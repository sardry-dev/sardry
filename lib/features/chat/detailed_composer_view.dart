// 詳細入力画面モード。
//
// - モバイル（幅 1000px 未満）では全画面、デスクトップでは半透明 scrim 上のモーダル。
// - 本文・カーソル・添付・返信/編集対象は通常コンポーザと共有する。
// - 送信成功時は自動で閉じ、失敗時は開いたまま編集を続けられる。

import 'dart:async';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/responsive.dart';
import '../../app/theme.dart';
import '../../l10n/generated/app_localizations.dart';
import '../settings/general_settings.dart';
import 'chat_settings.dart';
import 'composer_draft.dart';
import 'composer_keyboard.dart';
import 'composer_state.dart';
import 'composer_ui_state.dart';
import 'detailed_composer_discard_dialog.dart';
import 'detailed_composer_frame.dart';
import 'detailed_composer_header.dart';
import 'detailed_composer_preview.dart';
import 'detailed_composer_toolbar.dart';
import 'image_crop_dialog_result.dart';
import 'mention_list.dart';
import 'pending_attachment_list.dart';
import 'pending_attachment_preview.dart';
import 'pending_file.dart';
import 'random_file_name.dart';
import 'reactions.dart';
import 'target_bar.dart';

/// 詳細ルートを除去し、上に開いているダイアログ等も閉じる。
///
/// 上のルートを先に pop すると詳細ルートが再ビルドされ破棄済み controller を
/// 参照する恐れがあるため、詳細ルートを removeRoute した後に [anchorRoute] より
/// 上のルートだけを閉じる。
void _dismissRoute(
  NavigatorState navigator,
  Route<dynamic> route, {
  Route<dynamic>? anchorRoute,
}) {
  if (!navigator.mounted || !route.isActive) return;
  final wasCurrent = route.isCurrent;
  navigator.removeRoute(route);
  if (!wasCurrent) {
    navigator.popUntil(
      (r) => (anchorRoute != null && identical(r, anchorRoute)) || r.isFirst,
    );
  }
}

/// 詳細入力画面のセッション。背面の Composer が破棄されたときに安全に閉じる。
class DetailedComposerSession {
  DetailedComposerSession._(
    this._navigator,
    this._route,
    this._anchorRoute,
    this.closed,
  );

  final NavigatorState _navigator;
  final Route<void> _route;
  final Route<dynamic>? _anchorRoute;

  /// 詳細入力画面が閉じられたときに完了する。
  final Future<void> closed;

  bool _closeRequested = false;

  /// 詳細入力画面を閉じる。既に閉じている・閉じる途中なら何もしない。
  void close() {
    if (_closeRequested) return;
    _closeRequested = true;
    _dismissRoute(_navigator, _route, anchorRoute: _anchorRoute);
  }
}

/// 詳細入力画面を開く。閉じるまでに送信成功などで自動的に閉じることもある。
DetailedComposerSession showDetailedComposer(
  BuildContext context, {
  required Room room,
  required String composerKey,
  required bool canSend,
  required Future<bool> Function() onSend,
  required Future<void> Function() onPickFiles,
  required Future<void> Function() onPasteImage,
  required Future<void> Function(DropDoneDetails details) onDrop,
  required VoidCallback onCancelTarget,
  String? threadRootId,
  String? hint,
}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  final anchorRoute = ModalRoute.of(context);
  final route = PageRouteBuilder<void>(
    opaque: false,
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 160),
    reverseTransitionDuration: const Duration(milliseconds: 120),
    pageBuilder: (context, animation, secondaryAnimation) =>
        DetailedComposerView(
          room: room,
          composerKey: composerKey,
          canSend: canSend,
          onSend: onSend,
          onPickFiles: onPickFiles,
          onPasteImage: onPasteImage,
          onDrop: onDrop,
          onCancelTarget: onCancelTarget,
          anchorRoute: anchorRoute,
          threadRootId: threadRootId,
          hint: hint,
        ),
    transitionsBuilder: (context, animation, secondaryAnimation, child) =>
        FadeTransition(opacity: animation, child: child),
  );
  final closed = navigator.push<void>(route);
  return DetailedComposerSession._(navigator, route, anchorRoute, closed);
}

