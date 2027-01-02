// リアクションデッキ編集グリッド（直接ドラッグ並び替え・番号バッジ・削除・追加タイル）。

import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:material_ui/material_ui.dart';

import '../../app/l10n.dart';
import '../../app/responsive.dart';
import '../../app/theme.dart';
import '../../app/widgets/mxc_image.dart';
import 'emoji_item.dart';
import 'emoji_packs.dart';
import 'emoji_picker_grid.dart';

class ReactionDeckGrid extends StatelessWidget {
  const ReactionDeckGrid({
    super.key,
    required this.items,
    required this.draggingKey,
    required this.catalog,
    required this.onStartDrag,
    required this.onHoverIndex,
    required this.onDragEnd,
    required this.onRemove,
    required this.onMoveBy,
    required this.onAdd,
    this.imageBuilder,
  });

  final List<EmojiItem> items;
  final String? draggingKey;
  final EmojiCatalog catalog;
  final ValueChanged<int> onStartDrag;
  final ValueChanged<int> onHoverIndex;
  final void Function(EmojiItem item, bool wasAccepted) onDragEnd;
  final ValueChanged<EmojiItem> onRemove;
  final void Function(int index, int delta) onMoveBy;
  final VoidCallback onAdd;
  final MxcImageBuilder? imageBuilder;

  @override
  Widget build(BuildContext context) {
    final columns = isCompactLayout(context) ? 5 : 6;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          const spacing = 8.0;
          final available = constraints.maxWidth - spacing * (columns - 1);
          final cellSize = (available / columns).clamp(48.0, 60.0).toDouble();
          return Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: [
              for (var i = 0; i < items.length; i++)
                _buildCell(context, i, items[i], cellSize),
              _buildAddTile(context, cellSize),
            ],
          );
        },
      ),
    );
  }

  Widget _buildBadge(BuildContext context, int index) {
    if (index >= 6) return const SizedBox.shrink();
    final colors = context.appColors;
    return Positioned(
      top: 3,
      left: 3,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
        decoration: BoxDecoration(
          color: colors.accentSurface,
          borderRadius: MvRadius.brSm,
        ),
        child: Text(
          '${index + 1}',
          style: MvFonts.monoStyle.copyWith(
            fontSize: 9,
            fontWeight: FontWeight.w700,
            color: colors.accentText,
          ),
        ),
      ),
    );
  }

  Widget _buildCell(
    BuildContext context,
    int index,
    EmojiItem item,
    double size,
  ) {
    final colors = context.appColors;
    final l10n = context.l10n;
    final emojiSize = item is UnicodeEmojiItem ? 26.0 : 28.0;

    Widget cellContent({required bool placeholder, Key? contentKey}) {
      return Container(
        key: contentKey,
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: placeholder ? colors.base : colors.cardRaised,
          borderRadius: MvRadius.brLg,
          border: placeholder
              ? null
              : Border.all(color: colors.border, width: 1.2),
        ),
        child: Stack(
          children: [
            if (placeholder)
              Positioned.fill(
                child: CustomPaint(
                  painter: _DashedBorderPainter(
                    color: colors.accentBright,
                    fillColor: colors.base,
                    radius: MvRadius.lg.x,
                  ),
                ),
              )
            else
              Center(
                child: EmojiVisual(
                  item: item,
                  catalog: catalog,
                  size: emojiSize,
                  imageBuilder: imageBuilder,
                ),
              ),
            _buildBadge(context, index),
          ],
        ),
      );
    }

    final feedback = SizedBox(
      width: 64,
      height: 64,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.accentSurface,
          borderRadius: MvRadius.brXl,
          border: Border.all(color: colors.accentBright, width: 1.8),
          boxShadow: [
            BoxShadow(
              color: colors.shadow,
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Center(
          child: EmojiVisual(
            item: item,
            catalog: catalog,
            size: emojiSize,
            imageBuilder: imageBuilder,
          ),
        ),
      ),
    );

    final removeButton = Positioned(
      top: -18,
      right: -18,
      child: Tooltip(
        message: l10n.chatEmojiDeckRemove,
        child: Semantics(
          button: true,
          label: l10n.chatEmojiDeckRemove,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: Key('emojiPicker.deck.remove.$index'),
              customBorder: const CircleBorder(),
              onTap: () => onRemove(item),
              child: SizedBox(
                width: 40,
                height: 40,
                child: Align(
                  alignment: Alignment.topRight,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 18, right: 18),
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: colors.dangerSurface,
                        shape: BoxShape.circle,
                        border: Border.all(color: colors.danger),
                      ),
                      child: Icon(Icons.close, size: 11, color: colors.danger),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    return KeyedSubtree(
      key: ValueKey(item.storageKey),
      child: Semantics(
        key: ValueKey('emojiPicker.deck.semantics.${item.storageKey}'),
        container: true,
        customSemanticsActions: {
          CustomSemanticsAction(label: l10n.chatEmojiDeckMoveUp): () =>
              onMoveBy(index, -1),
          CustomSemanticsAction(label: l10n.chatEmojiDeckMoveDown): () =>
              onMoveBy(index, 1),
          CustomSemanticsAction(label: l10n.chatEmojiDeckRemove): () =>
              onRemove(item),
        },
        child: DragTarget<int>(
          onWillAcceptWithDetails: (details) {
            if (draggingKey == null) return false;
            onHoverIndex(index);
            return true;
          },
          onMove: (details) {
            if (draggingKey == null) return;
            onHoverIndex(index);
          },
          builder: (context, candidateData, rejectedData) => Stack(
            clipBehavior: Clip.none,
            children: [
              Draggable<int>(
                data: index,
                dragAnchorStrategy: pointerDragAnchorStrategy,
                feedback: feedback,
                childWhenDragging: cellContent(placeholder: true),
                onDragStarted: () => onStartDrag(index),
                onDragEnd: (details) => onDragEnd(item, details.wasAccepted),
                child: cellContent(
                  placeholder: false,
                  contentKey: Key('emojiPicker.deck.item.$index'),
                ),
              ),
              removeButton,
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAddTile(BuildContext context, double size) {
    final colors = context.appColors;
    final l10n = context.l10n;
    return Tooltip(
      message: l10n.chatEmojiDeckAdd,
      child: Semantics(
        button: true,
        label: l10n.chatEmojiDeckAdd,
        child: InkWell(
          key: const Key('emojiPicker.deck.addTile'),
          borderRadius: MvRadius.brLg,
          onTap: onAdd,
          child: SizedBox(
            width: size,
            height: size,
            child: CustomPaint(
              painter: _DashedBorderPainter(
                color: colors.borderStrong,
                fillColor: colors.base,
                radius: MvRadius.lg.x,
              ),
              child: Icon(Icons.add, size: 22, color: colors.textMuted),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({
    required this.color,
    required this.fillColor,
    required this.radius,
  });

  final Color color;
  final Color fillColor;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    canvas.drawRRect(rrect, Paint()..color = fillColor);
    final path = Path()..addRRect(rrect);
    final dashed = Path();
    const dash = 4.0;
    const gap = 3.0;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = (distance + dash).clamp(0.0, metric.length).toDouble();
        dashed.addPath(metric.extractPath(distance, end), Offset.zero);
        distance += dash + gap;
      }
    }
    canvas.drawPath(
      dashed,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.fillColor != fillColor ||
      oldDelegate.radius != radius;
}
