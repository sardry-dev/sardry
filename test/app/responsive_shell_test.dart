// レスポンシブシェルのモバイルでのドロワーと横スクロールの競合に関する
// ウィジェットテスト。
//
// モバイルではスレッドを右ドロワー（endDrawer）に表示し、デスクトップでは
// 従来どおり右カラムにインライン表示する（Issue #15）。

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/mobile_drawer_shell.dart';
import 'package:sardry/app/navigation.dart';
import 'package:sardry/app/responsive.dart';
import 'package:sardry/app/responsive_shell.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/chat/composer_state.dart';
import 'package:sardry/features/chat/composer_ui_state.dart';
import 'package:sardry/features/chat/detailed_composer_view.dart';
import 'package:sardry/features/chat/emoji_packs.dart';
import 'package:sardry/features/chat/emoji_packs_provider.dart';
import 'package:sardry/features/chat/members_toggle.dart';
import 'package:sardry/features/chat/pending_attachment_strip.dart';
import 'package:sardry/features/chat/pending_file.dart';
import 'package:sardry/features/chat/thread_list_view.dart';
import 'package:sardry/features/chat/thread_panel.dart';
import 'package:sardry/features/shell/member_list.dart';
import 'package:sardry/features/voice/audio_settings.dart';
import 'package:sardry/features/voice/broadcast_settings.dart';
import 'package:sardry/features/voice/ui/participant_grid.dart';
import 'package:sardry/features/voice/ui/stream_bottom_strip.dart';
import 'package:sardry/features/voice/ui/stream_selector_layout.dart';
import 'package:sardry/features/voice/ui/voice_chat_side_pane.dart';
import 'package:sardry/features/voice/ui/voice_room_controls.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../chat/composer_attachment_test_helpers.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _MockTimeline extends Mock implements Timeline {}

class _MockVoiceController extends Mock implements VoiceController {}

class _FixedAudioSettingsNotifier extends AudioSettingsNotifier {
  @override
  Future<AudioSettings> build() async => const AudioSettings();
}

class _FixedBroadcastSettingsNotifier extends BroadcastSettingsNotifier {
  @override
  Future<BroadcastSettings> build() async => const BroadcastSettings();
}

const _roomId = '!room:example.org';
const _otherRoomId = '!other:example.org';
const _rootId = r'$root';

const _voiceParticipant = VoiceParticipant(
  userId: '@alice:example.org',
  deviceId: 'DEV1',
  displayName: 'Alice',
);

List<VoiceParticipant> _voiceParticipants(int count) => [
  for (var i = 0; i < count; i++)
    VoiceParticipant(
      userId: '@user$i:example.org',
      deviceId: 'DEV$i',
      displayName: 'User $i',
    ),
];

VoiceVideoStream _voiceStream(int i) => VoiceVideoStream(
  streamId: '@user$i:example.org|DEV$i|screenShare',
  userId: '@user$i:example.org',
  deviceId: 'DEV$i',
  displayName: 'User $i',
  source: VoiceVideoSource.screenShare,
);

VoiceCallState _voiceCallState({
  required List<VoiceVideoStream> streams,
  Set<String> watched = const {},
  Set<String> minimized = const {},
  List<VoiceParticipant> participants = const [_voiceParticipant],
}) => VoiceCallState(
  roomId: _roomId,
  status: VoiceConnectionStatus.connected,
  participants: participants,
  videoStreams: streams,
  watchedStreamIds: watched,
  minimizedStreamIds: minimized,
);

class _Fixture {
  _Fixture() {
    client = _MockClient();
    room = _makeRoom(_roomId);
    otherRoom = _makeRoom(_otherRoomId);

    when(() => client.rooms).thenReturn(const <Room>[]);
    when(() => client.getRoomById(any())).thenAnswer((invocation) {
      final id = invocation.positionalArguments.first as RoomId;
      if (id == const RoomId(_roomId)) return room;
      if (id == const RoomId(_otherRoomId)) return otherRoom;
      return null;
    });
    when(() => client.userID).thenReturn(const UserId('@me:example.org'));
    when(() => client.encryptionEnabled).thenReturn(false);
    when(() => client.fetchOwnProfile()).thenAnswer(
      (_) async =>
          Profile(userId: const UserId('@me:example.org'), displayName: 'Me'),
    );
    when(
      () => client.getRelatingEventsWithRelType(
        any(),
        any(),
        any(),
        from: any(named: 'from'),
        limit: any(named: 'limit'),
        dir: any(named: 'dir'),
      ),
    ).thenAnswer((_) async => GetRelatingEventsWithRelTypeResponse(chunk: []));
    when(
      () => client.getThreadRoots(
        any(),
        include: any(named: 'include'),
        limit: any(named: 'limit'),
        from: any(named: 'from'),
      ),
    ).thenAnswer((_) async => GetThreadRootsResponse(chunk: const []));
  }

  late final _MockClient client;
  late final _MockRoom room;
  late final _MockRoom otherRoom;

  _MockRoom _makeRoom(String id) {
    final room = _MockRoom();
    final timeline = _MockTimeline();
    when(() => room.id).thenReturn(RoomId(id));
    when(() => room.client).thenReturn(client);
    when(() => room.membership).thenReturn(Membership.join);
    when(() => room.isSpace).thenReturn(false);
    when(() => room.isDirectChat).thenReturn(false);
    when(() => room.encrypted).thenReturn(false);
    when(() => room.topic).thenReturn('');
    when(() => room.getLocalizedDisplayname()).thenReturn('general');
    when(() => room.getState(EventTypes.RoomCreate)).thenReturn(null);
    when(() => room.canSendDefaultMessages).thenReturn(true);
    when(() => room.getParticipants()).thenReturn(const <User>[]);
    when(() => room.isUnread).thenReturn(false);
    when(() => room.hasNewMessages).thenReturn(false);
    when(() => room.notificationCount).thenReturn(0);
    when(() => room.highlightCount).thenReturn(0);
    when(() => room.lastEvent).thenReturn(null);
    when(() => room.getTimeline(onUpdate: any(named: 'onUpdate')))
        .thenAnswer((_) async => timeline);
    when(() => timeline.room).thenReturn(room);
    when(() => timeline.events).thenReturn(const <Event>[]);
    when(() => timeline.canRequestHistory).thenReturn(false);
    when(() => timeline.getEventById(any())).thenAnswer((_) async => null);
    return room;
  }
}

