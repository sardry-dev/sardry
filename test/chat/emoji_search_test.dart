// EmojiSearchIndex（日英・カスタム横断検索）の単体テスト。

import 'package:emoji_picker_flutter/emoji_picker_flutter.dart'
    show Category, CategoryEmoji, Emoji;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry/features/chat/emoji_item.dart';
import 'package:sardry/features/chat/emoji_packs.dart';
import 'package:sardry/features/chat/emoji_search.dart';

void main() {
  group('EmojiSearchIndex', () {
    test('日本語・英語で標準絵文字を検索できる', () {
      final index = EmojiSearchIndex();
      final ja = index.search('笑顔', EmojiCatalog.empty);
      expect(ja.standard, contains(const EmojiItem.unicode(emoji: '😀')));
      final en = index.search('grinning', EmojiCatalog.empty);
      expect(en.standard, contains(const EmojiItem.unicode(emoji: '😀')));
      final none = index.search('zzzznotfound', EmojiCatalog.empty);
      expect(none.isEmpty, isTrue);
      expect(index.search('   ', EmojiCatalog.empty).isEmpty, isTrue);
      expect(index.itemsForCategory(standardEmojiCategories.first), isNotEmpty);
    });

    test('スペース区切りの AND 検索はすべての語を満たす結果に絞る', () {
      final index = EmojiSearchIndex(
        japanese: const [
          CategoryEmoji(Category.SMILEYS, [
            Emoji('😀', '笑顔 | ハッピー'),
            Emoji('😃', '笑顔 | わーい'),
          ]),
        ],
        english: const [
          CategoryEmoji(Category.SMILEYS, [
            Emoji('😀', 'happy | face'),
            Emoji('😃', 'happy | excited'),
          ]),
        ],
      );
      final happy = index.search('happy', EmojiCatalog.empty).standard;
      expect(happy, hasLength(2));
      final happyFace = index.search('happy face', EmojiCatalog.empty).standard;
      expect(happyFace, [const EmojiItem.unicode(emoji: '😀')]);
      expect(
        index.search('happy zzzznotfound', EmojiCatalog.empty).standard,
        isEmpty,
      );
    });

    test('カスタム絵文字の横断検索とソート順', () {
      final catalog = EmojiCatalog([
        EmojiPack(
          id: 'pack',
          slug: 'my-pack',
          displayName: 'My Pack',
          images: [
            EmojiImage(
              shortcode: 'cat',
              mxc: Uri.parse('mxc://example.org/cat'),
              packId: 'pack',
              packDisplayName: 'My Pack',
            ),
            EmojiImage(
              shortcode: 'cat_wave',
              mxc: Uri.parse('mxc://example.org/cat_wave'),
              packId: 'pack',
              packDisplayName: 'My Pack',
            ),
            EmojiImage(
              shortcode: 'scatter',
              mxc: Uri.parse('mxc://example.org/scatter'),
              packId: 'pack',
              packDisplayName: 'My Pack',
            ),
            EmojiImage(
              shortcode: 'zzz',
              mxc: Uri.parse('mxc://example.org/zzz'),
              packId: 'pack',
              packDisplayName: 'My Pack',
              body: 'cat description',
            ),
          ],
        ),
      ]);
      final index = EmojiSearchIndex();
      final results = index.search('cat', catalog).custom;
      expect(results, [
        const EmojiItem.custom(
          mxc: 'mxc://example.org/cat',
          shortcode: 'cat',
          packSlug: 'my-pack',
        ),
        const EmojiItem.custom(
          mxc: 'mxc://example.org/cat_wave',
          shortcode: 'cat_wave',
          packSlug: 'my-pack',
        ),
        const EmojiItem.custom(
          mxc: 'mxc://example.org/scatter',
          shortcode: 'scatter',
          packSlug: 'my-pack',
        ),
        const EmojiItem.custom(
          mxc: 'mxc://example.org/zzz',
          shortcode: 'zzz',
          packSlug: 'my-pack',
        ),
      ]);
      expect(
        (index.search(':cat:', catalog).custom.first as CustomEmojiItem)
            .shortcode,
        'cat',
      );
      expect(
        (index.search(':my-pack~cat_wave:', catalog).custom.first
                as CustomEmojiItem)
            .shortcode,
        'cat_wave',
      );
      expect(index.search('My Pack', catalog).custom, hasLength(4));
      expect(index.search('cat description', catalog).custom, hasLength(1));
      expect(index.search(':', catalog).custom, isEmpty);
    });

    test('カスタム検索は重複する mxc を先勝ちにする', () {
      final catalog = EmojiCatalog([
        EmojiPack(
          id: 'first',
          slug: 'first-pack',
          displayName: 'First Pack',
          images: [
            EmojiImage(
              shortcode: 'cat',
              mxc: Uri.parse('mxc://example.org/shared'),
              packId: 'first',
              packDisplayName: 'First Pack',
            ),
          ],
        ),
        EmojiPack(
          id: 'second',
          slug: 'second-pack',
          displayName: 'Second Pack',
          images: [
            EmojiImage(
              shortcode: 'cat_clone',
              mxc: Uri.parse('mxc://example.org/shared'),
              packId: 'second',
              packDisplayName: 'Second Pack',
            ),
          ],
        ),
      ]);
      final results = EmojiSearchIndex().search('cat', catalog).custom;
      expect(results, [
        const EmojiItem.custom(
          mxc: 'mxc://example.org/shared',
          shortcode: 'cat',
          packSlug: 'first-pack',
        ),
      ]);
    });

    test('英語データのみの絵文字もカテゴリ表示と検索に含める', () {
      final index = EmojiSearchIndex(
        japanese: const [
          CategoryEmoji(Category.SMILEYS, [Emoji('😀', 'スマイル | 笑顔')]),
        ],
        english: const [
          CategoryEmoji(Category.SMILEYS, [
            Emoji('😀', 'grinning'),
            Emoji('🥳', 'partying | celebrate'),
          ]),
        ],
      );
      expect(
        index.itemsForCategory(Category.SMILEYS),
        contains(const EmojiItem.unicode(emoji: '🥳')),
      );
      expect(
        index.search('partying', EmojiCatalog.empty).standard,
        contains(const EmojiItem.unicode(emoji: '🥳')),
      );
      expect(index.displayNameOf('🥳', const Locale('en')), 'partying');
    });

    test('displayNameOf はロケールに応じた名前を返す', () {
      final index = EmojiSearchIndex();
      final ja = index.displayNameOf('😀', const Locale('ja'));
      final en = index.displayNameOf('😀', const Locale('en'));
      expect(ja, isNot('😀'));
      expect(en, isNot('😀'));
      expect(ja, isNot(en));
      expect(index.displayNameOf('unknown', const Locale('ja')), 'unknown');
    });
  });
}
