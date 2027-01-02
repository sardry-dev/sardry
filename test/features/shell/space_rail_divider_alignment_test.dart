// SpaceRail の DM 下部区切り線と RoomSidebar のヘッダー区切り線の
// 高さ位置が一致することを確認するテスト。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/navigation.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/app/widgets/mv_card.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/shell/room_sidebar.dart';
import 'package:sardry/features/shell/space_rail.dart';
import 'package:sardry/features/spaces/space_actions.dart';
import 'package:sardry/features/spaces/space_hierarchy_cache.dart';
import 'package:sardry/features/voice/ui/voice_room_view.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _MockVoiceController extends Mock implements VoiceController {}

const _spaceId = '!space-a:example.org';
const _voiceRoomId = '!voice-a:example.org';

_MockRoom _spaceRoom(String id, String name) {
  final room = _MockRoom();
  when(() => room.id).thenReturn(RoomId(id));
  when(() => room.membership).thenReturn(Membership.join);
  when(() => room.isSpace).thenReturn(true);
  when(() => room.isDirectChat).thenReturn(false);
  when(() => room.avatar).thenReturn(null);
  when(() => room.getLocalizedDisplayname()).thenReturn(name);
  when(() => room.spaceChildren).thenReturn(const []);
  when(() => room.spaceParents).thenReturn(const []);
  when(() => room.isUnread).thenReturn(false);
  when(() => room.hasNewMessages).thenReturn(false);
  when(() => room.lastEvent).thenReturn(null);
  when(() => room.notificationCount).thenReturn(0);
  when(() => room.highlightCount).thenReturn(0);
  when(() => room.encrypted).thenReturn(false);
  when(() => room.topic).thenReturn('');
  when(() => room.canonicalAlias).thenReturn(const RoomAlias(''));
  when(() => room.canChangeStateEvent(EventTypes.SpaceChild)).thenReturn(false);
  return room;
}

_MockRoom _voiceRoom(String id, String name) {
  final room = _MockRoom();
  when(() => room.id).thenReturn(RoomId(id));
  when(() => room.membership).thenReturn(Membership.join);
  when(() => room.isSpace).thenReturn(false);
  when(() => room.isDirectChat).thenReturn(false);
  when(() => room.avatar).thenReturn(null);
  when(() => room.getLocalizedDisplayname()).thenReturn(name);
  when(() => room.spaceChildren).thenReturn(const []);
  when(() => room.spaceParents).thenReturn(const []);
  when(() => room.isUnread).thenReturn(false);
  when(() => room.hasNewMessages).thenReturn(false);
  when(() => room.lastEvent).thenReturn(null);
  when(() => room.notificationCount).thenReturn(0);
  when(() => room.highlightCount).thenReturn(0);
  when(() => room.encrypted).thenReturn(true);
  when(() => room.topic).thenReturn('');
  when(() => room.canonicalAlias).thenReturn(const RoomAlias(''));
  when(() => room.getState(EventTypes.RoomCreate)).thenReturn(null);
  return room;
}

