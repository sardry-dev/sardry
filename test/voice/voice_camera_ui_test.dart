// Android カメラ配信 UI（設定画面のカメラ欄・通話画面のカメラ操作）のウィジェットテスト。

import 'dart:async';

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/responsive.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/app/widgets/mv_card.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/voice/audio_settings.dart';
import 'package:sardry/features/voice/broadcast_settings.dart';
import 'package:sardry/features/voice/ui/camera_picker_controller.dart';
import 'package:sardry/features/voice/ui/camera_picker_dialog.dart';
import 'package:sardry/features/voice/ui/camera_picker_state.dart';
import 'package:sardry/features/voice/ui/camera_settings_page.dart';
import 'package:sardry/features/voice/ui/stream_stage_tile.dart';
import 'package:sardry/features/voice/ui/video_stream_tile.dart';
import 'package:sardry/features/voice/ui/video_view_helpers.dart';
import 'package:sardry/features/voice/ui/voice_room_view.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_error_format.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _MockVoiceController extends Mock implements VoiceController {}

class _MockLocalVideoTrack extends Mock implements lk.LocalVideoTrack {}

class _FixedAudioSettingsNotifier extends AudioSettingsNotifier {
  _FixedAudioSettingsNotifier(this.initial);

  final AudioSettings initial;

  @override
  Future<AudioSettings> build() async => initial;
}

class _FixedBroadcastSettingsNotifier extends BroadcastSettingsNotifier {
  _FixedBroadcastSettingsNotifier(this.initial);

  final BroadcastSettings initial;

  @override
  Future<BroadcastSettings> build() async => initial;
}

