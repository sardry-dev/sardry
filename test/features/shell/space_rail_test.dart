import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kPrimaryButton, kSecondaryButton;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/space_child.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/navigation.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/app/widgets/mv_card.dart';
import 'package:sardry/app/widgets/sardry_popup_menu.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/notifications/room_notification_provider.dart';
import 'package:sardry/features/shell/space_rail.dart';
import 'package:sardry/features/spaces/space_order.dart';
import 'package:sardry/features/spaces/space_tree.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _MockStrippedStateEvent extends Mock implements StrippedStateEvent {}

const _idA = '!space-a:example.org';
const _idB = '!space-b:example.org';
const _idC = '!space-c:example.org';
const _childRoomId = '!room-a:example.org';

SpaceChild _spaceChild(String roomId) {
  final event = _MockStrippedStateEvent();
  when(() => event.type).thenReturn(EventTypes.SpaceChild);
  when(() => event.stateKey).thenReturn(roomId);
  when(() => event.content).thenReturn(const <String, Object?>{});
  return SpaceChild.fromState(event);
}

_MockRoom _childRoom(
  String id, {
  int notificationCount = 0,
  int highlightCount = 0,
  bool isUnread = false,
}) {
  final room = _MockRoom();
  when(() => room.id).thenReturn(RoomId(id));
  when(() => room.membership).thenReturn(Membership.join);
  when(() => room.isSpace).thenReturn(false);
  when(() => room.isDirectChat).thenReturn(false);
  when(() => room.getLocalizedDisplayname()).thenReturn('room');
  when(() => room.spaceChildren).thenReturn(const []);
  when(() => room.spaceParents).thenReturn(const []);
  when(() => room.roomAccountData).thenReturn(const {});
  when(() => room.notificationCount).thenReturn(notificationCount);
  when(() => room.highlightCount).thenReturn(highlightCount);
  when(() => room.isUnread).thenReturn(isUnread);
  when(() => room.hasNewMessages).thenReturn(false);
  when(() => room.avatar).thenReturn(null);
  when(() => room.encrypted).thenReturn(false);
  when(() => room.topic).thenReturn('');
  when(() => room.canonicalAlias).thenReturn(const RoomAlias(''));
  return room;
}

_MockRoom _space(
  String id,
  String name, {
  List<SpaceChild> children = const [],
}) {
  final room = _MockRoom();
  when(() => room.id).thenReturn(RoomId(id));
  when(() => room.membership).thenReturn(Membership.join);
  when(() => room.isSpace).thenReturn(true);
  when(() => room.isDirectChat).thenReturn(false);
  when(() => room.spaceChildren).thenReturn(children);
  when(() => room.spaceParents).thenReturn(const []);
  when(() => room.getLocalizedDisplayname()).thenReturn(name);
  when(() => room.avatar).thenReturn(null);
  when(() => room.roomAccountData).thenReturn(const {});
  when(() => room.notificationCount).thenReturn(0);
  when(() => room.highlightCount).thenReturn(0);
  when(() => room.isUnread).thenReturn(false);
  when(() => room.hasNewMessages).thenReturn(false);
  when(() => room.lastEvent).thenReturn(null);
  when(() => room.encrypted).thenReturn(false);
  when(() => room.topic).thenReturn('');
  when(() => room.canonicalAlias).thenReturn(const RoomAlias(''));
  when(() => room.ownPowerLevel).thenReturn(PowerLevel.admin);
  when(() => room.canChangeStateEvent(EventTypes.SpaceChild)).thenReturn(false);
  return room;
}

({_MockClient client, CachedStreamController<SyncUpdate> sync}) _clientFor(
  List<_MockRoom> rooms, {
  Future<void> Function()? onWrite,
}) {
  final client = _MockClient();
  final sync = CachedStreamController<SyncUpdate>();
  addTearDown(sync.close);
  when(() => client.onSync).thenReturn(sync);
  when(() => client.rooms).thenReturn(rooms);
  when(() => client.getRoomById(any())).thenAnswer((invocation) {
    final id = invocation.positionalArguments.first as RoomId;
    for (final room in rooms) {
      if (room.id == id) return room;
    }
    return null;
  });
  when(() => client.userID).thenReturn(const UserId('@alice:example.org'));
  when(() => client.fetchOwnProfile()).thenAnswer(
    (_) async => Profile(
      userId: const UserId('@alice:example.org'),
      displayName: 'Alice',
    ),
  );
  when(() => client.setAccountDataPerRoom(any(), any(), any(), any()))
      .thenAnswer((_) async {
        await onWrite?.call();
      });
  return (client: client, sync: sync);
}