Future<ProviderContainer> _pumpShell(
  WidgetTester tester, {
  required _Fixture fixture,
  Size size = const Size(400, 800),
  bool prepareThread = false,
  MainView view = MainView.chat,
  VoiceCallState? callState,
  _MockVoiceController? voiceController,
  TargetPlatform? platform,
  bool isDesktopPlatform = false,
  bool settle = true,
}) async {
  final container = ProviderContainer(
    overrides: [
      clientProvider.overrideWithValue(fixture.client),
      syncTickProvider.overrideWithValue(const AsyncData(0)),
      isDesktopPlatformProvider.overrideWithValue(isDesktopPlatform),
      voiceCallStateProvider.overrideWith(
        (ref) => Stream.value(callState ?? const VoiceCallState()),
      ),
      roomVoiceParticipantsProvider(_roomId).overrideWith(
        (ref) => Stream.value(callState?.participants ?? const []),
      ),
      roomVoiceParticipantsProvider(_otherRoomId)
          .overrideWith((ref) => Stream.value(const <VoiceParticipant>[])),
      audioSettingsProvider.overrideWith(_FixedAudioSettingsNotifier.new),
      broadcastSettingsProvider.overrideWith(
        _FixedBroadcastSettingsNotifier.new,
      ),
      voiceCameraUiSupportedProvider.overrideWithValue(false),
      voiceScreenShareUiSupportedProvider.overrideWithValue(false),
      if (voiceController != null)
        voiceControllerProvider.overrideWithValue(voiceController),
      roomMembersProvider(_roomId).overrideWith((ref) async => const <User>[]),
      roomMembersProvider(_otherRoomId)
          .overrideWith((ref) async => const <User>[]),
      emojiCatalogProvider(_roomId).overrideWithValue(EmojiCatalog.empty),
      emojiCatalogProvider(_otherRoomId).overrideWithValue(EmojiCatalog.empty),
    ],
  );
  addTearDown(container.dispose);
  final nav = container.read(navProvider.notifier);
  nav.openRoom(_roomId, view: view);
  if (prepareThread) nav.openThread(_rootId);

  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final theme = buildAppTheme(AppBuiltinThemes.green.dark);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: platform == null ? theme : theme.copyWith(platform: platform),
        locale: const Locale('ja'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const ResponsiveShell(),
      ),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }
  return container;
}