void main() {
  const roomId = '!voice:example.org';
  const me = '@me:example.org';
  const myDevice = 'DEV0';
  const localStreamId = '$me|$myDevice|camera';
  const alice = VoiceParticipant(
    userId: '@alice:example.org',
    deviceId: 'DEV1',
    displayName: 'Alice',
  );
  final l10n = lookupAppLocalizations(const Locale('ja'));

  late _MockClient client;
  late _MockRoom room;
  late _MockVoiceController controller;

  setUpAll(() {
    registerFallbackValue(const RoomId(roomId));
    registerFallbackValue(_MockRoom());
    registerFallbackValue(const AudioSettings());
    registerFallbackValue(const BroadcastSettings());
    registerFallbackValue(_MockLocalVideoTrack());
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    client = _MockClient();
    room = _MockRoom();
    controller = _MockVoiceController();

    when(() => room.id).thenReturn(const RoomId(roomId));
    when(() => room.membership).thenReturn(Membership.join);
    when(() => room.getLocalizedDisplayname()).thenReturn('雑談ボイス');
    when(() => room.isUnread).thenReturn(false);
    when(() => room.hasNewMessages).thenReturn(false);
    when(() => room.notificationCount).thenReturn(0);
    when(() => room.isDirectChat).thenReturn(false);
    when(() => room.highlightCount).thenReturn(0);

    when(() => client.getRoomById(const RoomId(roomId))).thenReturn(room);

    when(() => controller.audioDevicesChanged)
        .thenAnswer((_) => const Stream<void>.empty());
    when(() => controller.inputLevelDb)
        .thenAnswer((_) => const Stream<double>.empty());
    when(() => controller.listAudioDevices()).thenAnswer((_) async => const []);
    when(() => controller.startMicTest()).thenAnswer((_) async {});
    when(() => controller.stopMicTest()).thenAnswer((_) async {});
    when(() => controller.updateSettings(any())).thenAnswer((_) async {});
    when(() => controller.updateBroadcastSettings(any()))
        .thenAnswer((_) async {});
    when(() => controller.setCameraEnabled(any())).thenAnswer((_) async {});
    when(() => controller.switchCamera()).thenAnswer((_) async {});
    when(() => controller.listVideoDevices()).thenAnswer((_) async => const []);
    when(() => controller.discardPreparedCameraPreview(any()))
        .thenAnswer((_) async {});
    when(
      () => controller.startDesktopCamera(
        deviceId: any(named: 'deviceId'),
        deviceName: any(named: 'deviceName'),
        audioDeviceId: any(named: 'audioDeviceId'),
        preparedVideoTrack: any(named: 'preparedVideoTrack'),
      ),
    ).thenAnswer((_) async {});
    when(() => controller.videoTrackFor(any())).thenReturn(null);
    when(() => controller.watchStream(any())).thenAnswer((_) {});
    when(() => controller.unwatchStream(any())).thenAnswer((_) {});
    when(() => controller.leave()).thenAnswer((_) async {});
    when(() => controller.join(any())).thenAnswer((_) async {});
    when(() => controller.setMuted(any())).thenAnswer((_) async {});
    when(() => controller.setDeafened(any())).thenAnswer((_) async {});
  });

  VoiceVideoStream localCamera({
    VoiceCameraFacing? facing = VoiceCameraFacing.back,
  }) => VoiceVideoStream(
    streamId: localStreamId,
    userId: me,
    deviceId: myDevice,
    displayName: '自分',
    source: VoiceVideoSource.camera,
    trackId: 'TR_local',
    isLocal: true,
    cameraFacing: facing,
  );

  VoiceCallState joinedState({
    bool cameraEnabled = false,
    bool cameraBusy = false,
    VoiceCameraFacing cameraFacing = VoiceCameraFacing.back,
    List<VoiceVideoStream> streams = const [],
    Set<String> watched = const {},
    VoiceConnectionStatus status = VoiceConnectionStatus.connected,
  }) => VoiceCallState(
    roomId: roomId,
    status: status,
    participants: const [alice],
    videoStreams: streams,
    watchedStreamIds: watched,
    cameraEnabled: cameraEnabled,
    cameraBusy: cameraBusy,
    cameraFacing: cameraFacing,
  );

  Future<ProviderContainer> pumpSettingsPage(
    WidgetTester tester,
    Widget page, {
    BroadcastSettings broadcastSettings = const BroadcastSettings(),
    bool isMobile = true,
    bool desktopCameraUi = false,
  }) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: [
        voiceControllerProvider.overrideWithValue(controller),
        audioSettingsProvider.overrideWith(
          () => _FixedAudioSettingsNotifier(const AudioSettings()),
        ),
        broadcastSettingsProvider.overrideWith(
          () => _FixedBroadcastSettingsNotifier(broadcastSettings),
        ),
        voiceCameraUiSupportedProvider.overrideWithValue(true),
        voiceDesktopCameraUiProvider.overrideWithValue(desktopCameraUi),
        isMobilePlatformProvider.overrideWithValue(isMobile),
        // このファイルはカメラ UI のテストなので、ホスト OS によって
        // 画面共有ボタンが増えないよう明示的に無効にする。
        voiceScreenShareUiSupportedProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: page),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Future<ProviderContainer> pumpCameraSettings(
    WidgetTester tester, {
    required BroadcastSettings initial,
    bool isMobile = true,
    bool desktopCameraUi = false,
  }) => pumpSettingsPage(
    tester,
    const CameraSettingsPage(),
    broadcastSettings: initial,
    isMobile: isMobile,
    desktopCameraUi: desktopCameraUi,
  );

  Future<ProviderContainer> pumpCall(
    WidgetTester tester, {
    required VoiceCallState callState,
    BroadcastSettings broadcastSettings = const BroadcastSettings(),
    bool cameraUiSupported = true,
    bool desktopCameraUi = false,
  }) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        syncTickProvider.overrideWith((ref) => const Stream<int>.empty()),
        voiceControllerProvider.overrideWithValue(controller),
        voiceCallStateProvider.overrideWith((ref) => Stream.value(callState)),
        roomVoiceParticipantsProvider(roomId)
            .overrideWith((ref) => Stream.value(callState.participants)),
        audioSettingsProvider.overrideWith(
          () => _FixedAudioSettingsNotifier(const AudioSettings()),
        ),
        broadcastSettingsProvider.overrideWith(
          () => _FixedBroadcastSettingsNotifier(broadcastSettings),
        ),
        voiceCameraUiSupportedProvider.overrideWithValue(cameraUiSupported),
        voiceDesktopCameraUiProvider.overrideWithValue(desktopCameraUi),
        cameraPickerPreviewBuilderProvider.overrideWithValue(
          (_) => const SizedBox.expand(key: Key('test.cameraPickerPreview')),
        ),
        // このファイルはカメラ UI のテストなので、ホスト OS によって
        // 画面共有ボタンが増えないよう明示的に無効にする。
        voiceScreenShareUiSupportedProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);
    when(() => controller.state).thenReturn(callState);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildAppTheme(AppBuiltinThemes.green.dark),
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: VoiceRoomView(roomId: roomId)),
        ),
      ),
    );
    // ローカルカメラのプレビューは購読前ローディング（無限アニメーション）を
    // 表示するため pumpAndSettle は使わない。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    return container;
  }

  Future<ProviderContainer> pumpCameraPicker(
    WidgetTester tester, {
    BroadcastSettings broadcastSettings = const BroadcastSettings(),
    Widget Function(lk.LocalVideoTrack track)? previewBuilder,
    ValueChanged<CameraPickerResult?>? onResult,
    Size size = const Size(900, 1000),
    bool settle = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: [
        voiceControllerProvider.overrideWithValue(controller),
        broadcastSettingsProvider.overrideWith(
          () => _FixedBroadcastSettingsNotifier(broadcastSettings),
        ),
        cameraPickerPreviewBuilderProvider.overrideWithValue(
          previewBuilder ??
              (_) => const SizedBox.expand(key: Key('test.cameraPreview')),
        ),
      ],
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
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  key: const Key('cameraPickerTest.open'),
                  onPressed: () async {
                    final result = await showCameraPickerDialog(
                      context,
                      previewBuilder: previewBuilder,
                    );
                    onResult?.call(result);
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('cameraPickerTest.open')));
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 10));
    }
    return container;
  }

  Future<void> scrollToKey(WidgetTester tester, Key key) async {
    final finder = find.byKey(key);
    if (finder.evaluate().isEmpty) {
      final dialog = find.byType(Dialog);
      final scrollable = dialog.evaluate().isNotEmpty
          ? find.descendant(of: dialog, matching: find.byType(Scrollable)).first
          : find.byType(Scrollable).first;
      await tester.scrollUntilVisible(finder, 120, scrollable: scrollable);
    }
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }

  Future<void> tapKey(WidgetTester tester, Key key) async {
    await scrollToKey(tester, key);
    await tester.tap(find.byKey(key));
    await tester.pumpAndSettle();
  }

  Future<void> selectDropdown(
    WidgetTester tester,
    Key fieldKey,
    String label,
  ) async {
    final finder = find.byKey(fieldKey);
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
    await tester.tap(find.text(label).last);
    await tester.pumpAndSettle();
  }

  MvRoundButton cameraButton(WidgetTester tester) =>
      tester.widget<MvRoundButton>(
        find.byKey(const Key('voiceRoomView.cameraButton')),
      );

  group('CameraSettingsPage カメラ', () {
    testWidgets('カメラセクションが表示され、トグルで設定が変わる', (tester) async {
      final container = await pumpCameraSettings(
        tester,
        initial: const BroadcastSettings(),
      );

      final backToggle = find.byKey(
        const Key('voiceSettings.backCameraEnabled'),
      );
      await tester.scrollUntilVisible(
        backToggle,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(backToggle, findsOneWidget);
      expect(find.text(l10n.voiceCameraSettingsTitle), findsOneWidget);

      await tester.tap(
        find.descendant(of: backToggle, matching: find.byType(Switch)),
      );
      await tester.pumpAndSettle();

      expect(
        container.read(broadcastSettingsProvider).value?.backCameraEnabled,
        isFalse,
      );
      // フロントのみ有効になったため、初期向きはフロントへフォールバックする。
      expect(
        container.read(broadcastSettingsProvider).value?.defaultCameraFacing,
        VoiceCameraFacing.front,
      );
      verify(() => controller.updateBroadcastSettings(any()))
          .called(greaterThan(0));
    });

    testWidgets('無効にしたカメラは初期カメラ向きで選べない', (tester) async {
      final container = await pumpCameraSettings(
        tester,
        initial: const BroadcastSettings(frontCameraEnabled: false),
      );

      final facingSwitch = find.byKey(
        const Key('voiceSettings.defaultCameraFacing'),
      );
      await tester.scrollUntilVisible(
        facingSwitch,
        200,
        scrollable: find.byType(Scrollable).first,
      );

      final frontSeg = find.byKey(
        const Key('voiceSettings.defaultCameraFacing.front'),
      );
      expect(
        find.descendant(
          of: frontSeg,
          matching: find.byIcon(Icons.lock_outline),
        ),
        findsOneWidget,
      );

      await tester.tap(frontSeg);
      await tester.pumpAndSettle();
      expect(
        container.read(broadcastSettingsProvider).value?.defaultCameraFacing,
        VoiceCameraFacing.back,
      );

      // 無効な向きを選ぼうとしても設定変更が発生しない。
      verifyNever(
        () => controller.updateBroadcastSettings(
          any(
            that: isA<BroadcastSettings>().having(
              (s) => s.defaultCameraFacing,
              'defaultCameraFacing',
              VoiceCameraFacing.front,
            ),
          ),
        ),
      );
    });

    testWidgets('両方無効のときは警告を表示し、向きを選べない', (tester) async {
      final container = await pumpCameraSettings(
        tester,
        initial: const BroadcastSettings(
          backCameraEnabled: false,
          frontCameraEnabled: false,
        ),
      );

      final facingSwitch = find.byKey(
        const Key('voiceSettings.defaultCameraFacing'),
      );
      await tester.scrollUntilVisible(
        facingSwitch,
        200,
        scrollable: find.byType(Scrollable).first,
      );

      expect(find.text(l10n.voiceCameraAllDisabledHint), findsOneWidget);

      final backSeg = find.byKey(
        const Key('voiceSettings.defaultCameraFacing.back'),
      );
      await tester.tap(backSeg);
      await tester.pumpAndSettle();
      // タップしても変更されない（初期値のまま）。
      expect(
        container.read(broadcastSettingsProvider).value?.backCameraEnabled,
        isFalse,
      );
    });

    testWidgets('Wi-Fi / モバイル回線タブを切り替えて各回線の画質を独立して変更できる', (tester) async {
      final container = await pumpCameraSettings(
        tester,
        initial: const BroadcastSettings(),
      );

      // 初期状態は Wi-Fi タブ。
      expect(find.text(l10n.voiceCameraBitrateValue(3000)), findsOneWidget);

      // Wi-Fi の解像度を 1080p に変更する。
      final p1080 = find.byKey(const Key('cameraSettings.resolution.p1080'));
      await tester.scrollUntilVisible(
        p1080,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(p1080);
      await tester.pumpAndSettle();

      var current = container.read(broadcastSettingsProvider).value!;
      expect(current.cameraWifiQuality.resolution, CameraResolution.p1080);
      expect(current.cameraMobileQuality.resolution, CameraResolution.p720);

      // モバイル回線タブへ切り替える。
      final mobileTab = find.byKey(
        const Key('cameraSettings.networkTab.mobile'),
      );
      await tester.tap(mobileTab);
      await tester.pumpAndSettle();

      expect(find.text(l10n.voiceCameraBitrateValue(1200)), findsOneWidget);

      // モバイル回線の解像度を 480p に変更する。
      final p480 = find.byKey(const Key('cameraSettings.resolution.p480'));
      await tester.tap(p480);
      await tester.pumpAndSettle();

      current = container.read(broadcastSettingsProvider).value!;
      expect(current.cameraMobileQuality.resolution, CameraResolution.p480);
      expect(current.cameraWifiQuality.resolution, CameraResolution.p1080);
    });

    testWidgets('狭幅画面でも回線タブごとのビットレートスライダーの下限と操作が機能する', (tester) async {
      final container = await pumpCameraSettings(
        tester,
        initial: const BroadcastSettings(),
      );
      tester.view.physicalSize = const Size(360, 800);
      await tester.pumpAndSettle();

      // Wi-Fi タブのビットレートスライダーは下限 500 kbps、上限 10000 kbps。
      final bitrateFinder = find.byKey(
        const Key('cameraSettings.bitrateSlider'),
      );
      await tester.scrollUntilVisible(
        bitrateFinder,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      final wifiSlider = tester.widget<Slider>(bitrateFinder);
      expect(wifiSlider.min, kMinCameraBitrateKbps.toDouble());
      expect(wifiSlider.min, 500);
      expect(wifiSlider.max, kMaxCameraBitrateKbps.toDouble());
      expect(wifiSlider.max, 10000);
      wifiSlider.onChangeEnd?.call(5000);
      await tester.pumpAndSettle();

      var current = container.read(broadcastSettingsProvider).value!;
      expect(current.cameraWifiQuality.bitrateKbps, 5000);
      expect(
        current.cameraMobileQuality.bitrateKbps,
        kDefaultCameraMobileBitrateKbps,
      );

      // モバイル回線タブでも下限 500 kbps / 上限 10000 kbps で、独立して更新できる。
      final mobileTab = find.byKey(
        const Key('cameraSettings.networkTab.mobile'),
      );
      await tester.scrollUntilVisible(
        mobileTab,
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(mobileTab);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        bitrateFinder,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      final mobileSlider = tester.widget<Slider>(bitrateFinder);
      expect(mobileSlider.min, kMinCameraBitrateKbps.toDouble());
      expect(mobileSlider.min, 500);
      expect(mobileSlider.max, kMaxCameraBitrateKbps.toDouble());
      expect(mobileSlider.max, 10000);
      // 下限未満（400 kbps）を設定しようとしても 500 kbps にクランプされる。
      mobileSlider.onChangeEnd?.call(400);
      await tester.pumpAndSettle();

      current = container.read(broadcastSettingsProvider).value!;
      expect(current.cameraMobileQuality.bitrateKbps, kMinCameraBitrateKbps);
      expect(current.cameraMobileQuality.bitrateKbps, 500);
      expect(current.cameraWifiQuality.bitrateKbps, 5000);
    });

    testWidgets('モバイル以外では回線タブを出さず Wi-Fi 側の画質のみ変更できる', (tester) async {
      final container = await pumpCameraSettings(
        tester,
        initial: const BroadcastSettings(),
        isMobile: false,
      );

      // 回線タブは表示せず、Wi-Fi 側の見出しだけを表示する。
      expect(
        find.byKey(const Key('cameraSettings.networkTab.wifi')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('cameraSettings.networkTab.mobile')),
        findsNothing,
      );
      expect(find.text(l10n.voiceCameraNetworkWifi), findsOneWidget);

      final p1080 = find.byKey(const Key('cameraSettings.resolution.p1080'));
      await tester.scrollUntilVisible(
        p1080,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(p1080);
      await tester.pumpAndSettle();

      final bitrateFinder = find.byKey(
        const Key('cameraSettings.bitrateSlider'),
      );
      await tester.scrollUntilVisible(
        bitrateFinder,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      tester.widget<Slider>(bitrateFinder).onChangeEnd?.call(5000);
      await tester.pumpAndSettle();

      final current = container.read(broadcastSettingsProvider).value!;
      expect(current.cameraWifiQuality.resolution, CameraResolution.p1080);
      expect(current.cameraWifiQuality.bitrateKbps, 5000);
      // モバイル回線側の設定は変更されない。
      expect(current.cameraMobileQuality, kDefaultCameraMobileQuality);

      // 非モバイル用の注記を表示し、回線自動切替の注記は出さない。
      final note = find.text(l10n.voiceCameraQualityApplyNoteWifiOnly);
      await tester.scrollUntilVisible(
        note,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(note, findsOneWidget);
      expect(find.text(l10n.voiceCameraQualityApplyNote), findsNothing);
    });
  });

  group('VoiceRoomView カメラボタン', () {
    testWidgets('カメラ対応プラットフォームでは参加中に表示し、確認ダイアログの確定で開始する', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(),
        broadcastSettings: const BroadcastSettings(),
      );

      final button = cameraButton(tester);
      expect(button.onPressed, isNotNull);
      expect(button.icon, Icons.videocam_off_outlined);

      await tester.tap(find.byKey(const Key('voiceRoomView.cameraButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text(l10n.voiceCameraStartConfirmTitle), findsOneWidget);
      expect(find.text(l10n.voiceCameraStartConfirmBody), findsOneWidget);
      expect(find.text(l10n.commonCancel), findsOneWidget);
      expect(find.text(l10n.voiceCameraStartConfirmAction), findsOneWidget);
      // 確定前は開始しない。
      verifyNever(() => controller.setCameraEnabled(any()));

      await tester.tap(find.text(l10n.voiceCameraStartConfirmAction));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(AlertDialog), findsNothing);
      verify(() => controller.setCameraEnabled(true)).called(1);
    });

    testWidgets('確認ダイアログでキャンセルすると開始しない', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(),
        broadcastSettings: const BroadcastSettings(),
      );

      await tester.tap(find.byKey(const Key('voiceRoomView.cameraButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(AlertDialog), findsOneWidget);

      await tester.tap(find.text(l10n.commonCancel));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(AlertDialog), findsNothing);
      verifyNever(() => controller.setCameraEnabled(any()));
    });

    testWidgets('確認ダイアログのバリアタップでは開始しない', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(),
        broadcastSettings: const BroadcastSettings(),
      );

      await tester.tap(find.byKey(const Key('voiceRoomView.cameraButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(AlertDialog), findsOneWidget);

      // ダイアログの外側（左上のバリア）をタップして閉じる。
      await tester.tapAt(const Offset(10, 10));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(AlertDialog), findsNothing);
      verifyNever(() => controller.setCameraEnabled(any()));
    });

    testWidgets('確認ダイアログ表示中に再接続状態になったら開始しない', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(),
        broadcastSettings: const BroadcastSettings(),
      );

      await tester.tap(find.byKey(const Key('voiceRoomView.cameraButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(AlertDialog), findsOneWidget);

      when(() => controller.state)
          .thenReturn(joinedState(status: VoiceConnectionStatus.reconnecting));
      await tester.tap(find.text(l10n.voiceCameraStartConfirmAction));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text(l10n.voiceCameraNotConnected), findsOneWidget);
      verifyNever(() => controller.setCameraEnabled(any()));
    });

    testWidgets('確認ダイアログ表示中に別ルームへ移動したら開始しない', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(),
        broadcastSettings: const BroadcastSettings(),
      );

      await tester.tap(find.byKey(const Key('voiceRoomView.cameraButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(AlertDialog), findsOneWidget);

      when(() => controller.state)
          .thenReturn(joinedState().copyWith(roomId: '!other:example.org'));
      await tester.tap(find.text(l10n.voiceCameraStartConfirmAction));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text(l10n.voiceCameraNotConnected), findsOneWidget);
      verifyNever(() => controller.setCameraEnabled(any()));
    });

    testWidgets('再接続中でも配信中なら確認ダイアログなしでカメラを OFF にできる', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          cameraEnabled: true,
          status: VoiceConnectionStatus.reconnecting,
        ),
        broadcastSettings: const BroadcastSettings(),
      );

      final button = cameraButton(tester);
      expect(button.onPressed, isNotNull);

      await tester.tap(find.byKey(const Key('voiceRoomView.cameraButton')));
      await tester.pump();

      expect(find.byType(AlertDialog), findsNothing);
      verify(() => controller.setCameraEnabled(false)).called(1);
    });

    testWidgets('非対応プラットフォームではカメラボタンを出さない', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(),
        broadcastSettings: const BroadcastSettings(),
        cameraUiSupported: false,
      );

      expect(find.byKey(const Key('voiceRoomView.cameraButton')), findsNothing);
    });

    testWidgets('両方のカメラが無効ならグレーアウトして押せない', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(),
        broadcastSettings: const BroadcastSettings(
          backCameraEnabled: false,
          frontCameraEnabled: false,
        ),
      );

      final button = cameraButton(tester);
      expect(button.onPressed, isNull);
      expect(find.byTooltip(l10n.voiceCameraDisabledTooltip), findsOneWidget);

      final opacities = tester
          .widgetList<Opacity>(
            find.ancestor(
              of: find.byKey(const Key('voiceRoomView.cameraButton')),
              matching: find.byType(Opacity),
            ),
          )
          .map((o) => o.opacity);
      expect(opacities, contains(0.4));

      await tester.tap(find.byKey(const Key('voiceRoomView.cameraButton')));
      await tester.pump();
      verifyNever(() => controller.setCameraEnabled(any()));
    });

    testWidgets('配信中はアイコンと強調色が切り替わる', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(cameraEnabled: true),
        broadcastSettings: const BroadcastSettings(),
      );

      final button = cameraButton(tester);
      expect(button.icon, Icons.videocam);
      expect(button.background, AppBuiltinThemes.green.dark.accentSurface);
      expect(button.foreground, AppBuiltinThemes.green.dark.accentText);
      expect(button.onPressed, isNotNull);
    });

    testWidgets('処理中（busy）は押せない', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(cameraBusy: true),
        broadcastSettings: const BroadcastSettings(),
      );

      final button = cameraButton(tester);
      expect(button.onPressed, isNull);
    });

    testWidgets('権限拒否で開始に失敗したら SnackBar を出し、通話画面は残る', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(),
        broadcastSettings: const BroadcastSettings(),
      );
      when(() => controller.setCameraEnabled(any())).thenThrow(
        const VoiceCameraException(VoiceCameraErrorCode.permissionDenied),
      );

      await tester.tap(find.byKey(const Key('voiceRoomView.cameraButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text(l10n.voiceCameraStartConfirmAction));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text(l10n.voiceErrorCameraPermissionDenied), findsOneWidget);
      expect(find.byType(VoiceRoomView), findsOneWidget);
    });
  });

  group('VoiceRoomView カメラ切替', () {
    testWidgets('片方のカメラが無効なら切替ボタンを出さない', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          cameraEnabled: true,
          streams: [localCamera()],
          watched: {localStreamId},
        ),
        broadcastSettings: const BroadcastSettings(frontCameraEnabled: false),
      );

      expect(
        find.byKey(const Key('voiceRoomView.switchCameraButton')),
        findsNothing,
      );
    });

    testWidgets('再接続中は切替ボタンを出さない（押しても何も起きない状態を防ぐ）', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          cameraEnabled: true,
          status: VoiceConnectionStatus.reconnecting,
          streams: [localCamera()],
          watched: {localStreamId},
        ),
        broadcastSettings: const BroadcastSettings(),
      );

      expect(
        find.byKey(const Key('voiceRoomView.switchCameraButton')),
        findsNothing,
      );
    });

    testWidgets('両方有効なら切替ボタンを出し、確認ダイアログの確定でのみ切り替える', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          cameraEnabled: true,
          streams: [localCamera()],
          watched: {localStreamId},
        ),
        broadcastSettings: const BroadcastSettings(),
      );

      final switchButton = find.byKey(
        const Key('voiceRoomView.switchCameraButton'),
      );
      expect(switchButton, findsOneWidget);

      // キャンセルでは切り替えない。
      await tester.tap(switchButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(l10n.voiceCameraSwitchConfirmTitle), findsOneWidget);
      expect(find.text(l10n.voiceCameraSwitchConfirmToFront), findsOneWidget);
      await tester.tap(find.text(l10n.commonCancel));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      verifyNever(() => controller.switchCamera());

      // 確定では切り替える。
      await tester.tap(switchButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text(l10n.voiceCameraSwitchConfirmAction));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      verify(() => controller.switchCamera()).called(1);
    });

    testWidgets('切替に失敗したら SnackBar で理由を表示する', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          cameraEnabled: true,
          streams: [localCamera()],
          watched: {localStreamId},
        ),
        broadcastSettings: const BroadcastSettings(),
      );
      when(() => controller.switchCamera()).thenThrow(
        const VoiceCameraException(VoiceCameraErrorCode.switchFailed),
      );

      await tester.tap(
        find.byKey(const Key('voiceRoomView.switchCameraButton')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text(l10n.voiceCameraSwitchConfirmAction));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text(l10n.voiceErrorCameraSwitchFailed), findsOneWidget);
    });

    testWidgets('ローカルデスクトップカメラ（cameraFacing が null）では切替ボタンを出さない', (
      tester,
    ) async {
      await pumpCall(
        tester,
        callState: joinedState(
          cameraEnabled: true,
          streams: [localCamera(facing: null)],
          watched: {localStreamId},
        ),
        broadcastSettings: const BroadcastSettings(),
        desktopCameraUi: true,
      );

      expect(
        find.byKey(const Key('voiceRoomView.switchCameraButton')),
        findsNothing,
      );
    });

    testWidgets('ローカル配信タイルの停止ボタンはカメラをオフにする', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          cameraEnabled: true,
          streams: [localCamera()],
          watched: {localStreamId},
        ),
        broadcastSettings: const BroadcastSettings(),
      );

      expect(
        find.descendant(
          of: find.byType(StreamStageTile),
          matching: find.byTooltip(l10n.voiceCameraStop),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byType(StreamStopWatchingButton));
      await tester.pump();

      verify(() => controller.setCameraEnabled(false)).called(1);
    });
  });

  group('CameraSettingsPage デスクトップ', () {
    testWidgets('デスクトップ UI でデバイス・音声ビットレート・1440p/60fps/VP9 を設定できる', (
      tester,
    ) async {
      when(() => controller.listVideoDevices()).thenAnswer(
        (_) async => const [
          VoiceVideoDevice(id: 'cam-1', label: 'WebCam'),
          VoiceVideoDevice(id: 'cam-2', label: 'OBS Virtual Camera'),
        ],
      );
      when(() => controller.listAudioDevices()).thenAnswer(
        (_) async => const [
          VoiceAudioDevice(id: 'audio-1', label: 'CABLE Output', isInput: true),
          VoiceAudioDevice(id: 'out-1', label: 'Speaker', isInput: false),
        ],
      );
      final container = await pumpCameraSettings(
        tester,
        initial: const BroadcastSettings(),
        desktopCameraUi: true,
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('voiceSettings.backCameraEnabled')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('cameraSettings.videoDevice')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('cameraSettings.audioDevice')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('cameraSettings.reloadDevicesButton')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('cameraSettings.resolution.p1440')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('cameraSettings.fps.60')), findsOneWidget);
      expect(find.byKey(const Key('cameraSettings.codec.vp9')), findsOneWidget);
      expect(
        find.byKey(const Key('cameraSettings.codec.h264')),
        findsOneWidget,
      );

      // 既定選択: 1080p / 30fps / VP9 / 音声ビットレート 256 kbps。
      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(const Key('cameraSettings.resolution.p1080')),
            )
            .selected,
        isTrue,
      );
      expect(
        tester
            .widget<ChoiceChip>(find.byKey(const Key('cameraSettings.fps.30')))
            .selected,
        isTrue,
      );
      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(const Key('cameraSettings.codec.vp9')),
            )
            .selected,
        isTrue,
      );
      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(const Key('cameraSettings.audioBitrate.256')),
            )
            .selected,
        isTrue,
      );

      await tapKey(tester, const Key('cameraSettings.resolution.p1440'));
      await tapKey(tester, const Key('cameraSettings.fps.60'));
      await tapKey(tester, const Key('cameraSettings.codec.h264'));
      await tapKey(tester, const Key('cameraSettings.audioBitrate.320'));
      await selectDropdown(
        tester,
        const Key('cameraSettings.videoDevice'),
        'OBS Virtual Camera',
      );
      await selectDropdown(
        tester,
        const Key('cameraSettings.audioDevice'),
        'CABLE Output',
      );

      final saved = container.read(broadcastSettingsProvider).value!;
      expect(saved.desktopCameraResolution, CameraResolution.p1440);
      expect(saved.desktopCameraFps, 60);
      expect(saved.desktopCameraCodec, ScreenShareCodec.h264);
      expect(saved.desktopCameraAudioBitrateKbps, 320);
      expect(saved.desktopCameraDeviceId, 'cam-2');
      expect(saved.desktopCameraAudioDeviceId, 'audio-1');

      // 音声デバイスを「なし」に戻すと null クリアされる。
      await selectDropdown(
        tester,
        const Key('cameraSettings.audioDevice'),
        l10n.voiceCameraAudioDeviceNone,
      );
      expect(
        container
            .read(broadcastSettingsProvider)
            .value!
            .desktopCameraAudioDeviceId,
        isNull,
      );
    });

    testWidgets('モバイル UI はデスクトッププロバイダが false のとき既存のまま表示される', (tester) async {
      await pumpCameraSettings(
        tester,
        initial: const BroadcastSettings(),
        desktopCameraUi: false,
      );
      expect(
        find.byKey(const Key('voiceSettings.backCameraEnabled')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('cameraSettings.videoDevice')), findsNothing);
      expect(
        find.byKey(const Key('cameraSettings.resolution.p1440')),
        findsNothing,
      );
    });

    testWidgets('デバイス列挙の失敗をエラー表示し、再読み込みで復旧できる', (tester) async {
      var calls = 0;
      when(() => controller.listVideoDevices()).thenAnswer((_) async {
        calls++;
        if (calls == 1) {
          throw const VoiceCameraException(VoiceCameraErrorCode.unavailable);
        }
        return const [VoiceVideoDevice(id: 'cam-1', label: 'WebCam')];
      });
      when(() => controller.listAudioDevices())
          .thenAnswer((_) async => const []);
      await pumpCameraSettings(
        tester,
        initial: const BroadcastSettings(),
        desktopCameraUi: true,
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('cameraSettings.devicesError')),
        findsOneWidget,
      );
      expect(find.text(l10n.voiceErrorCameraUnavailable), findsOneWidget);

      await tester.tap(
        find.byKey(const Key('cameraSettings.reloadDevicesButton')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('cameraSettings.devicesError')),
        findsNothing,
      );
      expect(calls, 2);
    });
  });

  group('CameraPickerController', () {
    const cam1 = VoiceVideoDevice(id: 'cam-1', label: 'WebCam');
    const cam2 = VoiceVideoDevice(id: 'cam-2', label: 'OBS Virtual Camera');

    ProviderContainer createPickerContainer({
      BroadcastSettings initial = const BroadcastSettings(),
    }) {
      final container = ProviderContainer(
        overrides: [
          voiceControllerProvider.overrideWithValue(controller),
          broadcastSettingsProvider.overrideWith(
            () => _FixedBroadcastSettingsNotifier(initial),
          ),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('デバイス列挙中に discardPreview したら列挙完了後にプレビュー取得へ進まない', () async {
      // 1. listVideoDevices 待ち中に discardPreview。
      final videoGate = Completer<List<VoiceVideoDevice>>();
      when(() => controller.listVideoDevices())
          .thenAnswer((_) => videoGate.future);
      when(() => controller.listAudioDevices())
          .thenAnswer((_) async => const []);
      final container1 = createPickerContainer();
      final sub1 = container1.listen(cameraPickerControllerProvider, (_, _) {});
      addTearDown(sub1.close);
      await Future<void>.delayed(Duration.zero);

      await container1
          .read(cameraPickerControllerProvider.notifier)
          .discardPreview();
      videoGate.complete(const [cam1]);
      await Future<void>.delayed(Duration.zero);

      verifyNever(
        () => controller.prepareDesktopCameraPreview(
          deviceId: any(named: 'deviceId'),
        ),
      );

      // 2. listAudioDevices 待ち中に discardPreview。
      final audioGate = Completer<List<VoiceAudioDevice>>();
      when(() => controller.listVideoDevices())
          .thenAnswer((_) async => const [cam1]);
      when(() => controller.listAudioDevices())
          .thenAnswer((_) => audioGate.future);
      final container2 = createPickerContainer();
      final sub2 = container2.listen(cameraPickerControllerProvider, (_, _) {});
      addTearDown(sub2.close);
      await Future<void>.delayed(Duration.zero);

      await container2
          .read(cameraPickerControllerProvider.notifier)
          .discardPreview();
      audioGate.complete(const []);
      await Future<void>.delayed(Duration.zero);

      verifyNever(
        () => controller.prepareDesktopCameraPreview(
          deviceId: any(named: 'deviceId'),
        ),
      );
    });

    test('連続切替中に古いプレビュー取得結果が返っても破棄する（世代カウンタ）', () async {
      when(() => controller.listVideoDevices())
          .thenAnswer((_) async => const [cam1, cam2]);
      when(() => controller.listAudioDevices())
          .thenAnswer((_) async => const []);
      final firstGate = Completer<lk.LocalVideoTrack>();
      final track1 = _MockLocalVideoTrack();
      final track2 = _MockLocalVideoTrack();
      when(
        () => controller.prepareDesktopCameraPreview(
          deviceId: any(named: 'deviceId'),
        ),
      ).thenAnswer((invocation) {
        final id = invocation.namedArguments[#deviceId] as String?;
        return id == 'cam-2' ? Future.value(track2) : firstGate.future;
      });

      final container = createPickerContainer();
      final sub = container.listen(cameraPickerControllerProvider, (_, _) {});
      addTearDown(sub.close);
      await Future<void>.delayed(Duration.zero);

      container
          .read(cameraPickerControllerProvider.notifier)
          .selectVideoDevice('cam-2');
      await Future<void>.delayed(Duration.zero);
      expect(
        container.read(cameraPickerControllerProvider).previewState.track,
        same(track2),
      );

      firstGate.complete(track1);
      await Future<void>.delayed(Duration.zero);
      verify(() => controller.discardPreparedCameraPreview(track1)).called(1);
      expect(
        container.read(cameraPickerControllerProvider).previewState.track,
        same(track2),
      );
    });

    test('プレビュー取得中に discardPreview したら取得完了後にトラックを破棄する', () async {
      when(() => controller.listVideoDevices())
          .thenAnswer((_) async => const [cam1]);
      when(() => controller.listAudioDevices())
          .thenAnswer((_) async => const []);
      final gate = Completer<lk.LocalVideoTrack>();
      final track = _MockLocalVideoTrack();
      when(
        () => controller.prepareDesktopCameraPreview(
          deviceId: any(named: 'deviceId'),
        ),
      ).thenAnswer((_) => gate.future);

      final container = createPickerContainer();
      final sub = container.listen(cameraPickerControllerProvider, (_, _) {});
      addTearDown(sub.close);
      await Future<void>.delayed(Duration.zero);

      await container
          .read(cameraPickerControllerProvider.notifier)
          .discardPreview();
      gate.complete(track);
      await Future<void>.delayed(Duration.zero);

      verify(() => controller.discardPreparedCameraPreview(track)).called(1);
    });

    test('解像度・FPS の変更でプレビューを再取得し、ビットレート・コーデックでは再取得しない', () async {
      when(() => controller.listVideoDevices())
          .thenAnswer((_) async => const [cam1]);
      when(() => controller.listAudioDevices())
          .thenAnswer((_) async => const []);
      final tracks = <_MockLocalVideoTrack>[];
      when(
        () => controller.prepareDesktopCameraPreview(
          deviceId: any(named: 'deviceId'),
        ),
      ).thenAnswer((_) async {
        final track = _MockLocalVideoTrack();
        tracks.add(track);
        return track;
      });

      final container = createPickerContainer();
      final sub = container.listen(cameraPickerControllerProvider, (_, _) {});
      addTearDown(sub.close);
      await Future<void>.delayed(Duration.zero);
      expect(tracks, hasLength(1));

      final notifier = container.read(cameraPickerControllerProvider.notifier);
      notifier.updateBroadcastSettings(
        (s) => s.copyWith(desktopCameraResolution: CameraResolution.p1440),
        invalidatesPreview: true,
      );
      await Future<void>.delayed(Duration.zero);
      expect(tracks, hasLength(2));
      verify(() => controller.discardPreparedCameraPreview(tracks[0]))
          .called(1);

      notifier.updateBroadcastSettings(
        (s) => s.copyWith(desktopCameraFps: 60),
        invalidatesPreview: true,
      );
      await Future<void>.delayed(Duration.zero);
      expect(tracks, hasLength(3));
      verify(() => controller.discardPreparedCameraPreview(tracks[1]))
          .called(1);

      notifier.updateBroadcastSettings(
        (s) => s.copyWith(
          desktopCameraBitrateKbps: 6000,
          desktopCameraCodec: ScreenShareCodec.h264,
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(tracks, hasLength(3));
    });

    test('デバイス列挙失敗時に failed 状態になり reload で復旧する', () async {
      var calls = 0;
      final track = _MockLocalVideoTrack();
      when(() => controller.listVideoDevices()).thenAnswer((_) async {
        calls++;
        if (calls == 1) {
          throw const VoiceCameraException(VoiceCameraErrorCode.unavailable);
        }
        return const [cam1];
      });
      when(() => controller.listAudioDevices())
          .thenAnswer((_) async => const []);
      when(
        () => controller.prepareDesktopCameraPreview(
          deviceId: any(named: 'deviceId'),
        ),
      ).thenAnswer((_) async => track);

      final container = createPickerContainer();
      final sub = container.listen(cameraPickerControllerProvider, (_, _) {});
      addTearDown(sub.close);
      await Future<void>.delayed(Duration.zero);

      expect(
        container.read(cameraPickerControllerProvider).devicesState.error,
        isA<VoiceCameraException>(),
      );

      await container.read(cameraPickerControllerProvider.notifier).reload();
      expect(
        container.read(cameraPickerControllerProvider).previewState.track,
        same(track),
      );
      expect(calls, 2);
    });
  });

  group('CameraPickerDialog', () {
    const cam1 = VoiceVideoDevice(id: 'cam-1', label: 'WebCam');
    const cam2 = VoiceVideoDevice(id: 'cam-2', label: 'OBS Virtual Camera');
    const audio1 = VoiceAudioDevice(
      id: 'audio-1',
      label: 'CABLE Output',
      isInput: true,
    );

    void stubDevices({
      List<VoiceVideoDevice> video = const [cam1, cam2],
      List<VoiceAudioDevice> audio = const [],
    }) {
      when(() => controller.listVideoDevices()).thenAnswer((_) async => video);
      when(() => controller.listAudioDevices()).thenAnswer((_) async => audio);
    }

    testWidgets('プレビュー・デバイス・設定を表示し、開始でプレビューをハンドオフする', (tester) async {
      stubDevices(audio: const [audio1]);
      final track = _MockLocalVideoTrack();
      when(
        () => controller.prepareDesktopCameraPreview(
          deviceId: any(named: 'deviceId'),
        ),
      ).thenAnswer((_) async => track);
      CameraPickerResult? result;
      await pumpCameraPicker(
        tester,
        onResult: (r) => result = r,
        previewBuilder: (t) => SizedBox.expand(
          key: const Key('test.cameraPreview'),
          child: Text(identical(t, track) ? 'track' : 'other'),
        ),
      );

      expect(find.text(l10n.voiceCameraPickerTitle), findsOneWidget);
      expect(find.byKey(const Key('test.cameraPreview')), findsOneWidget);
      expect(find.byKey(const Key('cameraPicker.videoDevice')), findsOneWidget);
      expect(find.byKey(const Key('cameraPicker.audioDevice')), findsOneWidget);
      expect(
        find.byKey(const Key('cameraPicker.resolution.p1440')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('cameraPicker.fps.60')), findsOneWidget);
      await scrollToKey(tester, const Key('cameraPicker.audioBitrate.256'));
      expect(find.byKey(const Key('cameraPicker.codec.vp9')), findsOneWidget);
      expect(
        tester
            .widget<ChoiceChip>(
              find.byKey(const Key('cameraPicker.audioBitrate.256')),
            )
            .selected,
        isTrue,
      );
      // 音声「なし」では音声ビットレートが無効化される。
      final ignore = tester.widget<IgnorePointer>(
        find
            .ancestor(
              of: find.byKey(const Key('cameraPicker.audioBitrate.320')),
              matching: find.byType(IgnorePointer),
            )
            .first,
      );
      expect(ignore.ignoring, isTrue);

      final startButton = find.byKey(const Key('cameraPicker.startButton'));
      await tester.ensureVisible(startButton);
      await tester.tap(startButton);
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.videoDeviceId, 'cam-1');
      expect(result!.videoDeviceName, 'WebCam');
      expect(result!.audioDeviceId, isNull);
      expect(result!.preparedVideoTrack, same(track));
      verifyNever(() => controller.discardPreparedCameraPreview(track));
    });

    testWidgets('デバイス切替で旧プレビューを解放し、新しいプレビューを表示する', (tester) async {
      stubDevices();
      final track1 = _MockLocalVideoTrack();
      final track2 = _MockLocalVideoTrack();
      when(
        () => controller.prepareDesktopCameraPreview(
          deviceId: any(named: 'deviceId'),
        ),
      ).thenAnswer((invocation) async {
        final id = invocation.namedArguments[#deviceId] as String?;
        return id == 'cam-2' ? track2 : track1;
      });
      await pumpCameraPicker(
        tester,
        previewBuilder: (t) => Text(
          identical(t, track2) ? 'track2' : 'track1',
          key: const Key('test.cameraPreview'),
        ),
      );
      expect(find.text('track1'), findsOneWidget);

      await selectDropdown(
        tester,
        const Key('cameraPicker.videoDevice'),
        'OBS Virtual Camera',
      );

      expect(find.text('track2'), findsOneWidget);
      verify(() => controller.discardPreparedCameraPreview(track1)).called(1);
    });

    testWidgets('キャンセル・閉じる・バリアタップ・Esc でプレビュートラックを破棄する', (tester) async {
      stubDevices();
      Future<void> verifyDismiss(
        Future<void> Function(WidgetTester tester) dismiss,
      ) async {
        final track = _MockLocalVideoTrack();
        when(
          () => controller.prepareDesktopCameraPreview(
            deviceId: any(named: 'deviceId'),
          ),
        ).thenAnswer((_) async => track);
        CameraPickerResult? result;
        await pumpCameraPicker(tester, onResult: (r) => result = r);
        await dismiss(tester);
        await tester.pumpAndSettle();
        expect(result, isNull);
        verify(() => controller.discardPreparedCameraPreview(track)).called(1);
      }

      await verifyDismiss(
        (t) => t.tap(find.byKey(const Key('cameraPicker.cancelButton'))),
      );
      await verifyDismiss(
        (t) => t.tap(find.byKey(const Key('cameraPicker.closeButton'))),
      );
      await verifyDismiss((t) => t.tapAt(const Offset(5, 5)));
      await verifyDismiss((t) => t.sendKeyEvent(LogicalKeyboardKey.escape));
    });

    testWidgets('デバイス列挙中に閉じても逆トランジション中にカメラを開かない', (tester) async {
      final videoGate = Completer<List<VoiceVideoDevice>>();
      when(() => controller.listVideoDevices())
          .thenAnswer((_) => videoGate.future);
      when(() => controller.listAudioDevices())
          .thenAnswer((_) async => const []);
      await pumpCameraPicker(tester, settle: false);

      await tester.tap(find.byKey(const Key('cameraPicker.cancelButton')));
      // 逆トランジション途中に列挙が完了してもプレビュー取得へ進まない。
      await tester.pump(const Duration(milliseconds: 20));
      videoGate.complete(const [cam1]);
      await tester.pumpAndSettle();

      verifyNever(
        () => controller.prepareDesktopCameraPreview(
          deviceId: any(named: 'deviceId'),
        ),
      );
    });

    testWidgets('閉じた直後に開き直しても旧ダイアログと競合せず新プレビューを取得できる', (tester) async {
      stubDevices();
      final tracks = <_MockLocalVideoTrack>[];
      when(
        () => controller.prepareDesktopCameraPreview(
          deviceId: any(named: 'deviceId'),
        ),
      ).thenAnswer((_) async {
        final track = _MockLocalVideoTrack();
        tracks.add(track);
        return track;
      });
      await pumpCameraPicker(
        tester,
        previewBuilder: (t) => Text(
          'track-${tracks.indexOf(t as _MockLocalVideoTrack)}',
          key: const Key('test.cameraPreview'),
        ),
      );
      expect(find.text('track-0'), findsOneWidget);

      // 閉じて逆トランジション完了前にすぐ開き直す。
      await tester.tap(find.byKey(const Key('cameraPicker.cancelButton')));
      await tester.pump(const Duration(milliseconds: 20));
      await tester.tap(find.byKey(const Key('cameraPickerTest.open')));
      await tester.pumpAndSettle();

      expect(find.text('track-1'), findsOneWidget);
      verify(() => controller.discardPreparedCameraPreview(tracks[0]))
          .called(1);
    });

    testWidgets('音声デバイス選択で音声ビットレートが有効になり、設定が保存される', (tester) async {
      stubDevices(audio: const [audio1]);
      final track = _MockLocalVideoTrack();
      when(
        () => controller.prepareDesktopCameraPreview(
          deviceId: any(named: 'deviceId'),
        ),
      ).thenAnswer((_) async => track);
      final container = await pumpCameraPicker(tester);

      await selectDropdown(
        tester,
        const Key('cameraPicker.audioDevice'),
        'CABLE Output',
      );
      expect(
        container
            .read(broadcastSettingsProvider)
            .value!
            .desktopCameraAudioDeviceId,
        'audio-1',
      );
      await scrollToKey(tester, const Key('cameraPicker.audioBitrate.320'));
      final ignore = tester.widget<IgnorePointer>(
        find
            .ancestor(
              of: find.byKey(const Key('cameraPicker.audioBitrate.320')),
              matching: find.byType(IgnorePointer),
            )
            .first,
      );
      expect(ignore.ignoring, isFalse);

      await tapKey(tester, const Key('cameraPicker.audioBitrate.320'));
      expect(
        container
            .read(broadcastSettingsProvider)
            .value!
            .desktopCameraAudioBitrateKbps,
        320,
      );
    });

    testWidgets('デバイスが 0 件なら空表示と再試行を出し開始できない', (tester) async {
      stubDevices(video: const []);
      await pumpCameraPicker(tester);
      expect(find.text(l10n.voiceCameraPickerEmpty), findsOneWidget);
      expect(find.byKey(const Key('cameraPicker.retryButton')), findsOneWidget);
      final start = tester.widget<FilledButton>(
        find.byKey(const Key('cameraPicker.startButton')),
      );
      expect(start.onPressed, isNull);
      verifyNever(
        () => controller.prepareDesktopCameraPreview(
          deviceId: any(named: 'deviceId'),
        ),
      );
    });

    testWidgets('プレビュー取得失敗時にエラーと再試行を表示し、再試行で復旧する', (tester) async {
      stubDevices();
      var calls = 0;
      final track = _MockLocalVideoTrack();
      when(
        () => controller.prepareDesktopCameraPreview(
          deviceId: any(named: 'deviceId'),
        ),
      ).thenAnswer((_) async {
        calls++;
        if (calls == 1) {
          throw const VoiceCameraException(VoiceCameraErrorCode.unavailable);
        }
        return track;
      });
      await pumpCameraPicker(tester);

      expect(find.text(l10n.voiceErrorCameraUnavailable), findsOneWidget);
      expect(find.byKey(const Key('cameraPicker.retryButton')), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('cameraPicker.startButton')),
            )
            .onPressed,
        isNull,
      );

      await tester.tap(find.byKey(const Key('cameraPicker.retryButton')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('test.cameraPreview')), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('cameraPicker.startButton')),
            )
            .onPressed,
        isNotNull,
      );
    });

    testWidgets('プレビュー取得後に設定のデバイスが変わってもプレビューと開始結果が一致する', (tester) async {
      stubDevices();
      final track = _MockLocalVideoTrack();
      when(
        () => controller.prepareDesktopCameraPreview(
          deviceId: any(named: 'deviceId'),
        ),
      ).thenAnswer((_) async => track);
      CameraPickerResult? result;
      final container = await pumpCameraPicker(
        tester,
        onResult: (r) => result = r,
        previewBuilder: (t) => const SizedBox.expand(
          key: Key('test.cameraPreview'),
          child: Text('preview'),
        ),
      );

      // ダイアログ表示中に設定のデバイスだけが外部で変更された場合でも、
      // 表示中プレビューのデバイス（cam-1）を開始結果として返す。
      unawaited(
        container
            .read(broadcastSettingsProvider.notifier)
            .change((s) => s.copyWith(desktopCameraDeviceId: 'cam-2')),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('cameraPicker.startButton')));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.videoDeviceId, 'cam-1');
      expect(result!.videoDeviceName, 'WebCam');
      expect(result!.preparedVideoTrack, same(track));
    });
  });

  group('VoiceRoomView デスクトップカメラ', () {
    testWidgets('カメラ無効設定でもデスクトップではボタンが押せ、ピッカーから開始する', (tester) async {
      when(() => controller.listVideoDevices()).thenAnswer(
        (_) async => const [VoiceVideoDevice(id: 'cam-1', label: 'WebCam')],
      );
      final track = _MockLocalVideoTrack();
      when(
        () => controller.prepareDesktopCameraPreview(
          deviceId: any(named: 'deviceId'),
        ),
      ).thenAnswer((_) async => track);
      await pumpCall(
        tester,
        callState: joinedState(),
        broadcastSettings: const BroadcastSettings(
          backCameraEnabled: false,
          frontCameraEnabled: false,
        ),
        desktopCameraUi: true,
      );

      final button = cameraButton(tester);
      expect(button.onPressed, isNotNull);
      await tester.tap(find.byKey(const Key('voiceRoomView.cameraButton')));
      await tester.pumpAndSettle();

      expect(find.text(l10n.voiceCameraPickerTitle), findsOneWidget);
      await tester.tap(find.byKey(const Key('cameraPicker.startButton')));
      await tester.pumpAndSettle();

      verify(
        () => controller.startDesktopCamera(
          deviceId: 'cam-1',
          deviceName: 'WebCam',
          audioDeviceId: null,
          preparedVideoTrack: track,
        ),
      ).called(1);
    });

    testWidgets('配信中はデバイス名付きツールチップになり、押すと確認なしで停止する', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(cameraEnabled: true)
            .copyWith(cameraDeviceName: 'OBS Virtual Camera'),
        desktopCameraUi: true,
      );

      expect(
        find.byTooltip(l10n.voiceCameraStopWithDevice('OBS Virtual Camera')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('voiceRoomView.cameraButton')));
      await tester.pump();
      expect(find.byType(AlertDialog), findsNothing);
      verify(() => controller.setCameraEnabled(false)).called(1);
    });

    testWidgets('ピッカー表示中に再接続したら開始せずプレビューを破棄して理由を表示する', (tester) async {
      when(() => controller.listVideoDevices()).thenAnswer(
        (_) async => const [VoiceVideoDevice(id: 'cam-1', label: 'WebCam')],
      );
      final track = _MockLocalVideoTrack();
      when(
        () => controller.prepareDesktopCameraPreview(
          deviceId: any(named: 'deviceId'),
        ),
      ).thenAnswer((_) async => track);
      await pumpCall(tester, callState: joinedState(), desktopCameraUi: true);

      await tester.tap(find.byKey(const Key('voiceRoomView.cameraButton')));
      await tester.pumpAndSettle();
      when(() => controller.state)
          .thenReturn(joinedState(status: VoiceConnectionStatus.reconnecting));
      await tester.tap(find.byKey(const Key('cameraPicker.startButton')));
      await tester.pumpAndSettle();

      expect(find.text(l10n.voiceCameraNotConnected), findsOneWidget);
      verify(() => controller.discardPreparedCameraPreview(track)).called(1);
      verifyNever(
        () => controller.startDesktopCamera(
          deviceId: any(named: 'deviceId'),
          deviceName: any(named: 'deviceName'),
          audioDeviceId: any(named: 'audioDeviceId'),
          preparedVideoTrack: any(named: 'preparedVideoTrack'),
        ),
      );
    });

    testWidgets('開始に失敗したら理由を SnackBar で表示する', (tester) async {
      when(() => controller.listVideoDevices()).thenAnswer(
        (_) async => const [VoiceVideoDevice(id: 'cam-1', label: 'WebCam')],
      );
      final track = _MockLocalVideoTrack();
      when(
        () => controller.prepareDesktopCameraPreview(
          deviceId: any(named: 'deviceId'),
        ),
      ).thenAnswer((_) async => track);
      when(
        () => controller.startDesktopCamera(
          deviceId: any(named: 'deviceId'),
          deviceName: any(named: 'deviceName'),
          audioDeviceId: any(named: 'audioDeviceId'),
          preparedVideoTrack: any(named: 'preparedVideoTrack'),
        ),
      ).thenAnswer(
        (_) => Future<void>.error(
          const VoiceCameraException(VoiceCameraErrorCode.publishFailed),
        ),
      );
      await pumpCall(tester, callState: joinedState(), desktopCameraUi: true);

      await tester.tap(find.byKey(const Key('voiceRoomView.cameraButton')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('cameraPicker.startButton')));
      await tester.pumpAndSettle();

      expect(find.text(l10n.voiceErrorCameraPublishFailed), findsOneWidget);
    });
  });

  group('resolveVideoMirrorMode', () {
    VoiceVideoStream stream({
      required bool isLocal,
      VoiceCameraFacing? facing,
      VoiceVideoSource source = VoiceVideoSource.camera,
    }) => VoiceVideoStream(
      streamId: 'stream',
      userId: '@user:example.org',
      deviceId: 'DEV',
      displayName: 'User',
      source: source,
      isLocal: isLocal,
      cameraFacing: facing,
    );

    test('ローカルフロントはミラー', () {
      expect(
        resolveVideoMirrorMode(
          stream(isLocal: true, facing: VoiceCameraFacing.front),
        ),
        lk.VideoViewMirrorMode.mirror,
      );
    });

    test('ローカルリアは正像', () {
      expect(
        resolveVideoMirrorMode(
          stream(isLocal: true, facing: VoiceCameraFacing.back),
        ),
        lk.VideoViewMirrorMode.off,
      );
    });

    test('リモートはカメラ向きや向き不明でも正像', () {
      expect(
        resolveVideoMirrorMode(
          stream(isLocal: false, facing: VoiceCameraFacing.front),
        ),
        lk.VideoViewMirrorMode.off,
      );
      expect(
        resolveVideoMirrorMode(stream(isLocal: false)),
        lk.VideoViewMirrorMode.off,
      );
    });

    test('ローカル画面共有はカメラ向きがあっても正像', () {
      expect(
        resolveVideoMirrorMode(
          stream(
            isLocal: true,
            source: VoiceVideoSource.screenShare,
            facing: VoiceCameraFacing.front,
          ),
        ),
        lk.VideoViewMirrorMode.off,
      );
      expect(
        resolveVideoMirrorMode(
          stream(isLocal: true, source: VoiceVideoSource.screenShare),
        ),
        lk.VideoViewMirrorMode.off,
      );
    });
  });
}
