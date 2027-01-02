// ルーム・スペース単位の通知設定（Issue #260）の単体・Widget テスト。

import 'dart:async';
import 'dart:ui' show SemanticsAction, Tristate;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/space_child.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/chat/unread_badges.dart';
import 'package:sardry/features/notifications/room_notification_dialog.dart';
import 'package:sardry/features/notifications/room_notification_provider.dart';
import 'package:sardry/features/notifications/room_notification_rules.dart';
import 'package:sardry/features/settings/settings_notification_section.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:sardry/platform/notification_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _MockStrippedStateEvent extends Mock implements StrippedStateEvent {}

const _spaceA = '!space-a:example.org';
const _spaceB = '!space-b:example.org';
const _childSpace = '!child-space:example.org';
const _roomA = '!room-a:example.org';
const _roomB = '!room-b:example.org';
const _dmId = '!dm:example.org';

SpaceChild _child(String roomId) {
  final event = _MockStrippedStateEvent();
  when(() => event.type).thenReturn(EventTypes.SpaceChild);
  when(() => event.stateKey).thenReturn(roomId);
  when(() => event.content).thenReturn(const <String, Object?>{});
  return SpaceChild.fromState(event);
}

Map<String, BasicEvent> _spaceAccountData({required bool muted}) => {
  kSpaceNotificationAccountDataType: BasicEvent(
    type: kSpaceNotificationAccountDataType,
    content: {'muted': muted},
  ),
};

_MockRoom _room({
  required String id,
  String? name,
  bool isSpace = false,
  Membership membership = Membership.join,
  List<SpaceChild> children = const [],
  Map<String, BasicEvent> accountData = const {},
  bool isDirectChat = false,
  int notificationCount = 0,
  int highlightCount = 0,
  bool isUnread = false,
  bool hasNewMessages = false,
}) {
  final room = _MockRoom();
  when(() => room.id).thenReturn(RoomId(id));
  when(() => room.membership).thenReturn(membership);
  when(() => room.isSpace).thenReturn(isSpace);
  when(() => room.getLocalizedDisplayname()).thenReturn(name ?? id);
  when(() => room.spaceChildren).thenReturn(children);
  when(() => room.spaceParents).thenReturn(const []);
  when(() => room.roomAccountData).thenReturn(accountData);
  when(() => room.isDirectChat).thenReturn(isDirectChat);
  when(() => room.notificationCount).thenReturn(notificationCount);
  when(() => room.highlightCount).thenReturn(highlightCount);
  when(() => room.isUnread).thenReturn(isUnread);
  when(() => room.hasNewMessages).thenReturn(hasNewMessages);
  when(() => room.avatar).thenReturn(null);
  when(() => room.directChatMatrixID)
      .thenReturn(isDirectChat ? const UserId('@other:example.org') : null);
  when(() => room.encrypted).thenReturn(false);
  when(() => room.topic).thenReturn('');
  when(() => room.canonicalAlias).thenReturn(const RoomAlias(''));
  when(() => room.getState(any())).thenReturn(null);
  return room;
}

_MockClient _client({List<Room> rooms = const []}) {
  final client = _MockClient();
  when(() => client.rooms).thenReturn(rooms);
  when(() => client.globalPushRules).thenReturn(null);
  when(() => client.userID).thenReturn(const UserId('@me:example.org'));
  when(() => client.getRoomById(any())).thenAnswer((inv) {
    final id = inv.positionalArguments.first as RoomId;
    for (final room in rooms) {
      if (room.id == id) return room;
    }
    return null;
  });
  when(() => client.deletePushRule(any(), any())).thenAnswer((_) async {});
  when(
    () => client.setPushRule(
      any(),
      any(),
      any(),
      conditions: any(named: 'conditions'),
    ),
  ).thenAnswer((_) async {});
  when(() => client.setAccountDataPerRoom(any(), any(), any(), any()))
      .thenAnswer((_) async {});
  when(() => client.getProfileFromUserId(any())).thenAnswer(
    (inv) async => Profile(userId: inv.positionalArguments.first as UserId),
  );
  return client;
}