Future<ProviderContainer> _pumpShellComponent(
  WidgetTester tester, {
  required Widget body,
  required Widget drawer,
  Widget? endDrawer,
  _MockVoiceController? voiceController,
  Size size = const Size(400, 800),
  TargetPlatform platform = TargetPlatform.android,
}) async {
  final container = ProviderContainer(
    overrides: [
      if (voiceController != null)
        voiceControllerProvider.overrideWithValue(voiceController),
    ],
  );
  addTearDown(container.dispose);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final theme = buildAppTheme(AppBuiltinThemes.green.dark);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: theme.copyWith(platform: platform),
        locale: const Locale('ja'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: MobileDrawerShell(
          drawerWidth: 336,
          endDrawerWidth: 320,
          drawer: drawer,
          endDrawer: endDrawer,
          body: Scaffold(body: body),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

MobileDrawerShellState _drawerShellState(WidgetTester tester) =>
    tester.state<MobileDrawerShellState>(find.byType(MobileDrawerShell).first);

Widget _testDrawer(String label) =>
    Drawer(width: 336, child: Center(child: Text(label)));

Widget _testEndDrawer(String label) =>
    Drawer(width: 320, child: Center(child: Text(label)));

void _stubVoiceController(_MockVoiceController controller) {
  when(() => controller.audioDevicesChanged)
      .thenAnswer((_) => const Stream<void>.empty());
  when(() => controller.inputLevelDb)
      .thenAnswer((_) => const Stream<double>.empty());
  when(() => controller.updateSettings(any())).thenAnswer((_) async {});
  when(() => controller.updateBroadcastSettings(any()))
      .thenAnswer((_) async {});
  when(() => controller.setCameraEnabled(any())).thenAnswer((_) async {});
  when(() => controller.switchCamera()).thenAnswer((_) async {});
  when(() => controller.videoTrackFor(any())).thenReturn(null);
  when(() => controller.watchStream(any())).thenAnswer((_) {});
  when(() => controller.unwatchStream(any())).thenAnswer((_) {});
  when(() => controller.minimizeStream(any())).thenAnswer((_) {});
  when(() => controller.setStreamAudioMuted(any(), any()))
      .thenAnswer((_) async {});
  when(() => controller.setStreamAudioVolume(any(), any()))
      .thenAnswer((_) async {});
  when(() => controller.leave()).thenAnswer((_) async {});
  when(() => controller.setMuted(any())).thenAnswer((_) async {});
  when(() => controller.setDeafened(any())).thenAnswer((_) async {});
  when(() => controller.setPttPressed(any())).thenAnswer((_) {});
}

ScrollPosition _horizontalScrollPosition(WidgetTester tester, Finder list) {
  final scrollable = find.descendant(
    of: list,
    matching: find.byType(Scrollable),
  );
  return tester.state<ScrollableState>(scrollable.first).position;
}

void main() {
  setUpAll(() {
    registerComposerTestFallbacks();
    registerFallbackValue(Direction.b);
    registerFallbackValue(Include.all);
    registerFallbackValue(const RoomId(_roomId));
    registerFallbackValue(0);
    registerFallbackValue(const AudioSettings());
    registerFallbackValue(const BroadcastSettings());
    registerFallbackValue(false);
    registerFallbackValue('');
    registerFallbackValue(0.0);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('モバイルでスレッドを開くと右ドロワーが開いてスレッドパネルを表示する', (tester) async {
    final fixture = _Fixture();
    final container = await _pumpShell(tester, fixture: fixture);

    expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);

    container.read(navProvider.notifier).openThread(_rootId);
    await tester.pumpAndSettle();

    expect(_drawerShellState(tester).isEndDrawerOpen, isTrue);
    expect(find.byType(ThreadPanel), findsOneWidget);
  });

  testWidgets('モバイルでスレッドを閉じると右ドロワーも閉じる', (tester) async {
    final fixture = _Fixture();
    final container = await _pumpShell(tester, fixture: fixture);
    container.read(navProvider.notifier).openThread(_rootId);
    await tester.pumpAndSettle();
    expect(_drawerShellState(tester).isEndDrawerOpen, isTrue);

    await tester.tap(
      find.byTooltip(lookupAppLocalizations(const Locale('ja')).commonClose),
    );
    await tester.pumpAndSettle();

    expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);
    expect(container.read(navProvider).threadRootId, isNull);
  });

  testWidgets('モバイルでスレッド一覧からスレッドを開くと右ドロワーが開き、閉じると一覧に戻る', (tester) async {
    final fixture = _Fixture();
    final container = await _pumpShell(tester, fixture: fixture);

    container.read(navProvider.notifier).toggleThreadList();
    await tester.pumpAndSettle();
    expect(container.read(navProvider).showThreadList, isTrue);
    expect(find.byType(ThreadListView), findsOneWidget);

    container.read(navProvider.notifier).openThread(_rootId);
    await tester.pumpAndSettle();
    expect(_drawerShellState(tester).isEndDrawerOpen, isTrue);
    expect(find.byType(ThreadPanel), findsOneWidget);

    _drawerShellState(tester).closeEndDrawer();
    await tester.pumpAndSettle();
    expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);
    expect(container.read(navProvider).threadRootId, isNull);
    expect(container.read(navProvider).showThreadList, isTrue);
    expect(find.byType(ThreadListView), findsOneWidget);
  });

  testWidgets('モバイルで右ドロワーをスワイプ等で閉じるとスレッド選択も解除される', (tester) async {
    final fixture = _Fixture();
    final container = await _pumpShell(tester, fixture: fixture);
    container.read(navProvider.notifier).openThread(_rootId);
    await tester.pumpAndSettle();
    expect(_drawerShellState(tester).isEndDrawerOpen, isTrue);

    _drawerShellState(tester).closeEndDrawer();
    await tester.pumpAndSettle();

    expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);
    expect(container.read(navProvider).threadRootId, isNull);
  });

  testWidgets('右ドロワーを半分以上閉じる方向へドラッグして戻すとスレッドは開いたままになる', (tester) async {
    final fixture = _Fixture();
    final container = await _pumpShell(tester, fixture: fixture);
    container.read(navProvider.notifier).openThread(_rootId);
    await tester.pumpAndSettle();
    expect(_drawerShellState(tester).isEndDrawerOpen, isTrue);

    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(RightColumn)),
    );
    await gesture.moveBy(const Offset(220, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(-220, 0));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(_drawerShellState(tester).isEndDrawerOpen, isTrue);
    expect(container.read(navProvider).threadRootId, _rootId);
    expect(find.byType(ThreadPanel), findsOneWidget);
  });

  testWidgets('初期表示で残ったスレッド状態を解除したあと、同じスレッドを開くとドロワーが開く', (tester) async {
    final fixture = _Fixture();
    final container = await _pumpShell(
      tester,
      fixture: fixture,
      prepareThread: true,
    );
    expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);
    expect(container.read(navProvider).threadRootId, isNull);

    container.read(navProvider.notifier).openThread(_rootId);
    await tester.pumpAndSettle();

    expect(_drawerShellState(tester).isEndDrawerOpen, isTrue);
    expect(container.read(navProvider).threadRootId, _rootId);
    expect(find.byType(ThreadPanel), findsOneWidget);
  });

  testWidgets('モバイルで別ルームへ切り替えるとスレッドドロワーを閉じる', (tester) async {
    final fixture = _Fixture();
    final container = await _pumpShell(tester, fixture: fixture);
    container.read(navProvider.notifier).openThread(_rootId);
    await tester.pumpAndSettle();
    expect(_drawerShellState(tester).isEndDrawerOpen, isTrue);

    container.read(navProvider.notifier).openRoom(_otherRoomId);
    await tester.pumpAndSettle();

    expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);
    expect(container.read(navProvider).threadRootId, isNull);
  });

  testWidgets('デスクトップではスレッドを右カラムにインライン表示しドロワーを開かない', (tester) async {
    final fixture = _Fixture();
    final container = await _pumpShell(
      tester,
      fixture: fixture,
      size: const Size(1200, 800),
    );

    container.read(navProvider.notifier).openThread(_rootId);
    await tester.pumpAndSettle();

    expect(find.byType(RightColumn), findsOneWidget);
    expect(find.byType(ThreadPanel), findsOneWidget);
    expect(find.byType(Drawer), findsNothing);
    expect(find.byType(MobileDrawerShell), findsNothing);
  });

  testWidgets(
    'モバイルの右ドロワーは threadPaneWidth が最大値 640px でもオーバーフローせず収まりハンドルを出さない',
    (tester) async {
      final fixture = _Fixture();
      final container = await _pumpShell(
        tester,
        fixture: fixture,
        size: const Size(400, 800),
      );
      container
          .read(navProvider.notifier)
          .setThreadPaneWidth(MvSize.threadPaneMax);
      container.read(navProvider.notifier).openThread(_rootId);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(_drawerShellState(tester).isEndDrawerOpen, isTrue);
      expect(find.byType(ThreadPanel), findsOneWidget);
      expect(
        find.byKey(const ValueKey('thread-pane-resize-handle')),
        findsNothing,
      );
      final rightColumnRect = tester.getRect(find.byType(RightColumn));
      expect(rightColumnRect.width, lessThanOrEqualTo(320.0));
    },
  );

  testWidgets('デスクトップ最小幅 1000px でも threadPaneWidth がクランプされメイン領域が潰れない', (
    tester,
  ) async {
    final fixture = _Fixture();
    final container = await _pumpShell(
      tester,
      fixture: fixture,
      size: const Size(1000, 800),
    );
    container
        .read(navProvider.notifier)
        .setThreadPaneWidth(MvSize.threadPaneMax);
    container.read(navProvider.notifier).openThread(_rootId);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(ThreadPanel), findsOneWidget);
    expect(
      find.byKey(const ValueKey('thread-pane-resize-handle')),
      findsOneWidget,
    );
    final rightColumnRect = tester.getRect(find.byType(RightColumn));
    // 1000 - padding(16) - spaceRail(74) - gap(8) - roomSidebar(240) - gap(8) - chatMainMin(360) = 294
    // (handle 8 + pane 286)
    expect(rightColumnRect.width, lessThanOrEqualTo(294.5));
  });

  group('横スクロール領域とドロワースワイプの競合', () {
    testWidgets('StreamSelectorLayout 上の左右ドラッグはドロワーを開かず横スクロールする', (
      tester,
    ) async {
      final fixture = _Fixture();
      final voice = _MockVoiceController();
      _stubVoiceController(voice);
      final streams = [for (var i = 0; i < 4; i++) _voiceStream(i)];
      await _pumpShell(
        tester,
        fixture: fixture,
        view: MainView.voice,
        callState: _voiceCallState(streams: streams),
        voiceController: voice,
      );

      expect(find.byType(StreamSelectorLayout), findsOneWidget);
      final list = find.descendant(
        of: find.byType(StreamSelectorLayout),
        matching: find.byType(ListView),
      );
      expect(list, findsOneWidget);
      final rect = tester.getRect(list);
      final position = _horizontalScrollPosition(tester, list);
      final leftStart = Offset(rect.left + rect.width * 0.2, rect.center.dy);
      final rightStart = Offset(rect.left + rect.width * 0.8, rect.center.dy);
      expect(position.pixels, 0);

      await tester.dragFrom(leftStart, const Offset(120, 0));
      await tester.pumpAndSettle();
      expect(_drawerShellState(tester).isDrawerOpen, isFalse);
      expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);
      expect(position.pixels, 0);

      await tester.dragFrom(rightStart, const Offset(-120, 0));
      await tester.pumpAndSettle();
      expect(_drawerShellState(tester).isDrawerOpen, isFalse);
      expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);
      final firstScroll = position.pixels;
      expect(firstScroll, greaterThan(0));

      await tester.dragFrom(leftStart, const Offset(-80, 0));
      await tester.pumpAndSettle();
      expect(_drawerShellState(tester).isDrawerOpen, isFalse);
      expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);
      final secondScroll = position.pixels;
      expect(secondScroll, greaterThan(firstScroll));

      await tester.dragFrom(rightStart, const Offset(80, 0));
      await tester.pumpAndSettle();
      expect(_drawerShellState(tester).isDrawerOpen, isFalse);
      expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);
      expect(position.pixels, lessThan(secondScroll));
    });

    testWidgets('StreamBottomStrip 上の左右ドラッグはドロワーを開かず横スクロールする', (tester) async {
      final fixture = _Fixture();
      final voice = _MockVoiceController();
      _stubVoiceController(voice);
      final streams = [for (var i = 0; i < 4; i++) _voiceStream(i)];
      await _pumpShell(
        tester,
        fixture: fixture,
        view: MainView.voice,
        callState: _voiceCallState(
          streams: streams,
          watched: {streams.first.streamId},
          participants: _voiceParticipants(4),
        ),
        voiceController: voice,
        settle: false,
      );

      expect(find.byType(StreamBottomStrip), findsOneWidget);
      final list = find.descendant(
        of: find.byType(StreamBottomStrip),
        matching: find.byType(ListView),
      );
      expect(list, findsOneWidget);
      final rect = tester.getRect(list);
      final position = _horizontalScrollPosition(tester, list);
      final leftStart = Offset(rect.left + rect.width * 0.2, rect.center.dy);
      final rightStart = Offset(rect.left + rect.width * 0.8, rect.center.dy);
      expect(position.pixels, 0);

      // 配信プレビューの読み込みスピナーが回り続けるため pumpAndSettle は使わない。
      Future<void> settleFrames() async {
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 500));
      }

      await tester.dragFrom(leftStart, const Offset(120, 0));
      await settleFrames();
      expect(_drawerShellState(tester).isDrawerOpen, isFalse);
      expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);
      expect(position.pixels, 0);

      await tester.dragFrom(rightStart, const Offset(-120, 0));
      await settleFrames();
      expect(_drawerShellState(tester).isDrawerOpen, isFalse);
      expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);
      final firstScroll = position.pixels;
      expect(firstScroll, greaterThan(0));

      await tester.dragFrom(leftStart, const Offset(-80, 0));
      await settleFrames();
      expect(_drawerShellState(tester).isDrawerOpen, isFalse);
      expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);
      final secondScroll = position.pixels;
      expect(secondScroll, greaterThan(firstScroll));

      await tester.dragFrom(rightStart, const Offset(80, 0));
      await settleFrames();
      expect(_drawerShellState(tester).isDrawerOpen, isFalse);
      expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);
      expect(position.pixels, lessThan(secondScroll));
    });

    testWidgets('PendingAttachmentStrip 上のドラッグはドロワーを開かず横スクロールする', (
      tester,
    ) async {
      final files = [
        for (var i = 0; i < 6; i++)
          PendingFile('file$i.txt', Uint8List.fromList(const [])),
      ];
      await _pumpShellComponent(
        tester,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PendingAttachmentStrip(files: files, onRemove: (_) {}),
            const Expanded(child: SizedBox()),
          ],
        ),
        drawer: _testDrawer('left'),
        endDrawer: _testEndDrawer('right'),
      );

      final strip = find.byType(PendingAttachmentStrip);
      final rect = tester.getRect(strip);
      final position = _horizontalScrollPosition(tester, strip);
      final leftStart = Offset(rect.left + rect.width * 0.2, rect.center.dy);
      final rightStart = Offset(rect.left + rect.width * 0.8, rect.center.dy);
      expect(position.pixels, 0);

      await tester.dragFrom(rightStart, const Offset(-150, 0));
      await tester.pumpAndSettle();
      expect(_drawerShellState(tester).isDrawerOpen, isFalse);
      expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);
      final firstScroll = position.pixels;
      expect(firstScroll, greaterThan(0));

      await tester.dragFrom(leftStart, const Offset(80, 0));
      await tester.pumpAndSettle();
      expect(_drawerShellState(tester).isDrawerOpen, isFalse);
      expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);
      expect(position.pixels, lessThan(firstScroll));
    });

    testWidgets('横スクロール領域外では左右の開始位置からスワイプしてドロワーを開閉できる', (tester) async {
      final fixture = _Fixture();
      await _pumpShell(tester, fixture: fixture);
      expect(_drawerShellState(tester).isDrawerOpen, isFalse);
      expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);

      // 画面右寄りから右スワイプで左ドロワーを開く。
      await tester.dragFrom(const Offset(250, 350), const Offset(220, 0));
      await tester.pumpAndSettle();
      expect(_drawerShellState(tester).isDrawerOpen, isTrue);
      expect(find.byType(Drawer), findsOneWidget);

      // 逆方向へスワイプして閉じる。
      await tester.dragFrom(const Offset(150, 350), const Offset(-220, 0));
      await tester.pumpAndSettle();
      expect(_drawerShellState(tester).isDrawerOpen, isFalse);

      // 画面左寄りから左スワイプで右ドロワーを開く。
      await tester.dragFrom(const Offset(100, 350), const Offset(-220, 0));
      await tester.pumpAndSettle();
      expect(_drawerShellState(tester).isEndDrawerOpen, isTrue);
      expect(find.byType(RightColumn), findsOneWidget);

      // 逆方向へスワイプして閉じる。
      await tester.dragFrom(const Offset(150, 350), const Offset(220, 0));
      await tester.pumpAndSettle();
      expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);
    });

    testWidgets('右ドロワーはスクリムタップと maybePop で閉じられる', (tester) async {
      final fixture = _Fixture();
      await _pumpShell(tester, fixture: fixture);

      _drawerShellState(tester).openEndDrawer();
      await tester.pumpAndSettle();
      expect(_drawerShellState(tester).isEndDrawerOpen, isTrue);
      await tester.tapAt(const Offset(20, 350));
      await tester.pumpAndSettle();
      expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);

      _drawerShellState(tester).openEndDrawer();
      await tester.pumpAndSettle();
      expect(_drawerShellState(tester).isEndDrawerOpen, isTrue);
      final navigator = tester.state<NavigatorState>(
        find.byType(Navigator).first,
      );
      final popped = await navigator.maybePop();
      await tester.pumpAndSettle();
      expect(popped, isTrue);
      expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);
    });

    testWidgets('ボイス画面のヘッダーと参加者グリッドからスワイプしてドロワーを開ける', (tester) async {
      final fixture = _Fixture();
      final voice = _MockVoiceController();
      _stubVoiceController(voice);
      await _pumpShell(
        tester,
        fixture: fixture,
        view: MainView.voice,
        callState: _voiceCallState(streams: const []),
        voiceController: voice,
      );
      expect(find.byType(ParticipantGrid), findsOneWidget);

      await tester.dragFrom(const Offset(150, 36), const Offset(220, 0));
      await tester.pumpAndSettle();
      expect(_drawerShellState(tester).isDrawerOpen, isTrue);
      await tester.dragFrom(const Offset(100, 350), const Offset(-220, 0));
      await tester.pumpAndSettle();
      expect(_drawerShellState(tester).isDrawerOpen, isFalse);

      final gridRect = tester.getRect(find.byType(ParticipantGrid));
      await tester.dragFrom(
        Offset(gridRect.right - 40, gridRect.center.dy),
        const Offset(-220, 0),
      );
      await tester.pumpAndSettle();
      expect(_drawerShellState(tester).isEndDrawerOpen, isTrue);
    });

    testWidgets('デスクトッププラットフォームでは横ドラッグで開かずボタン操作でのみ開閉できる', (tester) async {
      final fixture = _Fixture();
      await _pumpShell(
        tester,
        fixture: fixture,
        platform: TargetPlatform.linux,
        isDesktopPlatform: true,
      );
      expect(_drawerShellState(tester).isDrawerOpen, isFalse);

      await tester.dragFrom(const Offset(250, 350), const Offset(220, 0));
      await tester.pumpAndSettle();
      expect(_drawerShellState(tester).isDrawerOpen, isFalse);
      await tester.dragFrom(const Offset(100, 350), const Offset(-180, 0));
      await tester.pumpAndSettle();
      expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);

      await tester.tap(find.byIcon(Icons.menu));
      await tester.pumpAndSettle();
      expect(_drawerShellState(tester).isDrawerOpen, isTrue);
      await tester.tapAt(const Offset(380, 350));
      await tester.pumpAndSettle();
      expect(_drawerShellState(tester).isDrawerOpen, isFalse);

      final l10n = lookupAppLocalizations(const Locale('ja'));
      await tester.tap(find.byTooltip(l10n.chatMembers));
      await tester.pumpAndSettle();
      expect(_drawerShellState(tester).isEndDrawerOpen, isTrue);
      await tester.tapAt(const Offset(20, 350));
      await tester.pumpAndSettle();
      expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);
    });

    testWidgets('endDrawer が途中で null になると即座に閉じてヒストリーエントリも外す', (tester) async {
      final showEnd = ValueNotifier(true);
      addTearDown(showEnd.dispose);
      var dismissed = 0;
      final container = ProviderContainer();
      addTearDown(container.dispose);
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final theme = buildAppTheme(AppBuiltinThemes.green.dark);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: theme,
            locale: const Locale('ja'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: ValueListenableBuilder<bool>(
              valueListenable: showEnd,
              builder: (context, show, _) => MobileDrawerShell(
                drawerWidth: 336,
                endDrawerWidth: 320,
                drawer: _testDrawer('left'),
                endDrawer: show ? _testEndDrawer('right') : null,
                onEndDrawerDismissed: () => dismissed++,
                body: const Scaffold(body: SizedBox.expand()),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      _drawerShellState(tester).openEndDrawer();
      await tester.pumpAndSettle();
      expect(_drawerShellState(tester).isEndDrawerOpen, isTrue);

      showEnd.value = false;
      await tester.pump();
      expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);
      expect(find.text('right'), findsNothing);
      await tester.pumpAndSettle();
      expect(dismissed, 1);

      final navigator = tester.state<NavigatorState>(
        find.byType(Navigator).first,
      );
      expect(await navigator.maybePop(), isFalse);
    });

    testWidgets('PttButton を長押ししながら横にドラッグしてもドロワーが開かず押下状態が維持される', (
      tester,
    ) async {
      final controller = _MockVoiceController();
      when(() => controller.setPttPressed(any())).thenAnswer((_) {});
      await _pumpShellComponent(
        tester,
        body: const Center(
          child: SizedBox(width: 360, child: PttButton(pressed: false)),
        ),
        drawer: _testDrawer('left'),
        endDrawer: _testEndDrawer('right'),
        voiceController: controller,
      );

      final rect = tester.getRect(find.byType(PttButton));
      final gesture = await tester.startGesture(rect.center);
      await tester.pump();
      verify(() => controller.setPttPressed(true)).called(1);

      await gesture.moveBy(const Offset(120, 0));
      await tester.pump();
      await gesture.moveBy(const Offset(-80, 0));
      await tester.pump();
      verifyNever(() => controller.setPttPressed(false));
      expect(_drawerShellState(tester).isDrawerOpen, isFalse);
      expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);

      await gesture.up();
      await tester.pumpAndSettle();
      verify(() => controller.setPttPressed(false)).called(1);
      expect(_drawerShellState(tester).isDrawerOpen, isFalse);
      expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);
    });

    testWidgets('片側のドロワーが開いているときに反対側を開くと切り替わる', (tester) async {
      final fixture = _Fixture();
      await _pumpShell(tester, fixture: fixture);

      _drawerShellState(tester).openDrawer();
      await tester.pumpAndSettle();
      expect(_drawerShellState(tester).isDrawerOpen, isTrue);
      expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);

      _drawerShellState(tester).openEndDrawer();
      await tester.pumpAndSettle();
      expect(_drawerShellState(tester).isDrawerOpen, isFalse);
      expect(_drawerShellState(tester).isEndDrawerOpen, isTrue);

      _drawerShellState(tester).openDrawer();
      await tester.pumpAndSettle();
      expect(_drawerShellState(tester).isDrawerOpen, isTrue);
      expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);
    });

    testWidgets('StreamSelectorLayout で配信が 1 本のみでスクロール不要な場合はドロワースワイプが通る', (
      tester,
    ) async {
      final fixture = _Fixture();
      final voice = _MockVoiceController();
      _stubVoiceController(voice);
      await _pumpShell(
        tester,
        fixture: fixture,
        view: MainView.voice,
        callState: _voiceCallState(streams: [_voiceStream(0)]),
        voiceController: voice,
      );

      final list = find.descendant(
        of: find.byType(StreamSelectorLayout),
        matching: find.byType(ListView),
      );
      final position = _horizontalScrollPosition(tester, list);
      expect(position.maxScrollExtent, 0);
      final rect = tester.getRect(list);

      await tester.dragFrom(rect.center, const Offset(220, 0));
      await tester.pumpAndSettle();
      expect(_drawerShellState(tester).isDrawerOpen, isTrue);
    });
  });

  group('コンポーザの下書きと添付の保持', () {
    testWidgets('詳細入力画面を開いたまま幅 1000px を跨いでリサイズしても下書きと添付が簡易入力に残る', (
      tester,
    ) async {
      final fixture = _Fixture();
      final container = await _pumpShell(
        tester,
        fixture: fixture,
        size: const Size(1200, 800),
        isDesktopPlatform: true,
        platform: TargetPlatform.linux,
      );

      await tester.enterText(
        find.byKey(const Key('composer.input')),
        'リサイズ前の下書き',
      );
      await tester.pump();
      container.read(composerUiProvider(_roomId).notifier).addPendingFiles([
        PendingFile('note.txt', Uint8List.fromList([1, 2])),
      ]);
      await tester.pump();

      await tester.tap(find.byKey(const Key('composer.expand')));
      await tester.pumpAndSettle();
      expect(find.byType(DetailedComposerView), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('detailedComposer.input')),
        '詳細入力で編集した下書き',
      );
      await tester.pump();

      // 1000px 未満へリサイズするとシェルが差し替わり詳細画面は閉じるが、
      // 下書きと添付は簡易入力側に残る。
      tester.view.physicalSize = const Size(800, 800);
      await tester.pumpAndSettle();

      expect(find.byType(DetailedComposerView), findsNothing);
      final tf = tester.widget<TextField>(
        find.byKey(const Key('composer.input')),
      );
      expect(tf.controller!.text, '詳細入力で編集した下書き');
      expect(tf.focusNode!.hasFocus, isTrue);
      expect(find.byType(PendingAttachmentStrip), findsOneWidget);
      expect(
        container.read(composerUiProvider(_roomId)).pending.single.name,
        'note.txt',
      );

      // 1000px 以上へ戻す方向でも同様に、詳細画面だけ閉じて下書きと添付が残る。
      await tester.tap(find.byKey(const Key('composer.expand')));
      await tester.pumpAndSettle();
      expect(find.byType(DetailedComposerView), findsOneWidget);
      tester.view.physicalSize = const Size(1200, 800);
      await tester.pumpAndSettle();

      expect(find.byType(DetailedComposerView), findsNothing);
      final restoredTf = tester.widget<TextField>(
        find.byKey(const Key('composer.input')),
      );
      expect(restoredTf.controller!.text, '詳細入力で編集した下書き');
      expect(find.byType(PendingAttachmentStrip), findsOneWidget);
    });

    testWidgets('スレッドを開いたまま幅 1000px を跨いでリサイズしても下書きと添付が残る', (tester) async {
      final fixture = _Fixture();
      final container = await _pumpShell(
        tester,
        fixture: fixture,
        size: const Size(1400, 800),
        isDesktopPlatform: true,
        platform: TargetPlatform.linux,
      );
      final threadKey = composerKey(_roomId, _rootId);
      container.read(navProvider.notifier).openThread(_rootId);
      await tester.pumpAndSettle();
      expect(find.byType(ThreadPanel), findsOneWidget);

      Finder threadFinder(Finder matching) =>
          find.descendant(of: find.byType(ThreadPanel), matching: matching);
      final threadInput = threadFinder(find.byKey(const Key('composer.input')));
      await tester.enterText(threadInput, 'スレッドの下書き');
      await tester.pump();
      container.read(composerUiProvider(threadKey).notifier).addPendingFiles([
        PendingFile('thread.txt', Uint8List.fromList([1, 2])),
      ]);
      await tester.pump();
      expect(threadFinder(find.byType(PendingAttachmentStrip)), findsOneWidget);

      // モバイル化するとスレッドは閉じるが、下書きと添付はスレッドキーで保持される。
      tester.view.physicalSize = const Size(800, 800);
      await tester.pumpAndSettle();
      expect(container.read(navProvider).threadRootId, isNull);

      container.read(navProvider.notifier).openThread(_rootId);
      await tester.pumpAndSettle();
      expect(find.byType(ThreadPanel), findsOneWidget);
      final reopenedInput = threadFinder(
        find.byKey(const Key('composer.input')),
      );
      expect(
        tester.widget<TextField>(reopenedInput).controller!.text,
        'スレッドの下書き',
      );
      expect(threadFinder(find.byType(PendingAttachmentStrip)), findsOneWidget);
      expect(
        container.read(composerUiProvider(threadKey)).pending.single.name,
        'thread.txt',
      );
    });

    testWidgets('スレッドを開いた状態で別ルームへ切り替えて戻るとスレッドの下書きと添付は残らない', (tester) async {
      final fixture = _Fixture();
      final container = await _pumpShell(
        tester,
        fixture: fixture,
        size: const Size(1400, 800),
        isDesktopPlatform: true,
        platform: TargetPlatform.linux,
      );
      final threadKey = composerKey(_roomId, _rootId);
      container.read(navProvider.notifier).openThread(_rootId);
      await tester.pumpAndSettle();
      expect(find.byType(ThreadPanel), findsOneWidget);

      Finder threadFinder(Finder matching) =>
          find.descendant(of: find.byType(ThreadPanel), matching: matching);
      await tester.enterText(
        threadFinder(find.byKey(const Key('composer.input'))),
        '破棄するスレッドの下書き',
      );
      await tester.pump();
      container.read(composerUiProvider(threadKey).notifier).addPendingFiles([
        PendingFile('discard-thread.txt', Uint8List.fromList([1])),
      ]);
      await tester.pump();

      container.read(navProvider.notifier).openRoom(_otherRoomId);
      await tester.pumpAndSettle();
      container.read(navProvider.notifier).openRoom(_roomId);
      await tester.pumpAndSettle();
      container.read(navProvider.notifier).openThread(_rootId);
      await tester.pumpAndSettle();
      expect(find.byType(ThreadPanel), findsOneWidget);

      final reopenedInput = threadFinder(
        find.byKey(const Key('composer.input')),
      );
      expect(tester.widget<TextField>(reopenedInput).controller!.text, isEmpty);
      expect(threadFinder(find.byType(PendingAttachmentStrip)), findsNothing);
      expect(container.read(composerUiProvider(threadKey)).pending, isEmpty);
    });

    testWidgets('下書きがあってもダイアログ表示中のリサイズでダイアログ側のフォーカスを奪わない', (tester) async {
      final fixture = _Fixture();
      await _pumpShell(
        tester,
        fixture: fixture,
        size: const Size(1200, 800),
        isDesktopPlatform: true,
        platform: TargetPlatform.linux,
      );
      await tester.enterText(
        find.byKey(const Key('composer.input')),
        'ダイアログを開く前の下書き',
      );
      await tester.pump();

      final dialogFocus = FocusNode();
      addTearDown(dialogFocus.dispose);
      unawaited(
        showDialog<void>(
          context: tester.element(find.byType(ResponsiveShell)),
          builder: (_) => AlertDialog(
            content: TextField(
              key: const Key('dialog.input'),
              focusNode: dialogFocus,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('dialog.input')));
      await tester.pump();
      expect(dialogFocus.hasFocus, isTrue);

      tester.view.physicalSize = const Size(800, 800);
      await tester.pumpAndSettle();

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(dialogFocus.hasFocus, isTrue);
      final composerTf = tester.widget<TextField>(
        find.byKey(const Key('composer.input')),
      );
      expect(composerTf.focusNode!.hasFocus, isFalse);
    });

    testWidgets('送信中に幅 1000px を跨いでリサイズしても送信が継続し、完了後に送信ボタンが再度有効になる', (
      tester,
    ) async {
      final fixture = _Fixture();
      final completer = Completer<EventId?>();
      when(
        () => fixture.room.sendTextEvent(
          any(),
          inReplyTo: any(named: 'inReplyTo'),
          editEventId: any(named: 'editEventId'),
          threadRootEventId: any(named: 'threadRootEventId'),
          threadLastEventId: any(named: 'threadLastEventId'),
        ),
      ).thenAnswer((_) => completer.future);
      final container = await _pumpShell(
        tester,
        fixture: fixture,
        size: const Size(1200, 800),
        isDesktopPlatform: true,
        platform: TargetPlatform.linux,
      );

      await tester.enterText(
        find.byKey(const Key('composer.input')),
        '送信中に残す本文',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('composer.send')));
      await tester.pump();
      expect(container.read(composerUiProvider(_roomId)).sending, isTrue);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('composer.send')))
            .onPressed,
        isNull,
      );

      tester.view.physicalSize = const Size(800, 800);
      await tester.pumpAndSettle();

      expect(container.read(composerUiProvider(_roomId)).sending, isTrue);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('composer.send')))
            .onPressed,
        isNull,
      );

      completer.complete(const EventId(r'$sent'));
      await tester.pumpAndSettle();

      expect(container.read(composerUiProvider(_roomId)).sending, isFalse);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('composer.send')))
            .onPressed,
        isNotNull,
      );
      verify(
        () => fixture.room.sendTextEvent(
          '送信中に残す本文',
          inReplyTo: any(named: 'inReplyTo'),
          editEventId: any(named: 'editEventId'),
          threadRootEventId: any(named: 'threadRootEventId'),
          threadLastEventId: any(named: 'threadLastEventId'),
        ),
      ).called(1);
    });

    testWidgets('送信中にリサイズして失敗すると新しい Composer に本文と添付が復元される', (tester) async {
      final fixture = _Fixture();
      final completer = Completer<EventId?>();
      var fileSendCalls = 0;
      when(
        () => fixture.room.sendFileEvent(
          any(),
          threadRootEventId: any(named: 'threadRootEventId'),
          threadLastEventId: any(named: 'threadLastEventId'),
        ),
      ).thenAnswer((_) {
        fileSendCalls++;
        return completer.future;
      });
      final container = await _pumpShell(
        tester,
        fixture: fixture,
        size: const Size(1200, 800),
        isDesktopPlatform: true,
        platform: TargetPlatform.linux,
      );

      await tester.enterText(
        find.byKey(const Key('composer.input')),
        '失敗で復元する本文',
      );
      await tester.pump();
      container.read(composerUiProvider(_roomId).notifier).addPendingFiles([
        PendingFile('restore.txt', Uint8List.fromList([1, 2])),
      ]);
      await tester.pump();
      expect(find.byType(PendingAttachmentStrip), findsOneWidget);

      await tester.tap(find.byKey(const Key('composer.send')));
      await waitForPump(
        tester,
        () => fileSendCalls > 0,
        reason: 'sendFileEvent call',
      );
      expect(container.read(composerUiProvider(_roomId)).sending, isTrue);
      expect(container.read(composerUiProvider(_roomId)).pending, isEmpty);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('composer.input')))
            .controller!
            .text,
        isEmpty,
      );

      tester.view.physicalSize = const Size(800, 800);
      await tester.pumpAndSettle();
      expect(container.read(composerUiProvider(_roomId)).sending, isTrue);

      completer.completeError(Exception('upload failed'));
      await tester.pumpAndSettle();

      expect(container.read(composerUiProvider(_roomId)).sending, isFalse);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('composer.input')))
            .controller!
            .text,
        '失敗で復元する本文',
      );
      expect(find.byType(PendingAttachmentStrip), findsOneWidget);
      expect(
        container.read(composerUiProvider(_roomId)).pending.single.name,
        'restore.txt',
      );
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('composer.send')))
            .onPressed,
        isNotNull,
      );
    });

    testWidgets('別ルームへ切り替えて戻ると下書きと添付は残らない', (tester) async {
      final fixture = _Fixture();
      final container = await _pumpShell(
        tester,
        fixture: fixture,
        size: const Size(1200, 800),
        isDesktopPlatform: true,
        platform: TargetPlatform.linux,
      );

      await tester.enterText(
        find.byKey(const Key('composer.input')),
        'ルーム切替で破棄する下書き',
      );
      await tester.pump();
      container.read(composerUiProvider(_roomId).notifier).addPendingFiles([
        PendingFile('discard.txt', Uint8List.fromList([1])),
      ]);
      await tester.pump();
      expect(find.byType(PendingAttachmentStrip), findsOneWidget);

      container.read(navProvider.notifier).openRoom(_otherRoomId);
      await tester.pumpAndSettle();
      container.read(navProvider.notifier).openRoom(_roomId);
      await tester.pumpAndSettle();

      final tf = tester.widget<TextField>(
        find.byKey(const Key('composer.input')),
      );
      expect(tf.controller!.text, isEmpty);
      expect(find.byType(PendingAttachmentStrip), findsNothing);
      expect(container.read(composerUiProvider(_roomId)).pending, isEmpty);
    });

    testWidgets('ルーム離脱して戻った後の旧送信は追加送信されず、再訪後の新しい送信状態も壊さない', (tester) async {
      final fixture = _Fixture();
      final oldFileCompleter = Completer<EventId?>();
      final newTextCompleter = Completer<EventId?>();
      var fileSendCalls = 0;
      final sentTexts = <String>[];
      when(
        () => fixture.room.sendFileEvent(
          any(),
          threadRootEventId: any(named: 'threadRootEventId'),
          threadLastEventId: any(named: 'threadLastEventId'),
        ),
      ).thenAnswer((_) {
        fileSendCalls++;
        if (fileSendCalls == 1) return oldFileCompleter.future;
        return Future.value(const EventId(r'$unexpectedFile'));
      });
      when(
        () => fixture.room.sendTextEvent(
          any(),
          inReplyTo: any(named: 'inReplyTo'),
          editEventId: any(named: 'editEventId'),
          threadRootEventId: any(named: 'threadRootEventId'),
          threadLastEventId: any(named: 'threadLastEventId'),
        ),
      ).thenAnswer((invocation) {
        sentTexts.add(invocation.positionalArguments.first as String);
        return newTextCompleter.future;
      });
      final container = await _pumpShell(
        tester,
        fixture: fixture,
        size: const Size(1200, 800),
        isDesktopPlatform: true,
        platform: TargetPlatform.linux,
      );

      await tester.enterText(find.byKey(const Key('composer.input')), '旧本文');
      await tester.pump();
      container.read(composerUiProvider(_roomId).notifier).addPendingFiles([
        PendingFile('old1.txt', Uint8List.fromList([1])),
        PendingFile('old2.txt', Uint8List.fromList([2])),
      ]);
      await tester.pump();
      await tester.tap(find.byKey(const Key('composer.send')));
      await waitForPump(
        tester,
        () => fileSendCalls > 0,
        reason: 'old sendFileEvent',
      );
      expect(container.read(composerUiProvider(_roomId)).sending, isTrue);

      // ルーム B へ移動して A へ戻る。
      container.read(navProvider.notifier).openRoom(_otherRoomId);
      await tester.pumpAndSettle();
      container.read(navProvider.notifier).openRoom(_roomId);
      await tester.pumpAndSettle();
      expect(container.read(composerUiProvider(_roomId)).sending, isFalse);

      // 再訪後のルーム A で新しい送信を開始して保留する。
      await tester.enterText(find.byKey(const Key('composer.input')), '新しい送信');
      await tester.pump();
      await tester.tap(find.byKey(const Key('composer.send')));
      await tester.pump();
      expect(sentTexts, ['新しい送信']);
      expect(container.read(composerUiProvider(_roomId)).sending, isTrue);

      // 旧送信を完了させても、残りファイル・本文は送信されず、新しい送信の
      // sending も false に戻されない。
      oldFileCompleter.complete(const EventId(r'$old'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(fileSendCalls, 1);
      expect(sentTexts, ['新しい送信']);
      expect(container.read(composerUiProvider(_roomId)).sending, isTrue);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('composer.send')))
            .onPressed,
        isNull,
      );

      newTextCompleter.complete(const EventId(r'$new'));
      await tester.pumpAndSettle();
      expect(container.read(composerUiProvider(_roomId)).sending, isFalse);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('composer.send')))
            .onPressed,
        isNotNull,
      );
      expect(sentTexts, ['新しい送信']);
    });

    testWidgets('ルーム離脱して戻った後の旧送信失敗は再訪後のルーム A の状態を壊さず例外も出ない', (tester) async {
      final fixture = _Fixture();
      final oldFileCompleter = Completer<EventId?>();
      var fileSendCalls = 0;
      when(
        () => fixture.room.sendFileEvent(
          any(),
          threadRootEventId: any(named: 'threadRootEventId'),
          threadLastEventId: any(named: 'threadLastEventId'),
        ),
      ).thenAnswer((_) {
        fileSendCalls++;
        return oldFileCompleter.future;
      });
      when(
        () => fixture.room.sendTextEvent(
          any(),
          inReplyTo: any(named: 'inReplyTo'),
          editEventId: any(named: 'editEventId'),
          threadRootEventId: any(named: 'threadRootEventId'),
          threadLastEventId: any(named: 'threadLastEventId'),
        ),
      ).thenAnswer((_) async => const EventId(r'$unexpectedText'));
      final container = await _pumpShell(
        tester,
        fixture: fixture,
        size: const Size(1200, 800),
        isDesktopPlatform: true,
        platform: TargetPlatform.linux,
      );

      await tester.enterText(find.byKey(const Key('composer.input')), '旧失敗本文');
      await tester.pump();
      container.read(composerUiProvider(_roomId).notifier).addPendingFiles([
        PendingFile('old-fail.txt', Uint8List.fromList([1])),
      ]);
      await tester.pump();
      await tester.tap(find.byKey(const Key('composer.send')));
      await waitForPump(
        tester,
        () => fileSendCalls > 0,
        reason: 'old sendFileEvent',
      );

      container.read(navProvider.notifier).openRoom(_otherRoomId);
      await tester.pumpAndSettle();
      container.read(navProvider.notifier).openRoom(_roomId);
      await tester.pumpAndSettle();

      final replyUser = MockUser();
      when(() => replyUser.calcDisplayname()).thenReturn('Alice');
      final replyEvent = MockEvent();
      when(() => replyEvent.senderFromMemoryOrFallback).thenReturn(replyUser);

      await tester.enterText(
        find.byKey(const Key('composer.input')),
        '再訪後の下書き',
      );
      await tester.pump();
      container.read(composerUiProvider(_roomId).notifier).addPendingFiles([
        PendingFile('new.txt', Uint8List.fromList([2])),
      ]);
      container
          .read(composerTargetProvider(_roomId).notifier)
          .reply(replyEvent);
      await tester.pump();

      oldFileCompleter.completeError(Exception('old send failed'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(container.read(composerUiProvider(_roomId)).sending, isFalse);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('composer.input')))
            .controller!
            .text,
        '再訪後の下書き',
      );
      expect(find.byType(PendingAttachmentStrip), findsOneWidget);
      expect(
        container.read(composerUiProvider(_roomId)).pending.map((f) => f.name),
        ['new.txt'],
      );
      final target = container.read(composerTargetProvider(_roomId));
      expect(target.replyTo, replyEvent);
      expect(target.editing, isNull);
      expect(fileSendCalls, 1);
      verifyNever(
        () => fixture.room.sendTextEvent(
          any(),
          inReplyTo: any(named: 'inReplyTo'),
          editEventId: any(named: 'editEventId'),
          threadRootEventId: any(named: 'threadRootEventId'),
          threadLastEventId: any(named: 'threadLastEventId'),
        ),
      );
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('composer.send')))
            .onPressed,
        isNotNull,
      );
    });
  });

  group('ボイス画面のメンバー一覧トグル', () {
    testWidgets('デスクトップのボイス画面ではヘッダーのボタンで右カラムを開閉できる', (tester) async {
      final fixture = _Fixture();
      final voice = _MockVoiceController();
      _stubVoiceController(voice);
      await _pumpShell(
        tester,
        fixture: fixture,
        size: const Size(1200, 800),
        view: MainView.voice,
        voiceController: voice,
        isDesktopPlatform: true,
        platform: TargetPlatform.linux,
      );
      final l10n = lookupAppLocalizations(const Locale('ja'));

      expect(find.byType(MembersToggle), findsOneWidget);
      // テキストチャットのメンバー一覧の開閉状態を継承して初期表示では開いている。
      expect(find.byType(RightColumn), findsOneWidget);

      await tester.tap(find.byTooltip(l10n.chatMembers));
      await tester.pumpAndSettle();
      expect(find.byType(RightColumn), findsNothing);

      await tester.tap(find.byTooltip(l10n.chatMembers));
      await tester.pumpAndSettle();
      expect(find.byType(RightColumn), findsOneWidget);
    });

    testWidgets('デスクトップのボイス画面ではチャットサイドペインを優先して右カラムを隠す', (tester) async {
      final fixture = _Fixture();
      final voice = _MockVoiceController();
      _stubVoiceController(voice);
      final container = await _pumpShell(
        tester,
        fixture: fixture,
        size: const Size(1200, 800),
        view: MainView.voice,
        voiceController: voice,
        isDesktopPlatform: true,
        platform: TargetPlatform.linux,
      );
      final l10n = lookupAppLocalizations(const Locale('ja'));
      expect(find.byType(RightColumn), findsOneWidget);

      container.read(navProvider.notifier).toggleVoiceChatPane();
      await tester.pumpAndSettle();
      expect(find.byType(VoiceChatSidePane), findsOneWidget);
      expect(find.byType(RightColumn), findsNothing);

      // ペインを閉じれば、チャットで開いていたメンバー一覧が戻る。
      container.read(navProvider.notifier).setVoiceChatPane(false);
      await tester.pumpAndSettle();
      expect(find.byType(VoiceChatSidePane), findsNothing);
      expect(find.byType(RightColumn), findsOneWidget);

      // ペイン表示中にメンバーボタンを押すとペインが閉じて右カラムが出る。
      container.read(navProvider.notifier).toggleVoiceChatPane();
      await tester.pumpAndSettle();
      expect(find.byType(VoiceChatSidePane), findsOneWidget);
      await tester.tap(find.byTooltip(l10n.chatMembers));
      await tester.pumpAndSettle();
      expect(find.byType(RightColumn), findsOneWidget);
      expect(find.byType(VoiceChatSidePane), findsNothing);
    });

    testWidgets('メンバー一覧の開閉状態がボイス画面とテキストチャットで共有される', (tester) async {
      final fixture = _Fixture();
      final voice = _MockVoiceController();
      _stubVoiceController(voice);
      final container = await _pumpShell(
        tester,
        fixture: fixture,
        size: const Size(1200, 800),
        view: MainView.voice,
        voiceController: voice,
        isDesktopPlatform: true,
        platform: TargetPlatform.linux,
      );
      final l10n = lookupAppLocalizations(const Locale('ja'));
      expect(find.byType(RightColumn), findsOneWidget);

      await tester.tap(find.byTooltip(l10n.chatMembers));
      await tester.pumpAndSettle();
      expect(find.byType(RightColumn), findsNothing);

      final notifier = container.read(navProvider.notifier);
      notifier.setMainView(MainView.chat);
      await tester.pumpAndSettle();
      expect(find.byType(RightColumn), findsNothing);

      notifier.setMainView(MainView.voice);
      await tester.pumpAndSettle();
      expect(find.byType(RightColumn), findsNothing);
    });

    testWidgets('モバイルのボイス画面ではヘッダーにメンバーボタンを出さない', (tester) async {
      final fixture = _Fixture();
      final voice = _MockVoiceController();
      _stubVoiceController(voice);
      await _pumpShell(
        tester,
        fixture: fixture,
        view: MainView.voice,
        voiceController: voice,
      );

      expect(find.byType(MembersToggle), findsNothing);
      expect(find.byIcon(Icons.group_outlined), findsNothing);
    });

    testWidgets('狭いデスクトッププラットフォームのボイス画面ではボタンで右ドロワーを開ける', (tester) async {
      final fixture = _Fixture();
      final voice = _MockVoiceController();
      _stubVoiceController(voice);
      await _pumpShell(
        tester,
        fixture: fixture,
        view: MainView.voice,
        voiceController: voice,
        isDesktopPlatform: true,
        platform: TargetPlatform.linux,
      );
      final l10n = lookupAppLocalizations(const Locale('ja'));

      expect(find.byType(MembersToggle), findsOneWidget);
      expect(_drawerShellState(tester).isEndDrawerOpen, isFalse);

      await tester.tap(find.byTooltip(l10n.chatMembers));
      await tester.pumpAndSettle();

      expect(_drawerShellState(tester).isEndDrawerOpen, isTrue);
      expect(find.byType(RightColumn), findsOneWidget);
    });
  });
}
