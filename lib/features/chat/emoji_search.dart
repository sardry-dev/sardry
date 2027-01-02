// Unicode 絵文字データのカテゴリ定義と、Unicode／カスタム絵文字の横断検索。

import 'package:emoji_picker_flutter/emoji_picker_flutter.dart'
    show Category, CategoryEmoji, Emoji, emojiSetEnglish, emojiSetJapanese;
import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import 'emoji_item.dart';
import 'emoji_packs.dart';

/// ピッカーの下部タブに並べる標準 8 カテゴリ（表示順）。
const List<Category> standardEmojiCategories = [
  Category.SMILEYS,
  Category.ANIMALS,
  Category.FOODS,
  Category.TRAVEL,
  Category.ACTIVITIES,
  Category.OBJECTS,
  Category.SYMBOLS,
  Category.FLAGS,
];

/// カテゴリタブに表示するアイコン。
IconData emojiCategoryIcon(Category category) => switch (category) {
  Category.RECENT => Icons.access_time,
  Category.SMILEYS => Icons.tag_faces,
  Category.ANIMALS => Icons.pets,
  Category.FOODS => Icons.fastfood,
  Category.TRAVEL => Icons.location_city,
  Category.ACTIVITIES => Icons.directions_run,
  Category.OBJECTS => Icons.lightbulb_outline,
  Category.SYMBOLS => Icons.emoji_symbols,
  Category.FLAGS => Icons.flag,
};

/// カテゴリのローカライズ表示名。
String emojiCategoryLabel(Category category, AppLocalizations l10n) =>
    switch (category) {
      Category.RECENT => l10n.chatEmojiTabRecents,
      Category.SMILEYS => l10n.chatEmojiCategorySmileys,
      Category.ANIMALS => l10n.chatEmojiCategoryAnimals,
      Category.FOODS => l10n.chatEmojiCategoryFoods,
      Category.TRAVEL => l10n.chatEmojiCategoryTravel,
      Category.ACTIVITIES => l10n.chatEmojiCategoryActivities,
      Category.OBJECTS => l10n.chatEmojiCategoryObjects,
      Category.SYMBOLS => l10n.chatEmojiCategorySymbols,
      Category.FLAGS => l10n.chatEmojiCategoryFlags,
    };

class _EmojiEntry {
  _EmojiEntry({
    required this.emoji,
    required this.category,
    required this.jaName,
    required this.enName,
  });

  final String emoji;
  final Category category;
  final String jaName;
  String enName;
  late final List<String> keywords = [
    for (final part in jaName.split(' | '))
      if (part.trim().isNotEmpty) part.trim().toLowerCase(),
    for (final part in enName.split(' | '))
      if (part.trim().isNotEmpty) part.trim().toLowerCase(),
  ];
}

/// 検索結果（カスタム絵文字セクション → 標準絵文字セクション）。
class EmojiSearchResults {
  const EmojiSearchResults({this.custom = const [], this.standard = const []});

  final List<EmojiItem> custom;
  final List<EmojiItem> standard;

  bool get isEmpty => custom.isEmpty && standard.isEmpty;
}

/// 日本語・英語の Unicode 絵文字とカスタム絵文字の横断検索インデックス。
class EmojiSearchIndex {
  EmojiSearchIndex({
    List<CategoryEmoji> japanese = emojiSetJapanese,
    List<CategoryEmoji> english = emojiSetEnglish,
  }) {
    final englishNames = <String, String>{};
    for (final categoryEmoji in english) {
      for (final emoji in categoryEmoji.emoji) {
        englishNames[emoji.emoji] = emoji.name;
      }
    }
    for (final categoryEmoji in japanese) {
      final entries = <_EmojiEntry>[];
      for (final emoji in categoryEmoji.emoji) {
        final entry = _EmojiEntry(
          emoji: emoji.emoji,
          category: categoryEmoji.category,
          jaName: emoji.name,
          enName: englishNames[emoji.emoji] ?? emoji.name,
        );
        entries.add(entry);
        _byEmoji.putIfAbsent(emoji.emoji, () => entry);
      }
      _byCategory[categoryEmoji.category] = entries;
    }
    // 英語セットにしかない絵文字も検索・カテゴリ表示の対象に含める。
    for (final categoryEmoji in english) {
      final entries = _byCategory.putIfAbsent(categoryEmoji.category, () => []);
      for (final emoji in categoryEmoji.emoji) {
        if (_byEmoji.containsKey(emoji.emoji)) continue;
        final entry = _EmojiEntry(
          emoji: emoji.emoji,
          category: categoryEmoji.category,
          jaName: emoji.name,
          enName: emoji.name,
        );
        entries.add(entry);
        _byEmoji[emoji.emoji] = entry;
      }
    }
    for (final entry in _byCategory.entries) {
      _itemsByCategory[entry.key] = List.unmodifiable([
        for (final emoji in entry.value) EmojiItem.unicode(emoji: emoji.emoji),
      ]);
    }
  }

  /// 標準データセットを読み込んだ共有インスタンス。
  static final EmojiSearchIndex instance = EmojiSearchIndex();

  final _byEmoji = <String, _EmojiEntry>{};
  final _byCategory = <Category, List<_EmojiEntry>>{};
  final _itemsByCategory = <Category, List<EmojiItem>>{};

