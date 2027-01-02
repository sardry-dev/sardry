// ルームサイドバーのカテゴリ折りたたみ状態・ルーム退出メニューに関する回帰テスト。

import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
// `SpaceChild` は SDK の公開 API から export されていないが、
// `Room.spaceChildren` の要素型として組み立てる必要がある。
// ignore: implementation_imports
import 'package:matrix/src/utils/space_child.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/navigation.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/app/widgets/mv_card.dart';
import 'package:sardry/features/notifications/room_notification_provider.dart';
import 'package:sardry/features/notifications/room_notification_rules.dart';
import 'package:sardry/features/shell/room_sidebar.dart';
import 'package:sardry/features/shell/sidebar_tile.dart';
import 'package:sardry/features/shell/voice_participant_row.dart';
import 'package:sardry/features/spaces/space_actions.dart';
import 'package:sardry/features/spaces/space_hierarchy_cache.dart';
import 'package:sardry/features/spaces/space_tree.dart';
import 'package:sardry/features/voice/ui/participant_volume_popover.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'room_sidebar_test_helpers.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));
  final defaultText = l10n.spacesDefaultTextCategory;

  setUpAll(() {
    registerFallbackValue(const RoomId('!fallback:example.org'));
    registerFallbackValue(const UserId('@fallback:example.org'));
    registerFallbackValue(<String, Object?>{});
    registerFallbackValue(PushRuleKind.override);
    registerFallbackValue(const <Object?>[]);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('カテゴリの並び順が変わっても折りたたみ状態は同じカテゴリに残る', (tester) async {
    final space = spaceRoom(spaceIdA, 'スペース A', [
      spaceChild(categoryIdB, 'a'),
      spaceChild(categoryIdC, 'b'),
    ]);
    final client = clientWith({spaceIdA: space});
    final hierarchies = <String, Map<String, SpaceRoomInfo>>{
      spaceIdA: {
        categoryIdB: const SpaceRoomInfo(
          id: categoryIdB,
          name: 'B',
          isSpace: true,
          children: [SpaceChildRef(roomIdB)],
        ),
        categoryIdC: const SpaceRoomInfo(
          id: categoryIdC,
          name: 'C',
          isSpace: true,
          children: [SpaceChildRef(roomIdC)],
        ),
        roomIdB: const SpaceRoomInfo(id: roomIdB, name: 'B のルーム'),
        roomIdC: const SpaceRoomInfo(id: roomIdC, name: 'C のルーム'),
      },
    };

    final container = await pumpSidebar(
      tester,
      client: client,
      hierarchies: hierarchies,
      spaceId: spaceIdA,
    );

    // 初期状態は 展開: B → 展開: C の順。
    expect(find.text('▼ B'), findsOneWidget);
    expect(find.text('▼ C'), findsOneWidget);
    expect(find.text('B のルーム'), findsOneWidget);
    expect(find.text('C のルーム'), findsOneWidget);

    // C を折りたたむ。
    await tester.tap(find.text('▼ C'));
    await tester.pumpAndSettle();
    expect(find.text('▶ C'), findsOneWidget);
    expect(find.text('C のルーム'), findsNothing);
    expect(find.text('B のルーム'), findsOneWidget);

    // 同期で order が入れ替わった（B: 'b', C: 'a'）状態を作る。
    final reordered = [
      spaceChild(categoryIdC, 'a'),
      spaceChild(categoryIdB, 'b'),
    ];
    when(() => space.spaceChildren).thenReturn(reordered);
    container.invalidate(spaceHierarchyProvider(spaceIdA));
    await tester.pumpAndSettle();

    // 折りたたんだ C は折りたたまれたまま、B は展開されたまま。
    expect(find.text('▶ C'), findsOneWidget);
    expect(find.text('C のルーム'), findsNothing);
    expect(find.text('▼ B'), findsOneWidget);
    expect(find.text('B のルーム'), findsOneWidget);

    // 実際に並び順が C → B に入れ替わっている。
    expect(
      tester.getTopLeft(find.text('▶ C')).dy,
      lessThan(tester.getTopLeft(find.text('▼ B')).dy),
    );
  });

  testWidgets('スペースヘッダーに m.space タグを表示しない', (tester) async {
    final space = spaceRoom(spaceIdA, 'スペース A', const []);
    final client = clientWith({spaceIdA: space});

    await pumpSidebar(
      tester,
      client: client,
      hierarchies: const {},
      spaceId: spaceIdA,
    );

    expect(find.text('スペース A'), findsOneWidget);
    expect(find.text('m.space'), findsNothing);
  });

  testWidgets('別のスペースに切り替えると折りたたみ状態は引き継がれない', (tester) async {
    final spaceA = spaceRoom(spaceIdA, 'スペース A', [spaceChild(roomIdA, 'a')]);
    final spaceB = spaceRoom(spaceIdB, 'スペース B', [spaceChild(roomIdB, 'a')]);
    final client = clientWith({spaceIdA: spaceA, spaceIdB: spaceB});
    final hierarchies = <String, Map<String, SpaceRoomInfo>>{
      spaceIdA: {roomIdA: const SpaceRoomInfo(id: roomIdA, name: 'A のルーム')},
      spaceIdB: {roomIdB: const SpaceRoomInfo(id: roomIdB, name: 'B のルーム')},
    };

    final container = await pumpSidebar(
      tester,
      client: client,
      hierarchies: hierarchies,
      spaceId: spaceIdA,
    );

    expect(find.text('スペース A'), findsOneWidget);
    expect(find.text('A のルーム'), findsOneWidget);

    // スペース A の既定テキストカテゴリを折りたたむ。
    await tester.tap(find.text('▼ $defaultText'));
    await tester.pumpAndSettle();
    expect(find.text('▶ $defaultText'), findsOneWidget);
    expect(find.text('A のルーム'), findsNothing);

    // スペース B へ切り替える。
    container.read(navProvider.notifier).selectSpace(spaceIdB);
    await tester.pumpAndSettle();

    expect(find.text('スペース B'), findsOneWidget);
    // スペース B の既定テキストカテゴリは展開されている。
    expect(find.text('▼ $defaultText'), findsOneWidget);
    expect(find.text('B のルーム'), findsOneWidget);
    expect(find.text('A のルーム'), findsNothing);
  });

  testWidgets('スペースを切り替えるとスクロール位置は先頭に戻る', (tester) async {
    // どちらのスペースもサイドバーより縦に長くし、切り替え時に
    // コンテンツが短いせいで 0 にクランプされる偽陽性を避ける。
    const count = 18;
    String categoryId(String space, int i) => '!$space-category-$i:example.org';
    String roomId(String space, int i) => '!$space-room-$i:example.org';

    List<SpaceChild> spaceChildren(String space) => [
      for (var i = 0; i < count; i++) spaceChild(categoryId(space, i), 'o$i'),
    ];

    Map<String, SpaceRoomInfo> hierarchyOf(String space) => {
      for (var i = 0; i < count; i++)
        categoryId(space, i): SpaceRoomInfo(
          id: categoryId(space, i),
          name: '$space カテゴリ $i',
          isSpace: true,
          children: [SpaceChildRef(roomId(space, i))],
        ),
      for (var i = 0; i < count; i++)
        roomId(space, i): SpaceRoomInfo(
          id: roomId(space, i),
          name: '$space ルーム $i',
        ),
    };

    final spaceA = spaceRoom(spaceIdA, 'スペース A', spaceChildren('a'));
    final spaceB = spaceRoom(spaceIdB, 'スペース B', spaceChildren('b'));
    final client = clientWith({spaceIdA: spaceA, spaceIdB: spaceB});
    final hierarchies = <String, Map<String, SpaceRoomInfo>>{
      spaceIdA: hierarchyOf('a'),
      spaceIdB: hierarchyOf('b'),
    };

    final container = await pumpSidebar(
      tester,
      client: client,
      hierarchies: hierarchies,
      spaceId: spaceIdA,
    );

    expect(find.text('スペース A'), findsOneWidget);
    final scrollable = find.descendant(
      of: find.byType(RoomSidebar),
      matching: find.byType(Scrollable),
    );
    expect(scrollable, findsOneWidget);
    expect(tester.state<ScrollableState>(scrollable).position.pixels, 0);

    // スペース B の階層を先に読み込んでおき、切り替え直後にツリーが
    // 一瞬空になってスクロール位置が 0 にクランプされるのを避ける。
    final keepB = container.listen(
      spaceHierarchyProvider(spaceIdB),
      (previous, next) {},
      fireImmediately: true,
    );
    addTearDown(keepB.close);
    await tester.pumpAndSettle();

    // 下方向へスクロールしておく。
    await tester.drag(find.byType(ListView), const Offset(0, -800));
    await tester.pumpAndSettle();
    expect(
      tester.state<ScrollableState>(scrollable).position.pixels,
      greaterThan(0),
    );

    // スペース B へ切り替えると、スクロール位置は先頭に戻る。
    container.read(navProvider.notifier).selectSpace(spaceIdB);
    await tester.pumpAndSettle();

    expect(find.text('スペース B'), findsOneWidget);
    expect(tester.state<ScrollableState>(scrollable).position.pixels, 0);
  });

  testWidgets('初回取得中は参加済みルームを描画せず、完了後に同時に描画する', (tester) async {
    final space = spaceRoom(spaceIdA, 'スペース A', [
      // 参加済みを order 'b'、未参加を order 'a' にして、参加済みだけを
      // 先に描画した場合に並び順が崩れる状態を作る。
      spaceChild(roomIdA, 'b'),
      spaceChild(roomIdB, 'a'),
    ]);
    final client = clientWith({
      spaceIdA: space,
      roomIdA: joinedRoom(roomIdA, '参加済みルーム'),
    });
    final completer = Completer<Map<String, SpaceRoomInfo>>();

    await pumpSidebar(
      tester,
      client: client,
      hierarchies: const {},
      spaceId: spaceIdA,
      loadHierarchy: (_) => completer.future,
      settle: false,
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('スペース A'), findsOneWidget);
    expect(find.text('参加済みルーム'), findsNothing);

    completer.complete({
      roomIdB: const SpaceRoomInfo(id: roomIdB, name: '未参加ルーム'),
    });
    await tester.pumpAndSettle();

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('参加済みルーム'), findsOneWidget);
    expect(find.text('未参加ルーム'), findsOneWidget);
    // 取得完了後は order 順どおり未参加ルームが上に来る。
    expect(
      tester.getTopLeft(find.text('未参加ルーム')).dy,
      lessThan(tester.getTopLeft(find.text('参加済みルーム')).dy),
    );
  });

  testWidgets('キャッシュがある場合は取得完了を待たずに描画し、取得後に最新データへ更新する', (tester) async {
    final space = spaceRoom(spaceIdA, 'スペース A', [
      spaceChild(roomIdA, 'a'),
      spaceChild(roomIdB, 'b'),
    ]);
    final client = clientWith({spaceIdA: space});
    final completer = Completer<Map<String, SpaceRoomInfo>>();

    await pumpSidebar(
      tester,
      client: client,
      hierarchies: const {},
      spaceId: spaceIdA,
      loadHierarchy: (_) => completer.future,
      prepare: (container) {
        container.read(spaceHierarchyCacheProvider.notifier).put(spaceIdA, {
          roomIdA: const SpaceRoomInfo(id: roomIdA, name: 'キャッシュ A'),
          roomIdB: const SpaceRoomInfo(id: roomIdB, name: 'キャッシュ B'),
        });
      },
      settle: false,
    );

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('キャッシュ A'), findsOneWidget);
    expect(find.text('キャッシュ B'), findsOneWidget);

    completer.complete({
      roomIdA: const SpaceRoomInfo(id: roomIdA, name: '最新 A'),
      roomIdB: const SpaceRoomInfo(id: roomIdB, name: '最新 B'),
    });
    await tester.pumpAndSettle();

    expect(find.text('最新 A'), findsOneWidget);
    expect(find.text('最新 B'), findsOneWidget);
    expect(find.text('キャッシュ A'), findsNothing);
    expect(find.text('キャッシュ B'), findsNothing);
  });

  testWidgets('全ルーム参加済みのスペースはキャッシュが無くても取得完了を待たずに描画する', (tester) async {
    final space = spaceRoom(spaceIdA, 'スペース A', [
      spaceChild(roomIdA, 'a'),
      spaceChild(roomIdB, 'b'),
    ]);
    final client = clientWith({
      spaceIdA: space,
      roomIdA: joinedRoom(roomIdA, '参加済み A'),
      roomIdB: joinedRoom(roomIdB, '参加済み B'),
    });
    final completer = Completer<Map<String, SpaceRoomInfo>>();

    await pumpSidebar(
      tester,
      client: client,
      hierarchies: const {},
      spaceId: spaceIdA,
      loadHierarchy: (_) => completer.future,
      settle: false,
    );

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('参加済み A'), findsOneWidget);
    expect(find.text('参加済み B'), findsOneWidget);

    completer.complete(const {});
    await tester.pumpAndSettle();
  });

  testWidgets('別スペースへの切り替え時も取得完了まで参加済みルームを描画しない', (tester) async {
    final spaceA = spaceRoom(spaceIdA, 'スペース A', [spaceChild(roomIdA, 'a')]);
    final spaceB = spaceRoom(spaceIdB, 'スペース B', [
      spaceChild(roomIdB, 'a'),
      spaceChild(roomIdC, 'b'),
    ]);
    final client = clientWith({
      spaceIdA: spaceA,
      spaceIdB: spaceB,
      roomIdB: joinedRoom(roomIdB, 'B の参加済み'),
    });
    final completerB = Completer<Map<String, SpaceRoomInfo>>();

    final container = await pumpSidebar(
      tester,
      client: client,
      hierarchies: const {},
      spaceId: spaceIdA,
      loadHierarchy: (id) {
        if (id == spaceIdA) {
          return Future.value({
            roomIdA: const SpaceRoomInfo(id: roomIdA, name: 'A の未参加'),
          });
        }
        return completerB.future;
      },
    );

    expect(find.text('A の未参加'), findsOneWidget);

    container.read(navProvider.notifier).selectSpace(spaceIdB);
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('スペース B'), findsOneWidget);
    expect(find.text('B の参加済み'), findsNothing);
    expect(find.text('A の未参加'), findsNothing);

    completerB.complete({
      roomIdC: const SpaceRoomInfo(id: roomIdC, name: 'B の未参加'),
    });
    await tester.pumpAndSettle();

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('B の参加済み'), findsOneWidget);
    expect(find.text('B の未参加'), findsOneWidget);
  });

  testWidgets('再取得中は直前のルーム一覧を維持する', (tester) async {
    final space = spaceRoom(spaceIdA, 'スペース A', [
      spaceChild(roomIdA, 'a'),
      spaceChild(roomIdB, 'b'),
    ]);
    final client = clientWith({
      spaceIdA: space,
      roomIdA: joinedRoom(roomIdA, '参加済みルーム'),
    });
    var calls = 0;
    final refreshCompleter = Completer<Map<String, SpaceRoomInfo>>();

    final container = await pumpSidebar(
      tester,
      client: client,
      hierarchies: const {},
      spaceId: spaceIdA,
      loadHierarchy: (_) {
        calls++;
        if (calls == 1) {
          return Future.value({
            roomIdB: const SpaceRoomInfo(id: roomIdB, name: '未参加・旧名'),
          });
        }
        return refreshCompleter.future;
      },
    );

    expect(find.text('参加済みルーム'), findsOneWidget);
    expect(find.text('未参加・旧名'), findsOneWidget);

    container.invalidate(spaceHierarchyProvider(spaceIdA));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('参加済みルーム'), findsOneWidget);
    expect(find.text('未参加・旧名'), findsOneWidget);

    refreshCompleter.complete({
      roomIdB: const SpaceRoomInfo(id: roomIdB, name: '未参加・新名'),
    });
    await tester.pumpAndSettle();

    expect(find.text('未参加・新名'), findsOneWidget);
    expect(find.text('未参加・旧名'), findsNothing);
  });

  testWidgets('初回取得に失敗した場合は参加済みルームでフォールバックする', (tester) async {
    final space = spaceRoom(spaceIdA, 'スペース A', [
      spaceChild(roomIdA, 'a'),
      spaceChild(roomIdB, 'b'),
    ]);
    final client = clientWith({
      spaceIdA: space,
      roomIdA: joinedRoom(roomIdA, '参加済みルーム'),
    });
    var calls = 0;
    final retryCompleter = Completer<Map<String, SpaceRoomInfo>>();

    await pumpSidebar(
      tester,
      client: client,
      hierarchies: const {},
      spaceId: spaceIdA,
      loadHierarchy: (_) async {
        calls++;
        if (calls == 1) throw Exception('offline');
        return retryCompleter.future;
      },
    );

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(RefreshIndicator), findsOneWidget);
    expect(find.text('参加済みルーム'), findsOneWidget);
    expect(find.text('未参加ルーム'), findsNothing);

    // Pull-to-Refresh で再取得を開始し、完了を保留する。
    await tester.fling(find.byType(ListView), const Offset(0, 300), 1000);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    // 再試行中もフォールバック表示と RefreshIndicator を維持する。
    expect(find.byType(RefreshIndicator), findsOneWidget);
    expect(find.byType(RefreshProgressIndicator), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('参加済みルーム'), findsOneWidget);
    expect(find.text('未参加ルーム'), findsNothing);

    retryCompleter.complete({
      roomIdB: const SpaceRoomInfo(id: roomIdB, name: '未参加ルーム'),
    });
    await tester.pumpAndSettle();

    expect(find.text('参加済みルーム'), findsOneWidget);
    expect(find.text('未参加ルーム'), findsOneWidget);
  });

  testWidgets('スペース A の更新中にスペース B へ切り替えると B 側に更新表示が残らない', (tester) async {
    final spaceA = spaceRoom(spaceIdA, 'スペース A', [spaceChild(roomIdA, 'a')]);
    final spaceB = spaceRoom(spaceIdB, 'スペース B', [spaceChild(roomIdB, 'a')]);
    final client = clientWith({spaceIdA: spaceA, spaceIdB: spaceB});
    var aCalls = 0;
    final refreshCompleter = Completer<Map<String, SpaceRoomInfo>>();

    final container = await pumpSidebar(
      tester,
      client: client,
      hierarchies: const {},
      spaceId: spaceIdA,
      loadHierarchy: (id) {
        if (id == spaceIdA) {
          aCalls++;
          if (aCalls == 1) {
            return Future.value({
              roomIdA: const SpaceRoomInfo(id: roomIdA, name: 'A の未参加'),
            });
          }
          return refreshCompleter.future;
        }
        return Future.value({
          roomIdB: const SpaceRoomInfo(id: roomIdB, name: 'B の未参加'),
        });
      },
    );

    expect(find.text('A の未参加'), findsOneWidget);

    // B の階層を先に読み込んでおき、切り替え時に初回ローディングを挟まず
    // RefreshIndicator の State が再利用される状況を作る。
    final keepB = container.listen(
      spaceHierarchyProvider(spaceIdB),
      (previous, next) {},
      fireImmediately: true,
    );
    addTearDown(keepB.close);
    await tester.pumpAndSettle();
    expect(find.text('A の未参加'), findsOneWidget);

    // A で Pull-to-Refresh を開始し、完了を保留する。
    await tester.fling(find.byType(ListView), const Offset(0, 300), 1000);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(RefreshProgressIndicator), findsOneWidget);
    expect(aCalls, 2);

    // B へ切り替えると、A の更新状態を引き継がず refresh 表示が消える。
    container.read(navProvider.notifier).selectSpace(spaceIdB);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('スペース B'), findsOneWidget);
    expect(find.text('B の未参加'), findsOneWidget);
    expect(find.byType(RefreshProgressIndicator), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    refreshCompleter.complete(const {});
    await tester.pumpAndSettle();
  });

  testWidgets('スペース退出時にそのスペースのキャッシュだけをメモリと保存先から削除する', (tester) async {
    final spaceA = spaceRoom(spaceIdA, 'スペース A', [spaceChild(roomIdA, 'a')]);
    final spaceB = spaceRoom(spaceIdB, 'スペース B', [spaceChild(roomIdB, 'a')]);
    when(() => spaceA.leave()).thenAnswer((_) async {});
    final client = clientWith({spaceIdA: spaceA, spaceIdB: spaceB});
    when(() => client.rooms).thenReturn(const []);

    final container = await pumpSidebar(
      tester,
      client: client,
      hierarchies: const {},
      spaceId: spaceIdA,
      prepare: (container) {
        final cache = container.read(spaceHierarchyCacheProvider.notifier);
        cache.put(spaceIdA, {
          roomIdA: const SpaceRoomInfo(id: roomIdA, name: 'A キャッシュ'),
        });
        cache.put(spaceIdB, {
          roomIdB: const SpaceRoomInfo(id: roomIdB, name: 'B キャッシュ'),
        });
      },
    );
    await tester.pumpAndSettle();
    final store = container.read(spaceHierarchyCacheStoreProvider);
    await store.idle;
    expect((await store.load()).keys.toSet(), {spaceIdA, spaceIdB});

    await tester.tap(find.byTooltip(l10n.shellSpaceMenu));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.shellLeaveSpace));
    await tester.pumpAndSettle();
    await store.idle;

    verify(() => spaceA.leave()).called(1);
    final memory = container.read(spaceHierarchyCacheProvider);
    expect(memory.containsKey(spaceIdA), isFalse);
    expect(memory.containsKey(spaceIdB), isTrue);
    final disk = await store.load();
    expect(disk.containsKey(spaceIdA), isFalse);
    expect(disk.containsKey(spaceIdB), isTrue);
  });

  testWidgets('スペース退出に失敗した場合はキャッシュを残す', (tester) async {
    final spaceA = spaceRoom(spaceIdA, 'スペース A', [spaceChild(roomIdA, 'a')]);
    final spaceB = spaceRoom(spaceIdB, 'スペース B', [spaceChild(roomIdB, 'a')]);
    when(() => spaceA.leave())
        .thenAnswer((_) async => throw Exception('leave failed'));
    final client = clientWith({spaceIdA: spaceA, spaceIdB: spaceB});

    final container = await pumpSidebar(
      tester,
      client: client,
      hierarchies: const {},
      spaceId: spaceIdA,
      prepare: (container) {
        final cache = container.read(spaceHierarchyCacheProvider.notifier);
        cache.put(spaceIdA, {
          roomIdA: const SpaceRoomInfo(id: roomIdA, name: 'A キャッシュ'),
        });
        cache.put(spaceIdB, {
          roomIdB: const SpaceRoomInfo(id: roomIdB, name: 'B キャッシュ'),
        });
      },
    );
    await tester.pumpAndSettle();
    final store = container.read(spaceHierarchyCacheStoreProvider);
    await store.idle;

    await tester.tap(find.byTooltip(l10n.shellSpaceMenu));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.shellLeaveSpace));
    await tester.pumpAndSettle();
    await store.idle;

    verify(() => spaceA.leave()).called(1);
    final memory = container.read(spaceHierarchyCacheProvider);
    expect(memory.containsKey(spaceIdA), isTrue);
    expect(memory.containsKey(spaceIdB), isTrue);
    final disk = await store.load();
    expect(disk.containsKey(spaceIdA), isTrue);
    expect(disk.containsKey(spaceIdB), isTrue);
  });

  group('ルームから退出', () {
    Future<void> openMenu(WidgetTester tester, String name) async {
      await tester.tap(find.text(name), buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
    }

    Future<void> confirmLeave(WidgetTester tester, String name) async {
      expect(find.text(l10n.roomLeave), findsOneWidget);
      await tester.tap(find.text(l10n.roomLeave));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text(l10n.roomLeaveConfirmTitle), findsOneWidget);
      expect(find.text(l10n.roomLeaveConfirmBody(name)), findsOneWidget);
      await tester.tap(find.text(l10n.roomLeaveAction));
      await tester.pumpAndSettle();
    }

    testWidgets('スペース内の参加済みテキストルームを右クリックして退出できる', (tester) async {
      final room = joinedRoom(roomIdA, '参加済みルーム');
      when(() => room.leave()).thenAnswer((_) async {});
      final space = spaceRoom(spaceIdA, 'スペース A', [spaceChild(roomIdA, 'a')]);
      final client = clientWith({spaceIdA: space, roomIdA: room});

      final container = await pumpSidebar(
        tester,
        client: client,
        hierarchies: const {},
        spaceId: spaceIdA,
        prepare: (container) =>
            container.read(navProvider.notifier).openRoom(roomIdA),
      );

      await openMenu(tester, '参加済みルーム');
      await confirmLeave(tester, '参加済みルーム');

      verify(() => room.leave()).called(1);
      final nav = container.read(navProvider);
      expect(nav.roomId, isNull);
      expect(nav.mainView, MainView.chat);
      expect(nav.lastRoomBySpace.containsKey(spaceIdA), isFalse);
    });

    testWidgets('スペース内の参加済みボイスルームを右クリックして退出できる', (tester) async {
      final room = joinedRoom(roomIdA, '参加済みボイス', voice: true);
      when(() => room.leave()).thenAnswer((_) async {});
      final space = spaceRoom(spaceIdA, 'スペース A', [spaceChild(roomIdA, 'a')]);
      final client = clientWith({spaceIdA: space, roomIdA: room});

      final container = await pumpSidebar(
        tester,
        client: client,
        hierarchies: const {},
        spaceId: spaceIdA,
        prepare: (container) => container
            .read(navProvider.notifier)
            .openRoom(roomIdA, view: MainView.voice),
        overrides: [
          roomVoiceParticipantsProvider(roomIdA)
              .overrideWith((ref) => Stream.value(const [])),
        ],
      );

      await openMenu(tester, '参加済みボイス');
      await confirmLeave(tester, '参加済みボイス');

      verify(() => room.leave()).called(1);
      final nav = container.read(navProvider);
      expect(nav.roomId, isNull);
      expect(nav.mainView, MainView.chat);
    });

    testWidgets('未参加ルームでは右クリック・長押ししても退出メニューを出さない', (tester) async {
      final space = spaceRoom(spaceIdA, 'スペース A', [spaceChild(roomIdB, 'a')]);
      final client = clientWith({spaceIdA: space});
      when(() => client.joinRoom(any(), via: any(named: 'via')))
          .thenAnswer((_) async => const RoomId(roomIdB));

      final container = await pumpSidebar(
        tester,
        client: client,
        hierarchies: {
          spaceIdA: {roomIdB: const SpaceRoomInfo(id: roomIdB, name: '未参加ルーム')},
        },
        spaceId: spaceIdA,
      );

      await openMenu(tester, '未参加ルーム');
      expect(find.text(l10n.roomLeave), findsNothing);

      await tester.longPress(find.text('未参加ルーム'));
      await tester.pumpAndSettle();
      expect(find.text(l10n.roomLeave), findsNothing);
      verifyNever(() => client.joinRoom(any(), via: any(named: 'via')));
      final nav = container.read(navProvider);
      expect(nav.spaceId, spaceIdA);
      expect(nav.roomId, isNull);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('別ルームを退出しても現在のルームは維持し、履歴のみ削除する', (tester) async {
      final room1 = joinedRoom(roomIdA, '参加済み A');
      final room2 = joinedRoom(roomIdB, '参加済み B');
      when(() => room1.leave()).thenAnswer((_) async {});
      final space = spaceRoom(spaceIdA, 'スペース A', [
        spaceChild(roomIdA, 'a'),
        spaceChild(roomIdB, 'b'),
      ]);
      final client = clientWith({
        spaceIdA: space,
        roomIdA: room1,
        roomIdB: room2,
      });

      final container = await pumpSidebar(
        tester,
        client: client,
        hierarchies: const {},
        spaceId: spaceIdA,
        prepare: (container) {
          final nav = container.read(navProvider.notifier);
          nav.openRoom(roomIdA, view: MainView.voice, spaceId: spaceIdB);
          nav.openRoom(roomIdB, view: MainView.voice, spaceId: spaceIdA);
        },
      );

      await openMenu(tester, '参加済み A');
      await confirmLeave(tester, '参加済み A');

      verify(() => room1.leave()).called(1);
      final nav = container.read(navProvider);
      expect(nav.spaceId, spaceIdA);
      expect(nav.roomId, roomIdB);
      expect(nav.mainView, MainView.voice);
      expect(nav.lastRoomBySpace.containsKey(spaceIdB), isFalse);
      expect(nav.lastRoomBySpace[spaceIdA], roomIdB);
      expect(nav.lastViewBySpace.containsKey(spaceIdB), isFalse);
      expect(nav.lastViewBySpace[spaceIdA], MainView.voice);
    });

    testWidgets('ホーム一覧の DM とその他のルームを右クリックして退出できる', (tester) async {
      final dm = joinedRoom('!dm:example.org', 'ダイレクト');
      when(() => dm.isDirectChat).thenReturn(true);
      when(() => dm.leave()).thenAnswer((_) async {});
      final other = joinedRoom(roomIdA, 'その他のルーム');
      when(() => other.leave()).thenAnswer((_) async {});
      final invite = joinedRoom(roomIdB, '招待ルーム');
      when(() => invite.membership).thenReturn(Membership.invite);
      final client = clientWith(
        {'!dm:example.org': dm, roomIdA: other, roomIdB: invite},
        allRooms: [dm, other, invite],
      );

      final container = await pumpSidebar(
        tester,
        client: client,
        hierarchies: const {},
        spaceId: null,
        prepare: (container) =>
            container.read(navProvider.notifier).openRoom('!dm:example.org'),
      );

      await openMenu(tester, 'ダイレクト');
      await confirmLeave(tester, 'ダイレクト');
      verify(() => dm.leave()).called(1);
      expect(container.read(navProvider).roomId, isNull);

      container.read(navProvider.notifier).openRoom(roomIdA);
      await tester.pump();
      await openMenu(tester, 'その他のルーム');
      await confirmLeave(tester, 'その他のルーム');
      verify(() => other.leave()).called(1);
      expect(container.read(navProvider).roomId, isNull);
    });

    testWidgets('ホーム一覧の招待中ルームでは退出メニューを出さない', (tester) async {
      final invite = joinedRoom(roomIdB, '招待ルーム');
      when(() => invite.membership).thenReturn(Membership.invite);
      final client = clientWith({roomIdB: invite}, allRooms: [invite]);
      when(() => client.joinRoom(any(), via: any(named: 'via')))
          .thenAnswer((_) async => const RoomId(roomIdB));

      final container = await pumpSidebar(
        tester,
        client: client,
        hierarchies: const {},
        spaceId: null,
      );

      await openMenu(tester, '招待ルーム');
      expect(find.text(l10n.roomLeave), findsNothing);

      await tester.longPress(find.text('招待ルーム'));
      await tester.pumpAndSettle();
      expect(find.text(l10n.roomLeave), findsNothing);
      verifyNever(() => client.joinRoom(any(), via: any(named: 'via')));
      final nav = container.read(navProvider);
      expect(nav.spaceId, isNull);
      expect(nav.roomId, isNull);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('通話中のボイスルーム退出では先に通話を切断し、完了後に room.leave を呼ぶ', (tester) async {
      final room = joinedRoom(roomIdA, '参加済みボイス', voice: true);
      final vc = MockVoiceController();
      final leaveCompleter = Completer<void>();
      final order = <String>[];
      when(() => vc.leave()).thenAnswer((_) {
        order.add('voice');
        return leaveCompleter.future;
      });
      when(() => room.leave()).thenAnswer((_) async {
        order.add('room');
      });
      final space = spaceRoom(spaceIdA, 'スペース A', [spaceChild(roomIdA, 'a')]);
      final client = clientWith({spaceIdA: space, roomIdA: room});

      final container = await pumpSidebar(
        tester,
        client: client,
        hierarchies: const {},
        spaceId: spaceIdA,
        callState: const VoiceCallState(
          roomId: roomIdA,
          status: VoiceConnectionStatus.connected,
        ),
        prepare: (container) => container
            .read(navProvider.notifier)
            .openRoom(roomIdA, view: MainView.voice),
        overrides: [
          voiceControllerProvider.overrideWithValue(vc),
          audioSettingsProvider.overrideWith(FixedAudioSettingsNotifier.new),
          roomVoiceParticipantsProvider(roomIdA)
              .overrideWith((ref) => Stream.value(const [])),
        ],
      );

      await openMenu(tester, '参加済みボイス');
      await tester.tap(find.text(l10n.roomLeave));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.roomLeaveAction));
      await tester.pumpAndSettle();

      verify(() => vc.leave()).called(1);
      verifyNever(() => room.leave());
      expect(order, ['voice']);

      leaveCompleter.complete();
      await tester.pumpAndSettle();

      verify(() => room.leave()).called(1);
      expect(order, ['voice', 'room']);
      expect(container.read(navProvider).roomId, isNull);
    });

    testWidgets('接続失敗状態のボイスルームでも VoiceController.leave を呼んでから退出する', (
      tester,
    ) async {
      final room = joinedRoom(roomIdA, '失敗ボイス', voice: true);
      when(() => room.leave()).thenAnswer((_) async {});
      final vc = MockVoiceController();
      when(() => vc.leave()).thenAnswer((_) async {});
      final space = spaceRoom(spaceIdA, 'スペース A', [spaceChild(roomIdA, 'a')]);
      final client = clientWith({spaceIdA: space, roomIdA: room});

      final container = await pumpSidebar(
        tester,
        client: client,
        hierarchies: const {},
        spaceId: spaceIdA,
        callState: const VoiceCallState(
          roomId: roomIdA,
          status: VoiceConnectionStatus.failed,
          error: '接続に失敗しました',
        ),
        prepare: (container) => container
            .read(navProvider.notifier)
            .openRoom(roomIdA, view: MainView.voice),
        overrides: [
          voiceControllerProvider.overrideWithValue(vc),
          audioSettingsProvider.overrideWith(FixedAudioSettingsNotifier.new),
          roomVoiceParticipantsProvider(roomIdA)
              .overrideWith((ref) => Stream.value(const [])),
        ],
      );

      await openMenu(tester, '失敗ボイス');
      await confirmLeave(tester, '失敗ボイス');

      verify(() => vc.leave()).called(1);
      verify(() => room.leave()).called(1);
      expect(container.read(navProvider).roomId, isNull);
    });

    testWidgets('モバイルの長押しでも退出メニューを開く', (tester) async {
      final room = joinedRoom(roomIdA, '参加済みルーム');
      final space = spaceRoom(spaceIdA, 'スペース A', [spaceChild(roomIdA, 'a')]);
      final client = clientWith({spaceIdA: space, roomIdA: room});

      await pumpSidebar(
        tester,
        client: client,
        hierarchies: const {},
        spaceId: spaceIdA,
      );

      await tester.longPress(find.text('参加済みルーム'));
      await tester.pumpAndSettle();
      expect(find.text(l10n.roomLeave), findsOneWidget);
    });

    testWidgets('未読のあるボイスルームはドット・太字・メンションバッジを表示する', (tester) async {
      final room = joinedRoom(roomIdA, '未読ボイス', voice: true);
      when(() => room.isUnread).thenReturn(true);
      when(() => room.highlightCount).thenReturn(2);
      final space = spaceRoom(spaceIdA, 'スペース A', [spaceChild(roomIdA, 'a')]);
      final client = clientWith({spaceIdA: space, roomIdA: room});

      await pumpSidebar(
        tester,
        client: client,
        hierarchies: const {},
        spaceId: spaceIdA,
        overrides: [
          roomVoiceParticipantsProvider(roomIdA)
              .overrideWith((ref) => Stream.value(const [])),
        ],
      );

      final tile = tester.widget<SidebarTile>(
        find.ancestor(
          of: find.text('未読ボイス'),
          matching: find.byType(SidebarTile),
        ),
      );
      expect(tile.unreadDot, isTrue);
      final title = tile.title as Text;
      expect(title.style!.fontWeight, FontWeight.w700);
      expect(
        title.style!.color,
        tester.element(find.byType(RoomSidebar)).appColors.textStrong,
      );
      expect(find.byType(MvCountBadge), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
    });

    testWidgets('未読のないボイスルームはドットもメンションバッジも表示しない', (tester) async {
      final room = joinedRoom(roomIdA, '既読ボイス', voice: true);
      final space = spaceRoom(spaceIdA, 'スペース A', [spaceChild(roomIdA, 'a')]);
      final client = clientWith({spaceIdA: space, roomIdA: room});

      await pumpSidebar(
        tester,
        client: client,
        hierarchies: const {},
        spaceId: spaceIdA,
        overrides: [
          roomVoiceParticipantsProvider(roomIdA)
              .overrideWith((ref) => Stream.value(const [])),
        ],
      );

      final tile = tester.widget<SidebarTile>(
        find.ancestor(
          of: find.text('既読ボイス'),
          matching: find.byType(SidebarTile),
        ),
      );
      expect(tile.unreadDot, isFalse);
      final title = tile.title as Text;
      expect(title.style!.fontWeight, isNot(FontWeight.w700));
      expect(
        title.style!.color,
        isNot(tester.element(find.byType(RoomSidebar)).appColors.textStrong),
      );
      expect(find.byType(MvCountBadge), findsNothing);
    });

    testWidgets('通知数 0 の hasNewMessages はボイスルームの未読として扱わない', (tester) async {
      final room = joinedRoom(roomIdA, 'ミュートボイス', voice: true);
      when(() => room.isUnread).thenReturn(false);
      when(() => room.hasNewMessages).thenReturn(true);
      when(() => room.notificationCount).thenReturn(0);
      final space = spaceRoom(spaceIdA, 'スペース A', [spaceChild(roomIdA, 'a')]);
      final client = clientWith({spaceIdA: space, roomIdA: room});

      await pumpSidebar(
        tester,
        client: client,
        hierarchies: const {},
        spaceId: spaceIdA,
        overrides: [
          roomVoiceParticipantsProvider(roomIdA)
              .overrideWith((ref) => Stream.value(const [])),
        ],
      );

      final tile = tester.widget<SidebarTile>(
        find.ancestor(
          of: find.text('ミュートボイス'),
          matching: find.byType(SidebarTile),
        ),
      );
      expect(tile.unreadDot, isFalse);
      final title = tile.title as Text;
      expect(title.style!.fontWeight, isNot(FontWeight.w700));
      expect(find.byType(MvCountBadge), findsNothing);
    });

    testWidgets('未読のボイスルームを選択しても未読ドットは表示されたままになる', (tester) async {
      final room = joinedRoom(roomIdA, '選択中ボイス', voice: true);
      when(() => room.isUnread).thenReturn(true);
      final space = spaceRoom(spaceIdA, 'スペース A', [spaceChild(roomIdA, 'a')]);
      final client = clientWith({spaceIdA: space, roomIdA: room});

      await pumpSidebar(
        tester,
        client: client,
        hierarchies: const {},
        spaceId: spaceIdA,
        prepare: (container) => container
            .read(navProvider.notifier)
            .openRoom(roomIdA, view: MainView.voice),
        overrides: [
          roomVoiceParticipantsProvider(roomIdA)
              .overrideWith((ref) => Stream.value(const [])),
        ],
      );

      final tile = tester.widget<SidebarTile>(
        find.ancestor(
          of: find.text('選択中ボイス'),
          matching: find.byType(SidebarTile),
        ),
      );
      expect(tile.selected, isTrue);
      expect(tile.unreadDot, isTrue);
      final title = tile.title as Text;
      expect(title.style!.fontWeight, FontWeight.w700);
      expect(
        title.style!.color,
        tester.element(find.byType(RoomSidebar)).appColors.accentText,
      );
    });

    testWidgets('通知数 0 でも isUnread のテキストルームは未読として扱う', (tester) async {
      final room = joinedRoom(roomIdA, '未読テキスト');
      when(() => room.isUnread).thenReturn(true);
      when(() => room.highlightCount).thenReturn(1);
      final space = spaceRoom(spaceIdA, 'スペース A', [spaceChild(roomIdA, 'a')]);
      final client = clientWith({spaceIdA: space, roomIdA: room});

      await pumpSidebar(
        tester,
        client: client,
        hierarchies: const {},
        spaceId: spaceIdA,
      );

      final tile = tester.widget<SidebarTile>(
        find.ancestor(
          of: find.text('未読テキスト'),
          matching: find.byType(SidebarTile),
        ),
      );
      expect(tile.unreadDot, isTrue);
      final title = tile.title as Text;
      expect(title.style!.fontWeight, FontWeight.w700);
      expect(
        title.style!.color,
        tester.element(find.byType(RoomSidebar)).appColors.textStrong,
      );
      expect(find.byType(MvCountBadge), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
    });

    testWidgets('未参加ルームは RoomEntry の未読・メンション値で表示する', (tester) async {
      final space = spaceRoom(spaceIdA, 'スペース A', [
        spaceChild(roomIdA, 'a'),
        spaceChild(roomIdB, 'b'),
      ]);
      final client = clientWith({spaceIdA: space});
      final hierarchies = <String, Map<String, SpaceRoomInfo>>{
        spaceIdA: {
          roomIdA: const SpaceRoomInfo(
            id: roomIdA,
            name: '未参加テキスト',
            joined: false,
            unread: 3,
            highlight: 1,
          ),
          roomIdB: const SpaceRoomInfo(
            id: roomIdB,
            name: '未参加ボイス',
            isVoice: true,
            joined: false,
            unread: 4,
            highlight: 2,
          ),
        },
      };

      await pumpSidebar(
        tester,
        client: client,
        hierarchies: hierarchies,
        spaceId: spaceIdA,
      );

      final colors = tester.element(find.byType(RoomSidebar)).appColors;
      final textTile = tester.widget<SidebarTile>(
        find.ancestor(
          of: find.text('未参加テキスト'),
          matching: find.byType(SidebarTile),
        ),
      );
      expect(textTile.unreadDot, isTrue);
      final textTitle = textTile.title as Text;
      expect(textTitle.style!.fontWeight, FontWeight.w700);
      expect(textTitle.style!.color, colors.textStrong);
      expect(find.byType(MvCountBadge), findsNWidgets(2));
      expect(find.text('1'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);

      final voiceTile = tester.widget<SidebarTile>(
        find.ancestor(
          of: find.text('未参加ボイス'),
          matching: find.byType(SidebarTile),
        ),
      );
      expect(voiceTile.unreadDot, isTrue);
      final voiceTitle = voiceTile.title as Text;
      expect(voiceTitle.style!.fontWeight, FontWeight.w700);
      expect(voiceTitle.style!.color, colors.textStrong);
    });

    testWidgets('ボイス参加者の音量メニューとルーム退出メニューは干渉しない', (tester) async {
      final room = joinedRoom(roomIdA, '参加済みボイス', voice: true);
      final vc = MockVoiceController();
      when(() => vc.leave()).thenAnswer((_) async {});
      when(() => vc.setParticipantVolume(any(), any(), any()))
          .thenAnswer((_) async {});
      when(() => vc.setParticipantNoiseSuppression(any(), any(), any()))
          .thenAnswer((_) async {});
      const participant = VoiceParticipant(
        userId: '@alice:example.org',
        deviceId: 'DEV1',
        displayName: 'Alice',
      );
      final space = spaceRoom(spaceIdA, 'スペース A', [spaceChild(roomIdA, 'a')]);
      final client = clientWith({spaceIdA: space, roomIdA: room});

      await pumpSidebar(
        tester,
        client: client,
        hierarchies: const {},
        spaceId: spaceIdA,
        callState: const VoiceCallState(
          roomId: roomIdA,
          status: VoiceConnectionStatus.connected,
        ),
        overrides: [
          voiceControllerProvider.overrideWithValue(vc),
          audioSettingsProvider.overrideWith(FixedAudioSettingsNotifier.new),
          roomVoiceParticipantsProvider(roomIdA)
              .overrideWith((ref) => Stream.value(const [participant])),
        ],
      );

      await tester.tap(
        find.byType(VoiceParticipantRow),
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      expect(find.byType(ParticipantVolumePopover), findsOneWidget);

      Navigator.of(tester.element(find.byType(ParticipantVolumePopover))).pop();
      await tester.pumpAndSettle();

      await openMenu(tester, '参加済みボイス');
      expect(find.text(l10n.roomLeave), findsOneWidget);
    });
  });

  group('ルーム・スペース単位の通知設定', () {
    testWidgets('ミュート中ルームは薄字・ミュートアイコンになり未読ドットと赤バッジを抑止する', (tester) async {
      final room = joinedRoom(roomIdA, 'ミュートルーム');
      when(() => room.isUnread).thenReturn(true);
      when(() => room.notificationCount).thenReturn(2);
      when(() => room.highlightCount).thenReturn(2);
      final space = spaceRoom(spaceIdA, 'スペース A', [spaceChild(roomIdA, 'a')]);
      final client = clientWith({spaceIdA: space, roomIdA: room});
      when(() => client.deletePushRule(any(), any())).thenAnswer((_) async {});
      when(
        () => client.setPushRule(
          any(),
          any(),
          any(),
          conditions: any(named: 'conditions'),
        ),
      ).thenAnswer((_) async {});

      final container = await pumpSidebar(
        tester,
        client: client,
        hierarchies: const {},
        spaceId: spaceIdA,
      );
      await container
          .read(roomNotificationProvider.notifier)
          .setRoomLevel(roomIdA, RoomNotificationLevel.muted);
      await tester.pumpAndSettle();

      final colors = tester.element(find.byType(RoomSidebar)).appColors;
      final tileFinder = find.ancestor(
        of: find.text('ミュートルーム'),
        matching: find.byType(SidebarTile),
      );
      final tile = tester.widget<SidebarTile>(tileFinder);
      expect(tile.unreadDot, isFalse);
      final title = tile.title as Text;
      expect(title.style!.color, colors.textDim);
      expect(find.byType(MvCountBadge), findsNothing);
      expect(
        find.descendant(
          of: tileFinder,
          matching: find.byIcon(Icons.notifications_off_outlined),
        ),
        findsOneWidget,
      );
    });

    testWidgets('ルーム右クリックメニューの通知設定からレベルを変更できる', (tester) async {
      final room = joinedRoom(roomIdA, '設定ルーム');
      final space = spaceRoom(spaceIdA, 'スペース A', [spaceChild(roomIdA, 'a')]);
      final client = clientWith({spaceIdA: space, roomIdA: room});
      when(() => client.deletePushRule(any(), any())).thenAnswer((_) async {});
      when(
        () => client.setPushRule(
          any(),
          any(),
          any(),
          conditions: any(named: 'conditions'),
        ),
      ).thenAnswer((_) async {});

      final container = await pumpSidebar(
        tester,
        client: client,
        hierarchies: const {},
        spaceId: spaceIdA,
      );

      await tester.tap(find.text('設定ルーム'), buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      expect(find.text(l10n.roomNotificationSettings), findsOneWidget);
      await tester.tap(find.text(l10n.roomNotificationSettings));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      for (final level in RoomNotificationLevel.values) {
        expect(find.text(level.label(l10n)), findsOneWidget);
      }

      await tester.tap(find.text(l10n.roomNotificationMentionsOnly));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.commonSave));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
      verify(() => client.deletePushRule(PushRuleKind.override, roomIdA))
          .called(1);
      verify(
        () => client.setPushRule(
          PushRuleKind.room,
          roomIdA,
          any(),
          conditions: any(named: 'conditions'),
        ),
      ).called(1);
      expect(
        container.read(roomNotificationProvider).roomLevels[roomIdA],
        RoomNotificationLevel.mentionsOnly,
      );
    });

    testWidgets('子スペースカテゴリを右クリックでミュートすると配下ルームも抑止表示になる', (tester) async {
      final room = joinedRoom(roomIdB, 'free-talk');
      when(() => room.isUnread).thenReturn(true);
      when(() => room.notificationCount).thenReturn(1);
      when(() => room.highlightCount).thenReturn(1);
      final space = spaceRoom(spaceIdA, 'スペース A', [
        spaceChild(categoryIdB, 'a'),
      ]);
      final category = spaceRoom(categoryIdB, '雑談カテゴリ', [
        spaceChild(roomIdB, 'a'),
      ]);
      final client = clientWith({
        spaceIdA: space,
        categoryIdB: category,
        roomIdB: room,
      });
      when(() => client.userID).thenReturn(const UserId('@alice:example.org'));
      when(() => client.setAccountDataPerRoom(any(), any(), any(), any()))
          .thenAnswer((_) async {});

      final container = await pumpSidebar(
        tester,
        client: client,
        hierarchies: {
          spaceIdA: {
            categoryIdB: const SpaceRoomInfo(
              id: categoryIdB,
              name: '雑談カテゴリ',
              isSpace: true,
              children: [SpaceChildRef(roomIdB)],
            ),
            roomIdB: const SpaceRoomInfo(id: roomIdB, name: 'free-talk'),
          },
        },
        spaceId: spaceIdA,
      );

      expect(find.byType(MvCountBadge), findsOneWidget);
      await tester.tap(find.text('▼ 雑談カテゴリ'), buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      expect(find.text(l10n.categoryMuteToggle), findsOneWidget);
      await tester.tap(find.text(l10n.categoryMuteToggle));
      await tester.pumpAndSettle();

      final captured = verify(
        () => client.setAccountDataPerRoom(any(), any(), any(), captureAny()),
      ).captured;
      expect(captured.last, {'muted': true});

      await tester.tapAt(const Offset(900, 20));
      await tester.pumpAndSettle();

      expect(
        container.read(roomNotificationProvider).spaceMuted[categoryIdB],
        isTrue,
      );
      final colors = tester.element(find.byType(RoomSidebar)).appColors;
      final header = tester.widget<Text>(find.text('▼ 雑談カテゴリ'));
      expect(header.style!.color, colors.textDim);
      final tileFinder = find.ancestor(
        of: find.text('free-talk'),
        matching: find.byType(SidebarTile),
      );
      final tile = tester.widget<SidebarTile>(tileFinder);
      expect(tile.unreadDot, isFalse);
      expect(find.byType(MvCountBadge), findsNothing);
      expect(
        find.descendant(
          of: tileFinder,
          matching: find.byIcon(Icons.notifications_off_outlined),
        ),
        findsOneWidget,
      );
    });
  });
}