class DetailedComposerView extends ConsumerStatefulWidget {
  const DetailedComposerView({
    super.key,
    required this.room,
    required this.composerKey,
    required this.canSend,
    required this.onSend,
    required this.onPickFiles,
    required this.onPasteImage,
    required this.onDrop,
    required this.onCancelTarget,
    this.anchorRoute,
    this.threadRootId,
    this.hint,
  });

  final Room room;
  final String composerKey;
  final bool canSend;
  final Future<bool> Function() onSend;
  final Future<void> Function() onPickFiles;
  final Future<void> Function() onPasteImage;
  final Future<void> Function(DropDoneDetails details) onDrop;
  final VoidCallback onCancelTarget;
  final Route<dynamic>? anchorRoute;
  final String? threadRootId;
  final String? hint;

  @override
  ConsumerState<DetailedComposerView> createState() =>
      _DetailedComposerViewState();
}

class _DetailedComposerViewState extends ConsumerState<DetailedComposerView> {
  final _focus = FocusNode();
  bool _confirmingClose = false;
  bool _cropping = false;

  String get _key => widget.composerKey;

  /// 下書き本文は `composerDraftProvider` が所有する controller を借りる。
  TextEditingController get _controller =>
      ref.read(composerDraftProvider(_key));

  ComposerUiController get _ui => ref.read(composerUiProvider(_key).notifier);

  @override
  void initState() {
    super.initState();
    _focus.onKeyEvent = _onKey;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    final ui = ref.read(composerUiProvider(_key));
    final sendKeyMode =
        (ref.read(chatSettingsProvider).value ?? const ChatSettings())
            .sendKeyMode;
    return handleComposerKeyEvent(
      event: e,
      controller: _controller,
      sendKeyMode: sendKeyMode,
      mentionCandidates: ui.mentionCandidates,
      mentionIndex: ui.mentionIndex,
      onNextMention: _ui.nextMention,
      onPreviousMention: _ui.previousMention,
      onInsertMention: _insertMention,
      onClearMentionCandidates: _ui.clearMentionCandidates,
      onSend: () => unawaited(_handleSend()),
      onEscape: () {
        final target = ref.read(composerTargetProvider(_key));
        if (!target.isEmpty) {
          widget.onCancelTarget();
          _focus.requestFocus();
          return true;
        }
        unawaited(_requestClose());
        return true;
      },
      onPasteImage: () {
        if (ui.sending) return;
        unawaited(widget.onPasteImage());
      },
      isMobile: ref.read(isMobilePlatformProvider),
    );
  }

  void _close() {
    final route = ModalRoute.of(context);
    if (route == null) return;
    _dismissRoute(
      Navigator.of(context, rootNavigator: true),
      route,
      anchorRoute: widget.anchorRoute,
    );
  }

  Future<void> _requestClose() async {
    if (_confirmingClose) return;
    if (ref.read(composerUiProvider(_key)).sending) return;
    final target = ref.read(composerTargetProvider(_key));
    final ui = ref.read(composerUiProvider(_key));
    final hasDraft =
        _controller.text.isNotEmpty || ui.pending.isNotEmpty || !target.isEmpty;
    if (!hasDraft) {
      _close();
      return;
    }

    _confirmingClose = true;
    final bool? discard;
    try {
      discard = await showDetailedComposerDiscardDialog(context);
    } finally {
      _confirmingClose = false;
    }
    if (!mounted) return;
    if (discard == true) {
      _controller.clear();
      _ui.clearPending();
      ref.read(composerTargetProvider(_key).notifier).clear();
      _ui.clearMentionCandidates();
      _close();
    } else {
      _focus.requestFocus();
    }
  }

  Future<void> _handleSend() async {
    final sent = await widget.onSend();
    if (!mounted) return;
    if (sent) {
      _close();
    } else {
      _focus.requestFocus();
    }
  }

  Future<void> _cropPending(PendingFile file) async {
    if (_cropping) return;
    final pending = ref.read(composerUiProvider(_key)).pending;
    final index = pending.indexWhere(
      (candidate) => identical(candidate.id, file.id),
    );
    if (index < 0) return;
    final current = pending[index];
    _cropping = true;
    final cropKey = _key;
    try {
      final updated = await cropPendingFile(context, current);
      if (!mounted || _key != cropKey || updated == null) return;
      if (ref.read(composerUiProvider(cropKey)).sending) return;
      ref
          .read(composerUiProvider(cropKey).notifier)
          .replacePending(current, updated);
    } finally {
      _cropping = false;
    }
  }

