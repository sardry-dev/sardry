// EmojiItem とリアクションデッキ設定の単体テスト。

import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/features/chat/emoji_deck_settings.dart';
import 'package:sardry/features/chat/emoji_item.dart';
import 'package:sardry/features/chat/emoji_packs.dart';

import 'emoji_picker_test_support.dart';

void main() {
  group('EmojiItem', () {
    test('JSON ラウンドトリップと破損データ除外', () {
      final items = [
        const EmojiItem.unicode(emoji: '😀'),
        const EmojiItem.custom(
          mxc: 'mxc://example.org/wave',
          shortcode: 'wave',
          packSlug: 'pack',
        ),
      ];
      for (final item in items) {
        expect(EmojiItem.tryFromJson(item.toJson()), item);
      }
      expect(const EmojiItem.unicode(emoji: '😀').storageKey, 'u:😀');
      expect(const EmojiItem.unicode(emoji: '😀').reactionKey, '😀');
      final custom = items[1] as CustomEmojiItem;
      expect(custom.storageKey, 'c:mxc://example.org/wave');
      expect(custom.reactionKey, 'mxc://example.org/wave');

      expect(EmojiItem.tryFromJson(null), isNull);
      expect(EmojiItem.tryFromJson('broken'), isNull);
      expect(EmojiItem.tryFromJson({'type': 'unicode', 'emoji': ''}), isNull);
      expect(EmojiItem.tryFromJson({'type': 'unicode'}), isNull);
      expect(
        EmojiItem.tryFromJson({
          'type': 'custom',
          'mxc': 'https://example.org/wave',
          'shortcode': 'wave',
        }),
        isNull,
      );
      expect(
        EmojiItem.tryFromJson({
          'type': 'custom',
          'mxc': 'mxc://',
          'shortcode': 'wave',
        }),
        isNull,
      );
      expect(
        EmojiItem.tryFromJson({
          'type': 'custom',
          'mxc': 'mxc://example.org/wave',
          'shortcode': '',
        }),
        isNull,
      );
      expect(
        EmojiItem.tryFromJson({
          'type': 'custom',
          'mxc': 'mxc://example.org/wave',
          'shortcode': 'bad code',
        }),
        isNull,
      );
    });

    test('resolveInsertText は通常・同名衝突・カタログ不在を解決する', () {
      final catalog = EmojiCatalog([
        EmojiPack(
          id: 'first',
          slug: 'first-pack',
          displayName: 'First',
          images: [
            EmojiImage(
              shortcode: 'wave',
              mxc: Uri.parse('mxc://example.org/first_wave'),
              packId: 'first',
              packDisplayName: 'First',
            ),
          ],
        ),
        EmojiPack(
          id: 'second',
          slug: 'second-pack',
          displayName: 'Second',
          images: [
            EmojiImage(
              shortcode: 'wave',
              mxc: Uri.parse('mxc://example.org/second_wave'),
              packId: 'second',
              packDisplayName: 'Second',
            ),
          ],
        ),
      ]);
      expect(
        const EmojiItem.unicode(emoji: '😀').resolveInsertText(catalog),
        '😀',
      );
      expect(
        const EmojiItem.custom(
          mxc: 'mxc://example.org/first_wave',
          shortcode: 'wave',
        ).resolveInsertText(catalog),
        ':wave:',
      );
      expect(
        const EmojiItem.custom(
          mxc: 'mxc://example.org/second_wave',
          shortcode: 'wave',
        ).resolveInsertText(catalog),
        ':second-pack~wave:',
      );
      expect(
        const EmojiItem.custom(
          mxc: 'mxc://example.org/missing',
          shortcode: 'missing',
        ).resolveInsertText(catalog),
        isNull,
      );
      expect(
        const EmojiItem.custom(
          mxc: 'https://example.org/first_wave',
          shortcode: 'wave',
        ).resolveInsertText(catalog),
        isNull,
      );
    });

    test('resolveQuickReactions は空ならデフォルト6種、登録時は先頭最大6件', () {
      expect(defaultQuickReactionItems, hasLength(6));
      final defaults = resolveQuickReactions(const []);
      expect(defaults, defaultQuickReactionItems);
      final deck = [
        for (var i = 0; i < 8; i++) EmojiItem.unicode(emoji: 'e$i'),
      ];
      expect(resolveQuickReactions(deck), deck.take(6).toList());
      expect(resolveQuickReactions(deck.take(2).toList()), hasLength(2));
      expect(resolveQuickReactions(deck, limit: 3), deck.take(3).toList());
    });
  });

  group('EmojiDeck の純粋操作と永続化', () {
    const a = EmojiItem.unicode(emoji: '😀');
    const b = EmojiItem.unicode(emoji: '👍');
    const c = EmojiItem.unicode(emoji: '🎉');

    test('toggleDeckEmoji は追加・解除・上限を扱う', () {
      final added = toggleDeckEmoji([a], b);
      expect(added.items, [a, b]);
      expect(added.added, isTrue);
      expect(added.limitReached, isFalse);
      final removed = toggleDeckEmoji([a, b], a);
      expect(removed.items, [b]);
      expect(removed.added, isFalse);
      final limited = toggleDeckEmoji([a, b], c, maxCount: 2);
      expect(limited.items, [a, b]);
      expect(limited.added, isFalse);
      expect(limited.limitReached, isTrue);
    });

    test('reorderDeckItems と moveDeckItemBy', () {
      expect(reorderDeckItems([a, b, c], 0, 2), [b, c, a]);
      expect(reorderDeckItems([a, b, c], 2, 0), [c, a, b]);
      expect(reorderDeckItems([a, b, c], 1, 1), [a, b, c]);
      expect(reorderDeckItems([a, b, c], -1, 0), [a, b, c]);
      expect(reorderDeckItems([a, b, c], 0, 3), [a, b, c]);
      expect(moveDeckItemBy([a, b, c], 0, 1), [b, a, c]);
      expect(moveDeckItemBy([a, b, c], 2, -1), [a, c, b]);
      expect(moveDeckItemBy([a, b, c], 0, -1), [a, b, c]);
      expect(moveDeckItemBy([a, b, c], 2, 1), [a, b, c]);
    });

    test('recordRecentEmoji は先頭へ移動し上限でトリムする', () {
      expect(recordRecentEmoji([a, b, c], c), [c, a, b]);
      expect(recordRecentEmoji([a, b, c], b), [b, a, c]);
      expect(recordRecentEmoji([a, b, c], c, maxCount: 2), [c, a]);
      expect(recordRecentEmoji([a], b, maxCount: 0), isEmpty);
    });

    test('EmojiDeckState.fromJson は破損・重複・上限を正規化する', () {
      final deck = [
        for (var i = 0; i < 105; i++) {'type': 'unicode', 'emoji': 'e$i'},
      ];
      final recents = [
        for (var i = 0; i < 30; i++) {'type': 'unicode', 'emoji': 'r$i'},
      ];
      final state = EmojiDeckState.fromJson({
        'deck': [
          ...deck.take(3),
          {'type': 'broken'},
          null,
          {'type': 'custom', 'mxc': 'bad', 'shortcode': 'x'},
          {'type': 'unicode', 'emoji': 'e0'},
          ...deck.skip(3),
        ],
        'recents': recents,
      });
      expect(state.deck, hasLength(kMaxReactionDeckEmojis));
      expect(state.deck.first, const EmojiItem.unicode(emoji: 'e0'));
      expect(state.deck[1], const EmojiItem.unicode(emoji: 'e1'));
      expect(state.deck[2], const EmojiItem.unicode(emoji: 'e2'));
      expect(state.deck[3], const EmojiItem.unicode(emoji: 'e3'));
      expect(state.recents, hasLength(kMaxRecentEmojis));
      expect(
        EmojiDeckState.fromJson({'deck': 'oops', 'recents': 1}).deck,
        isEmpty,
      );
    });

    test('EmojiDeckNotifier は永続化・再読み込み・破損JSON耐性を満たす', () async {
      final container = createPickerContainer(prefs: {});
      await container.read(emojiDeckProvider.future);
      final notifier = container.read(emojiDeckProvider.notifier);
      final added = await notifier.toggleDeck(a);
      expect(added, (added: true, limitReached: false));
      await notifier.addToDeck(b);
      await notifier.reorderDeck(0, 1);
      await notifier.recordRecent(c);
      expect(container.read(emojiDeckProvider).requireValue.deck, [b, a]);
      expect(container.read(emojiDeckProvider).requireValue.recents, [c]);

      // 同じ SharedPreferences から別コンテナで再読み込みする。
      final reloaded = createPickerContainer();
      final state = await reloaded.read(emojiDeckProvider.future);
      expect(state.deck, [b, a]);
      expect(state.recents, [c]);

      // 破損 JSON は空状態へフォールバックする。
      final broken = createPickerContainer(
        prefs: {'emoji_deck.v1': '{not json'},
      );
      expect(
        await broken.read(emojiDeckProvider.future),
        const EmojiDeckState(),
      );
    });

    test('連続呼び出しでも更新が失われない', () async {
      final container = createPickerContainer(prefs: {});
      await container.read(emojiDeckProvider.future);
      final notifier = container.read(emojiDeckProvider.notifier);
      await Future.wait([
        notifier.addToDeck(a),
        notifier.addToDeck(b),
        notifier.addToDeck(c),
      ]);
      expect(container.read(emojiDeckProvider).requireValue.deck, [a, b, c]);
      await notifier.moveDeckBy(2, -2);
      expect(container.read(emojiDeckProvider).requireValue.deck, [c, a, b]);
      await notifier.removeFromDeck(a);
      expect(container.read(emojiDeckProvider).requireValue.deck, [c, b]);
      await notifier.addDefaultDeckItems();
      final deck = container.read(emojiDeckProvider).requireValue.deck;
      expect(deck.take(2), [c, b]);
      // c と b はデフォルト 6 種に含まれるため、残りの 4 種だけが追加される。
      expect(deck, hasLength(6));
    });

    test('addToDeck は重複を無視し、toggleDeck は上限到達を結果で返す', () async {
      final container = createPickerContainer(prefs: {});
      await container.read(emojiDeckProvider.future);
      final notifier = container.read(emojiDeckProvider.notifier);
      await notifier.addToDeck(a);
      await notifier.addToDeck(a);
      expect(container.read(emojiDeckProvider).requireValue.deck, [a]);
      final removed = await notifier.toggleDeck(a);
      expect(removed, (added: false, limitReached: false));
      expect(container.read(emojiDeckProvider).requireValue.deck, isEmpty);

      final full = [
        for (var i = 0; i < kMaxReactionDeckEmojis; i++)
          EmojiItem.unicode(emoji: 'x$i'),
      ];
      final fullContainer = createPickerContainer(
        prefs: deckPrefs(EmojiDeckState(deck: full)),
      );
      await fullContainer.read(emojiDeckProvider.future);
      final fullNotifier = fullContainer.read(emojiDeckProvider.notifier);
      await fullNotifier.addToDeck(a);
      expect(
        fullContainer.read(emojiDeckProvider).requireValue.deck,
        hasLength(kMaxReactionDeckEmojis),
      );
      final limited = await fullNotifier.toggleDeck(a);
      expect(limited, (added: false, limitReached: true));
      expect(
        fullContainer.read(emojiDeckProvider).requireValue.deck,
        hasLength(kMaxReactionDeckEmojis),
      );
    });

    test('ロード中でも toggleDeck が上限到達を返す', () async {
      final full = [
        for (var i = 0; i < kMaxReactionDeckEmojis; i++)
          EmojiItem.unicode(emoji: 'x$i'),
      ];
      final container = createPickerContainer(
        prefs: deckPrefs(EmojiDeckState(deck: full)),
      );
      final notifier = container.read(emojiDeckProvider.notifier);
      final result = await notifier.toggleDeck(a);
      expect(result, (added: false, limitReached: true));
      expect(
        container.read(emojiDeckProvider).requireValue.deck,
        hasLength(kMaxReactionDeckEmojis),
      );
    });

    test('addDefaultDeckItems は空きに応じて追加し上限到達を返す', () async {
      final almostFull = [
        for (var i = 0; i < kMaxReactionDeckEmojis - 2; i++)
          EmojiItem.unicode(emoji: 'x$i'),
      ];
      final container = createPickerContainer(
        prefs: deckPrefs(EmojiDeckState(deck: almostFull)),
      );
      await container.read(emojiDeckProvider.future);
      final result = await container
          .read(emojiDeckProvider.notifier)
          .addDefaultDeckItems();
      expect(result, (added: 2, limitReached: true));
      expect(
        container.read(emojiDeckProvider).requireValue.deck,
        hasLength(kMaxReactionDeckEmojis),
      );

      final full = [
        for (var i = 0; i < kMaxReactionDeckEmojis; i++)
          EmojiItem.unicode(emoji: 'x$i'),
      ];
      final fullContainer = createPickerContainer(
        prefs: deckPrefs(EmojiDeckState(deck: full)),
      );
      await fullContainer.read(emojiDeckProvider.future);
      final fullResult = await fullContainer
          .read(emojiDeckProvider.notifier)
          .addDefaultDeckItems();
      // すでに上限に達しているのでデフォルトは追加できない。
      expect(fullResult, (added: 0, limitReached: true));
    });
  });
}