PushRule _rule(
  String ruleId, {
  List<Object?> actions = const [],
  bool enabled = true,
}) => PushRule(
  actions: List<Object?>.of(actions),
  default$: false,
  enabled: enabled,
  ruleId: ruleId,
);

SyncUpdate _pushRulesSync(String batch) => SyncUpdate(
  nextBatch: batch,
  accountData: [BasicEvent(type: EventTypes.PushRules, content: const {})],
);

SyncUpdate _spaceMutedSync(String batch, String spaceId, bool muted) =>
    SyncUpdate(
      nextBatch: batch,
      rooms: RoomsUpdate(
        join: {
          spaceId: JoinedRoomUpdate(
            accountData: [
              BasicEvent(
                type: kSpaceNotificationAccountDataType,
                content: {'muted': muted},
              ),
            ],
          ),
        },
      ),
    );

Widget _testApp(ProviderContainer container, Widget body) =>
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildAppTheme(AppBuiltinThemes.green.dark),
        locale: const Locale('ja'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: body),
      ),
    );

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));

  setUpAll(() {
    registerFallbackValue(const UserId('@fallback:example.org'));
    registerFallbackValue(const RoomId('!fallback:example.org'));
    registerFallbackValue(<String, Object?>{});
    registerFallbackValue(PushRuleKind.override);
    registerFallbackValue(const <Object?>[]);
    registerFallbackValue(_MockRoom());
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('readRoomPushRuleLevel', () {
    test('push rules の override / room / 無効・非抑制ルールを非破壊に解釈する', () {
      expect(readRoomPushRuleLevel(null, _roomA), RoomNotificationLevel.all);

      final overrideActions = <Object?>['dont_notify', 'coalesce'];
      final roomActions = <Object?>['dont_notify', 'coalesce'];
      final mutedRules = PushRuleSet(
        override: [_rule(_roomA, actions: overrideActions)],
        room: [_rule(_roomA, actions: roomActions)],
      );
      expect(
        readRoomPushRuleLevel(mutedRules, _roomA),
        RoomNotificationLevel.muted,
      );
      expect(overrideActions, ['dont_notify', 'coalesce']);
      expect(roomActions, ['dont_notify', 'coalesce']);

      // 無効化されたルールや別ルームのルールは無視する。
      final disabledRules = PushRuleSet(
        override: [
          _rule(_roomA, actions: ['dont_notify'], enabled: false),
          _rule(_roomB, actions: ['dont_notify']),
        ],
        room: [
          _rule(_roomA, actions: const [], enabled: false),
          _rule(_roomB, actions: const []),
        ],
      );
      expect(
        readRoomPushRuleLevel(disabledRules, _roomA),
        RoomNotificationLevel.all,
      );

      // notify を含む override は抑制扱いにせず room ルールへフォールバックする。
      final notifyOverride = PushRuleSet(
        override: [
          _rule(_roomA, actions: ['notify', 'dont_notify']),
        ],
        room: [
          _rule(_roomA, actions: ['dont_notify', 'coalesce']),
        ],
      );
      expect(
        readRoomPushRuleLevel(notifyOverride, _roomA),
        RoomNotificationLevel.mentionsOnly,
      );
    });
  });

  group('resolveRoomNotification / computeMutedJoinedRoomIds', () {
    test('DM・orphan・招待中ルームはスペースミュートの影響を受けない', () {
      final space = _room(
        id: _spaceA,
        name: 'Space A',
        isSpace: true,
        children: [_child(_roomA)],
        accountData: _spaceAccountData(muted: true),
      );
      final dm = _room(id: _dmId, isDirectChat: true, isUnread: true);
      final invited = _room(id: _roomA, membership: Membership.invite);
      final client = _client(rooms: [space, dm, invited]);

      expect(resolveRoomNotification(client, dm).isMuted, isFalse);
      final dmMuted = resolveRoomNotification(
        client,
        dm,
        overrides: const RoomNotificationOverrides(
          roomLevels: {_dmId: RoomNotificationLevel.muted},
        ),
      );
      expect(dmMuted.mutedBySpace, isFalse);
      expect(dmMuted.isMuted, isTrue);

      final invitedEffective = resolveRoomNotification(client, invited);
      expect(invitedEffective.mutedBySpace, isFalse);
      expect(invitedEffective.isMuted, isFalse);
    });

    test('ルートスペース・子スペース（カテゴリ）のミュートとコンテキスト評価を解決する', () {
      final space = _room(
        id: _spaceA,
        name: 'Space A',
        isSpace: true,
        children: [_child(_childSpace)],
      );
      final child = _room(
        id: _childSpace,
        name: '雑談カテゴリ',
        isSpace: true,
        children: [_child(_roomA)],
      );
      final room = _room(id: _roomA);
      final client = _client(rooms: [space, child, room]);

      // ルートのみミュート → ルート名を採用。
      final rootOnly = resolveRoomNotification(
        client,
        room,
        overrides: const RoomNotificationOverrides(spaceMuted: {_spaceA: true}),
      );
      expect(rootOnly.mutedBySpace, isTrue);
      expect(rootOnly.mutedSpaceName, 'Space A');

      // 子スペースのみミュート（コンテキストあり・なし両方）→ カテゴリ名を採用。
      final childOnly = resolveRoomNotification(
        client,
        room,
        overrides: const RoomNotificationOverrides(
          spaceMuted: {_childSpace: true},
        ),
      );
      expect(childOnly.mutedBySpace, isTrue);
      expect(childOnly.mutedSpaceName, '雑談カテゴリ');

      // 両方ミュート時も直接の子スペース名を優先する。
      final bothByContext = resolveRoomNotification(
        client,
        room,
        contextSpaceId: _spaceA,
        contextCategoryId: _childSpace,
        overrides: const RoomNotificationOverrides(
          spaceMuted: {_spaceA: true, _childSpace: true},
        ),
      );
      expect(bothByContext.mutedBySpace, isTrue);
      expect(bothByContext.mutedSpaceName, '雑談カテゴリ');
    });

    test('複数スペース共有ルームは未ミュート経路が残る限り抑止せず、コンテキスト指定時はその経路で判定する', () {
      final spaceA = _room(
        id: _spaceA,
        name: 'Space A',
        isSpace: true,
        children: [_child(_roomA)],
        accountData: _spaceAccountData(muted: true),
      );
      final spaceB = _room(
        id: _spaceB,
        name: 'Space B',
        isSpace: true,
        children: [_child(_roomA)],
      );
      final room = _room(id: _roomA);
      final client = _client(rooms: [spaceA, spaceB, room]);

      expect(resolveRoomNotification(client, room).mutedBySpace, isFalse);
      expect(
        resolveRoomNotification(
          client,
          room,
          contextSpaceId: _spaceA,
        ).mutedBySpace,
        isTrue,
      );
      expect(
        resolveRoomNotification(
          client,
          room,
          overrides: const RoomNotificationOverrides(
            spaceMuted: {_spaceB: true},
          ),
        ).isMuted,
        isTrue,
      );
    });

    test('自己参照・相互参照の循環スペースでも無限ループせずミュートを評価できる', () {
      final mutualA = _room(
        id: _spaceA,
        name: 'Mutual A',
        isSpace: true,
        children: [_child(_spaceA), _child(_spaceB), _child(_roomA)],
        accountData: _spaceAccountData(muted: true),
      );
      final mutualB = _room(
        id: _spaceB,
        name: 'Mutual B',
        isSpace: true,
        children: [_child(_spaceA), _child(_roomA)],
      );
      final room = _room(id: _roomA);
      final client = _client(rooms: [mutualA, mutualB, room]);

      final effective = resolveRoomNotification(client, room);
      expect(effective.mutedBySpace, isTrue);
      expect(effective.mutedSpaceName, 'Mutual A');
    });

    test('computeMutedJoinedRoomIds は参加済み非スペースルームの実効ミュート集合を返す', () {
      final space = _room(
        id: _spaceA,
        isSpace: true,
        children: [_child(_roomA)],
        accountData: _spaceAccountData(muted: true),
      );
      final roomA = _room(id: _roomA);
      final roomB = _room(id: _roomB);
      final invited = _room(id: _dmId, membership: Membership.invite);
      final client = _client(rooms: [space, roomA, roomB, invited]);

      final initial = computeMutedJoinedRoomIds(
        client,
        const RoomNotificationOverrides(),
      );
      expect(initial, {_roomA});

      final updated = computeMutedJoinedRoomIds(
        client,
        const RoomNotificationOverrides(
          roomLevels: {_roomB: RoomNotificationLevel.muted},
        ),
      );
      expect(updated.difference(initial), {_roomB});
    });
  });

  group('RoomNotificationNotifier', () {
    late _MockClient client;
    late CachedStreamController<SyncUpdate> sync;
    late ProviderContainer container;

    setUp(() {
      client = _client();
      sync = CachedStreamController<SyncUpdate>();
      addTearDown(sync.close);
      when(() => client.onSync).thenReturn(sync);
      container = ProviderContainer(
        overrides: [clientProvider.overrideWithValue(client)],
      );
      addTearDown(container.dispose);
    });

    test('各通知レベルに応じた push rules API を呼び、/sync で楽観的値を解除する', () async {
      final notifier = container.read(roomNotificationProvider.notifier);

      await notifier.setRoomLevel(_roomA, RoomNotificationLevel.muted);
      expect(
        container.read(roomNotificationProvider).roomLevels[_roomA],
        RoomNotificationLevel.muted,
      );
      verify(() => client.deletePushRule(PushRuleKind.room, _roomA)).called(1);
      verify(
        () => client.setPushRule(
          PushRuleKind.override,
          _roomA,
          any(),
          conditions: any(named: 'conditions'),
        ),
      ).called(1);

      sync.add(_pushRulesSync('s1'));
      await pumpEventQueue();
      expect(container.read(roomNotificationProvider).roomLevels, isEmpty);
      expect(container.read(roomNotificationProvider).syncRevision, 1);

      clearInteractions(client);
      await notifier.setRoomLevel(_roomA, RoomNotificationLevel.mentionsOnly);
      verify(() => client.deletePushRule(PushRuleKind.override, _roomA))
          .called(1);
      verify(
        () => client.setPushRule(
          PushRuleKind.room,
          _roomA,
          any(),
          conditions: any(named: 'conditions'),
        ),
      ).called(1);

      clearInteractions(client);
      await notifier.setRoomLevel(_roomA, RoomNotificationLevel.all);
      verify(() => client.deletePushRule(PushRuleKind.override, _roomA))
          .called(1);
      verify(() => client.deletePushRule(PushRuleKind.room, _roomA)).called(1);
      verifyNever(
        () => client.setPushRule(
          any(),
          any(),
          any(),
          conditions: any(named: 'conditions'),
        ),
      );
    });

    test('M_NOT_FOUND は無視し、その他の API 失敗時はロールバックして再送出する', () async {
      when(() => client.deletePushRule(any(), _roomA)).thenThrow(
        MatrixException.fromJson({
          'errcode': 'M_NOT_FOUND',
          'error': 'not found',
        }),
      );
      final notifier = container.read(roomNotificationProvider.notifier);
      await expectLater(
        notifier.setRoomLevel(_roomA, RoomNotificationLevel.all),
        completes,
      );

      when(
        () => client.setPushRule(
          any(),
          any(),
          any(),
          conditions: any(named: 'conditions'),
        ),
      ).thenThrow(Exception('network'));
      await expectLater(
        notifier.setRoomLevel(_roomB, RoomNotificationLevel.mentionsOnly),
        throwsException,
      );
      expect(
        container.read(roomNotificationProvider).roomLevels.containsKey(_roomB),
        isFalse,
      );
    });

    test('連続切替は直列化され、途中の stale 書き込みは後続 API をスキップする', () async {
      final gate = Completer<void>();
      final calls = <String>[];
      when(() => client.deletePushRule(any(), any())).thenAnswer((inv) async {
        final kind = inv.positionalArguments[0] as PushRuleKind;
        calls.add('delete:${kind.name}');
        if (calls.length == 1) await gate.future;
      });
      when(
        () => client.setPushRule(
          any(),
          any(),
          any(),
          conditions: any(named: 'conditions'),
        ),
      ).thenAnswer((inv) async {
        final kind = inv.positionalArguments[0] as PushRuleKind;
        calls.add('set:${kind.name}');
      });

      final notifier = container.read(roomNotificationProvider.notifier);
      final first = notifier.setRoomLevel(_roomA, RoomNotificationLevel.all);
      await pumpEventQueue();
      final second = notifier.setRoomLevel(_roomA, RoomNotificationLevel.muted);
      expect(
        container.read(roomNotificationProvider).roomLevels[_roomA],
        RoomNotificationLevel.muted,
      );
      gate.complete();
      await Future.wait([first, second]);

      expect(calls, ['delete:override', 'delete:room', 'set:override']);
      expect(
        container.read(roomNotificationProvider).roomLevels[_roomA],
        RoomNotificationLevel.muted,
      );
    });

    test('スペースミュートの楽観的更新・/sync 解除・API 失敗ロールバックが動作する', () async {
      final notifier = container.read(roomNotificationProvider.notifier);
      await notifier.setSpaceMuted(_spaceA, true);
      expect(
        container.read(roomNotificationProvider).spaceMuted[_spaceA],
        true,
      );
      verify(
        () => client.setAccountDataPerRoom(
          any(),
          const RoomId(_spaceA),
          kSpaceNotificationAccountDataType,
          {'muted': true},
        ),
      ).called(1);

      sync.add(_spaceMutedSync('s1', _spaceA, true));
      await pumpEventQueue();
      expect(container.read(roomNotificationProvider).spaceMuted, isEmpty);

      when(() => client.setAccountDataPerRoom(any(), any(), any(), any()))
          .thenThrow(Exception('network'));
      await expectLater(
        notifier.setSpaceMuted(_spaceA, false),
        throwsException,
      );
      expect(container.read(roomNotificationProvider).spaceMuted, isEmpty);
    });

    test('resetForLogout は楽観的状態を破棄し、旧書き込みを待たずに新セッション書き込みを実行する', () async {
      final gate = Completer<void>();
      final calls = <String>[];
      when(() => client.deletePushRule(any(), any())).thenAnswer((inv) async {
        calls.add(
          'delete:${(inv.positionalArguments[0] as PushRuleKind).name}',
        );
      });
      when(
        () => client.setPushRule(
          any(),
          any(),
          any(),
          conditions: any(named: 'conditions'),
        ),
      ).thenAnswer((inv) async {
        final kind = inv.positionalArguments[0] as PushRuleKind;
        calls.add('set:${kind.name}');
        if (kind == PushRuleKind.override) await gate.future;
      });

      final notifier = container.read(roomNotificationProvider.notifier);
      final oldWrite = notifier.setRoomLevel(
        _roomA,
        RoomNotificationLevel.muted,
      );
      await pumpEventQueue();

      notifier.resetForLogout();
      expect(
        container.read(roomNotificationProvider),
        const RoomNotificationOverrides(),
      );

      final newWrite = notifier.setRoomLevel(
        _roomA,
        RoomNotificationLevel.mentionsOnly,
      );
      await pumpEventQueue();
      expect(
        calls,
        containsAllInOrder([
          'delete:room',
          'set:override',
          'delete:override',
          'set:room',
        ]),
      );
      expect(
        container.read(roomNotificationProvider).roomLevels[_roomA],
        RoomNotificationLevel.mentionsOnly,
      );

      gate.complete();
      await Future.wait([oldWrite, newWrite]);
    });

    test('in-flight 中の同期ではオーバーライドを保持し、一致値反映後に完了で解除する', () async {
      // ルーム push rules: 未反映なら保持、反映済みなら書き込み完了で解除。
      var gate = Completer<void>();
      when(
        () => client.setPushRule(
          any(),
          any(),
          any(),
          conditions: any(named: 'conditions'),
        ),
      ).thenAnswer((_) => gate.future);
      final notifier = container.read(roomNotificationProvider.notifier);
      final pendingRoom = notifier.setRoomLevel(
        _roomA,
        RoomNotificationLevel.muted,
      );
      await pumpEventQueue();
      sync.add(_pushRulesSync('s1'));
      await pumpEventQueue();
      expect(
        container.read(roomNotificationProvider).roomLevels[_roomA],
        RoomNotificationLevel.muted,
      );
      when(() => client.globalPushRules).thenReturn(
        PushRuleSet(
          override: [
            _rule(_roomA, actions: ['dont_notify']),
          ],
        ),
      );
      gate.complete();
      await pendingRoom;
      expect(container.read(roomNotificationProvider).roomLevels, isEmpty);

      // スペース roomAccountData: 未反映なら保持、反映済みなら書き込み完了で解除。
      final space = _room(id: _spaceA, isSpace: true);
      when(() => client.getRoomById(const RoomId(_spaceA))).thenReturn(space);
      gate = Completer<void>();
      when(() => client.setAccountDataPerRoom(any(), any(), any(), any()))
          .thenAnswer((_) => gate.future);
      final pendingSpace = notifier.setSpaceMuted(_spaceA, true);
      await pumpEventQueue();
      sync.add(_spaceMutedSync('s2', _spaceA, false));
      await pumpEventQueue();
      expect(
        container.read(roomNotificationProvider).spaceMuted[_spaceA],
        isTrue,
      );
      when(() => space.roomAccountData)
          .thenReturn(_spaceAccountData(muted: true));
      gate.complete();
      await pendingSpace;
      expect(container.read(roomNotificationProvider).spaceMuted, isEmpty);
    });
  });

  group('未読集計', () {
    test('unreadOf は通常ルーム・DM の通知レベルに応じて未読とバッジを抑止する', () {
      final room = _room(
        id: _roomA,
        isUnread: true,
        hasNewMessages: true,
        notificationCount: 3,
        highlightCount: 1,
      );
      expect(unreadOf(room).notifications, 3);
      expect(
        unreadOf(room, level: RoomNotificationLevel.muted).unread,
        isFalse,
      );
      final mentions = unreadOf(
        room,
        level: RoomNotificationLevel.mentionsOnly,
      );
      expect(mentions.unread, isTrue);
      expect(mentions.mentions, 1);

      final dmNoHighlight = _room(
        id: _dmId,
        isDirectChat: true,
        isUnread: true,
        notificationCount: 2,
        highlightCount: 0,
      );
      expect(unreadOf(dmNoHighlight).mentions, 2);
      expect(
        unreadOf(
          dmNoHighlight,
          level: RoomNotificationLevel.mentionsOnly,
        ).unread,
        isFalse,
      );
    });

    test('unreadOfSpace / unreadOfDirectChats はスペース・カテゴリ・DM 設定と招待を反映する', () {
      final space = _room(
        id: _spaceA,
        isSpace: true,
        children: [_child(_roomA), _child(_childSpace)],
      );
      final child = _room(
        id: _childSpace,
        isSpace: true,
        children: [_child(_roomB)],
      );
      final roomA = _room(id: _roomA, isUnread: true, notificationCount: 2);
      final roomB = _room(
        id: _roomB,
        isUnread: true,
        notificationCount: 1,
        highlightCount: 1,
      );
      final dm = _room(
        id: _dmId,
        isDirectChat: true,
        isUnread: true,
        notificationCount: 2,
        highlightCount: 1,
      );
      final invite = _room(
        id: '!invite:example.org',
        membership: Membership.invite,
      );
      final client = _client(rooms: [space, child, roomA, roomB, dm, invite]);

      expect(unreadOfSpace(space, client).notifications, 3);
      expect(
        unreadOfSpace(
          space,
          client,
          overrides: const RoomNotificationOverrides(
            roomLevels: {_roomA: RoomNotificationLevel.muted},
          ),
        ).notifications,
        1,
      );
      expect(
        unreadOfSpace(
          space,
          client,
          overrides: const RoomNotificationOverrides(
            spaceMuted: {_childSpace: true},
          ),
        ).notifications,
        2,
      );
      expect(
        unreadOfSpace(
          space,
          client,
          overrides: const RoomNotificationOverrides(
            spaceMuted: {_spaceA: true},
          ),
        ).unread,
        isFalse,
      );

      expect(unreadOfDirectChats(client).mentions, 3);
      expect(
        unreadOfDirectChats(
          client,
          overrides: const RoomNotificationOverrides(
            roomLevels: {_dmId: RoomNotificationLevel.muted},
          ),
        ).mentions,
        1,
      );
      expect(
        unreadOfDirectChats(
          client,
          overrides: const RoomNotificationOverrides(
            roomLevels: {_dmId: RoomNotificationLevel.mentionsOnly},
          ),
        ).mentions,
        2,
      );
    });
  });

  group('通知設定ダイアログ', () {
    Future<ProviderContainer> pumpDialog(
      WidgetTester tester, {
      required _MockClient client,
      required Room room,
      String? contextSpaceId,
    }) async {
      final container = ProviderContainer(
        overrides: [clientProvider.overrideWithValue(client)],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        _testApp(
          container,
          Consumer(
            builder: (context, ref, _) => TextButton(
              onPressed: () => unawaited(
                showRoomNotificationDialog(
                  context,
                  ref,
                  room: room,
                  contextSpaceId: contextSpaceId,
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets('3 択のラジオ選択カードと親スペースミュート注記を表示し、Semantics と保存が機能する', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        final space = _room(
          id: _spaceA,
          name: '雑談スペース',
          isSpace: true,
          children: [_child(_roomA)],
          accountData: _spaceAccountData(muted: true),
        );
        final room = _room(id: _roomA, name: 'dev-chat');
        final client = _client(rooms: [space, room]);
        final container = await pumpDialog(
          tester,
          client: client,
          room: room,
          contextSpaceId: _spaceA,
        );

        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('# dev-chat'), findsOneWidget);
        expect(
          find.text(l10n.roomNotificationMutedBySpaceNote('雑談スペース')),
          findsOneWidget,
        );
        for (final level in RoomNotificationLevel.values) {
          expect(find.text(level.label(l10n)), findsOneWidget);
        }

        // ラジオカードがスクリーンリーダーからタップ可能な Semantics を持つ。
        final mentionsNode = tester.getSemantics(
          find.bySemanticsLabel(l10n.roomNotificationMentionsOnly),
        );
        final data = mentionsNode.getSemanticsData();
        expect(data.flagsCollection.isInMutuallyExclusiveGroup, isTrue);
        expect(data.flagsCollection.isSelected, Tristate.isFalse);
        expect(data.hasAction(SemanticsAction.tap), isTrue);

        await tester.tap(find.text(l10n.roomNotificationMentionsOnly));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l10n.commonSave));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        verify(() => client.deletePushRule(PushRuleKind.override, _roomA))
            .called(1);
        verify(
          () => client.setPushRule(
            PushRuleKind.room,
            _roomA,
            any(),
            conditions: any(named: 'conditions'),
          ),
        ).called(1);
        expect(
          container.read(roomNotificationProvider).roomLevels[_roomA],
          RoomNotificationLevel.mentionsOnly,
        );
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('キャンセルまたは未変更で保存した場合は API を呼ばない', (tester) async {
      final room = _room(id: _roomA, name: 'dev-chat');
      final client = _client(rooms: [room]);
      await pumpDialog(tester, client: client, room: room);

      await tester.tap(find.text(l10n.roomNotificationMuted));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.commonCancel));
      await tester.pumpAndSettle();

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.commonSave));
      await tester.pumpAndSettle();

      verifyNever(() => client.deletePushRule(any(), any()));
      verifyNever(
        () => client.setPushRule(
          any(),
          any(),
          any(),
          conditions: any(named: 'conditions'),
        ),
      );
    });
  });

  group('SettingsNotificationSection の個別設定一覧', () {
    Future<ProviderContainer> pumpSection(
      WidgetTester tester, {
      required _MockClient client,
    }) async {
      final container = ProviderContainer(
        overrides: [
          clientProvider.overrideWithValue(client),
          syncTickProvider.overrideWithValue(const AsyncData(0)),
        ],
      );
      addTearDown(container.dispose);
      await container.read(notificationSettingsProvider.future);
      await tester.pumpWidget(
        _testApp(container, const SettingsNotificationSection()),
      );
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets('設定が無ければ空状態メッセージを表示する', (tester) async {
      await pumpSection(tester, client: _client());
      expect(find.text(l10n.settingsNotificationsPerRoomTitle), findsOneWidget);
      expect(find.text(l10n.settingsNotificationsPerRoomEmpty), findsOneWidget);
    });

    testWidgets('スペース・カテゴリ・ルーム・DM を一覧表示し、ダイアログ起動と既定リセットができる', (tester) async {
      final space = _room(
        id: _spaceA,
        name: '雑談スペース',
        isSpace: true,
        children: [_child(_childSpace), _child(_roomA)],
        accountData: _spaceAccountData(muted: true),
      );
      final category = _room(
        id: _childSpace,
        name: 'ゲームカテゴリ',
        isSpace: true,
        children: [_child(_roomB)],
        accountData: _spaceAccountData(muted: true),
      );
      final room = _room(id: _roomA, name: 'random');
      final dm = _room(id: _dmId, name: 'Alert Bot', isDirectChat: true);
      final client = _client(rooms: [space, category, room, dm]);
      final container = await pumpSection(tester, client: client);
      await container
          .read(roomNotificationProvider.notifier)
          .setRoomLevel(_roomA, RoomNotificationLevel.muted);
      await container
          .read(roomNotificationProvider.notifier)
          .setRoomLevel(_dmId, RoomNotificationLevel.mentionsOnly);
      await tester.pumpAndSettle();

      expect(
        find.text(l10n.settingsNotificationsSpaceMutedSub),
        findsOneWidget,
      );
      expect(find.text('ゲームカテゴリ'), findsOneWidget);
      expect(find.text(l10n.settingsNotificationsTypeCategory), findsOneWidget);
      expect(find.text('random'), findsOneWidget);
      expect(find.text('Alert Bot'), findsOneWidget);
      expect(find.text(l10n.settingsNotificationsTypeDm), findsOneWidget);
      expect(
        find.text(l10n.settingsNotificationsResetToDefault),
        findsNWidgets(4),
      );

      // ルーム行タップでダイアログを起動できる。
      await tester.tap(find.text('random'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tap(find.text(l10n.commonCancel));
      await tester.pumpAndSettle();

      // スペース → カテゴリ → DM → ルームの順にすべて既定へ戻す。
      clearInteractions(client);
      await tester.tap(
        find.text(l10n.settingsNotificationsResetToDefault).first,
      );
      await tester.pumpAndSettle();
      expect(find.text(l10n.settingsNotificationsSpaceMutedSub), findsNothing);

      await tester.tap(
        find.text(l10n.settingsNotificationsResetToDefault).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('ゲームカテゴリ'), findsNothing);
      verify(
        () => client.setAccountDataPerRoom(
          any(),
          const RoomId(_childSpace),
          kSpaceNotificationAccountDataType,
          {'muted': false},
        ),
      ).called(1);

      await tester.tap(
        find.text(l10n.settingsNotificationsResetToDefault).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.text(l10n.settingsNotificationsResetToDefault).first,
      );
      await tester.pumpAndSettle();
      expect(find.text(l10n.settingsNotificationsPerRoomEmpty), findsOneWidget);
    });
  });
}
