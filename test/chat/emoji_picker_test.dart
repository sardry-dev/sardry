// 絵文字ピッカー・リアクションデッキ UI の Widget テスト。

import 'dart:convert';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/chat/custom_emoji_view.dart';
import 'package:sardry/features/chat/emoji_deck_settings.dart';
import 'package:sardry/features/chat/emoji_item.dart';
import 'package:sardry/features/chat/emoji_packs.dart';
import 'package:sardry/features/chat/emoji_packs_provider.dart';
import 'package:sardry/features/chat/emoji_picker_dialog.dart';
import 'package:sardry/features/chat/message_actions.dart';
import 'package:sardry/features/chat/reactions.dart' as reactions;
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'emoji_picker_test_support.dart';

void main() {
  setUpAll(() {
    registerFallbackValue(<String, dynamic>{});
  });

  group('絵文字ピッカー Widget', () {
    testWidgets('初期表示・下部タブ切替・空表示・Unicode とカスタムの描画', (tester) async {
      useDesktopPickerSize(tester);
      final catalog = testEmojiCatalog();
      final container = createPickerContainer(prefs: {}, catalog: catalog);
      await tester.pumpWidget(
        buildPickerApp(
          container: container,
          catalog: catalog,
          onPicked: (_) {},
        ),
      );
      await openEmojiPicker(tester);

      // カタログがあるので先頭のカスタムパックが初期選択される。
      expect(
        find.byKey(const Key('emojiPicker.tile.c:mxc://example.org/cat_wave')),
        findsOneWidget,
      );
      expect(find.byType(CustomEmoteImage), findsWidgets);

      // 最近使ったタブ（空・編集 UI なし）。
      await tester.tap(find.byKey(const Key('emojiPicker.tab.recents')));
      await tester.pumpAndSettle();
      expect(find.text(pickerL10n.chatEmojiNoRecents), findsOneWidget);
      expect(find.byKey(const Key('emojiPicker.deck.edit')), findsNothing);

      // リアクションデッキタブ（空表示）。
      await tester.tap(find.byKey(const Key('emojiPicker.tab.deck')));
      await tester.pumpAndSettle();
      expect(find.text(pickerL10n.chatEmojiDeckEmpty), findsOneWidget);
      expect(find.text(pickerL10n.chatEmojiDeckEmptyHint), findsOneWidget);
      expect(
        find.byKey(const Key('emojiPicker.deck.emptyAdd')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('emojiPicker.deck.emptyAddDefaults')),
        findsOneWidget,
      );

      // 標準カテゴリタブ。
      await tester.tap(
        find.byKey(const Key('emojiPicker.tab.category.SMILEYS')),
      );
      await tester.pumpAndSettle();
      expect(find.text(pickerL10n.chatEmojiCategorySmileys), findsOneWidget);
      final selectedTabSemantics = tester
          .widgetList<Semantics>(
            find.descendant(
              of: find.byKey(const Key('emojiPicker.tab.category.SMILEYS')),
              matching: find.byType(Semantics),
            ),
          )
          .where((semantics) => semantics.properties.selected == true);
      expect(selectedTabSemantics, isNotEmpty);
      final tile = find.byKey(const Key('emojiPicker.tile.u:😀'));
      expect(tile, findsOneWidget);
      expect(
        find.descendant(of: tile, matching: find.text('😀')),
        findsOneWidget,
      );

      // カスタムパックタブ。
      await tester.tap(
        find.byKey(const Key('emojiPicker.tab.pack.pack-other')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Other Pack'), findsOneWidget);
      expect(
        find.byKey(const Key('emojiPicker.tile.c:mxc://example.org/other_cat')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('履歴のみ・デッキのみのとき初期タブが優先順位どおり選ばれる', (tester) async {
      useDesktopPickerSize(tester);
      final catalog = testEmojiCatalog();
      final recentsOnly = createPickerContainer(
        prefs: deckPrefs(
          const EmojiDeckState(recents: [EmojiItem.unicode(emoji: '😀')]),
        ),
        catalog: catalog,
      );
      await tester.pumpWidget(
        buildPickerApp(
          container: recentsOnly,
          catalog: catalog,
          onPicked: (_) {},
        ),
      );
      await openEmojiPicker(tester);
      expect(find.byKey(const Key('emojiPicker.tile.u:😀')), findsOneWidget);
      expect(find.text(pickerL10n.chatEmojiTabRecents), findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      final deckOnly = createPickerContainer(
        prefs: deckPrefs(EmojiDeckState(deck: [catWaveItem])),
        catalog: catalog,
      );
      await tester.pumpWidget(
        buildPickerApp(container: deckOnly, catalog: catalog, onPicked: (_) {}),
      );
      await openEmojiPicker(tester);
      expect(
        find.byKey(const Key('emojiPicker.tile.c:mxc://example.org/cat_wave')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('emojiPicker.deck.edit')), findsOneWidget);
    });

    testWidgets('検索で横断絞り込みし、クリアで元のタブ表示に戻る', (tester) async {
      useDesktopPickerSize(tester);
      final catalog = testEmojiCatalog();
      final container = createPickerContainer(prefs: {}, catalog: catalog);
      await tester.pumpWidget(
        buildPickerApp(
          container: container,
          catalog: catalog,
          onPicked: (_) {},
        ),
      );
      await openEmojiPicker(tester);

      await tester.enterText(
        find.byKey(const Key('emojiPicker.search')),
        'cat',
      );
      await tester.pumpAndSettle();
      expect(
        find.text(pickerL10n.chatEmojiSearchCustomSection),
        findsOneWidget,
      );
      expect(
        find.text(pickerL10n.chatEmojiSearchStandardSection),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('emojiPicker.tile.c:mxc://example.org/cat_wave')),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const Key('emojiPicker.search')),
        'zzzznotfound',
      );
      await tester.pumpAndSettle();
      expect(find.text(pickerL10n.chatEmojiSearchEmpty), findsOneWidget);

      await tester.tap(find.byKey(const Key('emojiPicker.clearSearch')));
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(
        find.byKey(const Key('emojiPicker.search')),
      );
      expect(field.controller!.text, isEmpty);
      expect(
        find.byKey(const Key('emojiPicker.tile.c:mxc://example.org/cat_wave')),
        findsOneWidget,
      );
    });

    testWidgets('本文モードで shortcode と pack~shortcode を返し履歴を記録する', (tester) async {
      useDesktopPickerSize(tester);
      final catalog = EmojiCatalog([
        EmojiPack(
          id: 'first',
          slug: 'first-pack',
          displayName: 'First Pack',
          images: [
            EmojiImage(
              shortcode: 'wave',
              mxc: Uri.parse('mxc://example.org/first_wave'),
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
              shortcode: 'wave',
              mxc: Uri.parse('mxc://example.org/second_wave'),
              packId: 'second',
              packDisplayName: 'Second Pack',
            ),
          ],
        ),
      ]);
      final container = createPickerContainer(prefs: {}, catalog: catalog);
      String? picked;
      await tester.pumpWidget(
        buildPickerApp(
          container: container,
          catalog: catalog,
          onPicked: (value) => picked = value,
        ),
      );
      await openEmojiPicker(tester);
      await tester.tap(
        find.byKey(
          const Key('emojiPicker.tile.c:mxc://example.org/first_wave'),
        ),
      );
      await tester.pumpAndSettle();
      expect(picked, ':wave:');
      expect(
        container.read(emojiDeckProvider).requireValue.recents.first,
        const EmojiItem.custom(
          mxc: 'mxc://example.org/first_wave',
          shortcode: 'wave',
          packSlug: 'first-pack',
        ),
      );

      picked = null;
      await openEmojiPicker(tester);
      await tester.tap(find.byKey(const Key('emojiPicker.tab.pack.second')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(
          const Key('emojiPicker.tile.c:mxc://example.org/second_wave'),
        ),
      );
      await tester.pumpAndSettle();
      expect(picked, ':second-pack~wave:');
    });

    testWidgets('他ルーム限定カスタムは本文モードで無効、リアクションモードでは選べる', (tester) async {
      useDesktopPickerSize(tester);
      final catalog = testEmojiCatalog();
      final remote = const EmojiItem.custom(
        mxc: 'mxc://example.org/remote',
        shortcode: 'remote',
      );
      final prefs = deckPrefs(EmojiDeckState(deck: [remote]));
      final container = createPickerContainer(prefs: prefs, catalog: catalog);
      String? picked;
      await tester.pumpWidget(
        buildPickerApp(
          container: container,
          catalog: catalog,
          onPicked: (value) => picked = value,
        ),
      );
      await openEmojiPicker(tester);
      final tileKey = const Key('emojiPicker.tile.c:mxc://example.org/remote');
      expect(
        find.byTooltip(pickerL10n.chatEmojiUnavailableInRoom),
        findsOneWidget,
      );
      await tester.tap(find.byKey(tileKey), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(picked, isNull);
      expect(find.byType(Dialog), findsOneWidget);

      // 閉じてリアクションモードで開き直す。
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      final reactionContainer = createPickerContainer(
        prefs: prefs,
        catalog: catalog,
      );
      await tester.pumpWidget(
        buildPickerApp(
          container: reactionContainer,
          catalog: catalog,
          mode: EmojiPickerMode.reaction,
          onPicked: (value) => picked = value,
        ),
      );
      await openEmojiPicker(tester);
      expect(
        find.byTooltip(pickerL10n.chatEmojiUnavailableInRoom),
        findsNothing,
      );
      await tester.tap(find.byKey(tileKey));
      await tester.pumpAndSettle();
      expect(picked, 'mxc://example.org/remote');
      expect(
        reactionContainer.read(emojiDeckProvider).requireValue.recents.first,
        remote,
      );
    });

    testWidgets('コンテキストメニューからデッキに追加・解除できる', (tester) async {
      useDesktopPickerSize(tester);
      final catalog = testEmojiCatalog();
      final container = createPickerContainer(prefs: {}, catalog: catalog);
      await tester.pumpWidget(
        buildPickerApp(
          container: container,
          catalog: catalog,
          onPicked: (_) {},
        ),
      );
      await openEmojiPicker(tester);
      await tester.tap(
        find.byKey(const Key('emojiPicker.tab.category.SMILEYS')),
      );
      await tester.pumpAndSettle();
      final tile = find.byKey(const Key('emojiPicker.tile.u:😀'));
      await tester.longPress(tile);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('emojiPicker.context.toggleDeck')));
      await tester.pumpAndSettle();
      expect(container.read(emojiDeckProvider).requireValue.deck, [
        const EmojiItem.unicode(emoji: '😀'),
      ]);

      await tester.longPress(tile);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('emojiPicker.context.toggleDeck')));
      await tester.pumpAndSettle();
      expect(container.read(emojiDeckProvider).requireValue.deck, isEmpty);
    });

    testWidgets('連続追加モードでタップ登録・解除し、上限時は通知する', (tester) async {
      useDesktopPickerSize(tester);
      final catalog = testEmojiCatalog();
      final container = createPickerContainer(prefs: {}, catalog: catalog);
      await tester.pumpWidget(
        buildPickerApp(
          container: container,
          catalog: catalog,
          onPicked: (_) {},
        ),
      );
      await openEmojiPicker(tester);
      await tester.tap(find.byKey(const Key('emojiPicker.tab.deck')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('emojiPicker.deck.emptyAdd')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('emojiPicker.addMode.backToEdit')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const Key('emojiPicker.tab.category.SMILEYS')),
      );
      await tester.pumpAndSettle();
      final tile = find.byKey(const Key('emojiPicker.tile.u:😀'));
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      expect(container.read(emojiDeckProvider).requireValue.deck, [
        const EmojiItem.unicode(emoji: '😀'),
      ]);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(container.read(emojiDeckProvider).requireValue.deck, isEmpty);

      // 上限到達。
      final fullDeck = [
        for (var i = 0; i < kMaxReactionDeckEmojis; i++)
          EmojiItem.unicode(emoji: 'x$i'),
      ];
      await tester.pumpWidget(const SizedBox.shrink());
      final fullContainer = createPickerContainer(
        prefs: deckPrefs(EmojiDeckState(deck: fullDeck)),
        catalog: catalog,
      );
      await tester.pumpWidget(
        buildPickerApp(
          container: fullContainer,
          catalog: catalog,
          onPicked: (_) {},
        ),
      );
      await openEmojiPicker(tester);
      await tester.tap(find.byKey(const Key('emojiPicker.editDeck')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('emojiPicker.deckEditor.add')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('emojiPicker.tab.category.SMILEYS')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('emojiPicker.tile.u:😀')));
      await tester.pumpAndSettle();
      final notice = find.byKey(const Key('emojiPicker.notice'));
      expect(notice, findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text(
            pickerL10n.chatEmojiDeckLimitReached(kMaxReactionDeckEmojis),
          ),
        ),
        findsOneWidget,
      );
      expect(
        fullContainer.read(emojiDeckProvider).requireValue.deck,
        hasLength(kMaxReactionDeckEmojis),
      );
      // 次の操作（タブ切替）で通知が消える。
      await tester.tap(find.byKey(const Key('emojiPicker.tab.recents')));
      await tester.pumpAndSettle();
      expect(notice, findsNothing);
    });

    testWidgets('モバイル幅の BottomSheet でも上限通知がピッカー内に表示される', (tester) async {
      final catalog = testEmojiCatalog();
      final fullDeck = [
        for (var i = 0; i < kMaxReactionDeckEmojis; i++)
          EmojiItem.unicode(emoji: 'x$i'),
      ];
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final container = createPickerContainer(
        prefs: deckPrefs(EmojiDeckState(deck: fullDeck)),
        catalog: catalog,
      );
      await tester.pumpWidget(
        buildPickerApp(
          container: container,
          catalog: catalog,
          onPicked: (_) {},
        ),
      );
      await openEmojiPicker(tester);
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.tap(find.byKey(const Key('emojiPicker.editDeck')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('emojiPicker.deckEditor.add')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('emojiPicker.tab.category.SMILEYS')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('emojiPicker.tile.u:😀')));
      await tester.pumpAndSettle();

      final sheet = find.byKey(const Key('emojiPicker.sheet'));
      final notice = find.byKey(const Key('emojiPicker.notice'));
      expect(notice, findsOneWidget);
      expect(
        find.descendant(
          of: sheet,
          matching: find.text(
            pickerL10n.chatEmojiDeckLimitReached(kMaxReactionDeckEmojis),
          ),
        ),
        findsOneWidget,
      );
      final sheetRect = tester.getRect(sheet);
      final noticeRect = tester.getRect(notice);
      expect(noticeRect.top, greaterThanOrEqualTo(sheetRect.top));
      expect(noticeRect.bottom, lessThanOrEqualTo(sheetRect.bottom));
      expect(
        container.read(emojiDeckProvider).requireValue.deck,
        hasLength(kMaxReactionDeckEmojis),
      );
    });

    testWidgets('ホバープレビューは常に高さを確保し、★トグルへ移動しても保持される', (tester) async {
      useDesktopPickerSize(tester);
      final catalog = testEmojiCatalog();
      final container = createPickerContainer(prefs: {}, catalog: catalog);
      await tester.pumpWidget(
        buildPickerApp(
          container: container,
          catalog: catalog,
          onPicked: (_) {},
        ),
      );
      await openEmojiPicker(tester);
      await tester.tap(
        find.byKey(const Key('emojiPicker.tab.category.SMILEYS')),
      );
      await tester.pumpAndSettle();

      final preview = find.byKey(const Key('emojiPicker.preview'));
      expect(preview, findsOneWidget);
      expect(tester.getSize(preview).height, 40);
      final tabTopBefore = tester
          .getTopLeft(find.byKey(const Key('emojiPicker.tab.recents')))
          .dy;
      expect(
        find.byKey(const Key('emojiPicker.preview.toggleDeck')),
        findsNothing,
      );

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(
        tester.getCenter(find.byKey(const Key('emojiPicker.tile.u:😀'))),
      );
      await tester.pumpAndSettle();

      expect(tester.getSize(preview).height, 40);
      expect(
        tester.getTopLeft(find.byKey(const Key('emojiPicker.tab.recents'))).dy,
        tabTopBefore,
      );
      final toggle = find.byKey(const Key('emojiPicker.preview.toggleDeck'));
      expect(toggle, findsOneWidget);

      // タイルから離れてプレビューバーの★へ移動しても表示が維持される。
      await mouse.moveTo(tester.getCenter(toggle));
      await tester.pumpAndSettle();
      expect(toggle, findsOneWidget);

      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(container.read(emojiDeckProvider).requireValue.deck, [
        const EmojiItem.unicode(emoji: '😀'),
      ]);

      // 検索クエリ変更でホバー表示をクリアする（ポインタはプレビューバー上）。
      await tester.enterText(
        find.byKey(const Key('emojiPicker.search')),
        'smile',
      );
      await tester.pumpAndSettle();
      expect(toggle, findsNothing);

      // クリアボタンでもホバーは復活しない。
      await tester.tap(find.byKey(const Key('emojiPicker.clearSearch')));
      await tester.pumpAndSettle();
      expect(toggle, findsNothing);

      // タブ切替でもクリアされる。
      await mouse.moveTo(
        tester.getCenter(find.byKey(const Key('emojiPicker.tile.u:😀'))),
      );
      await tester.pumpAndSettle();
      expect(toggle, findsOneWidget);
      await tester.tap(find.byKey(const Key('emojiPicker.tab.recents')));
      await tester.pumpAndSettle();
      expect(toggle, findsNothing);
    });

    testWidgets('編集モードで番号バッジ・×削除・ドラッグ並び替え・永続化が動く', (tester) async {
      useDesktopPickerSize(tester);
      final catalog = testEmojiCatalog();
      final items = [
        const EmojiItem.unicode(emoji: '😀'),
        const EmojiItem.unicode(emoji: '👍'),
        catWaveItem,
        const EmojiItem.unicode(emoji: '❤️'),
        const EmojiItem.unicode(emoji: '😂'),
        const EmojiItem.unicode(emoji: '🎉'),
        const EmojiItem.unicode(emoji: '👀'),
        const EmojiItem.unicode(emoji: '✨'),
      ];
      final container = createPickerContainer(
        prefs: deckPrefs(EmojiDeckState(deck: items)),
        catalog: catalog,
      );
      await tester.pumpWidget(
        buildPickerApp(
          container: container,
          catalog: catalog,
          onPicked: (_) {},
        ),
      );
      await openEmojiPicker(tester);
      await tester.tap(find.byKey(const Key('emojiPicker.editDeck')));
      await tester.pumpAndSettle();

      expect(find.text(pickerL10n.chatEmojiDeckEditTitle), findsOneWidget);
      for (var i = 1; i <= 6; i++) {
        expect(find.text('$i'), findsOneWidget);
      }
      expect(find.text('7'), findsNothing);
      expect(find.byKey(const Key('emojiPicker.deck.addTile')), findsOneWidget);

      // アクセシビリティ用のカスタムアクションとツールチップ。
      final semantics = tester.widget<Semantics>(
        find.byKey(const Key('emojiPicker.deck.semantics.u:😀')),
      );
      final labels = semantics.properties.customSemanticsActions!.keys
          .map((action) => action.label)
          .toSet();
      expect(
        labels,
        containsAll([
          pickerL10n.chatEmojiDeckMoveUp,
          pickerL10n.chatEmojiDeckMoveDown,
          pickerL10n.chatEmojiDeckRemove,
        ]),
      );
      expect(find.byTooltip(pickerL10n.chatEmojiDeckRemove), findsWidgets);
      expect(find.byTooltip(pickerL10n.chatEmojiDeckAdd), findsOneWidget);

      // × 削除。
      await tester.tap(find.byKey(const Key('emojiPicker.deck.remove.0')));
      await tester.pumpAndSettle();
      expect(
        container.read(emojiDeckProvider).requireValue.deck.first,
        const EmojiItem.unicode(emoji: '👍'),
      );

      // グリッド直接ドラッグで 0 番を 2 番へ移動する。
      // フレーム描画を挟んでライブ並び替え後も Draggable が破棄されないことを検証する。
      final from = find.byKey(const Key('emojiPicker.deck.item.0'));
      final to = find.byKey(const Key('emojiPicker.deck.item.2'));
      final gesture = await tester.startGesture(tester.getCenter(from));
      await tester.pump();
      await gesture.moveBy(const Offset(30, 0));
      await tester.pump();
      await gesture.moveTo(tester.getCenter(to));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      final deck = container.read(emojiDeckProvider).requireValue.deck;
      expect(deck[0], catWaveItem);
      expect(deck[2], const EmojiItem.unicode(emoji: '👍'));

      // 永続化された内容が現在の状態と一致し、再読み込みでも維持される。
      final prefs = await SharedPreferences.getInstance();
      final saved = EmojiDeckState.fromJson(
        (jsonDecode(prefs.getString('emoji_deck.v1')!) as Map)
            .cast<String, Object?>(),
      );
      expect(saved.deck, deck);
      final reloaded = createPickerContainer();
      expect((await reloaded.read(emojiDeckProvider.future)).deck, deck);

      // 完了で通常ピッカーへ戻る。
      await tester.tap(find.byKey(const Key('emojiPicker.deckEditor.done')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('emojiPicker.search')), findsOneWidget);
    });

    testWidgets('空のデッキ編集では定番を追加でき、追加タイルから連続追加へ移る', (tester) async {
      useDesktopPickerSize(tester);
      final catalog = testEmojiCatalog();
      final container = createPickerContainer(prefs: {}, catalog: catalog);
      await tester.pumpWidget(
        buildPickerApp(
          container: container,
          catalog: catalog,
          onPicked: (_) {},
        ),
      );
      await openEmojiPicker(tester);
      await tester.tap(find.byKey(const Key('emojiPicker.editDeck')));
      await tester.pumpAndSettle();
      expect(find.text(pickerL10n.chatEmojiDeckEmpty), findsOneWidget);
      expect(
        find.byTooltip(pickerL10n.chatEmojiDeckBackToPicker),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const Key('emojiPicker.deckEditor.addDefaults')),
      );
      await tester.pumpAndSettle();
      expect(container.read(emojiDeckProvider).requireValue.deck, hasLength(6));
      for (var i = 1; i <= 6; i++) {
        expect(find.text('$i'), findsOneWidget);
      }

      await tester.tap(find.byKey(const Key('emojiPicker.deck.addTile')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('emojiPicker.addMode.backToEdit')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('emojiPicker.addMode.backToEdit')));
      await tester.pumpAndSettle();
      expect(find.text(pickerL10n.chatEmojiDeckEditTitle), findsOneWidget);
    });

    testWidgets('広幅は Dialog、狭幅は BottomSheet で表示しキーボード余白に対応する', (tester) async {
      final catalog = testEmojiCatalog();
      useDesktopPickerSize(tester);
      final wideContainer = createPickerContainer(prefs: {}, catalog: catalog);
      await tester.pumpWidget(
        buildPickerApp(
          container: wideContainer,
          catalog: catalog,
          onPicked: (_) {},
        ),
      );
      await openEmojiPicker(tester);
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      final dialogSize = tester.getSize(
        find.byKey(const Key('emojiPicker.dialog')),
      );
      expect(dialogSize.width, lessThanOrEqualTo(420));
      expect(dialogSize.height, lessThanOrEqualTo(500));
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      // 狭幅（デフォルト 800x600）ではボトムシート。
      tester.view.physicalSize = const Size(800, 600);
      tester.view.devicePixelRatio = 1.0;
      tester.view.viewInsets = const FakeViewPadding(bottom: 100);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpWidget(const SizedBox.shrink());
      final narrowContainer = createPickerContainer(
        prefs: {},
        catalog: catalog,
      );
      await tester.pumpWidget(
        buildPickerApp(
          container: narrowContainer,
          catalog: catalog,
          onPicked: (_) {},
        ),
      );
      await openEmojiPicker(tester);
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      final sheet = find.byKey(const Key('emojiPicker.sheet'));
      expect(tester.getSize(sheet).height, lessThanOrEqualTo(450));
      expect(tester.getBottomLeft(sheet).dy, lessThanOrEqualTo(500));
    });
  });

  group('showMessageActionSheet クイックリアクション', () {
    late PickerMockClient client;
    late PickerMockRoom room;
    late PickerMockEvent event;
    late PickerMockTimeline timeline;

    setUp(() {
      client = PickerMockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('token');
      when(() => client.authenticatedMediaSupported())
          .thenAnswer((_) async => false);
      when(() => client.userID).thenReturn(const UserId('@me:example.org'));
      room = PickerMockRoom();
      when(() => room.id).thenReturn(const RoomId(pickerRoomId));
      when(() => room.client).thenReturn(client);
      when(() => room.canSendEvent(EventTypes.Reaction)).thenReturn(true);
      when(() => room.canSendDefaultMessages).thenReturn(false);
      when(() => room.sendReaction(any(), any()))
          .thenAnswer((_) async => const EventId(r'$reaction'));
      event = PickerMockEvent();
      timeline = PickerMockTimeline();
      when(() => event.room).thenReturn(room);
      when(() => event.eventId).thenReturn(const EventId(r'$event'));
      when(() => event.senderId).thenReturn(const UserId('@other:example.org'));
      when(() => event.redacted).thenReturn(false);
      when(() => event.canRedact).thenReturn(false);
      when(() => event.aggregatedEvents(timeline, RelationshipTypes.reaction))
          .thenReturn(<Event>{});
    });

    Widget buildSheetApp(ProviderContainer container, {EmojiCatalog? catalog}) {
      return UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('ja'),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => ElevatedButton(
                key: const Key('openSheet'),
                onPressed: () => showMessageActionSheet(
                  context,
                  MessageActionsHandler(ref, event, timeline),
                  imageBuilder: fakePickerImageBuilder,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('デッキ空ではデフォルト6種を表示し、タップで送信・履歴記録する', (tester) async {
      final container = ProviderContainer(
        overrides: [
          clientProvider.overrideWithValue(client),
          emojiCatalogProvider(pickerRoomId)
              .overrideWithValue(testEmojiCatalog()),
        ],
      );
      addTearDown(container.dispose);
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(buildSheetApp(container));
      await tester.tap(find.byKey(const Key('openSheet')));
      await tester.pumpAndSettle();

      for (final item in defaultQuickReactionItems) {
        expect(
          find.byKey(Key('messageActions.quickReaction.${item.storageKey}')),
          findsOneWidget,
        );
      }
      expect(find.byTooltip('👍'), findsOneWidget);
      await tester.tap(
        find.byKey(
          Key(
            'messageActions.quickReaction.${defaultQuickReactionItems.first.storageKey}',
          ),
        ),
      );
      await tester.pumpAndSettle();
      verify(() => room.sendReaction(const EventId(r'$event'), '👍')).called(1);
      expect(
        container.read(emojiDeckProvider).requireValue.recents.first,
        defaultQuickReactionItems.first,
      );
    });

    testWidgets('デッキ登録時は先頭最大6件を表示しカスタムも選べる', (tester) async {
      final catalog = testEmojiCatalog();
      final deck = [catWaveItem, const EmojiItem.unicode(emoji: '👍')];
      SharedPreferences.setMockInitialValues(
        deckPrefs(EmojiDeckState(deck: deck)),
      );
      final container = ProviderContainer(
        overrides: [
          clientProvider.overrideWithValue(client),
          emojiCatalogProvider(pickerRoomId).overrideWithValue(catalog),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(buildSheetApp(container));
      await tester.tap(find.byKey(const Key('openSheet')));
      await tester.pumpAndSettle();

      expect(find.byType(CustomEmoteImage), findsOneWidget);
      expect(
        find.byKey(
          const Key(
            'messageActions.quickReaction.c:mxc://example.org/cat_wave',
          ),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('messageActions.quickReaction.u:✨')),
        findsNothing,
      );
      await tester.tap(
        find.byKey(
          const Key(
            'messageActions.quickReaction.c:mxc://example.org/cat_wave',
          ),
        ),
      );
      await tester.pumpAndSettle();
      verify(
        () => room.sendReaction(
          const EventId(r'$event'),
          'mxc://example.org/cat_wave',
        ),
      ).called(1);
      expect(
        container.read(emojiDeckProvider).requireValue.recents.first,
        catWaveItem,
      );
    });
  });

  test('reactions.dart が pickEmoji と EmojiPickerMode を再エクスポートする', () {
    expect(reactions.EmojiPickerMode.values, hasLength(2));
    expect(reactions.pickEmoji, isA<Function>());
  });
}
