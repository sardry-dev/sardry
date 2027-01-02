// 絵文字ピッカーのコンテンツ領域（検索結果・最近使った・デッキ・パック・カテゴリ）。

import 'package:emoji_picker_flutter/emoji_picker_flutter.dart' show Category;
import 'package:material_ui/material_ui.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import 'emoji_deck_settings.dart';
import 'emoji_item.dart';
import 'emoji_packs.dart';
import 'emoji_picker_grid.dart';
import 'emoji_search.dart';

class EmojiPickerSections extends StatelessWidget {
  const EmojiPickerSections({
    super.key,
    required this.catalog,
    required this.deckState,
    required this.tab,
    required this.query,
    required this.normalMode,
    required this.onEditDeck,
    required this.onOpenAddMode,
    required this.onAddDefaults,
    required this.tileBuilder,
  });

  final EmojiCatalog catalog;
  final EmojiDeckState deckState;
  final EmojiPickerTab tab;
  final String query;
  final bool normalMode;
  final VoidCallback onEditDeck;
  final VoidCallback onOpenAddMode;
  final VoidCallback onAddDefaults;
  final Widget Function(BuildContext context, EmojiItem item) tileBuilder;

  @override
  Widget build(BuildContext context) {
    final trimmed = query.trim();
    if (trimmed.isNotEmpty) {
      return _buildSearchResults(context, trimmed);
    }
    return switch (tab.kind) {
      EmojiPickerTabKind.recents => _buildRecents(context),
      EmojiPickerTabKind.deck => _buildDeckTab(context),
      EmojiPickerTabKind.pack => _buildPackTab(context, tab.packId),
      EmojiPickerTabKind.category => _buildCategoryTab(
        context,
        tab.category ?? Category.SMILEYS,
      ),
    };
  }

  Widget _buildSearchResults(BuildContext context, String query) {
    final l10n = context.l10n;
    final colors = context.appColors;
    final results = EmojiSearchIndex.instance.search(query, catalog);
    if (results.isEmpty) {
      return Center(
        child: Text(
          l10n.chatEmojiSearchEmpty,
          style: TextStyle(fontSize: 12, color: colors.textMuted),
        ),
      );
    }
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (results.custom.isNotEmpty)
            EmojiSectionGrid(
              title: l10n.chatEmojiSearchCustomSection,
              count: results.custom.length,
              items: results.custom,
              scrollable: false,
              itemBuilder: tileBuilder,
            ),
          if (results.standard.isNotEmpty)
            EmojiSectionGrid(
              title: l10n.chatEmojiSearchStandardSection,
              count: results.standard.length,
              items: results.standard,
              scrollable: false,
              itemBuilder: tileBuilder,
            ),
        ],
      ),
    );
  }

  Widget _buildRecents(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.appColors;
    return EmojiSectionGrid(
      title: l10n.chatEmojiTabRecents,
      count: deckState.recents.length,
      items: deckState.recents,
      empty: Center(
        child: Text(
          l10n.chatEmojiNoRecents,
          style: TextStyle(fontSize: 12, color: colors.textMuted),
        ),
      ),
      itemBuilder: tileBuilder,
    );
  }

  Widget _buildDeckTab(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.appColors;
    final items = deckState.deck;
    final editButton = normalMode
        ? TextButton(
            key: const Key('emojiPicker.deck.edit'),
            onPressed: onEditDeck,
            style: TextButton.styleFrom(
              foregroundColor: colors.accentBright,
              visualDensity: VisualDensity.compact,
            ),
            child: Text(l10n.chatEmojiDeckEdit),
          )
        : null;
    if (items.isEmpty) {
      return EmojiSectionGrid(
        title: l10n.chatEmojiTabDeck,
        count: 0,
        items: const [],
        itemBuilder: tileBuilder,
        trailing: editButton,
        empty: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.chatEmojiDeckEmpty,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: colors.textSoft,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              l10n.chatEmojiDeckEmptyHint,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: colors.textMuted),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                if (normalMode)
                  FilledButton(
                    key: const Key('emojiPicker.deck.emptyAdd'),
                    onPressed: onOpenAddMode,
                    style: FilledButton.styleFrom(
                      backgroundColor: colors.accentBright,
                      foregroundColor: colors.onAccent,
                    ),
                    child: Text(l10n.chatEmojiDeckAdd),
                  ),
                OutlinedButton(
                  key: const Key('emojiPicker.deck.emptyAddDefaults'),
                  onPressed: onAddDefaults,
                  child: Text(l10n.chatEmojiDeckAddDefaults),
                ),
              ],
            ),
          ],
        ),
      );
    }
    return EmojiSectionGrid(
      title: l10n.chatEmojiTabDeck,
      count: items.length,
      trailing: editButton,
      items: items,
      itemBuilder: tileBuilder,
    );
  }

  Widget _buildPackTab(BuildContext context, String? packId) {
    EmojiPack? pack;
    for (final p in catalog.packs) {
      if (p.id == packId) {
        pack = p;
        break;
      }
    }
    if (pack == null) {
      return EmojiSectionGrid(items: const [], itemBuilder: tileBuilder);
    }
    final items = [
      for (final image in pack.images)
        EmojiItem.custom(
          mxc: image.mxc.toString(),
          shortcode: image.shortcode,
          packSlug: pack.slug,
        ),
    ];
    return EmojiSectionGrid(
      title: pack.displayName,
      count: items.length,
      items: items,
      itemBuilder: tileBuilder,
    );
  }

  Widget _buildCategoryTab(BuildContext context, Category category) {
    final l10n = context.l10n;
    final items = EmojiSearchIndex.instance.itemsForCategory(category);
    return EmojiSectionGrid(
      title: emojiCategoryLabel(category, l10n),
      count: items.length,
      items: items,
      itemBuilder: tileBuilder,
    );
  }
}
