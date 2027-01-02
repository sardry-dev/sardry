// リアクションデッキの編集 UI（並び替え状態管理・ヘッダー・空状態）。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../app/widgets/mxc_image.dart';
import 'emoji_deck_settings.dart';
import 'emoji_item.dart';
import 'emoji_packs.dart';
import 'emoji_picker_header.dart';
import 'reaction_deck_grid.dart';

class ReactionDeckEditor extends ConsumerStatefulWidget {
  const ReactionDeckEditor({
    super.key,
    required this.catalog,
    required this.onAdd,
    required this.onClose,
    this.imageBuilder,
  });

  final EmojiCatalog catalog;
  final VoidCallback onAdd;
  final VoidCallback onClose;
  final MxcImageBuilder? imageBuilder;

  @override
  ConsumerState<ReactionDeckEditor> createState() => _ReactionDeckEditorState();
}

class _ReactionDeckEditorState extends ConsumerState<ReactionDeckEditor> {
  List<EmojiItem>? _localDeck;
  String? _draggingKey;
  List<EmojiItem>? _dragBaseItems;
  int _dragGeneration = 0;
  bool _showLimitNotice = false;

  List<EmojiItem> _currentDisplayedItems() =>
      _localDeck ??
      ref.read(emojiDeckProvider).value?.deck ??
      const <EmojiItem>[];

  void _startDrag(int index) {
    final items = _currentDisplayedItems();
    if (index < 0 || index >= items.length) return;
    _dragGeneration++;
    setState(() {
      _draggingKey = items[index].storageKey;
      _dragBaseItems = List<EmojiItem>.of(items);
      _localDeck = List<EmojiItem>.of(items);
    });
  }

  void _hoverReorder(int targetIndex) {
    final key = _draggingKey;
    final local = _localDeck;
    if (key == null || local == null) return;
    final currentIndex = local.indexWhere((e) => e.storageKey == key);
    if (currentIndex < 0 ||
        targetIndex < 0 ||
        targetIndex >= local.length ||
        currentIndex == targetIndex) {
      return;
    }
    setState(() {
      final next = List<EmojiItem>.of(local);
      final item = next.removeAt(currentIndex);
      next.insert(targetIndex, item);
      _localDeck = next;
    });
  }

  void _handleDragEnd(EmojiItem item, bool wasAccepted) {
    if (_draggingKey != item.storageKey) return;
    if (wasAccepted) {
      _finishDrag();
    } else {
      _cancelDrag(_dragGeneration);
    }
  }

  void _finishDrag() {
    final base = _dragBaseItems;
    final local = _localDeck;
    final key = _draggingKey;
    var from = -1;
    var to = -1;
    if (base != null && local != null && key != null) {
      from = base.indexWhere((e) => e.storageKey == key);
      to = local.indexWhere((e) => e.storageKey == key);
    }
    // await 前にドラッグ状態をクリアし、確定保存の待機中に新しいドラッグや
    // 削除が始まっても古いローカル状態を参照しないようにする。
    _dragGeneration++;
    if (mounted) {
      setState(() {
        _draggingKey = null;
        _dragBaseItems = null;
        _localDeck = null;
      });
    }
    if (from >= 0 && to >= 0 && from != to) {
      unawaited(ref.read(emojiDeckProvider.notifier).reorderDeck(from, to));
    }
  }

  void _cancelDrag(int generation) {
    if (!mounted || generation != _dragGeneration) return;
    setState(() {
      _draggingKey = null;
      _dragBaseItems = null;
      _localDeck = null;
    });
  }

  Future<void> _remove(EmojiItem item) async {
    _dragGeneration++;
    if (mounted) {
      setState(() {
        _localDeck = null;
        _draggingKey = null;
        _dragBaseItems = null;
      });
    }
    await ref.read(emojiDeckProvider.notifier).removeFromDeck(item);
  }

  void _moveBy(int index, int delta) {
    unawaited(ref.read(emojiDeckProvider.notifier).moveDeckBy(index, delta));
  }

  Future<void> _addDefaults() async {
    final result = await ref
        .read(emojiDeckProvider.notifier)
        .addDefaultDeckItems();
    if (!mounted) return;
    setState(() => _showLimitNotice = result.limitReached);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final l10n = context.l10n;
    final persisted =
        ref.watch(emojiDeckProvider).value?.deck ?? const <EmojiItem>[];
    final items = _localDeck ?? persisted;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
          decoration: BoxDecoration(
            color: colors.accentSurface,
            border: Border(bottom: BorderSide(color: colors.border)),
          ),
          child: Row(
            children: [
              IconButton(
                key: const Key('emojiPicker.deckEditor.back'),
                tooltip: l10n.chatEmojiDeckBackToPicker,
                onPressed: widget.onClose,
                icon: Icon(
                  Icons.arrow_back,
                  size: 18,
                  color: colors.accentBright,
                ),
                visualDensity: VisualDensity.compact,
              ),
              Expanded(
                child: Text(
                  l10n.chatEmojiDeckEditTitle,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: colors.textStrong,
                  ),
                ),
              ),
              TextButton.icon(
                key: const Key('emojiPicker.deckEditor.add'),
                onPressed: widget.onAdd,
                style: TextButton.styleFrom(
                  foregroundColor: colors.textStrong,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                icon: const Icon(Icons.add, size: 16),
                label: Text(l10n.chatEmojiDeckAdd),
              ),
              const SizedBox(width: 4),
              FilledButton(
                key: const Key('emojiPicker.deckEditor.done'),
                onPressed: widget.onClose,
                style: FilledButton.styleFrom(
                  backgroundColor: colors.accentBright,
                  foregroundColor: colors.onAccent,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                child: Text(l10n.chatEmojiDeckDone),
              ),
            ],
          ),
        ),
        if (_showLimitNotice)
          EmojiDeckLimitNotice(
            message: l10n.chatEmojiDeckLimitReached(kMaxReactionDeckEmojis),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text(
            l10n.chatEmojiDeckQuickReactionNote,
            style: TextStyle(fontSize: 11, color: colors.textDim),
          ),
        ),
        Expanded(
          child: items.isEmpty
              ? _buildEmpty(context)
              : ReactionDeckGrid(
                  items: items,
                  draggingKey: _draggingKey,
                  catalog: widget.catalog,
                  imageBuilder: widget.imageBuilder,
                  onStartDrag: _startDrag,
                  onHoverIndex: _hoverReorder,
                  onDragEnd: _handleDragEnd,
                  onRemove: (item) => unawaited(_remove(item)),
                  onMoveBy: _moveBy,
                  onAdd: widget.onAdd,
                ),
        ),
      ],
    );
  }

  Widget _buildEmpty(BuildContext context) {
    final colors = context.appColors;
    final l10n = context.l10n;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.chatEmojiDeckEmpty,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: colors.textSoft,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.chatEmojiDeckEmptyHint,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, color: colors.textMuted),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                FilledButton(
                  key: const Key('emojiPicker.deckEditor.emptyAdd'),
                  onPressed: widget.onAdd,
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.accentBright,
                    foregroundColor: colors.onAccent,
                  ),
                  child: Text(l10n.chatEmojiDeckAdd),
                ),
                OutlinedButton(
                  key: const Key('emojiPicker.deckEditor.addDefaults'),
                  onPressed: () => unawaited(_addDefaults()),
                  child: Text(l10n.chatEmojiDeckAddDefaults),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