Widget _app(Widget home) => MaterialApp(
  theme: buildAppTheme(AppBuiltinThemes.green.dark),
  locale: const Locale('ja'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: home),
);

Future<({ProviderContainer container, _MockClient client})> _pumpRail(
  WidgetTester tester, {
  required List<_MockRoom> rooms,
  Future<void> Function()? onWrite,
}) async {
  final mocks = _clientFor(rooms, onWrite: onWrite);
  final container = ProviderContainer(
    overrides: [
      clientProvider.overrideWithValue(mocks.client),
      syncTickProvider.overrideWithValue(const AsyncData(0)),
    ],
  );
  addTearDown(container.dispose);
  await tester.binding.setSurfaceSize(const Size(400, 700));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: _app(
        const Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: MvSize.spaceRail,
            height: 700,
            child: SpaceRail(),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (container: container, client: mocks.client);
}

double _top(WidgetTester tester, String id) =>
    tester.getTopLeft(find.byKey(ValueKey(id))).dy;

SardryPopupMenuActionItem<String> _menuItem(WidgetTester tester, String label) {
  final finder = find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate(
      (w) => w is SardryPopupMenuActionItem<String>,
    ),
  );
  return tester.widget<SardryPopupMenuActionItem<String>>(finder);
}

List<String> _order(ProviderContainer container, Client client) =>
    topLevelSpaces(
      client,
      orderOverrides: container.read(spaceOrderProvider),
    ).map((room) => room.id).toList();

Set<String> _moveActionLabels(WidgetTester tester, String id) {
  final labels = <String>{};
  for (final widget in tester.widgetList<Semantics>(
    find.descendant(
      of: find.byKey(ValueKey(id)),
      matching: find.byType(Semantics),
    ),
  )) {
    final actions = widget.properties.customSemanticsActions;
    if (actions == null) continue;
    labels.addAll(
      actions.keys.map((action) => action.label).whereType<String>(),
    );
  }
  return labels;
}

