// メッセージ入力欄。
//
// - 設定した送信キー（Enter / Ctrl+Enter / Shift+Enter）で送信（IME 変換中は送信しない）
// - モバイルでは Enter による送信を行わず（メンション候補確定を除き改行として扱う）、
//   送信ボタンのタップでのみ送信する
// - 返信・編集のプレビューバー
// - 添付: ファイル選択 / ドラッグ＆ドロップ / クリップボードの画像を貼り付け（Ctrl+V）
// - @ で始まる入力でメンバーを補完（@user:server を挿入し、SDK がピルに変換する）

import 'dart:async';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:pasteboard/pasteboard.dart';

import '../../app/app.dart';
import '../../app/l10n.dart';
import '../../app/navigation.dart';
import '../../app/responsive.dart';
import '../../app/theme.dart';
import '../../core/logging.dart';
import '../../platform/heic_converter.dart';
import '../settings/general_settings.dart';
import 'attachment_preprocessor.dart';
import 'attachment_source_sheet.dart';
import 'chat_settings.dart';
import 'composer_draft.dart';
import 'composer_formatted_body.dart';
import 'composer_keyboard.dart';
import 'composer_state.dart';
import 'composer_ui_state.dart';
import 'detailed_composer_view.dart';
import 'emoji_packs.dart';
import 'emoji_packs_provider.dart';
import 'mention_list.dart';
import 'message_tile.dart';
import 'pending_attachment_preview.dart';
import 'pending_attachment_strip.dart';
import 'pending_file.dart';
import 'random_file_name.dart';
import 'reactions.dart';
import 'target_bar.dart';

export 'pending_file.dart';

part 'composer_attachments.dart';
part 'composer_mentions.dart';
part 'composer_send.dart';

class Composer extends ConsumerStatefulWidget {
  const Composer({
    super.key,
    required this.room,
    this.threadRootId,
    this.threadLastEventId,
    this.hint,
  });

  final Room room;
  final String? threadRootId;

  /// スレッド内の最新イベント（スレッド非対応クライアント向けの返信フォールバックに使う）。
  final String? Function()? threadLastEventId;
  final String? hint;

  /// メインタイムライン・スレッド・ボイスチャットで共通のコンポーザ外側余白。
  static const EdgeInsets outerPadding = EdgeInsets.all(10);

  @override
  ConsumerState<Composer> createState() => _ComposerState();
}

class _ComposerState extends ConsumerState<Composer> {
  late final VoidCallback _controllerListener;
  TextEditingController? _listeningController;
  final _focus = FocusNode();
  bool _requestedParticipants = false;
  bool _pickingAttachment = false;
  int _attachmentGeneration = 0;
  AttachmentSourceSheet? _attachmentSheet;
  List<User>? _fetchedParticipants;
  bool _detailedOpen = false;
  DetailedComposerSession? _detailedSession;
  ComposerDraftNotifier? _detailedDraftNotifier;

  String get _key => composerKey(widget.room.id, widget.threadRootId);

  /// 下書き本文は `composerDraftProvider` が所有する controller を借りる。
  TextEditingController get _controller =>
      ref.read(composerDraftProvider(_key));

  ComposerUiController get _ui => ref.read(composerUiProvider(_key).notifier);

  void _syncControllerListener(TextEditingController controller) {
    if (identical(_listeningController, controller)) return;
    _listeningController?.removeListener(_controllerListener);
    controller.addListener(_controllerListener);
    _listeningController = controller;
  }