  Future<void> _pickEmoji() async {
    final emoji = await pickEmoji(context);
    if (!mounted || emoji == null) return;
    insertTextAtSelection(_controller, emoji);
    _focus.requestFocus();
  }

  void _insertMention(MentionCandidate candidate) {
    final inserted = insertMentionIntoController(_controller, candidate);
    _ui.clearMentionCandidates();
    if (inserted) _focus.requestFocus();
  }

  void _insertMentionTrigger() {
    final controller = _controller;
    final sel = controller.selection;
    final text = controller.text;
    final start = sel.isValid && sel.start >= 0 && sel.end <= text.length
        ? sel.start
        : text.length;
    final needsSpace =
        start > 0 && !RegExp(r'\s').hasMatch(text.substring(start - 1, start));
    insertTextAtSelection(controller, needsSpace ? ' @' : '@');
    _focus.requestFocus();
  }

  String _destination(AppLocalizations l10n) {
    if (widget.threadRootId != null) {
      return l10n.chatDetailedComposerDestinationThread;
    }
    final name = widget.room.getLocalizedDisplayname();
    if (widget.room.isDirectChat) {
      return l10n.chatDetailedComposerDestinationDirect(name);
    }
    return l10n.chatDetailedComposerDestinationRoom(name);
  }

  @override
  Widget build(BuildContext context) {
    // 詳細画面が開いている間は下書き controller が破棄されないよう購読する。
    final controller = ref.watch(composerDraftProvider(_key));
    final target = ref.watch(composerTargetProvider(_key));
    final ui = ref.watch(composerUiProvider(_key));
    final isMobile = ref.watch(isMobilePlatformProvider);
    final chatSettings =
        ref.watch(chatSettingsProvider).value ?? const ChatSettings();
    final randomFileNameMode =
        (ref.watch(generalSettingsProvider).value ?? const GeneralSettings())
            .randomFileNameMode;
    ref.listen(composerTargetProvider(_key), (prev, next) {
      if (!next.isEmpty) _focus.requestFocus();
    });

    // ヘッダー・ツールバー・候補リスト・余白等を含むパネル全体を入力欄の
    // タップ領域に含め、パネル外（デスクトップの背景など）のタップだけで
    // フォーカスを外す。behavior を opaque にして余白も領域内として扱う。
    final panel = TapRegion(
      groupId: EditableText,
      behavior: HitTestBehavior.opaque,
      child: DropTarget(
        onDragEntered: (_) {
          if (ref.read(composerUiProvider(_key)).sending) return;
          _ui.setDragging(true);
        },
        onDragExited: (_) => _ui.setDragging(false),
        onDragDone: (details) {
          _ui.setDragging(false);
          if (ref.read(composerUiProvider(_key)).sending) return;
          unawaited(widget.onDrop(details));
        },
        child: _buildPanel(
          context,
          controller: controller,
          target: target,
          ui: ui,
          chatSettings: chatSettings,
          isMobile: isMobile,
          randomFileNameMode: randomFileNameMode,
        ),
      ),
    );

    return DetailedComposerFrame(
      onRequestClose: () => unawaited(_requestClose()),
      child: panel,
    );
  }