VoidCallback _moveAction(WidgetTester tester, String id, String label) {
  for (final widget in tester.widgetList<Semantics>(
    find.descendant(
      of: find.byKey(ValueKey(id)),
      matching: find.byType(Semantics),
    ),
  )) {
    final actions = widget.properties.customSemanticsActions;
    if (actions == null) continue;
    for (final entry in actions.entries) {
      if (entry.key.label == label) return entry.value;
    }
  }
  throw StateError('move action not found: $label');
}

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));

  setUpAll(() {
    registerFallbackValue(const UserId('@fallback:example.org'));
    registerFallbackValue(const RoomId('!fallback:example.org'));
    registerFallbackValue(<String, Object?>{});
  });

  testWidgets('初期表示は入力順に依存しない決定論的な順序になる', (tester) async {
    await _pumpRail(
      tester,
      rooms: [
        _space(_idB, 'Beta'),
        _space(_idA, 'Alpha'),
        _space(_idC, 'Gamma'),
      ],
    );

    expect(_top(tester, _idA), lessThan(_top(tester, _idB)));
    expect(_top(tester, _idB), lessThan(_top(tester, _idC)));
  });

  testWidgets('マウスクリック選択とドラッグ並び替えが共存する', (tester) async {
    final result = await _pumpRail(
      tester,
      rooms: [_space(_idA, 'Alpha'), _space(_idB, 'Beta')],
    );

    await tester.tap(
      find.byKey(const ValueKey(_idA)),
      kind: PointerDeviceKind.mouse,
      buttons: kPrimaryButton,
    );
    await tester.pumpAndSettle();
    expect(result.container.read(navProvider).spaceId, _idA);

    await tester.drag(
      find.byKey(const ValueKey(_idA)),
      const Offset(0, 150),
      kind: PointerDeviceKind.mouse,
      buttons: kPrimaryButton,
    );
    await tester.pumpAndSettle();
    expect(_top(tester, _idB), lessThan(_top(tester, _idA)));
  });

  testWidgets('タッチの長押しドラッグで並び替えられる', (tester) async {
    await _pumpRail(
      tester,
      rooms: [_space(_idA, 'Alpha'), _space(_idB, 'Beta')],
    );

    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey(_idA))),
      kind: PointerDeviceKind.touch,
    );
    await tester.pump(const Duration(milliseconds: 600));
    await gesture.moveBy(const Offset(0, 150));
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(_top(tester, _idB), lessThan(_top(tester, _idA)));
  });

  testWidgets('右クリックメニューから上下に移動でき、端では無効になる', (tester) async {
    await _pumpRail(
      tester,
      rooms: [
        _space(_idA, 'Alpha'),
        _space(_idB, 'Beta'),
        _space(_idC, 'Gamma'),
      ],
    );

    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey(_idB))),
      buttons: kSecondaryButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(_menuItem(tester, l10n.shellMoveSpaceUp).enabled, isTrue);
    expect(_menuItem(tester, l10n.shellMoveSpaceDown).enabled, isTrue);

    await tester.tap(find.text(l10n.shellMoveSpaceUp));
    await tester.pumpAndSettle();
    expect(_top(tester, _idB), lessThan(_top(tester, _idA)));

    // 先頭になったので「上へ移動」が無効。
    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey(_idB))),
      buttons: kSecondaryButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(_menuItem(tester, l10n.shellMoveSpaceUp).enabled, isFalse);
    expect(_menuItem(tester, l10n.shellMoveSpaceDown).enabled, isTrue);
    await tester.tapAt(const Offset(350, 650));
    await tester.pumpAndSettle();

    // 末尾のスペースは「下へ移動」が無効。
    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey(_idC))),
      buttons: kSecondaryButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(_menuItem(tester, l10n.shellMoveSpaceUp).enabled, isTrue);
    expect(_menuItem(tester, l10n.shellMoveSpaceDown).enabled, isFalse);
  });

  testWidgets('保存失敗時はロールバックしスナックバーを表示する', (tester) async {
    await _pumpRail(
      tester,
      rooms: [_space(_idA, 'Alpha'), _space(_idB, 'Beta')],
      onWrite: () async => throw Exception('network'),
    );

    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey(_idB))),
      buttons: kSecondaryButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.shellMoveSpaceUp));
    await tester.pump();
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.text(l10n.shellReorderSpaceFailed), findsOneWidget);
    expect(_top(tester, _idA), lessThan(_top(tester, _idB)));
  });

  testWidgets('「＋」フッターは並び替え後も末尾に固定される', (tester) async {
    await _pumpRail(
      tester,
      rooms: [_space(_idA, 'Alpha'), _space(_idB, 'Beta')],
    );
    final addButton = find.byTooltip(l10n.shellAddSpace);
    expect(addButton, findsOneWidget);
    expect(tester.getTopLeft(addButton).dy, greaterThan(_top(tester, _idB)));

    await tester.drag(
      find.byKey(const ValueKey(_idA)),
      const Offset(0, 150),
      kind: PointerDeviceKind.mouse,
      buttons: kPrimaryButton,
    );
    await tester.pumpAndSettle();
    expect(_top(tester, _idB), lessThan(_top(tester, _idA)));
    expect(tester.getTopLeft(addButton).dy, greaterThan(_top(tester, _idA)));
  });

  testWidgets('端のスペースには無動作の移動セマンティクスアクションを登録しない', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pumpRail(
      tester,
      rooms: [
        _space(_idA, 'Alpha'),
        _space(_idB, 'Beta'),
        _space(_idC, 'Gamma'),
      ],
    );

    expect(_moveActionLabels(tester, _idA), {l10n.shellMoveSpaceDown});
    expect(_moveActionLabels(tester, _idB), {
      l10n.shellMoveSpaceUp,
      l10n.shellMoveSpaceDown,
    });
    expect(_moveActionLabels(tester, _idC), {l10n.shellMoveSpaceUp});
    semantics.dispose();
  });

  testWidgets('再ビルドを挟んだ連続移動でも最新の順序を基準に移動する', (tester) async {
    final result = await _pumpRail(
      tester,
      rooms: [
        _space(_idA, 'Alpha'),
        _space(_idB, 'Beta'),
        _space(_idC, 'Gamma'),
      ],
    );

    final moveDown = _moveAction(tester, _idA, l10n.shellMoveSpaceDown);
    moveDown();
    moveDown();
    await tester.pumpAndSettle();

    expect(_order(result.container, result.client), [_idB, _idC, _idA]);
  });

  testWidgets('右クリックメニュー表示中に並びが変わっても古い位置で誤移動しない', (tester) async {
    final result = await _pumpRail(
      tester,
      rooms: [
        _space(_idA, 'Alpha'),
        _space(_idB, 'Beta'),
        _space(_idC, 'Gamma'),
      ],
    );

    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey(_idB))),
      buttons: kSecondaryButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();

    final current = topLevelSpaces(
      result.client,
      orderOverrides: result.container.read(spaceOrderProvider),
    );
    await result.container
        .read(spaceOrderProvider.notifier)
        .reorder(current, 2, 0);
    await tester.pumpAndSettle();
    expect(_order(result.container, result.client), [_idC, _idA, _idB]);

    await tester.tap(find.text(l10n.shellMoveSpaceDown));
    await tester.pumpAndSettle();
    expect(_order(result.container, result.client), [_idC, _idA, _idB]);
  });

  testWidgets('同じ項目を続けてドラッグしても最終順序と表示が壊れない', (tester) async {
    final result = await _pumpRail(
      tester,
      rooms: [
        _space(_idA, 'Alpha'),
        _space(_idB, 'Beta'),
        _space(_idC, 'Gamma'),
      ],
    );

    await tester.drag(
      find.byKey(const ValueKey(_idA)),
      const Offset(0, 150),
      kind: PointerDeviceKind.mouse,
      buttons: kPrimaryButton,
    );
    await tester.pumpAndSettle();
    final afterFirst = _order(result.container, result.client);
    expect(afterFirst, isNot([_idA, _idB, _idC]));
    for (var i = 1; i < afterFirst.length; i++) {
      expect(
        _top(tester, afterFirst[i - 1]),
        lessThan(_top(tester, afterFirst[i])),
      );
    }

    await tester.drag(
      find.byKey(const ValueKey(_idA)),
      const Offset(0, -150),
      kind: PointerDeviceKind.mouse,
      buttons: kPrimaryButton,
    );
    await tester.pumpAndSettle();
    final afterSecond = _order(result.container, result.client);
    expect(afterSecond, [_idA, _idB, _idC]);
    for (var i = 1; i < afterSecond.length; i++) {
      expect(
        _top(tester, afterSecond[i - 1]),
        lessThan(_top(tester, afterSecond[i])),
      );
    }
  });

  group('スペースのミュート', () {
    testWidgets('1 件でも右クリックメニューでミュートでき、未読・バッジを抑止してミュートバッジを表示する', (
      tester,
    ) async {
      final child = _childRoom(
        _childRoomId,
        notificationCount: 3,
        highlightCount: 2,
        isUnread: true,
      );
      final space = _space(
        _idA,
        'Alpha',
        children: [_spaceChild(_childRoomId)],
      );
      final result = await _pumpRail(tester, rooms: [space, child]);
      expect(find.byType(MvCountBadge), findsOneWidget);

      await tester.tapAt(
        tester.getCenter(find.byKey(const ValueKey(_idA))),
        buttons: kSecondaryButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(find.text(l10n.spaceMuteToggle), findsOneWidget);
      expect(find.text(l10n.shellMoveSpaceUp), findsNothing);

      await tester.tap(find.text(l10n.spaceMuteToggle));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(350, 650));
      await tester.pumpAndSettle();

      final captured = verify(
        () => result.client.setAccountDataPerRoom(
          any(),
          any(),
          any(),
          captureAny(),
        ),
      ).captured;
      expect(captured.last, {'muted': true});
      expect(find.byType(MvCountBadge), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey(_idA)),
          matching: find.byIcon(Icons.notifications_off_outlined),
        ),
        findsOneWidget,
      );
    });

    testWidgets('ミュート保存に失敗したらスナックバーを表示してトグル表示を戻す', (tester) async {
      final space = _space(_idA, 'Alpha');
      final result = await _pumpRail(
        tester,
        rooms: [space],
        onWrite: () async => throw Exception('network'),
      );

      await tester.tapAt(
        tester.getCenter(find.byKey(const ValueKey(_idA))),
        buttons: kSecondaryButton,
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.spaceMuteToggle));
      await tester.pumpAndSettle();

      expect(find.text(l10n.spaceMuteUpdateFailed), findsOneWidget);
      final toggleSwitch = tester.widget<SardryMenuToggleSwitch>(
        find.byType(SardryMenuToggleSwitch),
      );
      expect(toggleSwitch.value, isFalse);
      expect(
        result.container.read(roomNotificationProvider).spaceMuted,
        isEmpty,
      );
    });
  });
}
