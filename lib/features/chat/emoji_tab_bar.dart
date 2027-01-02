// 下部カテゴリ／パックタブバー。

import 'package:material_ui/material_ui.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../app/widgets/mxc_image.dart';
import 'custom_emoji_view.dart';
import 'emoji_packs.dart';
import 'emoji_picker_tab.dart';
import 'emoji_search.dart';

class EmojiPickerTabBar extends StatelessWidget {
  const EmojiPickerTabBar({
    super.key,
    required this.selectedTab,
    required this.onSelected,
    required this.packs,
    this.imageBuilder,
  });

  final EmojiPickerTab selectedTab;
  final ValueChanged<EmojiPickerTab> onSelected;
  final List<EmojiPack> packs;
  final MxcImageBuilder? imageBuilder;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final l10n = context.l10n;
    final divider = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: SizedBox(
        width: 1,
        height: 22,
        child: ColoredBox(color: colors.border),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.cardRaised,
        border: Border(top: BorderSide(color: colors.border)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 46,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            children: [
              _EmojiTabButton(
                key: const Key('emojiPicker.tab.recents'),
                selected: selectedTab.kind == EmojiPickerTabKind.recents,
                tooltip: l10n.chatEmojiTabRecents,
                onTap: () => onSelected(recentsTab()),
                child: Icon(
                  Icons.access_time,
                  size: 20,
                  color: selectedTab.kind == EmojiPickerTabKind.recents
                      ? colors.accentBright
                      : colors.textMuted,
                ),
              ),
              _EmojiTabButton(
                key: const Key('emojiPicker.tab.deck'),
                selected: selectedTab.kind == EmojiPickerTabKind.deck,
                tooltip: l10n.chatEmojiTabDeck,
                onTap: () => onSelected(deckTab()),
                child: Icon(
                  selectedTab.kind == EmojiPickerTabKind.deck
                      ? Icons.star
                      : Icons.star_border,
                  size: 20,
                  color: selectedTab.kind == EmojiPickerTabKind.deck
                      ? colors.accentBright
                      : colors.textMuted,
                ),
              ),
              if (packs.isNotEmpty) divider,
              for (final pack in packs)
                _EmojiTabButton(
                  key: Key('emojiPicker.tab.pack.${pack.id}'),
                  selected:
                      selectedTab.kind == EmojiPickerTabKind.pack &&
                      selectedTab.packId == pack.id,
                  tooltip: pack.displayName,
                  onTap: () => onSelected(packTab(pack.id)),
                  child: pack.images.isNotEmpty
                      ? CustomEmoteImage.of(
                          pack.images.first,
                          size: 22,
                          tooltip: false,
                          imageBuilder: imageBuilder,
                        )
                      : Icon(
                          Icons.emoji_emotions_outlined,
                          size: 20,
                          color: colors.textMuted,
                        ),
                ),
              divider,
              for (final category in standardEmojiCategories)
                _EmojiTabButton(
                  key: Key('emojiPicker.tab.category.${category.name}'),
                  selected:
                      selectedTab.kind == EmojiPickerTabKind.category &&
                      selectedTab.category == category,
                  tooltip: emojiCategoryLabel(category, l10n),
                  onTap: () => onSelected(categoryTab(category)),
                  child: Icon(
                    emojiCategoryIcon(category),
                    size: 20,
                    color:
                        selectedTab.kind == EmojiPickerTabKind.category &&
                            selectedTab.category == category
                        ? colors.accentBright
                        : colors.textMuted,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmojiTabButton extends StatelessWidget {
  const _EmojiTabButton({
    super.key,
    required this.selected,
    required this.tooltip,
    required this.onTap,
    required this.child,
  });

  final bool selected;
  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        selected: selected,
        button: true,
        label: tooltip,
        child: InkWell(
          onTap: onTap,
          child: Container(
            width: 44,
            height: 46,
            decoration: BoxDecoration(
              color: selected ? colors.accentSurface : Colors.transparent,
              borderRadius: const BorderRadius.vertical(top: MvRadius.sm),
              border: Border(
                top: BorderSide(
                  color: selected ? colors.accentBright : Colors.transparent,
                  width: 2.5,
                ),
              ),
            ),
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}