  @override
  void initState() {
    super.initState();
    _controllerListener = _updateMentions;
    final controller = _controller;
    _syncControllerListener(controller);
    _focus.onKeyEvent = _onKey;
    _syncInitialTarget();
    if (controller.text.isNotEmpty) {
      // 詳細入力画面を開いたままシェル差し替えで Composer が作り直された
      // 直後だけ、残っている下書きへフォーカスを戻す。別画面やダイアログの
      // 入力欄からは奪わない。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _detailedOpen) return;
        final draftNotifier = ref.read(composerDraftProvider(_key).notifier);
        if (!draftNotifier.consumeFocusRestorePending()) return;
        if (_controller.text.isEmpty) return;
        final route = ModalRoute.of(context);
        if (route != null && !route.isCurrent) return;
        final primary = FocusManager.instance.primaryFocus;
        if (primary != null &&
            primary != _focus &&
            primary.hasFocus &&
            primary is! FocusScopeNode) {
          final primaryContext = primary.context;
          if (primaryContext == null) return;
          final primaryRoute = ModalRoute.of(primaryContext);
          // 別画面・ダイアログの入力欄なら奪わない。閉じられた詳細画面など
          // 現在のルートに属さないフォーカスは無視して下書きへ戻す。
          if (primaryRoute == null || primaryRoute.isCurrent) return;
        }
        _focus.requestFocus();
      });
    }
  }

  @override
  void didUpdateWidget(Composer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.room.id != widget.room.id ||
        oldWidget.threadRootId != widget.threadRootId) {
      _dismissAttachmentSheet();
      _attachmentGeneration++;
      _pickingAttachment = false;
      _syncControllerListener(_controller);
    }
    if (oldWidget.room.id != widget.room.id) {
      _requestedParticipants = false;
      _fetchedParticipants = null;
    }
    if (oldWidget.room.id != widget.room.id ||
        oldWidget.threadRootId != widget.threadRootId) {
      _syncInitialTarget();
    }
  }

  void _syncInitialTarget() {
    final target = ref.read(composerTargetProvider(_key));
    final e = target.editing;
    if (e != null && _controller.text.isEmpty) {
      final body = messageBodyOf(e);
      _controller.value = TextEditingValue(
        text: body,
        selection: TextSelection.collapsed(offset: body.length),
      );
    }
    if (!target.isEmpty && !_detailedOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_detailedOpen) _focus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _dismissAttachmentSheet();
    _attachmentGeneration++;
    _pickingAttachment = false;
    // 背面の Composer が消えても詳細入力画面が破棄済みの controller を
    // 参照しないよう、詳細ルートを閉じる。controller は下書き Provider が
    // 所有するため、ここでは破棄せずリスナーだけを外す。
    if (_detailedOpen) {
      _detailedDraftNotifier?.markFocusRestorePending();
    }
    _detailedSession?.close();
    _detailedSession = null;
    _detailedDraftNotifier = null;
    _listeningController?.removeListener(_controllerListener);
    _listeningController = null;
    _focus.dispose();
    super.dispose();
  }

  void _dismissAttachmentSheet() {
    final sheet = _attachmentSheet;
    _attachmentSheet = null;
    sheet?.dismiss();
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
      onSend: () => unawaited(_send()),
      onEscape: () {
        final target = ref.read(composerTargetProvider(_key));
        if (target.isEmpty) return false;
        _cancelTarget();
        return true;
      },
      onPasteImage: () => unawaited(_pasteImage()),
      isMobile: ref.read(isMobilePlatformProvider),
      // 空の状態で ↑ を押すと、自分の最後のメッセージを編集する（Discord と同じ）。
      onArrowUpEmpty: () {
        final last = _lastOwnMessage();
        if (last == null) return false;
        _startEdit(last);
        return true;
      },
    );
  }

  Future<void> _openDetailedComposer() async {
    if (_detailedOpen || !widget.room.canSendDefaultMessages) return;
    _detailedOpen = true;
    _detailedDraftNotifier = ref.read(composerDraftProvider(_key).notifier);
    _focus.unfocus();
    try {
      final session = showDetailedComposer(
        context,
        room: widget.room,
        composerKey: _key,
        canSend: widget.room.canSendDefaultMessages,
        onSend: _send,
        onPickFiles: _onAttachPressed,
        onPasteImage: _pasteImage,
        onDrop: _onDrop,
        onCancelTarget: _cancelTarget,
        threadRootId: widget.threadRootId,
        hint: widget.hint,
      );
      _detailedSession = session;
      await session.closed;
    } finally {
      _detailedSession = null;
      _detailedDraftNotifier = null;
      _detailedOpen = false;
      if (mounted) _focus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    final controller = ref.watch(composerDraftProvider(_key));
    _syncControllerListener(controller);
    final target = ref.watch(composerTargetProvider(_key));
    final ui = ref.watch(composerUiProvider(_key));
    final isMobile = ref.watch(isMobilePlatformProvider);
    final chatSettings =
        ref.watch(chatSettingsProvider).value ?? const ChatSettings();
    // 編集を始めたら本文を入力欄に入れる。
    ref.listen(composerTargetProvider(_key), (prev, next) {
      final e = next.editing;
      if (e != null && prev?.editing?.eventId != e.eventId) {
        final body = messageBodyOf(e);
        _controller.value = TextEditingValue(
          text: body,
          selection: TextSelection.collapsed(offset: body.length),
        );
      }
      if (!next.isEmpty && !_detailedOpen) _focus.requestFocus();
    });

    final canSend = widget.room.canSendDefaultMessages;
    final l10n = context.l10n;
    final hint =
        widget.hint ??
        l10n.chatComposerHint(widget.room.getLocalizedDisplayname());

    final box = Container(
      key: const Key('composer.box'),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: MvRadius.brXl,
        border: Border.all(
          color: ui.dragging ? colors.accentBright : colors.border,
          width: ui.dragging ? 1.5 : 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!target.isEmpty)
            TargetBar(target: target, onCancel: _cancelTarget),
          if (ui.pending.isNotEmpty)
            PendingAttachmentStrip(
              files: ui.pending,
              onRemove: _ui.removePending,
              onTapImage: (file) {
                if (!mounted) return;
                final openKey = _key;
                final latest = ref.read(composerUiProvider(openKey));
                if (latest.sending) return;
                unawaited(
                  showPendingAttachmentPreview(
                    context,
                    files: latest.pending,
                    initialFile: file,
                    onRemove: (removed) {
                      if (!mounted || _key != openKey) return;
                      if (ref.read(composerUiProvider(openKey)).sending) {
                        return;
                      }
                      _ui.removePending(removed);
                    },
                    onReplace: (oldFile, newFile) {
                      if (!mounted || _key != openKey) return false;
                      if (ref.read(composerUiProvider(openKey)).sending) {
                        return false;
                      }
                      return _ui.replacePending(oldFile, newFile);
                    },
                  ),
                );
              },
            ),
          TextField(
            key: const Key('composer.input'),
            controller: controller,
            focusNode: _focus,
            enabled: canSend,
            minLines: 1,
            maxLines: 8,
            keyboardType: TextInputType.multiline,
            textInputAction: TextInputAction.newline,
            // モバイルのタッチでも入力欄外タップでフォーカスと IME を閉じる。
            onTapOutside: (_) => _focus.unfocus(),
            style: TextStyle(fontSize: 14, color: colors.text),
            decoration: InputDecoration(
              hintText: canSend
                  ? hint
                  : widget.room.encrypted &&
                        !widget.room.client.encryptionEnabled
                  ? l10n.chatCannotPostNoEncryption
                  : l10n.chatCannotPost,
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
              contentPadding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Row(
              children: [
                IconButton(
                  tooltip: l10n.chatAttachFile,
                  onPressed: canSend ? _onAttachPressed : null,
                  icon: const Icon(
                    Icons.add_photo_alternate_outlined,
                    size: 20,
                  ),
                ),
                IconButton(
                  tooltip: l10n.chatEmoji,
                  onPressed: canSend
                      ? () async {
                          final catalog = ref.read(
                            emojiCatalogProvider(widget.room.id),
                          );
                          final emoji = await pickEmoji(
                            context,
                            catalog: catalog,
                            mode: EmojiPickerMode.text,
                          );
                          if (!mounted || emoji == null) return;
                          insertTextAtSelection(_controller, emoji);
                          _focus.requestFocus();
                        }
                      : null,
                  icon: const Icon(Icons.emoji_emotions_outlined, size: 20),
                ),
                IconButton(
                  key: const Key('composer.expand'),
                  tooltip: l10n.chatDetailedComposerOpen,
                  onPressed: canSend ? _openDetailedComposer : null,
                  icon: const Icon(Icons.open_in_full, size: 20),
                ),
                const Spacer(),
                Tooltip(
                  message: target.editing != null
                      ? isMobile
                            ? l10n.commonSave
                            : l10n.chatSaveWithShortcut(
                                chatSettings.sendKeyMode.shortcutLabel,
                              )
                      : isMobile
                      ? l10n.chatSend
                      : l10n.chatSendWithShortcut(
                          chatSettings.sendKeyMode.shortcutLabel,
                        ),
                  child: FilledButton.icon(
                    key: const Key('composer.send'),
                    onPressed: canSend && !ui.sending ? _send : null,
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    icon: const Icon(Icons.send, size: 16),
                    label: Text(
                      target.editing != null ? l10n.commonSave : l10n.chatSend,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    // Composer 内のボタン・メンション候補・添付ストリップ・余白等のタップでは
    // 入力欄の onTapOutside が発火しないようにまとめてタップ領域に含める。
    // behavior を opaque にして、子がヒットしない余白も領域内として扱う。
    return TapRegion(
      groupId: EditableText,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (ui.mentionCandidates.isNotEmpty)
            MentionList(
              candidates: ui.mentionCandidates,
              selected: ui.mentionIndex,
              onSelect: _insertMention,
            ),
          DropTarget(
            onDragEntered: (_) => _ui.setDragging(true),
            onDragExited: (_) => _ui.setDragging(false),
            onDragDone: (d) => unawaited(_onDrop(d)),
            child: box,
          ),
        ],
      ),
    );
  }
}