Future<void> _pumpShellPair(
  WidgetTester tester, {
  required String? spaceId,
  bool includeVoiceRoom = false,
}) async {
  SharedPreferences.setMockInitialValues({});
  if (includeVoiceRoom) {
    tester.view.physicalSize = const Size(1200, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }
  final space = _spaceRoom(_spaceId, 'Test Space');
  final voice = _voiceRoom(_voiceRoomId, 'Voice Room');
  final client = _MockClient();
  when(() => client.rooms).thenReturn([space, voice]);
  when(() => client.userID).thenReturn(const UserId('@alice:example.org'));
  when(() => client.fetchOwnProfile()).thenAnswer(
    (_) async => Profile(
      userId: const UserId('@alice:example.org'),
      displayName: 'Alice',
    ),
  );
  when(() => client.getRoomById(any())).thenAnswer((invocation) {
    final id = invocation.positionalArguments.first as RoomId;
    if (id == space.id) return space;
    if (id == voice.id) return voice;
    return null;
  });

  final container = ProviderContainer(
    overrides: [
      clientProvider.overrideWithValue(client),
      syncTickProvider.overrideWithValue(const AsyncData(0)),
      voiceCallStateProvider.overrideWithValue(
        const AsyncData(VoiceCallState()),
      ),
      voiceControllerProvider.overrideWithValue(_MockVoiceController()),
      roomVoiceParticipantsProvider(_voiceRoomId)
          .overrideWithValue(const AsyncData([])),
      spaceHierarchyProvider.overrideWith((ref, id) async => const {}),
      spaceHierarchyCacheProvider.overrideWith(SpaceHierarchyCacheNotifier.new),
      voiceCameraUiSupportedProvider.overrideWithValue(false),
      voiceDesktopCameraUiProvider.overrideWithValue(false),
      voiceScreenShareUiSupportedProvider.overrideWithValue(false),
    ],
  );
  addTearDown(container.dispose);
  container.read(navProvider.notifier).selectSpace(spaceId);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildAppTheme(AppBuiltinThemes.green.light),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ja'),
        home: Scaffold(
          body: SizedBox(
            width: includeVoiceRoom ? 900 : 400,
            height: 600,
            child: Padding(
              padding: const EdgeInsets.all(MvSize.gap),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SpaceRail(),
                  const SizedBox(width: MvSize.gap),
                  const RoomSidebar(),
                  if (includeVoiceRoom) ...[
                    const SizedBox(width: MvSize.gap),
                    const Expanded(
                      child: MvCard(
                        shadow: false,
                        child: VoiceRoomView(roomId: _voiceRoomId),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('スペース表示時に DM 下部の線とサイドバーヘッダーの線の高さ位置が一致する', (tester) async {
    await _pumpShellPair(tester, spaceId: _spaceId);

    final railDivider = find.descendant(
      of: find.byType(SpaceRail),
      matching: find.byType(Divider),
    );
    final sidebarDivider = find.descendant(
      of: find.byType(RoomSidebar),
      matching: find.byType(Divider),
    );

    expect(railDivider, findsOneWidget);
    expect(sidebarDivider, findsOneWidget);

    final railRect = tester.getRect(railDivider);
    final sidebarRect = tester.getRect(sidebarDivider);
    expect(railRect.top, sidebarRect.top);
    expect(railRect.bottom, sidebarRect.bottom);
  });

  testWidgets('ホーム表示時に DM 下部の線とサイドバーヘッダーの線の高さ位置が一致する', (tester) async {
    await _pumpShellPair(tester, spaceId: null);

    final railDivider = find.descendant(
      of: find.byType(SpaceRail),
      matching: find.byType(Divider),
    );
    final sidebarDivider = find.descendant(
      of: find.byType(RoomSidebar),
      matching: find.byType(Divider),
    );

    expect(railDivider, findsOneWidget);
    expect(sidebarDivider, findsOneWidget);

    final railRect = tester.getRect(railDivider);
    final sidebarRect = tester.getRect(sidebarDivider);
    expect(railRect.top, sidebarRect.top);
    expect(railRect.bottom, sidebarRect.bottom);
  });

  testWidgets('ボイスルーム表示時にもヘッダー区切り線の高さ位置が他ペインと一致する', (tester) async {
    await _pumpShellPair(tester, spaceId: _spaceId, includeVoiceRoom: true);

    final railDivider = find.descendant(
      of: find.byType(SpaceRail),
      matching: find.byType(Divider),
    );
    final sidebarDivider = find.descendant(
      of: find.byType(RoomSidebar),
      matching: find.byType(Divider),
    );
    final voiceDivider = find.descendant(
      of: find.byType(VoiceRoomView),
      matching: find.byType(Divider),
    );

    expect(railDivider, findsOneWidget);
    expect(sidebarDivider, findsOneWidget);
    expect(voiceDivider, findsOneWidget);

    final railRect = tester.getRect(railDivider);
    final sidebarRect = tester.getRect(sidebarDivider);
    final voiceRect = tester.getRect(voiceDivider);
    expect(voiceRect.top, railRect.top);
    expect(voiceRect.bottom, railRect.bottom);
    expect(voiceRect.top, sidebarRect.top);
    expect(voiceRect.bottom, sidebarRect.bottom);
  });
}
