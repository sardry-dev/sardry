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
import 'composer_markdown.dart';
import 'emoji_packs_provider.dart';
import 'mention_view.dart';
import 'message_body.dart';
import 'room_link_view.dart';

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
  static final _emptyParsed = (
    mentions: EventMentionSet.empty,
    roomLinks: EventRoomLinkSet.empty,
  );

  late final ValueNotifier<String> _body;
  late final FocusNode _selectionFocusNode;
  String? _parsedText;
  Room? _parsedRoom;
  ({EventMentionSet mentions, EventRoomLinkSet roomLinks}) _parsed =
      _emptyParsed;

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
    if (oldWidget.room != widget.room) {
      _parsedText = null;
      _parsedRoom = null;
    }
  }

  ({EventMentionSet mentions, EventRoomLinkSet roomLinks}) _parse(
    String trimmed,
  ) {
    if (_parsedText == trimmed && _parsedRoom == widget.room) return _parsed;
    final parsed = parseComposerMarkdown(trimmed, widget.room);
    _parsedText = trimmed;
    _parsedRoom = widget.room;
    _parsed = parsed;
    return parsed;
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
        // 送信時（composer_send.dart）と同じく前後の空白を除いた本文を描画する。
        final trimmed = body.trim();
        final parsed = trimmed.isEmpty ? _emptyParsed : _parse(trimmed);
        return SingleChildScrollView(
          key: const Key('detailedComposer.preview'),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          child: trimmed.isEmpty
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
                  trimmed,
                  catalog: catalog,
                  mentions: parsed.mentions,
                  roomLinks: parsed.roomLinks,
                  room: widget.room,
                  myUserId: widget.room.client.userID,
                  selectionFocusNode: _selectionFocusNode,
                ),
        );
      },
    );
  }
}