  /// カテゴリ内の絵文字（表示順）。
  List<EmojiItem> itemsForCategory(Category category) =>
      _itemsByCategory[category] ?? const [];

  /// ロケールに応じた表示名（先頭のキーワード）。見つからなければ絵文字自体。
  String displayNameOf(String emoji, Locale locale) {
    final entry = _byEmoji[emoji];
    if (entry == null) return emoji;
    final name = locale.languageCode == 'ja' ? entry.jaName : entry.enName;
    final primary = name.split(' | ').first.trim();
    return primary.isEmpty ? emoji : primary;
  }

  /// [query] でカスタム絵文字と標準絵文字を横断検索する。
  EmojiSearchResults search(String query, EmojiCatalog catalog) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return const EmojiSearchResults();
    return EmojiSearchResults(
      custom: _searchCustom(q, catalog),
      standard: _searchStandard(q),
    );
  }

  List<EmojiItem> _searchCustom(String q, EmojiCatalog catalog) {
    final stripped = q.replaceAll(':', '').trim();
    if (stripped.isEmpty) return const [];
    final ranked = <({EmojiItem item, int rank, int order})>[];
    final seenMxc = <String>{};
    var order = 0;
    for (final pack in catalog.packs) {
      for (final image in pack.images) {
        final mxc = image.mxc.toString();
        if (!seenMxc.add(mxc)) continue;
        final rank = _customRank(q, stripped, image, pack);
        if (rank == null) continue;
        ranked.add((
          item: EmojiItem.custom(
            mxc: mxc,
            shortcode: image.shortcode,
            packSlug: pack.slug,
          ),
          rank: rank,
          order: order++,
        ));
      }
    }
    ranked.sort((a, b) {
      final byRank = a.rank.compareTo(b.rank);
      return byRank != 0 ? byRank : a.order.compareTo(b.order);
    });
    return [for (final entry in ranked) entry.item];
  }

  int? _customRank(
    String q,
    String stripped,
    EmojiImage image,
    EmojiPack pack,
  ) {
    final shortcode = image.shortcode.toLowerCase();
    final slug = pack.slug.toLowerCase();
    final withColons = ':$shortcode:';
    final packed = '$slug~$shortcode';
    final packedColons = ':$slug~$shortcode:';
    if (q == shortcode ||
        q == withColons ||
        q == packed ||
        q == packedColons ||
        stripped == shortcode ||
        stripped == packed) {
      return 0;
    }
    if (shortcode.startsWith(stripped) ||
        shortcode.startsWith(q) ||
        withColons.startsWith(q) ||
        packed.startsWith(stripped) ||
        packedColons.startsWith(q)) {
      return 1;
    }
    if (shortcode.contains(stripped) ||
        shortcode.contains(q) ||
        withColons.contains(q) ||
        packed.contains(stripped) ||
        packedColons.contains(q)) {
      return 2;
    }
    final body = image.body?.toLowerCase() ?? '';
    final packName = pack.displayName.toLowerCase();
    if (body.contains(stripped) ||
        body.contains(q) ||
        packName.contains(stripped) ||
        packName.contains(q) ||
        slug.contains(stripped)) {
      return 3;
    }
    return null;
  }

  List<EmojiItem> _searchStandard(String q) {
    final terms = q
        .split(RegExp(r'\s+'))
        .where((term) => term.isNotEmpty)
        .toList();
    if (terms.isEmpty) return const [];
    final ranked = <({EmojiItem item, int rank, int order})>[];
    var order = 0;
    for (final category in standardEmojiCategories) {
      for (final entry in _byCategory[category] ?? const <_EmojiEntry>[]) {
        int? worstRank;
        var matchedAll = true;
        for (final term in terms) {
          final rank = _standardTermRank(entry, term);
          if (rank == null) {
            matchedAll = false;
            break;
          }
          if (worstRank == null || rank > worstRank) worstRank = rank;
        }
        if (!matchedAll || worstRank == null) continue;
        ranked.add((
          item: EmojiItem.unicode(emoji: entry.emoji),
          rank: worstRank,
          order: order++,
        ));
      }
    }
    ranked.sort((a, b) {
      final byRank = a.rank.compareTo(b.rank);
      return byRank != 0 ? byRank : a.order.compareTo(b.order);
    });
    return [for (final entry in ranked) entry.item];
  }

  int? _standardTermRank(_EmojiEntry entry, String term) {
    if (entry.emoji == term) return 0;
    var best = 3;
    for (final keyword in entry.keywords) {
      if (keyword == term) return 0;
      if (keyword.startsWith(term) && best > 1) best = 1;
      if (keyword.contains(term) && best > 2) best = 2;
    }
    if (best < 3) return best;
    if (entry.emoji.contains(term)) return 2;
    if (entry.jaName.toLowerCase().contains(term) ||
        entry.enName.toLowerCase().contains(term)) {
      return 2;
    }
    return null;
  }
}

/// カテゴリの Emoji データ（テスト等で参照する元データ）。
List<Emoji> emojiSetForCategory(
  Category category, {
  List<CategoryEmoji> set = emojiSetJapanese,
}) {
  for (final categoryEmoji in set) {
    if (categoryEmoji.category == category) return categoryEmoji.emoji;
  }
  return const [];
}