  Widget _buildPanel(
    BuildContext context, {
    required TextEditingController controller,
    required ComposerTarget target,
    required ComposerUiState ui,
    required ChatSettings chatSettings,
    required bool isMobile,
    required RandomFileNameMode randomFileNameMode,
  }) {
    final colors = context.appColors;
    final l10n = context.l10n;
    final editing = target.editing != null;
    final inputHint = widget.canSend
        ? (widget.hint ??
              l10n.chatComposerHint(widget.room.getLocalizedDisplayname()))
        : widget.room.encrypted && !widget.room.client.encryptionEnabled
        ? l10n.chatCannotPostNoEncryption
        : l10n.chatCannotPost;
    final canEdit = widget.canSend && !ui.sending;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DetailedComposerHeader(
          destination: _destination(l10n),
          editing: editing,
          canEdit: canEdit,
          isMobile: isMobile,
          sendKeyMode: chatSettings.sendKeyMode,
          onClose: () => unawaited(_requestClose()),
          onSend: () => unawaited(_handleSend()),
        ),
        if (!target.isEmpty)
          TargetBar(target: target, onCancel: widget.onCancelTarget),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: ui.pending.isEmpty ? 1 : 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: Container(
                                key: const Key('detailedComposer.box'),
                                decoration: BoxDecoration(
                                  color: colors.card,
                                  borderRadius: MvRadius.brLg,
                                  border: Border.all(
                                    color: ui.dragging
                                        ? colors.accentBright
                                        : colors.border,
                                    width: ui.dragging ? 1.5 : 1,
                                  ),
                                ),
                                child: TextField(
                                  key: const Key('detailedComposer.input'),
                                  controller: controller,
                                  focusNode: _focus,
                                  enabled: widget.canSend,
                                  readOnly: ui.sending,
                                  minLines: null,
                                  maxLines: null,
                                  expands: true,
                                  textAlignVertical: TextAlignVertical.top,
                                  keyboardType: TextInputType.multiline,
                                  textInputAction: TextInputAction.newline,
                                  // モバイルのタッチでもパネル外タップで
                                  // フォーカスと IME を閉じる。
                                  onTapOutside: (_) => _focus.unfocus(),
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: colors.text,
                                    height: 1.5,
                                  ),
                                  decoration: InputDecoration(
                                    hintText: inputHint,
                                    filled: false,
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    disabledBorder: InputBorder.none,
                                    contentPadding: const EdgeInsets.fromLTRB(
                                      16,
                                      14,
                                      16,
                                      12,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            if (chatSettings.showDetailedComposerPreview)
                              Expanded(
                                child: DetailedComposerPreview(
                                  controller: controller,
                                  room: widget.room,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (ui.mentionCandidates.isNotEmpty)
                        Flexible(
                          fit: FlexFit.loose,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 220),
                            child: SingleChildScrollView(
                              child: MentionList(
                                candidates: ui.mentionCandidates,
                                selected: ui.mentionIndex,
                                onSelect: _insertMention,
                              ),
                            ),
                          ),
                        ),
                      DetailedComposerToolbar(
                        canEdit: canEdit,
                        onPickFiles: () => unawaited(widget.onPickFiles()),
                        onPickEmoji: () => unawaited(_pickEmoji()),
                        onInsertMention: _insertMentionTrigger,
                        previewVisible:
                            chatSettings.showDetailedComposerPreview,
                        onTogglePreview: (visible) {
                          if (!mounted) return false;
                          unawaited(
                            ref
                                .read(chatSettingsProvider.notifier)
                                .change(
                                  (s) => s.copyWith(
                                    showDetailedComposerPreview: visible,
                                  ),
                                ),
                          );
                          return true;
                        },
                        onMenuClosed: _focus.requestFocus,
                      ),
                    ],
                  ),
                ),
                if (ui.pending.isNotEmpty)
                  Expanded(
                    flex: 2,
                    child: PendingAttachmentList(
                      files: ui.pending,
                      enabled: canEdit,
                      randomFileNameMode: randomFileNameMode,
                      onToggleRandomFileName: (file, randomize) {
                        if (!mounted) return false;
                        final latest = ref.read(composerUiProvider(_key));
                        if (latest.sending) return false;
                        final index = latest.pending.indexWhere(
                          (candidate) => identical(candidate.id, file.id),
                        );
                        if (index < 0) return false;
                        final current = latest.pending[index];
                        final mode =
                            (ref.read(generalSettingsProvider).value ??
                                    const GeneralSettings())
                                .randomFileNameMode;
                        return _ui.setPendingRandomizeFileNameOverride(
                          current,
                          randomizeFileNameOverrideFor(
                            mode: mode,
                            name: current.name,
                            bytes: current.bytes,
                            randomize: randomize,
                          ),
                        );
                      },
                      onRemove: _ui.removePending,
                      onReorder: _ui.reorderPending,
                      onTapImage: (file) {
                        if (!mounted) return;
                        final latest = ref.read(composerUiProvider(_key));
                        if (latest.sending) return;
                        unawaited(
                          showPendingAttachmentPreview(
                            context,
                            files: latest.pending,
                            initialFile: file,
                            onRemove: (removed) {
                              if (!mounted) return;
                              if (ref.read(composerUiProvider(_key)).sending) {
                                return;
                              }
                              _ui.removePending(removed);
                            },
                            onReplace: (oldFile, newFile) {
                              if (!mounted) return false;
                              if (ref.read(composerUiProvider(_key)).sending) {
                                return false;
                              }
                              return _ui.replacePending(oldFile, newFile);
                            },
                          ),
                        );
                      },
                      onCrop: (file) => unawaited(_cropPending(file)),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
