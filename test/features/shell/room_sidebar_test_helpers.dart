// ルームサイドバーのテスト用共通モック・ヘルパー。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
// `SpaceChild` は SDK の公開 API から export されていないが、
// `Room.spaceChildren` の要素型として組み立てる必要がある。
// ignore: implementation_imports
import 'package:matrix/src/utils/space_child.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/navigation.dart';
import 'package:sardry/core/app_config.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/shell/room_sidebar.dart';
import 'package:sardry/features/spaces/space_actions.dart';
import 'package:sardry/features/spaces/space_tree.dart';
import 'package:sardry/features/voice/audio_settings.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

class MockClient extends Mock implements Client {}

class MockRoom extends Mock implements Room {}

class MockStrippedStateEvent extends Mock implements StrippedStateEvent {}

class MockVoiceController extends Mock implements VoiceController {}

class FixedAudioSettingsNotifier extends AudioSettingsNotifier {
  @override
  Future<AudioSettings> build() async => const AudioSettings();
}

const spaceIdA = '!space-a:example.org';
const spaceIdB = '!space-b:example.org';
const categoryIdB = '!category-b:example.org';
const categoryIdC = '!category-c:example.org';
const roomIdA = '!room-a:example.org';
const roomIdB = '!room-b:example.org';
const roomIdC = '!room-c:example.org';

/// スペースの `m.space.child` 1 件分。子ルームの情報自体は
/// `spaceHierarchyProvider` の override から供給する。
SpaceChild spaceChild(String roomId, String order) {
  final event = MockStrippedStateEvent();
  when(() => event.type).thenReturn(EventTypes.SpaceChild);
  when(() => event.stateKey).thenReturn(roomId);
  when(() => event.content).thenReturn({'order': order});
  return SpaceChild.fromState(event);
}

/// スペースの [Room]。`buildSpaceTree` と `_SpaceHeader` が読むものだけを返す。
MockRoom spaceRoom(String id, String name, List<SpaceChild> children) {
  final room = MockRoom();
  when(() => room.id).thenReturn(RoomId(id));
  when(() => room.membership).thenReturn(Membership.join);
  when(() => room.isSpace).thenReturn(true);
  when(() => room.getLocalizedDisplayname()).thenReturn(name);
  when(() => room.spaceChildren).thenReturn(children);
  when(() => room.roomAccountData).thenReturn(const {});
  when(() => room.notificationCount).thenReturn(0);
  when(() => room.highlightCount).thenReturn(0);
  when(() => room.encrypted).thenReturn(false);
  when(() => room.topic).thenReturn('');
  when(() => room.canonicalAlias).thenReturn(const RoomAlias(''));
  when(() => room.isDirectChat).thenReturn(false);
  when(() => room.ownPowerLevel).thenReturn(PowerLevel.admin);
  when(() => room.canChangeStateEvent(EventTypes.SpaceChild)).thenReturn(true);
  return room;
}

/// 参加済みの通常ルーム。[voice] が true ならボイスルームにする。
MockRoom joinedRoom(String id, String name, {bool voice = false}) {
  final room = MockRoom();
  when(() => room.id).thenReturn(RoomId(id));
  when(() => room.membership).thenReturn(Membership.join);
  when(() => room.isSpace).thenReturn(false);
  when(() => room.getLocalizedDisplayname()).thenReturn(name);
  when(() => room.spaceChildren).thenReturn(const []);
  when(() => room.roomAccountData).thenReturn(const {});
  when(() => room.notificationCount).thenReturn(0);
  when(() => room.highlightCount).thenReturn(0);
  when(() => room.isUnread).thenReturn(false);
  when(() => room.hasNewMessages).thenReturn(false);
  when(() => room.isDirectChat).thenReturn(false);
  when(() => room.spaceParents).thenReturn(const []);
  when(() => room.encrypted).thenReturn(false);
  when(() => room.topic).thenReturn('');
  when(() => room.canonicalAlias).thenReturn(const RoomAlias(''));
  when(() => room.ownPowerLevel).thenReturn(PowerLevel.admin);
  if (voice) {
    final event = MockStrippedStateEvent();
    when(() => event.content).thenReturn({'type': AppConfig.voiceRoomType});
    when(() => room.getState(EventTypes.RoomCreate)).thenReturn(event);
  } else {
    when(() => room.getState(EventTypes.RoomCreate)).thenReturn(null);
  }
  return room;
}

/// スペースの Room だけを返し、子ルームは階層プロバイダに任せる Client。
MockClient clientWith(
  Map<String, Room> rooms, {
  List<Room> allRooms = const [],
}) {
  final client = MockClient();
  when(() => client.getRoomById(any())).thenAnswer((invocation) {
    final id = invocation.positionalArguments.first as RoomId;
    return rooms[id];
  });
  when(() => client.rooms).thenReturn(allRooms);
  return client;
}

Future<ProviderContainer> pumpSidebar(
  WidgetTester tester, {
  required Client client,
  required Map<String, Map<String, SpaceRoomInfo>> hierarchies,
  required String? spaceId,
  Future<Map<String, SpaceRoomInfo>> Function(String spaceId)? loadHierarchy,
  bool settle = true,
  void Function(ProviderContainer container)? prepare,
  VoiceCallState callState = const VoiceCallState(),
  List<Override> overrides = const [],
}) async {
  final container = ProviderContainer(
    overrides: [
      clientProvider.overrideWithValue(client),
      syncTickProvider.overrideWithValue(const AsyncData(0)),
      voiceCallStateProvider.overrideWithValue(AsyncData(callState)),
      ...overrides,
      // 毎回新しい Map を返し、invalidate のたびに確実に再描画させる。
      spaceHierarchyProvider.overrideWith((ref, id) async {
        if (loadHierarchy != null) return loadHierarchy(id);
        return Map<String, SpaceRoomInfo>.of(hierarchies[id] ?? {});
      }),
    ],
  );
  addTearDown(container.dispose);
  container.read(navProvider.notifier).selectSpace(spaceId);
  prepare?.call(container);

  await tester.binding.setSurfaceSize(const Size(1000, 700));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        locale: Locale('ja'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: RoomSidebar()),
      ),
    ),
  );
  await tester.pump();
  if (settle) await tester.pumpAndSettle();
  return container;
}
