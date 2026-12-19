// 未参加チャンネル・カテゴリのスペース階層キャッシュ自動更新と手動更新のテスト（Issue #61）。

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
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/shell/space_list.dart';
import 'package:sardry/features/spaces/space_actions.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _MockStrippedStateEvent extends Mock implements StrippedStateEvent {}

const _spaceId = '!space:example.org';
const _childSpaceId = '!child-space:example.org';
const _unjoinedChannelId = '!unjoined:example.org';

SpaceRoomsChunk$2 _chunk(String roomId, String name) =>
    SpaceRoomsChunk$2.fromJson({
      'room_id': roomId,
      'name': name,
      'children_state': <Object>[],
      'num_joined_members': 1,
      'world_readable': false,
      'guest_can_join': false,
    });

GetSpaceHierarchyResponse _hierarchyResponse(List<SpaceRoomsChunk$2> rooms) =>
    GetSpaceHierarchyResponse(rooms: rooms);

SpaceChild _spaceChild(String roomId) {
  final event = _MockStrippedStateEvent();
  when(() => event.type).thenReturn(EventTypes.SpaceChild);
  when(() => event.stateKey).thenReturn(roomId);
  when(() => event.content).thenReturn(const <String, Object?>{});
  return SpaceChild.fromState(event);
}

_MockRoom _mockSpaceRoom(String id, List<SpaceChild> children) {
  final room = _MockRoom();
  when(() => room.id).thenReturn(RoomId(id));
  when(() => room.membership).thenReturn(Membership.join);
  when(() => room.isSpace).thenReturn(true);
  when(() => room.getLocalizedDisplayname()).thenReturn('テストスペース');
  when(() => room.spaceChildren).thenReturn(children);
  when(() => room.notificationCount).thenReturn(0);
  when(() => room.highlightCount).thenReturn(0);
  when(() => room.encrypted).thenReturn(false);
  when(() => room.topic).thenReturn('');
  when(() => room.canChangeStateEvent(EventTypes.SpaceChild)).thenReturn(true);
  return room;
}

