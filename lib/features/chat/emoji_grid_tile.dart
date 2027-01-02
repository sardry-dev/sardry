// ピッカー内の絵文字セル。右クリック／長押しでデッキ登録メニューを出す。

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../app/widgets/mxc_image.dart';
import 'emoji_item.dart';
import 'emoji_packs.dart';
import 'emoji_visual.dart';

class EmojiGridTile extends StatelessWidget {
  const EmojiGridTile({
    super.key,
    required this.item,
    required this.catalog,
    required this.onTap,
    required this.onToggleDeck,
    this.onHoverChanged,
    this.textMode = true,
    this.disableUnavailable = true,
    this.inDeck = false,
    this.showDeckCheck = false,
    this.imageBuilder,
  });

  final EmojiItem item;
  final EmojiCatalog catalog;
  final VoidCallback? onTap;
  final VoidCallback onToggleDeck;
  final ValueChanged<bool>? onHoverChanged;
  final bool textMode;
  final bool disableUnavailable;
  final bool inDeck;
  final bool showDeckCheck;
  final MxcImageBuilder? imageBuilder;

  bool get _unavailable =>
      disableUnavailable &&
      textMode &&
      item is CustomEmojiItem &&
      item.resolveInsertText(catalog) == null;

  Future<void> _showContextMenu(
    BuildContext context,
    Offset globalPosition,
  ) async {
    final overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox?;
    if (overlay == null) return;
    final l10n = context.l10n;
    final colors = context.appColors;
    final selected = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(
        globalPosition & const Size(1, 1),
        Offset.zero & overlay.size,
      ),
      items: [
        PopupMenuItem<String>(
          key: const Key('emojiPicker.context.toggleDeck'),
          value: 'toggle',
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                inDeck ? Icons.star_border : Icons.star,
                size: 16,
                color: inDeck ? colors.textMuted : colors.accentBright,
              ),
              const SizedBox(width: 8),
              Text(
                inDeck
                    ? l10n.chatEmojiDeckRemoveAction
                    : l10n.chatEmojiDeckAddAction,
              ),
            ],
          ),
        ),
      ],
    );
    if (selected == 'toggle') onToggleDeck();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final l10n = context.l10n;
    final unavailable = _unavailable;
    final visual = EmojiVisual(
      item: item,
      catalog: catalog,
      size: item is UnicodeEmojiItem ? 26 : 28,
      imageBuilder: imageBuilder,
    );
    Widget content = Center(
      child: unavailable ? Opacity(opacity: 0.38, child: visual) : visual,
    );
    if (unavailable) {
      content = Tooltip(
        message: l10n.chatEmojiUnavailableInRoom,
        child: content,
      );
    }
    final decorated = DecoratedBox(
      decoration: BoxDecoration(
        color: showDeckCheck && inDeck
            ? colors.accentSurface
            : Colors.transparent,
        borderRadius: MvRadius.brMd,
        border: showDeckCheck && inDeck
            ? Border.all(color: colors.accentBright, width: 1.2)
            : null,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: MvRadius.brMd,
          hoverColor: colors.hover,
          onTap: unavailable ? null : onTap,
          child: content,
        ),
      ),
    );
    return MouseRegion(
      onEnter: (_) => onHoverChanged?.call(true),
      onExit: (_) => onHoverChanged?.call(false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onSecondaryTapDown: (details) =>
            unawaited(_showContextMenu(context, details.globalPosition)),
        onLongPressStart: (details) =>
            unawaited(_showContextMenu(context, details.globalPosition)),
        child: Stack(
          fit: StackFit.expand,
          children: [
            decorated,
            if (showDeckCheck && inDeck)
              Positioned(
                top: 2,
                right: 2,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: colors.accentBright,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.check, size: 10, color: colors.onAccent),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
