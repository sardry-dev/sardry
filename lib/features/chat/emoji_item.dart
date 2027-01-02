// 絵文字ピッカー／リアクションデッキで扱う Unicode・カスタム絵文字の統一モデル。

import 'package:freezed_annotation/freezed_annotation.dart';

import 'emoji_packs.dart';

part 'emoji_item.freezed.dart';

final _shortcodePattern = RegExp(r'^[A-Za-z0-9_-]{1,100}$');

/// `mxc://host/...` として妥当なら [Uri] を返す。不正なら null。
Uri? parseMxcUri(String raw) {
  final uri = Uri.tryParse(raw);
  if (uri == null || uri.scheme != 'mxc' || uri.host.isEmpty) return null;
  return uri;
}

/// クイックリアクションのデフォルト 6 種。
final List<EmojiItem> defaultQuickReactionItems = List.unmodifiable([
  for (final emoji in const ['👍', '❤️', '😂', '🎉', '👀', '✨'])
    EmojiItem.unicode(emoji: emoji),
]);

/// Unicode 絵文字または Matrix カスタム絵文字（`mxc://`）。
@freezed
sealed class EmojiItem with _$EmojiItem {
  const EmojiItem._();

  const factory EmojiItem.unicode({required String emoji}) = UnicodeEmojiItem;

  const factory EmojiItem.custom({
    required String mxc,
    required String shortcode,
    String? packSlug,
  }) = CustomEmojiItem;

  /// 永続化・重複判定に使うキー。Unicode は `'u:<emoji>'`、カスタムは `'c:<mxc>'`。
  String get storageKey => switch (this) {
    UnicodeEmojiItem(:final emoji) => 'u:$emoji',
    CustomEmojiItem(:final mxc) => 'c:$mxc',
  };

  /// Matrix のリアクションキー（Unicode は絵文字文字列、カスタムは `mxc://`）。
  String get reactionKey => switch (this) {
    UnicodeEmojiItem(:final emoji) => emoji,
    CustomEmojiItem(:final mxc) => mxc,
  };

  /// 本文へ挿入する文字列を返す。カタログで解決できないカスタム絵文字は null。
  String? resolveInsertText(EmojiCatalog catalog) {
    switch (this) {
      case UnicodeEmojiItem(:final emoji):
        return emoji;
      case CustomEmojiItem(:final mxc):
        final uri = parseMxcUri(mxc);
        if (uri == null) return null;
        final found = catalog.resolveByMxc(uri);
        if (found == null) return null;
        final plain = catalog.resolve(found.shortcode);
        if (plain != null && plain.mxc == found.mxc) {
          return ':${found.shortcode}:';
        }
        // 同名 shortcode が複数パックにある場合は該当パックの slug を付ける。
        String? slug;
        for (final pack in catalog.packs) {
          if (pack.id == found.packId) {
            slug = pack.slug;
            break;
          }
        }
        if (slug == null) {
          for (final pack in catalog.packs) {
            if (pack.images.any((image) => image.mxc == found.mxc)) {
              slug = pack.slug;
              break;
            }
          }
        }
        if (slug != null && slug.isNotEmpty) {
          return ':$slug~${found.shortcode}:';
        }
        return ':${found.shortcode}:';
    }
  }

  Map<String, Object?> toJson() => switch (this) {
    UnicodeEmojiItem(:final emoji) => {'type': 'unicode', 'emoji': emoji},
    CustomEmojiItem(:final mxc, :final shortcode, :final packSlug) => {
      'type': 'custom',
      'mxc': mxc,
      'shortcode': shortcode,
      if (packSlug != null && packSlug.isNotEmpty) 'packSlug': packSlug,
    },
  };

  /// 保存データ 1 件を復元する。不正・欠損エントリは null を返す。
  static EmojiItem? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    final type = raw['type'];
    if (type == 'unicode') {
      final emoji = raw['emoji'];
      if (emoji is! String || emoji.isEmpty) return null;
      return EmojiItem.unicode(emoji: emoji);
    }
    if (type == 'custom') {
      final mxcRaw = raw['mxc'];
      final shortcode = raw['shortcode'];
      if (mxcRaw is! String || shortcode is! String) return null;
      if (parseMxcUri(mxcRaw) == null) return null;
      if (!_shortcodePattern.hasMatch(shortcode)) return null;
      final slugRaw = raw['packSlug'];
      final packSlug = slugRaw is String && slugRaw.isNotEmpty ? slugRaw : null;
      return EmojiItem.custom(
        mxc: mxcRaw,
        shortcode: shortcode,
        packSlug: packSlug,
      );
    }
    return null;
  }
}

/// クイックリアクションに表示する絵文字を決める。
///
/// デッキが空ならデフォルト 6 種、登録済みなら先頭から最大 [limit] 件。
List<EmojiItem> resolveQuickReactions(List<EmojiItem> deck, {int limit = 6}) {
  if (limit <= 0) return const [];
  if (deck.isEmpty) return defaultQuickReactionItems.take(limit).toList();
  return deck.take(limit).toList();
}