void main() {
  late _MockClient client;
  late CachedStreamController<({String roomId, StrippedStateEvent state})>
  roomStateController;

  setUpAll(() {
    registerFallbackValue(const RoomId(_spaceId));
  });

  setUp(() {
    client = _MockClient();
    roomStateController = CachedStreamController();
    when(() => client.onRoomState).thenReturn(roomStateController);
    when(() => client.getRoomById(any())).thenReturn(null);
  });

  tearDown(() async {
    await roomStateController.close();
  });

  test('定期更新で未参加チャンネル名の変更が自動反映される', () async {
    var callCount = 0;
    when(
      () => client.getSpaceHierarchy(
        const RoomId(_spaceId),
        maxDepth: any(named: 'maxDepth'),
        limit: any(named: 'limit'),
      ),
    ).thenAnswer((_) async {
      callCount++;
      return _hierarchyResponse([
        _chunk(_unjoinedChannelId, callCount == 1 ? '旧チャンネル名' : '新チャンネル名'),
      ]);
    });

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        spaceHierarchyRefreshIntervalProvider.overrideWithValue(
          const Duration(milliseconds: 40),
        ),
      ],
    );
    addTearDown(container.dispose);

    final updated = Completer<String>();
    final sub = container.listen(spaceHierarchyProvider(_spaceId), (_, next) {
      final name = next.value?[_unjoinedChannelId]?.name;
      if (name == '新チャンネル名' && !updated.isCompleted) {
        updated.complete(name);
      }
    }, fireImmediately: true);
    addTearDown(sub.close);

    final first = await container.read(spaceHierarchyProvider(_spaceId).future);
    expect(first[_unjoinedChannelId]?.name, '旧チャンネル名');

    final secondName = await updated.future.timeout(const Duration(seconds: 2));
    expect(secondName, '新チャンネル名');
    expect(callCount, greaterThanOrEqualTo(2));
  });

  test('対象スペースまたは子スペースの m.space.child 更新で即時再取得する', () async {
    final spaceRoom = _mockSpaceRoom(_spaceId, [_spaceChild(_childSpaceId)]);
    when(() => client.getRoomById(const RoomId(_spaceId)))
        .thenReturn(spaceRoom);

    var callCount = 0;
    when(
      () => client.getSpaceHierarchy(
        const RoomId(_spaceId),
        maxDepth: any(named: 'maxDepth'),
        limit: any(named: 'limit'),
      ),
    ).thenAnswer((_) async {
      callCount++;
      return _hierarchyResponse([_chunk(_unjoinedChannelId, '名前$callCount')]);
    });

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        spaceHierarchyRefreshIntervalProvider.overrideWithValue(Duration.zero),
      ],
    );
    addTearDown(container.dispose);

    final sub = container.listen(spaceHierarchyProvider(_spaceId), (_, _) {});
    addTearDown(sub.close);

    expect(
      (await container.read(
        spaceHierarchyProvider(_spaceId).future,
      ))[_unjoinedChannelId]?.name,
      '名前1',
    );

    // 無関係なイベントでは再取得しない。
    final topicEvent = _MockStrippedStateEvent();
    when(() => topicEvent.type).thenReturn(EventTypes.RoomTopic);
    roomStateController.add((roomId: _spaceId, state: topicEvent));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(callCount, 1);

    // 対象スペースの m.space.child 更新で再取得する。
    final childEvent = _MockStrippedStateEvent();
    when(() => childEvent.type).thenReturn(EventTypes.SpaceChild);
    roomStateController.add((roomId: _spaceId, state: childEvent));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(
      (await container.read(
        spaceHierarchyProvider(_spaceId).future,
      ))[_unjoinedChannelId]?.name,
      '名前2',
    );

    // 子スペースの m.space.child 更新でも再取得する。
    roomStateController.add((roomId: _childSpaceId, state: childEvent));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(
      (await container.read(
        spaceHierarchyProvider(_spaceId).future,
      ))[_unjoinedChannelId]?.name,
      '名前3',
    );
  });

  test('再取得が一時失敗しても直前の未参加チャンネル情報を保持する', () async {
    var callCount = 0;
    when(
      () => client.getSpaceHierarchy(
        const RoomId(_spaceId),
        maxDepth: any(named: 'maxDepth'),
        limit: any(named: 'limit'),
      ),
    ).thenAnswer((_) async {
      callCount++;
      if (callCount == 1) {
        return _hierarchyResponse([_chunk(_unjoinedChannelId, '初期チャンネル名')]);
      }
      throw Exception('temporary network error');
    });

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        spaceHierarchyRefreshIntervalProvider.overrideWithValue(Duration.zero),
      ],
    );
    addTearDown(container.dispose);

    final sub = container.listen(spaceHierarchyProvider(_spaceId), (_, _) {});
    addTearDown(sub.close);

    final first = await container.read(spaceHierarchyProvider(_spaceId).future);
    expect(first[_unjoinedChannelId]?.name, '初期チャンネル名');

    container.invalidate(spaceHierarchyProvider(_spaceId));
    await expectLater(
      container.read(spaceHierarchyProvider(_spaceId).future),
      throwsException,
    );

    // AsyncError でも .value は直前の成功データを保持する。
    final state = container.read(spaceHierarchyProvider(_spaceId));
    expect(state.hasError, isTrue);
    expect(state.value?[_unjoinedChannelId]?.name, '初期チャンネル名');
  });

  testWidgets('SpaceList の引っ張り更新で未参加チャンネル名が更新される', (tester) async {
    final spaceRoom = _mockSpaceRoom(_spaceId, [
      _spaceChild(_unjoinedChannelId),
    ]);
    when(() => client.getRoomById(const RoomId(_spaceId)))
        .thenReturn(spaceRoom);

    var callCount = 0;
    when(
      () => client.getSpaceHierarchy(
        const RoomId(_spaceId),
        maxDepth: any(named: 'maxDepth'),
        limit: any(named: 'limit'),
      ),
    ).thenAnswer((_) async {
      callCount++;
      return _hierarchyResponse([
        _chunk(_unjoinedChannelId, callCount == 1 ? '未参加・旧名' : '未参加・新名'),
      ]);
    });

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        syncTickProvider.overrideWithValue(const AsyncData(0)),
        spaceHierarchyRefreshIntervalProvider.overrideWithValue(Duration.zero),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          locale: Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: SpaceList(spaceId: _spaceId)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('未参加・旧名'), findsOneWidget);

    await tester.fling(find.byType(ListView), const Offset(0, 300), 1000);
    await tester.pumpAndSettle();

    expect(find.text('未参加・新名'), findsOneWidget);
    expect(find.text('未参加・旧名'), findsNothing);
  });
}
