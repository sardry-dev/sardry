// ホバー中の絵文字を拡大表示し、デッキの登録／解除★トグルを出すバー。
//
// 絵文字が未ホバーでも常に 40px の高さを確保してレイアウトシフトを防ぐ。

import 'package:material_ui/material_ui.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../app/widgets/mxc_image.dart';
import 'emoji_item.dart';
import 'emoji_packs.dart';
import 'emoji_search.dart';
import 'emoji_visual.dart';

class EmojiPreviewBar extends StatelessWidget {
  const EmojiPreviewBar({
    super.key,
    required this.item,
    required this.catalog,
    required this.inDeck,
    required this.onToggleDeck,
    this.imageBuilder,
  });

  final EmojiItem? item;
  final EmojiCatalog catalog;
  final bool inDeck;
  final VoidCallback onToggleDeck;
  final MxcImageBuilder? imageBuilder;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final hovered = item;
    return DecoratedBox(
      key: const Key('emojiPicker.preview'),
      decoration: BoxDecoration(
        color: colors.card,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: SizedBox(
        height: 40,
        child: hovered == null
            ? const SizedBox.expand()
            : _buildContent(context, hovered),
      ),
    );
  }

  Widget _buildContent(BuildContext context, EmojiItem hovered) {
    final colors = context.appColors;
    final l10n = context.l10n;
    final locale = Localizations.maybeLocaleOf(context) ?? const Locale('ja');
    final Widget name;
    switch (hovered) {
      case UnicodeEmojiItem(:final emoji):
        name = Text(
          EmojiSearchIndex.instance.displayNameOf(emoji, locale),
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12, color: colors.textSoft),
        );
      case CustomEmojiItem(:final mxc, :final shortcode):
        String? packName;
        final uri = parseMxcUri(mxc);
        if (uri != null) packName = catalog.resolveByMxc(uri)?.packDisplayName;
        if (packName == null || packName.isEmpty) {
          for (final pack in catalog.packs) {
            if (pack.images.any((image) => image.mxc.toString() == mxc)) {
              packName = pack.displayName;
              break;
            }
          }
        }
        name = Row(
          children: [
            Flexible(
              child: Text(
                ':$shortcode:',
                overflow: TextOverflow.ellipsis,
                style: MvFonts.monoStyle.copyWith(
                  fontSize: 11,
                  color: colors.accentCode,
                ),
              ),
            ),
            if (packName != null && packName.isNotEmpty)
              Flexible(
                child: Text(
                  '・$packName',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: colors.textDim),
                ),
              ),
          ],
        );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          EmojiVisual(
            item: hovered,
            catalog: catalog,
            size: 24,
            imageBuilder: imageBuilder,
          ),
          const SizedBox(width: 8),
          Expanded(child: name),
          const SizedBox(width: 8),
          Tooltip(
            message: inDeck
                ? l10n.chatEmojiDeckRemoveAction
                : l10n.chatEmojiDeckAddAction,
            child: Semantics(
              button: true,
              label: inDeck
                  ? l10n.chatEmojiDeckRemoveAction
                  : l10n.chatEmojiDeckAddAction,
              child: InkWell(
                key: const Key('emojiPicker.preview.toggleDeck'),
                borderRadius: MvRadius.brSm,
                onTap: onToggleDeck,
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: inDeck ? colors.accentSurface : colors.input,
                    borderRadius: MvRadius.brSm,
                    border: Border.all(color: colors.border),
                  ),
                  child: Icon(
                    inDeck ? Icons.star : Icons.star_border,
                    size: 15,
                    color: inDeck ? colors.accentBright : colors.textMuted,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
