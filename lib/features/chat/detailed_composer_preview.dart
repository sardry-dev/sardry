// 詳細入力画面の Markdown プレビュー。
//
// 入力中の本文を送信後と同じ MarkdownText で描画する。
// プレビューへのタップ・選択・スクロールで入力欄のフォーカスが外れないよう、
// パネル全体と同じ TapRegion グループに属し、プレビュー内の選択領域は
// フォーカスを要求しない FocusNode を使う。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import 'emoji_packs_provider.dart';
import 'message_body.dart';

class DetailedComposerPreview extends ConsumerStatefulWidget {
  const DetailedComposerPreview({
    super.key,
    required this.controller,
    required this.room,
  });

  final TextEditingController controller;
  final Room room;

  @override
  ConsumerState<DetailedComposerPreview> createState() =>
      _DetailedComposerPreviewState();
}

class _DetailedComposerPreviewState
    extends ConsumerState<DetailedComposerPreview> {
  late final ValueNotifier<String> _body;
  late final FocusNode _selectionFocusNode;

  @override
  void initState() {
    super.initState();
    _body = ValueNotifier<String>(widget.controller.text);
    widget.controller.addListener(_onControllerChanged);
    _selectionFocusNode = FocusNode(
      debugLabel: 'DetailedComposerPreviewSelection',
      canRequestFocus: false,
    );
  }

  @override
  void didUpdateWidget(covariant DetailedComposerPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _onControllerChanged();
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _body.dispose();
    _selectionFocusNode.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    final text = widget.controller.text;
    if (text != _body.value) _body.value = text;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final l10n = context.l10n;
    final catalog = ref.watch(emojiCatalogProvider(widget.room.id));

    return ValueListenableBuilder<String>(
      valueListenable: _body,
      builder: (context, body, _) {
        return SingleChildScrollView(
          key: const Key('detailedComposer.preview'),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          child: body.trim().isEmpty
              ? Text(
                  l10n.chatDetailedComposerPreviewEmpty,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    fontStyle: FontStyle.italic,
                    color: colors.textDim,
                  ),
                )
              : MarkdownText(
                  body,
                  catalog: catalog,
                  room: widget.room,
                  myUserId: widget.room.client.userID,
                  selectionFocusNode: _selectionFocusNode,
                ),
        );
      },
    );
  }
}
