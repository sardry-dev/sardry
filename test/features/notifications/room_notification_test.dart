// ルーム・スペース単位の通知設定（Issue #260）の単体・Widget テスト。

import 'dart:async';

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
import 'package:sardry/platform/notification_mute_cancel.dart';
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
    test('push rules が無ければ all', () {
      expect(readRoomPushRuleLevel(null, _roomA), RoomNotificationLevel.all);
    });

    test('override の抑制ルールは muted、room ルールは mentionsOnly', () {
      final overrideRules = PushRuleSet(
        override: [
          _rule(_roomA, actions: ['dont_notify']),
        ],
      );
      expect(
        readRoomPushRuleLevel(overrideRules, _roomA),
        RoomNotificationLevel.muted,
      );
      final roomRules = PushRuleSet(
        room: [
          _rule(_roomA, actions: ['dont_notify', 'coalesce']),
        ],
      );
      expect(
        readRoomPushRuleLevel(roomRules, _roomA),
        RoomNotificationLevel.mentionsOnly,
      );
    });

    test('無効化されたルールは無視し、別ルームのルールも無視する', () {
      final rules = PushRuleSet(
        override: [
          _rule(_roomA, actions: ['dont_notify'], enabled: false),
          _rule(_roomB, actions: ['dont_notify']),
        ],
        room: [
          _rule(_roomA, actions: const [], enabled: false),
          _rule(_roomB, actions: const []),
        ],
      );
      expect(readRoomPushRuleLevel(rules, _roomA), RoomNotificationLevel.all);
    });

    test('notify を含むアクションは抑制とみなさない', () {
      final rules = PushRuleSet(
        override: [
          _rule(_roomA, actions: ['notify', 'dont_notify']),
        ],
        room: [
          _rule(_roomA, actions: ['dont_notify', 'coalesce']),
        ],
      );
      expect(
        readRoomPushRuleLevel(rules, _roomA),
        RoomNotificationLevel.mentionsOnly,
      );
    });

    test('元の actions リストを破壊的に変更しない', () {
      final overrideActions = <Object?>['dont_notify', 'coalesce'];
      final roomActions = <Object?>['dont_notify', 'coalesce'];
      final rules = PushRuleSet(
        override: [_rule(_roomA, actions: overrideActions)],
        room: [_rule(_roomA, actions: roomActions)],
      );
      expect(readRoomPushRuleLevel(rules, _roomA), RoomNotificationLevel.muted);
      expect(overrideActions, ['dont_notify', 'coalesce']);
      expect(roomActions, ['dont_notify', 'coalesce']);
    });
  });

  group('resolveRoomNotification', () {
    test('DM・どのスペースにも属さないルームは個別設定のみに従う', () {
      final dm = _room(id: _dmId, isDirectChat: true, isUnread: true);
      final client = _client(rooms: [dm]);
      expect(resolveRoomNotification(client, dm).isMuted, isFalse);
      final muted = resolveRoomNotification(
        client,
        dm,
        overrides: const RoomNotificationOverrides(
          roomLevels: {_dmId: RoomNotificationLevel.muted},
        ),
      );
      expect(muted.roomLevel, RoomNotificationLevel.muted);
      expect(muted.mutedBySpace, isFalse);
      expect(muted.isMuted, isTrue);
    });

    test('招待中ルームはスペースミュートの対象にしない', () {
      final space = _room(
        id: _spaceA,
        name: 'Space A',
        isSpace: true,
        children: [_child(_roomA)],
        accountData: _spaceAccountData(muted: true),
      );
      final invited = _room(id: _roomA, membership: Membership.invite);
      final client = _client(rooms: [space, invited]);
      final effective = resolveRoomNotification(client, invited);
      expect(effective.mutedBySpace, isFalse);
      expect(effective.isMuted, isFalse);
    });

    test('単一スペースがミュートなら配下ルームは抑止される', () {
      final space = _room(
        id: _spaceA,
        name: 'Space A',
        isSpace: true,
        children: [_child(_roomA)],
        accountData: _spaceAccountData(muted: true),
      );
      final room = _room(id: _roomA, name: 'room');
      final client = _client(rooms: [space, room]);
      final effective = resolveRoomNotification(client, room);
      expect(effective.mutedBySpace, isTrue);
      expect(effective.mutedSpaceName, 'Space A');
      expect(effective.effectiveLevel, RoomNotificationLevel.muted);
    });

    test('子スペース（カテゴリ）のミュートはルートより優先して名前を採用する', () {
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
        accountData: _spaceAccountData(muted: true),
      );
      final room = _room(id: _roomA);
      final client = _client(rooms: [space, child, room]);
      final effective = resolveRoomNotification(client, room);
      expect(effective.mutedBySpace, isTrue);
      expect(effective.mutedSpaceName, '雑談カテゴリ');

      final rootMuted = resolveRoomNotification(
        client,
        room,
        overrides: const RoomNotificationOverrides(spaceMuted: {_spaceA: true}),
      );
      expect(rootMuted.mutedBySpace, isTrue);
      expect(rootMuted.mutedSpaceName, '雑談カテゴリ');
    });

    test('ルートスペースのみミュートならルート名を採用する', () {
      final space = _room(
        id: _spaceA,
        name: 'Space A',
        isSpace: true,
        children: [_child(_childSpace)],
        accountData: _spaceAccountData(muted: true),
      );
      final child = _room(
        id: _childSpace,
        name: '雑談カテゴリ',
        isSpace: true,
        children: [_child(_roomA)],
      );
      final room = _room(id: _roomA);
      final client = _client(rooms: [space, child, room]);
      final effective = resolveRoomNotification(client, room);
      expect(effective.mutedBySpace, isTrue);
      expect(effective.mutedSpaceName, 'Space A');
    });

    test('複数スペース共有ルームは未ミュート経路が残る限り抑止しない', () {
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

      final bothMuted = resolveRoomNotification(
        client,
        room,
        overrides: const RoomNotificationOverrides(spaceMuted: {_spaceB: true}),
      );
      expect(bothMuted.mutedBySpace, isTrue);
      expect(bothMuted.isMuted, isTrue);
    });

    test('コンテキストでカテゴリのみミュート（ルート未ミュート）ならカテゴリ名で抑止する', () {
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
        accountData: _spaceAccountData(muted: true),
      );
      final room = _room(id: _roomA);
      final client = _client(rooms: [space, child, room]);
      final effective = resolveRoomNotification(
        client,
        room,
        contextSpaceId: _spaceA,
        contextCategoryId: _childSpace,
      );
      expect(effective.mutedBySpace, isTrue);
      expect(effective.mutedSpaceName, '雑談カテゴリ');
    });

    test('祖先でないコンテキスト指定は経路評価へフォールバックする', () {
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
        children: const [],
      );
      final room = _room(id: _roomA);
      final client = _client(rooms: [spaceA, spaceB, room]);

      final byUnrelatedSpace = resolveRoomNotification(
        client,
        room,
        contextSpaceId: _spaceB,
      );
      expect(byUnrelatedSpace.mutedBySpace, isTrue);
      expect(byUnrelatedSpace.mutedSpaceName, 'Space A');

      final byUnrelatedCategory = resolveRoomNotification(
        client,
        room,
        contextSpaceId: _spaceB,
        contextCategoryId: _spaceA,
      );
      expect(byUnrelatedCategory.mutedBySpace, isTrue);
      expect(byUnrelatedCategory.mutedSpaceName, 'Space A');
    });

    test('複数経路でミュート元が異なる場合は子スペース由来の名前を優先する', () {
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
        children: [_child(_childSpace)],
      );
      final child = _room(
        id: _childSpace,
        name: 'Child Category',
        isSpace: true,
        children: [_child(_roomA)],
        accountData: _spaceAccountData(muted: true),
      );
      final room = _room(id: _roomA);
      final client = _client(rooms: [spaceA, spaceB, child, room]);
      final effective = resolveRoomNotification(client, room);
      expect(effective.mutedBySpace, isTrue);
      expect(effective.mutedSpaceName, 'Child Category');
    });

    test('自己参照・相互参照スペースでもミュートが配下ルームに効く', () {
      final selfRef = _room(
        id: _spaceA,
        name: 'Self Space',
        isSpace: true,
        children: [_child(_spaceA), _child(_roomA)],
        accountData: _spaceAccountData(muted: true),
      );
      final selfRoom = _room(id: _roomA);
      final selfClient = _client(rooms: [selfRef, selfRoom]);
      final selfEffective = resolveRoomNotification(selfClient, selfRoom);
      expect(selfEffective.mutedBySpace, isTrue);
      expect(selfEffective.mutedSpaceName, 'Self Space');

      final mutualA = _room(
        id: _spaceA,
        name: 'Mutual A',
        isSpace: true,
        children: [_child(_spaceB), _child(_roomA)],
        accountData: _spaceAccountData(muted: true),
      );
      final mutualB = _room(
        id: _spaceB,
        name: 'Mutual B',
        isSpace: true,
        children: [_child(_spaceA)],
      );
      final mutualRoom = _room(id: _roomA);
      final mutualClient = _client(rooms: [mutualA, mutualB, mutualRoom]);
      final mutualEffective = resolveRoomNotification(mutualClient, mutualRoom);
      expect(mutualEffective.mutedBySpace, isTrue);
      expect(mutualEffective.mutedSpaceName, 'Mutual A');
    });

    test('コンテキスト指定時はカテゴリ→スペースの順で評価する', () {
      final space = _room(
        id: _spaceA,
        name: 'Space A',
        isSpace: true,
        children: [_child(_childSpace)],
        accountData: _spaceAccountData(muted: true),
      );
      final child = _room(
        id: _childSpace,
        name: '雑談カテゴリ',
        isSpace: true,
        children: [_child(_roomA)],
      );
      final room = _room(id: _roomA);
      final client = _client(rooms: [space, child, room]);

      final bySpace = resolveRoomNotification(
        client,
        room,
        contextSpaceId: _spaceA,
      );
      expect(bySpace.mutedBySpace, isTrue);
      expect(bySpace.mutedSpaceName, 'Space A');

      final byCategory = resolveRoomNotification(
        client,
        room,
        contextSpaceId: _spaceA,
        contextCategoryId: _childSpace,
        overrides: const RoomNotificationOverrides(
          spaceMuted: {_childSpace: true},
        ),
      );
      expect(byCategory.mutedBySpace, isTrue);
      expect(byCategory.mutedSpaceName, '雑談カテゴリ');
    });

    test('循環参照する m.space.child でも無限ループしない', () {
      final space = _room(
        id: _spaceA,
        name: 'Space A',
        isSpace: true,
        children: [_child(_childSpace), _child(_roomA)],
        accountData: _spaceAccountData(muted: true),
      );
      final child = _room(
        id: _childSpace,
        name: 'Child',
        isSpace: true,
        children: [_child(_childSpace), _child(_roomA)],
      );
      final room = _room(id: _roomA);
      final client = _client(rooms: [space, child, room]);
      final effective = resolveRoomNotification(client, room);
      expect(effective.mutedBySpace, isTrue);
      expect(
        collectJoinedRoomIdsUnderSpace(client, _spaceA),
        containsAll(<String>[_roomA]),
      );
    });
  });

  group('collectJoinedRoomIdsUnderSpace', () {
    test('参加済みの非スペースルームを深さ 2 まで重複なく集める', () {
      final space = _room(
        id: _spaceA,
        isSpace: true,
        children: [
          _child(_roomA),
          _child(_childSpace),
          _child('!unjoined:example.org'),
        ],
      );
      final child = _room(
        id: _childSpace,
        isSpace: true,
        children: [_child(_roomB), _child(_spaceA), _child(_childSpace)],
      );
      final roomA = _room(id: _roomA);
      final roomB = _room(id: _roomB);
      final client = _client(rooms: [space, child, roomA, roomB]);
      expect(collectJoinedRoomIdsUnderSpace(client, _spaceA), {_roomA, _roomB});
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

    test('楽観的に反映し、/sync の push rules で解除する', () async {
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

      sync.add(
        SyncUpdate(
          nextBatch: 's1',
          accountData: [
            BasicEvent(type: EventTypes.PushRules, content: const {}),
          ],
        ),
      );
      await pumpEventQueue();
      final state = container.read(roomNotificationProvider);
      expect(state.roomLevels, isEmpty);
      expect(state.syncRevision, 1);
    });

    test('all は override / room ルールの両方を削除する', () async {
      final notifier = container.read(roomNotificationProvider.notifier);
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

    test('mentionsOnly は override を削除して room ルールを設定する', () async {
      final notifier = container.read(roomNotificationProvider.notifier);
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
    });

    test('M_NOT_FOUND の削除エラーは無視する', () async {
      when(() => client.deletePushRule(PushRuleKind.override, _roomA))
          .thenThrow(
            MatrixException.fromJson({
              'errcode': 'M_NOT_FOUND',
              'error': 'not found',
            }),
          );
      when(() => client.deletePushRule(PushRuleKind.room, _roomA)).thenThrow(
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
      expect(
        readRoomLevel(
          client,
          _roomA,
          overrides: container.read(roomNotificationProvider).roomLevels,
        ),
        RoomNotificationLevel.all,
      );
    });

    test('API 失敗時は楽観的値をロールバックして再送出する', () async {
      when(
        () => client.setPushRule(
          any(),
          any(),
          any(),
          conditions: any(named: 'conditions'),
        ),
      ).thenThrow(Exception('network'));
      final notifier = container.read(roomNotificationProvider.notifier);
      await expectLater(
        notifier.setRoomLevel(_roomA, RoomNotificationLevel.mentionsOnly),
        throwsException,
      );
      expect(container.read(roomNotificationProvider).roomLevels, isEmpty);
    });

    test('連続切替は直列化され、最終状態が最後に書き込まれる', () async {
      final gate = Completer<void>();
      final calls = <String>[];
      when(() => client.deletePushRule(any(), any())).thenAnswer((inv) async {
        final kind = inv.positionalArguments[0] as PushRuleKind;
        calls.add('delete:${kind.name}');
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
        if (calls.length == 2) await gate.future;
      });
      final notifier = container.read(roomNotificationProvider.notifier);
      final first = notifier.setRoomLevel(
        _roomA,
        RoomNotificationLevel.mentionsOnly,
      );
      await pumpEventQueue();
      final second = notifier.setRoomLevel(_roomA, RoomNotificationLevel.muted);
      expect(
        container.read(roomNotificationProvider).roomLevels[_roomA],
        RoomNotificationLevel.muted,
      );
      gate.complete();
      await Future.wait([first, second]);
      expect(calls, [
        'delete:override',
        'set:room',
        'delete:room',
        'set:override',
      ]);
      expect(
        container.read(roomNotificationProvider).roomLevels[_roomA],
        RoomNotificationLevel.muted,
      );
    });

    test('スペースミュートを楽観的に反映し、roomAccountData の /sync で解除する', () async {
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
          any(),
        ),
      ).called(1);

      sync.add(
        SyncUpdate(
          nextBatch: 's2',
          rooms: RoomsUpdate(
            join: {
              _spaceA: JoinedRoomUpdate(
                accountData: [
                  BasicEvent(
                    type: kSpaceNotificationAccountDataType,
                    content: const {'muted': true},
                  ),
                ],
              ),
            },
          ),
        ),
      );
      await pumpEventQueue();
      final state = container.read(roomNotificationProvider);
      expect(state.spaceMuted, isEmpty);
      expect(state.syncRevision, 1);
    });

    test('スペースミュート API 失敗時はロールバックする', () async {
      when(() => client.setAccountDataPerRoom(any(), any(), any(), any()))
          .thenThrow(Exception('network'));
      final notifier = container.read(roomNotificationProvider.notifier);
      await expectLater(notifier.setSpaceMuted(_spaceA, true), throwsException);
      expect(container.read(roomNotificationProvider).spaceMuted, isEmpty);
    });

    test('resetForLogout で楽観的状態と保留中の書き込みを破棄する', () async {
      final gate = Completer<void>();
      when(
        () => client.setPushRule(
          any(),
          any(),
          any(),
          conditions: any(named: 'conditions'),
        ),
      ).thenAnswer((_) async {
        await gate.future;
      });
      final notifier = container.read(roomNotificationProvider.notifier);
      final pending = notifier.setRoomLevel(
        _roomA,
        RoomNotificationLevel.muted,
      );
      await pumpEventQueue();
      expect(container.read(roomNotificationProvider).roomLevels, isNotEmpty);
      notifier.resetForLogout();
      expect(
        container.read(roomNotificationProvider),
        const RoomNotificationOverrides(),
      );
      gate.complete();
      await pending;
      expect(
        container.read(roomNotificationProvider),
        const RoomNotificationOverrides(),
      );
    });

    test('resetForLogout 後は旧セッションの書き込みを待たずに新しい書き込みを実行する', () async {
      final gate = Completer<void>();
      final calls = <String>[];
      when(() => client.deletePushRule(any(), any())).thenAnswer((inv) async {
        final kind = inv.positionalArguments[0] as PushRuleKind;
        calls.add('delete:${kind.name}');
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
      expect(calls, ['delete:room', 'set:override']);

      notifier.resetForLogout();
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

    test('書き込み途中で stale になったら残りの API 呼び出しをスキップする', () async {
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
      gate.complete();
      await Future.wait([first, second]);
      expect(calls, ['delete:override', 'delete:room', 'set:override']);
      verify(() => client.deletePushRule(PushRuleKind.room, _roomA)).called(1);
    });

    test('in-flight 中の無関係な push rules 同期ではオーバーライドを保持し、該当値の同期で解除する', () async {
      final gate = Completer<void>();
      when(
        () => client.setPushRule(
          any(),
          any(),
          any(),
          conditions: any(named: 'conditions'),
        ),
      ).thenAnswer((_) async {
        await gate.future;
      });
      final notifier = container.read(roomNotificationProvider.notifier);
      final pending = notifier.setRoomLevel(
        _roomA,
        RoomNotificationLevel.muted,
      );
      await pumpEventQueue();
      sync.add(
        SyncUpdate(
          nextBatch: 's1',
          accountData: [
            BasicEvent(type: EventTypes.PushRules, content: const {}),
          ],
        ),
      );
      await pumpEventQueue();
      expect(
        container.read(roomNotificationProvider).roomLevels[_roomA],
        RoomNotificationLevel.muted,
      );
      gate.complete();
      await pending;
      // ローカルに該当値がまだ反映されていないため保持される。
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
      sync.add(
        SyncUpdate(
          nextBatch: 's2',
          accountData: [
            BasicEvent(type: EventTypes.PushRules, content: const {}),
          ],
        ),
      );
      await pumpEventQueue();
      expect(container.read(roomNotificationProvider).roomLevels, isEmpty);
    });

    test('in-flight 中に該当値が反映された同期が来たら書き込み完了後に解除する', () async {
      final gate = Completer<void>();
      when(
        () => client.setPushRule(
          any(),
          any(),
          any(),
          conditions: any(named: 'conditions'),
        ),
      ).thenAnswer((_) async {
        await gate.future;
      });
      final notifier = container.read(roomNotificationProvider.notifier);
      final pending = notifier.setRoomLevel(
        _roomA,
        RoomNotificationLevel.muted,
      );
      await pumpEventQueue();
      when(() => client.globalPushRules).thenReturn(
        PushRuleSet(
          override: [
            _rule(_roomA, actions: ['dont_notify']),
          ],
        ),
      );
      sync.add(
        SyncUpdate(
          nextBatch: 's1',
          accountData: [
            BasicEvent(type: EventTypes.PushRules, content: const {}),
          ],
        ),
      );
      await pumpEventQueue();
      expect(
        container.read(roomNotificationProvider).roomLevels[_roomA],
        RoomNotificationLevel.muted,
      );
      gate.complete();
      await pending;
      expect(container.read(roomNotificationProvider).roomLevels, isEmpty);
    });

    test(
      'in-flight 中の無関係な roomAccountData 同期ではスペースミュートを保持し、該当値の同期で解除する',
      () async {
        final space = _room(id: _spaceA, isSpace: true);
        when(() => client.getRoomById(const RoomId(_spaceA))).thenReturn(space);
        final gate = Completer<void>();
        when(() => client.setAccountDataPerRoom(any(), any(), any(), any()))
            .thenAnswer((_) async {
              await gate.future;
            });
        final notifier = container.read(roomNotificationProvider.notifier);
        final pending = notifier.setSpaceMuted(_spaceA, true);
        await pumpEventQueue();
        sync.add(
          SyncUpdate(
            nextBatch: 's1',
            rooms: RoomsUpdate(
              join: {
                _spaceA: JoinedRoomUpdate(
                  accountData: [
                    BasicEvent(
                      type: kSpaceNotificationAccountDataType,
                      content: const {'muted': false},
                    ),
                  ],
                ),
              },
            ),
          ),
        );
        await pumpEventQueue();
        expect(
          container.read(roomNotificationProvider).spaceMuted[_spaceA],
          true,
        );
        when(() => space.roomAccountData)
            .thenReturn(_spaceAccountData(muted: true));
        sync.add(
          SyncUpdate(
            nextBatch: 's2',
            rooms: RoomsUpdate(
              join: {
                _spaceA: JoinedRoomUpdate(
                  accountData: [
                    BasicEvent(
                      type: kSpaceNotificationAccountDataType,
                      content: const {'muted': true},
                    ),
                  ],
                ),
              },
            ),
          ),
        );
        await pumpEventQueue();
        expect(
          container.read(roomNotificationProvider).spaceMuted[_spaceA],
          true,
        );
        gate.complete();
        await pending;
        expect(container.read(roomNotificationProvider).spaceMuted, isEmpty);
      },
    );
  });

  group('未読集計', () {
    test('unreadOf は通知レベルに応じて未読・バッジを抑止する', () {
      final room = _room(
        id: _roomA,
        isUnread: true,
        hasNewMessages: true,
        notificationCount: 3,
        highlightCount: 1,
      );
      final all = unreadOf(room);
      expect(all.unread, isTrue);
      expect(all.notifications, 3);
      expect(all.mentions, 1);

      expect(
        unreadOf(room, level: RoomNotificationLevel.muted).unread,
        isFalse,
      );
      expect(unreadOf(room, level: RoomNotificationLevel.muted).mentions, 0);

      final mentions = unreadOf(
        room,
        level: RoomNotificationLevel.mentionsOnly,
      );
      expect(mentions.unread, isTrue);
      expect(mentions.notifications, 1);
      expect(mentions.mentions, 1);

      final noHighlight = _room(
        id: _roomB,
        isUnread: true,
        notificationCount: 3,
        highlightCount: 0,
      );
      expect(
        unreadOf(noHighlight, level: RoomNotificationLevel.mentionsOnly).unread,
        isFalse,
      );
    });

    test('DM のメンションのみは highlightCount のみを対象にする', () {
      final dm = _room(
        id: _dmId,
        isDirectChat: true,
        isUnread: true,
        notificationCount: 2,
        highlightCount: 0,
      );
      expect(unreadOf(dm).mentions, 2);
      expect(
        unreadOf(dm, level: RoomNotificationLevel.mentionsOnly).unread,
        isFalse,
      );
      final highlighted = _room(
        id: _dmId,
        isDirectChat: true,
        isUnread: true,
        notificationCount: 2,
        highlightCount: 1,
      );
      final result = unreadOf(
        highlighted,
        level: RoomNotificationLevel.mentionsOnly,
      );
      expect(result.unread, isTrue);
      expect(result.mentions, 1);
    });

    test('unreadOfSpace はスペース・カテゴリ・ルーム単位の設定を反映する', () {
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
      final roomA = _room(
        id: _roomA,
        isUnread: true,
        notificationCount: 2,
        highlightCount: 0,
      );
      final roomB = _room(
        id: _roomB,
        isUnread: true,
        notificationCount: 1,
        highlightCount: 1,
      );
      final client = _client(rooms: [space, child, roomA, roomB]);

      final base = unreadOfSpace(space, client);
      expect(base.unread, isTrue);
      expect(base.notifications, 3);
      expect(base.mentions, 1);

      final roomMuted = unreadOfSpace(
        space,
        client,
        overrides: const RoomNotificationOverrides(
          roomLevels: {_roomA: RoomNotificationLevel.muted},
        ),
      );
      expect(roomMuted.notifications, 1);

      final categoryMuted = unreadOfSpace(
        space,
        client,
        overrides: const RoomNotificationOverrides(
          spaceMuted: {_childSpace: true},
        ),
      );
      expect(categoryMuted.notifications, 2);

      final spaceMuted = unreadOfSpace(
        space,
        client,
        overrides: const RoomNotificationOverrides(spaceMuted: {_spaceA: true}),
      );
      expect(spaceMuted.unread, isFalse);
    });

    test('unreadOfDirectChats は DM のミュート・メンションのみと招待を扱う', () {
      final dm = _room(
        id: _dmId,
        isDirectChat: true,
        isUnread: true,
        notificationCount: 2,
        highlightCount: 1,
      );
      final invite = _room(id: _roomA, membership: Membership.invite);
      final spaceInvite = _room(
        id: _spaceA,
        isSpace: true,
        membership: Membership.invite,
      );
      final client = _client(rooms: [dm, invite, spaceInvite]);

      final base = unreadOfDirectChats(client);
      expect(base.mentions, 3);

      final muted = unreadOfDirectChats(
        client,
        overrides: const RoomNotificationOverrides(
          roomLevels: {_dmId: RoomNotificationLevel.muted},
        ),
      );
      expect(muted.mentions, 1);

      final mentionsOnly = unreadOfDirectChats(
        client,
        overrides: const RoomNotificationOverrides(
          roomLevels: {_dmId: RoomNotificationLevel.mentionsOnly},
        ),
      );
      expect(mentionsOnly.mentions, 2);
    });
  });

  group('通知設定ダイアログ', () {
    Future<ProviderContainer> pumpDialog(
      WidgetTester tester, {
      required _MockClient client,
      required Room room,
      String? contextSpaceId,
      String? contextCategoryId,
    }) async {
      final container = ProviderContainer(
        overrides: [clientProvider.overrideWithValue(client)],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildAppTheme(AppBuiltinThemes.green.dark),
            locale: const Locale('ja'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) => TextButton(
                  onPressed: () => unawaited(
                    showRoomNotificationDialog(
                      context,
                      ref,
                      room: room,
                      contextSpaceId: contextSpaceId,
                      contextCategoryId: contextCategoryId,
                    ),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets('3 択のラジオ選択カードを表示し、保存でレベルを変更する', (tester) async {
      final room = _room(id: _roomA, name: 'dev-chat');
      final client = _client(rooms: [room]);
      final container = await pumpDialog(tester, client: client, room: room);

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('# dev-chat'), findsOneWidget);
      for (final level in RoomNotificationLevel.values) {
        expect(find.text(level.label(l10n)), findsOneWidget);
        expect(find.text(level.description(l10n)), findsOneWidget);
      }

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
    });

    testWidgets('親スペースがミュート中なら注記バナーを表示する', (tester) async {
      final space = _room(
        id: _spaceA,
        name: '雑談スペース',
        isSpace: true,
        children: [_child(_roomA)],
        accountData: _spaceAccountData(muted: true),
      );
      final room = _room(id: _roomA, name: 'free-talk');
      final client = _client(rooms: [space, room]);
      await pumpDialog(
        tester,
        client: client,
        room: room,
        contextSpaceId: _spaceA,
      );

      expect(
        find.text(l10n.roomNotificationMutedBySpaceNote('雑談スペース')),
        findsOneWidget,
      );
    });

    testWidgets('キャンセルすると変更を適用しない', (tester) async {
      final room = _room(id: _roomA, name: 'dev-chat');
      final client = _client(rooms: [room]);
      await pumpDialog(tester, client: client, room: room);

      await tester.tap(find.text(l10n.roomNotificationMuted));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.commonCancel));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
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

    testWidgets('変更が無いまま保存しても API を呼ばない', (tester) async {
      final room = _room(id: _roomA, name: 'dev-chat');
      final client = _client(rooms: [room]);
      await pumpDialog(tester, client: client, room: room);

      await tester.tap(find.text(l10n.commonSave));
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsNothing);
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
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildAppTheme(AppBuiltinThemes.green.dark),
            locale: const Locale('ja'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: SettingsNotificationSection()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets('設定が無ければ空状態メッセージを表示する', (tester) async {
      final client = _client();
      await pumpSection(tester, client: client);
      expect(find.text(l10n.settingsNotificationsPerRoomTitle), findsOneWidget);
      expect(find.text(l10n.settingsNotificationsPerRoomEmpty), findsOneWidget);
    });

    testWidgets('スペース・カテゴリ・ルーム・DM の個別設定を一覧表示する', (tester) async {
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

      expect(find.text('雑談スペース'), findsNWidgets(2));
      expect(
        find.text(l10n.settingsNotificationsSpaceMutedSub),
        findsOneWidget,
      );
      expect(find.text('ゲームカテゴリ'), findsOneWidget);
      expect(find.text(l10n.settingsNotificationsTypeCategory), findsOneWidget);
      expect(find.text('random'), findsOneWidget);
      expect(find.text('Alert Bot'), findsOneWidget);
      expect(find.text(l10n.settingsNotificationsTypeDm), findsOneWidget);
      expect(find.text(l10n.roomNotificationMuted), findsNWidgets(3));
      expect(find.text(l10n.roomNotificationMentionsShort), findsOneWidget);
      expect(
        find.text(l10n.settingsNotificationsResetToDefault),
        findsNWidgets(4),
      );
    });

    testWidgets('ルーム行タップで通知設定ダイアログを開き、既定に戻すで解除できる', (tester) async {
      final space = _room(
        id: _spaceA,
        name: '雑談スペース',
        isSpace: true,
        children: [_child(_roomA)],
        accountData: _spaceAccountData(muted: true),
      );
      final room = _room(id: _roomA, name: 'random');
      final client = _client(rooms: [space, room]);
      final container = await pumpSection(tester, client: client);
      await container
          .read(roomNotificationProvider.notifier)
          .setRoomLevel(_roomA, RoomNotificationLevel.muted);
      await tester.pumpAndSettle();
      expect(find.text('random'), findsOneWidget);

      await tester.tap(find.text('random'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text(l10n.roomNotificationSettings), findsOneWidget);
      await tester.tap(find.text(l10n.commonCancel));
      await tester.pumpAndSettle();

      clearInteractions(client);
      final resetButtons = find.text(l10n.settingsNotificationsResetToDefault);
      // 先頭（スペース）を既定に戻す。
      await tester.tap(resetButtons.first);
      await tester.pumpAndSettle();
      final captured = verify(
        () => client.setAccountDataPerRoom(any(), any(), any(), captureAny()),
      ).captured;
      expect(captured.last, {'muted': false});
      expect(find.text(l10n.settingsNotificationsSpaceMutedSub), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);

      // ルームも既定に戻す。
      await tester.tap(find.text(l10n.settingsNotificationsResetToDefault));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      verify(() => client.deletePushRule(PushRuleKind.override, _roomA))
          .called(1);
      verify(() => client.deletePushRule(PushRuleKind.room, _roomA)).called(1);
      expect(find.text('random'), findsNothing);
      expect(find.text(l10n.settingsNotificationsPerRoomEmpty), findsOneWidget);
    });

    testWidgets('カテゴリ行の既定に戻すでカテゴリのミュートを解除できる', (tester) async {
      final space = _room(
        id: _spaceA,
        name: '雑談スペース',
        isSpace: true,
        children: [_child(_childSpace)],
      );
      final category = _room(
        id: _childSpace,
        name: 'ゲームカテゴリ',
        isSpace: true,
        children: [_child(_roomB)],
        accountData: _spaceAccountData(muted: true),
      );
      final client = _client(rooms: [space, category]);
      await pumpSection(tester, client: client);
      expect(find.text('ゲームカテゴリ'), findsOneWidget);
      expect(find.text(l10n.settingsNotificationsTypeCategory), findsOneWidget);

      clearInteractions(client);
      await tester.tap(find.text(l10n.settingsNotificationsResetToDefault));
      await tester.pumpAndSettle();

      final captured = verify(
        () => client.setAccountDataPerRoom(
          any(),
          const RoomId(_childSpace),
          kSpaceNotificationAccountDataType,
          captureAny(),
        ),
      ).captured;
      expect(captured.single, {'muted': false});
      expect(find.text('ゲームカテゴリ'), findsNothing);
      expect(find.text(l10n.settingsNotificationsPerRoomEmpty), findsOneWidget);
    });
  });

  group('既出通知キャンセルの差分計算', () {
    test('参加済み非スペースルームの実効ミュートを評価し、新規ミュート分だけ差分を返す', () {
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

      final current = computeMutedJoinedRoomIds(
        client,
        const RoomNotificationOverrides(),
      );
      expect(current, {_roomA});
      expect(newlyMutedRoomIds(const {_roomA}, current), isEmpty);
      expect(newlyMutedRoomIds(const {}, current), {_roomA});

      final withRoomOverride = computeMutedJoinedRoomIds(
        client,
        const RoomNotificationOverrides(
          roomLevels: {_roomB: RoomNotificationLevel.muted},
        ),
      );
      expect(withRoomOverride, {_roomA, _roomB});
      expect(newlyMutedRoomIds(current, withRoomOverride), {_roomB});
    });
  });
}
