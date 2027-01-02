// 画面共有 UI（通話バーのボタン・ピッカー・ローカル配信タイルの停止・設定画面）の
// ウィジェットテスト。プラットフォーム判定は voiceScreenShareUiSupportedProvider を
// 各テストで明示的に override し、ホスト OS に依存させない。

import 'dart:async';

import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/app/widgets/mv_card.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/settings/settings_page.dart';
import 'package:sardry/features/voice/audio_settings.dart';
import 'package:sardry/features/voice/broadcast_settings.dart';
import 'package:sardry/features/voice/ui/screen_share_picker_dialog.dart';
import 'package:sardry/features/voice/ui/screen_share_settings_page.dart';
import 'package:sardry/features/voice/ui/video_stream_tile.dart';
import 'package:sardry/features/voice/ui/voice_room_view.dart';
import 'package:sardry/features/voice/ui/whip_preview_view.dart';
import 'package:sardry/features/voice/ui/whip_settings_section.dart';
import 'package:sardry/features/voice/ui/whip_stats_section.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_error_format.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/features/voice/whip/whip_models.dart';
import 'package:sardry/features/voice/whip/whip_providers.dart';
import 'package:sardry/features/voice/whip/whip_session.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'whip_test_support.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _MockVoiceController extends Mock implements VoiceController {}

class _MockLocalVideoTrack extends Mock implements lk.LocalVideoTrack {}

class _MockLocalAudioTrack extends Mock implements lk.LocalAudioTrack {}

class _FixedAudioSettingsNotifier extends AudioSettingsNotifier {
  @override
  Future<AudioSettings> build() async => const AudioSettings();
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
  const localScreenShareId = '$me|$myDevice|screenShare';
  const localCameraId = '$me|$myDevice|camera';
  const alice = VoiceParticipant(
    userId: '@alice:example.org',
    deviceId: 'DEV1',
    displayName: 'Alice',
  );
  final l10n = lookupAppLocalizations(const Locale('ja'));

  const monitor = VoiceScreenShareSource(
    id: 'screen:1',
    name: 'モニター 1',
    isWindow: false,
  );
  const terminal = VoiceScreenShareSource(
    id: 'window:1',
    name: 'ターミナル',
    isWindow: true,
  );

  late _MockClient client;
  late _MockRoom room;
  late _MockVoiceController controller;

  setUpAll(() {
    registerFallbackValue(const RoomId(roomId));
    registerFallbackValue(_MockRoom());
    registerFallbackValue(const AudioSettings());
    registerFallbackValue(const BroadcastSettings());
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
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
    when(() => client.userID).thenReturn(const UserId(me));
    when(() => client.deviceName).thenReturn('device');
    when(() => client.deviceID).thenReturn(const DeviceId(myDevice));
    when(() => client.fetchOwnProfile()).thenAnswer(
      (_) async => Profile(userId: const UserId(me), displayName: 'Me'),
    );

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
    when(() => controller.leave()).thenAnswer((_) async {});
    when(() => controller.join(any())).thenAnswer((_) async {});
    when(() => controller.setMuted(any())).thenAnswer((_) async {});
    when(() => controller.setDeafened(any())).thenAnswer((_) async {});
    when(() => controller.stopScreenShare()).thenAnswer((_) async {});
    when(
      () => controller.startScreenShare(
        sourceId: any(named: 'sourceId'),
        sourceName: any(named: 'sourceName'),
      ),
    ).thenAnswer((_) async {});
    when(() => controller.listScreenShareSources())
        .thenAnswer((_) async => [monitor]);
    when(() => controller.refreshWhipSendStats()).thenAnswer((_) async => null);
  });

  VoiceVideoStream localScreenShare() => const VoiceVideoStream(
    streamId: localScreenShareId,
    userId: me,
    deviceId: myDevice,
    displayName: '自分',
    source: VoiceVideoSource.screenShare,
    trackId: 'TR_share',
    isLocal: true,
  );

  VoiceVideoStream localCamera() => const VoiceVideoStream(
    streamId: localCameraId,
    userId: me,
    deviceId: myDevice,
    displayName: '自分',
    source: VoiceVideoSource.camera,
    trackId: 'TR_cam',
    isLocal: true,
    cameraFacing: VoiceCameraFacing.back,
  );

  VoiceCallState joinedState({
    bool cameraEnabled = false,
    bool screenShareEnabled = false,
    bool screenShareBusy = false,
    String? screenShareSourceName,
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
    screenShareEnabled: screenShareEnabled,
    screenShareBusy: screenShareBusy,
    screenShareSourceName: screenShareSourceName,
  );

  Future<ProviderContainer> pumpCall(
    WidgetTester tester, {
    required VoiceCallState callState,
    bool screenShareUiSupported = true,
    bool cameraUiSupported = false,
    bool nativePicker = false,
    bool whipPreviewEnabled = true,
    WhipRuntime? whipRuntime,
    Widget Function(WhipPreviewSource source)? whipPreviewBuilder,
    Size size = const Size(1200, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    when(() => controller.state).thenReturn(callState);

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        syncTickProvider.overrideWith((ref) => const Stream<int>.empty()),
        voiceControllerProvider.overrideWithValue(controller),
        voiceCallStateProvider.overrideWith((ref) => Stream.value(callState)),
        roomVoiceParticipantsProvider(roomId)
            .overrideWith((ref) => Stream.value(callState.participants)),
        audioSettingsProvider.overrideWith(_FixedAudioSettingsNotifier.new),
        broadcastSettingsProvider.overrideWith(
          () => _FixedBroadcastSettingsNotifier(const BroadcastSettings()),
        ),
        voiceCameraUiSupportedProvider.overrideWithValue(cameraUiSupported),
        voiceScreenShareUiSupportedProvider.overrideWithValue(
          screenShareUiSupported,
        ),
        voiceScreenShareNativePickerProvider.overrideWithValue(nativePicker),
        screenShareNativePreviewBuilderProvider.overrideWithValue(
          (_) => const SizedBox.shrink(),
        ),
        whipInputSupportedProvider.overrideWith(
          (ref) => Future.value(whipRuntime != null),
        ),
        whipPreviewEnabledProvider.overrideWith(
          () => MutableWhipPreviewNotifier(whipPreviewEnabled),
        ),
        whipRuntimeProvider.overrideWith(
          () => whipRuntime ?? FakeWhipRuntime(),
        ),
        if (whipPreviewBuilder != null)
          whipPreviewBuilderProvider.overrideWithValue(whipPreviewBuilder),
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
          home: const Scaffold(body: VoiceRoomView(roomId: roomId)),
        ),
      ),
    );
    // ローカル配信のプレビューは購読前ローディング（無限アニメーション）を
    // 表示することがあるため、pumpAndSettle は使わない。
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();
    return container;
  }

  Future<ProviderContainer> pumpPicker(
    WidgetTester tester, {
    Size size = const Size(900, 1000),
    BroadcastSettings broadcastSettings = const BroadcastSettings(),
    bool nativePicker = false,
    bool whipSupported = false,
    WhipRuntime? whipRuntime,
    Widget Function(lk.LocalVideoTrack track)? nativePreviewBuilder,
    Widget Function(WhipPreviewSource source)? whipPreviewBuilder,
    bool whipPreviewEnabled = true,
    ValueChanged<ScreenSharePickerResult?>? onResult,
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
        voiceScreenShareNativePickerProvider.overrideWithValue(nativePicker),
        if (whipSupported)
          whipInputSupportedProvider.overrideWith((ref) => Future.value(true)),
        if (whipRuntime != null)
          whipRuntimeProvider.overrideWith(() => whipRuntime),
        whipPreviewEnabledProvider.overrideWith(
          () => MutableWhipPreviewNotifier(whipPreviewEnabled),
        ),
        if (whipPreviewBuilder != null)
          whipPreviewBuilderProvider.overrideWithValue(whipPreviewBuilder),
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
                  key: const Key('screenSharePickerTest.open'),
                  onPressed: () async {
                    final result = await showScreenSharePickerDialog(
                      context,
                      nativePreviewBuilder: nativePreviewBuilder,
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
    await tester.tap(find.byKey(const Key('screenSharePickerTest.open')));
    await tester.pumpAndSettle();
    return container;
  }

  Future<ProviderContainer> pumpSettingsPage(
    WidgetTester tester, {
    required bool screenShareUiSupported,
    BroadcastSettings initial = const BroadcastSettings(),
    Size size = const Size(1000, 900),
    bool directScreenSharePage = false,
    bool whipSupported = false,
    WhipRuntime? whipRuntime,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        voiceControllerProvider.overrideWithValue(controller),
        audioSettingsProvider.overrideWith(_FixedAudioSettingsNotifier.new),
        broadcastSettingsProvider.overrideWith(
          () => _FixedBroadcastSettingsNotifier(initial),
        ),
        // このファイルは画面共有のテストなので、カメラ節は明示的に無効にする。
        voiceCameraUiSupportedProvider.overrideWithValue(false),
        voiceScreenShareUiSupportedProvider.overrideWithValue(
          screenShareUiSupported,
        ),
        if (whipSupported)
          whipInputSupportedProvider.overrideWith((ref) => Future.value(true)),
        if (whipRuntime != null)
          whipRuntimeProvider.overrideWith(() => whipRuntime),
      ],
    );
    addTearDown(container.dispose);

    final page = directScreenSharePage
        ? const Scaffold(body: ScreenShareSettingsPage())
        : const SettingsPage();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: page,
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  /// WHIP 単体 Widget (`WhipSettingsSection` / `WhipStatsSection` / `WhipPreviewView`) を直接マウントする。
  Future<ProviderContainer> pumpWhipWidget(
    WidgetTester tester, {
    required Widget child,
    WhipRuntime? whipRuntime,
    bool whipPreviewEnabled = true,
    Widget Function(WhipPreviewSource source)? whipPreviewBuilder,
    ValueNotifier<bool>? tickerEnabled,
    bool settle = true,
  }) async {
    tester.view.physicalSize = const Size(900, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: [
        voiceControllerProvider.overrideWithValue(controller),
        whipRuntimeProvider.overrideWith(
          () => whipRuntime ?? FakeWhipRuntime(),
        ),
        whipPreviewEnabledProvider.overrideWith(
          () => MutableWhipPreviewNotifier(whipPreviewEnabled),
        ),
        if (whipPreviewBuilder != null)
          whipPreviewBuilderProvider.overrideWithValue(whipPreviewBuilder),
      ],
    );
    addTearDown(container.dispose);

    final body = Scaffold(body: SingleChildScrollView(child: child));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildAppTheme(AppBuiltinThemes.green.dark),
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: tickerEnabled == null
              ? body
              : ValueListenableBuilder<bool>(
                  valueListenable: tickerEnabled,
                  builder: (_, enabled, _) =>
                      TickerMode(enabled: enabled, child: body),
                ),
        ),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }
    return container;
  }

  MvRoundButton screenShareButton(WidgetTester tester) =>
      tester.widget<MvRoundButton>(
        find.byKey(const Key('voiceRoomView.screenShareButton')),
      );

  Finder screenShareSettingsScrollable() => find
      .descendant(
        of: find.byType(ScreenShareSettingsPage),
        matching: find.byType(Scrollable),
      )
      .first;

  group('通話バーの画面共有ボタン', () {
    testWidgets('非対応環境では表示しない', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(),
        screenShareUiSupported: false,
      );
      expect(
        find.byKey(const Key('voiceRoomView.screenShareButton')),
        findsNothing,
      );
    });

    testWidgets('対応環境では表示し、ピッカーで選んだソースで開始する', (tester) async {
      await pumpCall(tester, callState: joinedState());

      final button = screenShareButton(tester);
      expect(button.icon, Icons.screen_share_outlined);
      expect(button.onPressed, isNotNull);
      expect(find.byTooltip(l10n.voiceScreenShareStart), findsOneWidget);

      await tester.tap(
        find.byKey(const Key('voiceRoomView.screenShareButton')),
      );
      await tester.pumpAndSettle();
      expect(find.text(l10n.voiceScreenSharePickerTitle), findsOneWidget);

      await tester.tap(
        find.byKey(const Key('screenSharePicker.source.screen:1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('screenSharePicker.startButton')));
      await tester.pumpAndSettle();

      verify(
        () => controller.startScreenShare(
          sourceId: 'screen:1',
          sourceName: 'モニター 1',
        ),
      ).called(1);
    });

    testWidgets('ピッカーをキャンセルしたら開始せず SnackBar も出さない', (tester) async {
      await pumpCall(tester, callState: joinedState());

      await tester.tap(
        find.byKey(const Key('voiceRoomView.screenShareButton')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('screenSharePicker.cancelButton')));
      await tester.pumpAndSettle();

      verifyNever(
        () => controller.startScreenShare(
          sourceId: any(named: 'sourceId'),
          sourceName: any(named: 'sourceName'),
        ),
      );
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('ピッカー表示中に再接続したら開始せず理由を表示する', (tester) async {
      await pumpCall(tester, callState: joinedState());

      await tester.tap(
        find.byKey(const Key('voiceRoomView.screenShareButton')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('screenSharePicker.source.screen:1')),
      );
      await tester.pumpAndSettle();

      // ピッカーを開いたまま接続が切れた状況を再現する。
      when(() => controller.state)
          .thenReturn(joinedState(status: VoiceConnectionStatus.reconnecting));

      await tester.tap(find.byKey(const Key('screenSharePicker.startButton')));
      await tester.pumpAndSettle();

      verifyNever(
        () => controller.startScreenShare(
          sourceId: any(named: 'sourceId'),
          sourceName: any(named: 'sourceName'),
        ),
      );
      expect(find.text(l10n.voiceScreenShareNotConnected), findsOneWidget);
    });

    testWidgets('Wayland ネイティブポータルで事前取得した画面を共有開始でき、別ルーム移動時は破棄する', (
      tester,
    ) async {
      final firstPrepared = PreparedScreenShare(
        videoTrack: _MockLocalVideoTrack(),
      );
      final secondPrepared = PreparedScreenShare(
        videoTrack: _MockLocalVideoTrack(),
      );
      var count = 0;
      when(() => controller.prepareScreenShare(captureScreenAudio: true))
          .thenAnswer((_) async {
            count++;
            return count == 1 ? firstPrepared : secondPrepared;
          });
      when(() => controller.startPreparedScreenShare(firstPrepared))
          .thenAnswer((_) async {});
      when(() => controller.discardPreparedScreenShare(secondPrepared))
          .thenAnswer((_) async {});

      await pumpCall(tester, callState: joinedState(), nativePicker: true);

      // 1 回目: 接続中のまま確定 → startPreparedScreenShare が呼ばれる。
      await tester.tap(
        find.byKey(const Key('voiceRoomView.screenShareButton')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('screenSharePicker.selectNativeButton')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('screenSharePicker.startButton')));
      await tester.pumpAndSettle();
      verify(() => controller.startPreparedScreenShare(firstPrepared))
          .called(1);

      // 2 回目: ピッカー表示中に別ルームへ移動 → discardPreparedScreenShare と SnackBar。
      await tester.tap(
        find.byKey(const Key('voiceRoomView.screenShareButton')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('screenSharePicker.selectNativeButton')),
      );
      await tester.pumpAndSettle();
      when(() => controller.state).thenReturn(
        const VoiceCallState(
          roomId: '!other:example.org',
          status: VoiceConnectionStatus.connected,
        ),
      );
      await tester.tap(find.byKey(const Key('screenSharePicker.startButton')));
      await tester.pumpAndSettle();

      verify(() => controller.discardPreparedScreenShare(secondPrepared))
          .called(1);
      verifyNever(() => controller.startPreparedScreenShare(secondPrepared));
      expect(find.text(l10n.voiceScreenShareNotConnected), findsOneWidget);
    });

    testWidgets('ピッカー表示中に別ルームへ移動したら開始せず理由を表示する', (tester) async {
      await pumpCall(tester, callState: joinedState());

      await tester.tap(
        find.byKey(const Key('voiceRoomView.screenShareButton')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('screenSharePicker.source.screen:1')),
      );
      await tester.pumpAndSettle();

      // ピッカーを開いたまま別ルームへ移動した状況を再現する。
      when(() => controller.state).thenReturn(
        const VoiceCallState(
          roomId: '!other:example.org',
          status: VoiceConnectionStatus.connected,
        ),
      );

      await tester.tap(find.byKey(const Key('screenSharePicker.startButton')));
      await tester.pumpAndSettle();

      verifyNever(
        () => controller.startScreenShare(
          sourceId: any(named: 'sourceId'),
          sourceName: any(named: 'sourceName'),
        ),
      );
      expect(find.text(l10n.voiceScreenShareNotConnected), findsOneWidget);
    });

    testWidgets('開始に失敗したら理由を SnackBar で表示する', (tester) async {
      when(
        () => controller.startScreenShare(
          sourceId: any(named: 'sourceId'),
          sourceName: any(named: 'sourceName'),
        ),
      ).thenThrow(
        const VoiceScreenShareException(
          VoiceScreenShareErrorCode.permissionDenied,
        ),
      );
      await pumpCall(tester, callState: joinedState());

      await tester.tap(
        find.byKey(const Key('voiceRoomView.screenShareButton')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('screenSharePicker.source.screen:1')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('screenSharePicker.startButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        find.text(l10n.voiceErrorScreenSharePermissionDenied),
        findsOneWidget,
      );
    });

    testWidgets('共有中はアクティブ表示になり、押すと停止する', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          screenShareEnabled: true,
          screenShareSourceName: 'モニター 1',
        ),
      );

      final button = screenShareButton(tester);
      expect(button.icon, Icons.stop_screen_share_outlined);
      expect(button.background, AppBuiltinThemes.green.dark.accentSurface);
      expect(button.foreground, AppBuiltinThemes.green.dark.accentText);
      expect(button.tooltip, l10n.voiceScreenShareStopWithSource('モニター 1'));

      await tester.tap(
        find.byKey(const Key('voiceRoomView.screenShareButton')),
      );
      await tester.pump();

      verify(() => controller.stopScreenShare()).called(1);
    });

    testWidgets('処理中（busy）は押せない', (tester) async {
      await pumpCall(tester, callState: joinedState(screenShareBusy: true));
      expect(screenShareButton(tester).onPressed, isNull);
    });

    testWidgets('未接続で未共有なら押せない（共有中は停止できる）', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(status: VoiceConnectionStatus.reconnecting),
      );
      expect(screenShareButton(tester).onPressed, isNull);

      await pumpCall(
        tester,
        callState: joinedState(
          screenShareEnabled: true,
          status: VoiceConnectionStatus.reconnecting,
        ),
      );
      expect(screenShareButton(tester).onPressed, isNotNull);
    });

    testWidgets('400px 幅でもコントロールバーがオーバーフローしない', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(),
        cameraUiSupported: true,
        size: const Size(400, 700),
      );

      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const Key('voiceRoomView.screenShareButton')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('voiceRoomView.cameraButton')),
        findsOneWidget,
      );
    });
  });

  group('配信中の画質パネル・統計', () {
    testWidgets('共有中も画質パネルを開くボタンや統計を表示しない', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          screenShareEnabled: true,
          streams: [localScreenShare()],
          watched: {localScreenShareId},
        ),
      );

      expect(find.byTooltip('配信の画質'), findsNothing);
      expect(find.byKey(const Key('screenShareStats')), findsNothing);
      expect(
        find.byKey(const Key('voiceRoomView.screenShareButton')),
        findsOneWidget,
      );
    });
  });

  group('ローカル配信タイルの停止', () {
    testWidgets('画面共有タイルの × は画面共有だけを停止する', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          screenShareEnabled: true,
          streams: [localScreenShare()],
          watched: {localScreenShareId},
        ),
      );

      final tile = find.byKey(const ValueKey(localScreenShareId));
      expect(
        find.descendant(
          of: tile,
          matching: find.byTooltip(l10n.voiceScreenShareStop),
        ),
        findsOneWidget,
      );

      await tester.tap(
        find.descendant(
          of: tile,
          matching: find.byType(StreamStopWatchingButton),
        ),
      );
      await tester.pump();

      verify(() => controller.stopScreenShare()).called(1);
      verifyNever(() => controller.setCameraEnabled(any()));
    });

    testWidgets('カメラタイルの × はカメラだけを停止する', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          cameraEnabled: true,
          streams: [localCamera()],
          watched: {localCameraId},
        ),
      );

      final tile = find.byKey(const ValueKey(localCameraId));
      expect(
        find.descendant(
          of: tile,
          matching: find.byTooltip(l10n.voiceCameraStop),
        ),
        findsOneWidget,
      );

      await tester.tap(
        find.descendant(
          of: tile,
          matching: find.byType(StreamStopWatchingButton),
        ),
      );
      await tester.pump();

      verify(() => controller.setCameraEnabled(false)).called(1);
      verifyNever(() => controller.stopScreenShare());
    });

    testWidgets('画面共有タイルにはカメラ切替ボタンを出さない', (tester) async {
      await pumpCall(
        tester,
        callState: joinedState(
          cameraEnabled: true,
          screenShareEnabled: true,
          streams: [localScreenShare(), localCamera()],
          watched: {localScreenShareId, localCameraId},
        ),
      );

      expect(
        find.descendant(
          of: find.byKey(const ValueKey(localScreenShareId)),
          matching: find.byType(StreamCameraSwitchButton),
        ),
        findsNothing,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey(localCameraId)),
          matching: find.byType(StreamCameraSwitchButton),
        ),
        findsOneWidget,
      );
    });
  });

  group('画面共有ピッカー', () {
    FilledButton startButton(WidgetTester tester) =>
        tester.widget<FilledButton>(
          find.byKey(const Key('screenSharePicker.startButton')),
        );

    Future<void> reveal(
      WidgetTester tester,
      Finder finder, {
      bool settle = true,
    }) async {
      await tester.ensureVisible(finder);
      if (settle) {
        await tester.pumpAndSettle();
      } else {
        await tester.pump();
      }
    }

    testWidgets('タブを切り替えると選択が解除され、開始できなくなる', (tester) async {
      when(() => controller.listScreenShareSources())
          .thenAnswer((_) async => [monitor, terminal]);
      await pumpPicker(tester);

      await tester.tap(find.byKey(const Key('screenSharePicker.tabWindow')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const Key('screenSharePicker.source.window:1')),
      );
      await tester.pumpAndSettle();
      expect(startButton(tester).onPressed, isNotNull);

      await tester.tap(find.byKey(const Key('screenSharePicker.tabScreen')));
      await tester.pumpAndSettle();
      expect(startButton(tester).onPressed, isNull);

      // 戻しても選択は復活しない。
      await tester.tap(find.byKey(const Key('screenSharePicker.tabWindow')));
      await tester.pumpAndSettle();
      expect(startButton(tester).onPressed, isNull);
    });

    testWidgets('読み込み中は開始できない', (tester) async {
      await pumpPicker(tester);
      await tester.tap(
        find.byKey(const Key('screenSharePicker.source.screen:1')),
      );
      await tester.pumpAndSettle();
      expect(startButton(tester).onPressed, isNotNull);

      final pending = Completer<List<VoiceScreenShareSource>>();
      when(() => controller.listScreenShareSources())
          .thenAnswer((_) => pending.future);
      await tester.tap(find.byKey(const Key('screenSharePicker.reloadButton')));
      await tester.pump();

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(startButton(tester).onPressed, isNull);

      pending.complete([monitor]);
      await tester.pumpAndSettle();
      expect(startButton(tester).onPressed, isNotNull);
    });

    testWidgets('取得に失敗したら開始できず、専用の文言を出す', (tester) async {
      await pumpPicker(tester);
      await tester.tap(
        find.byKey(const Key('screenSharePicker.source.screen:1')),
      );
      await tester.pumpAndSettle();
      expect(startButton(tester).onPressed, isNotNull);

      when(() => controller.listScreenShareSources())
          .thenAnswer((_) async => throw StateError('boom'));
      await tester.tap(find.byKey(const Key('screenSharePicker.reloadButton')));
      await tester.pumpAndSettle();

      expect(startButton(tester).onPressed, isNull);
      expect(find.text(l10n.voiceScreenShareSourcesError), findsOneWidget);
      expect(find.textContaining('boom'), findsNothing);
    });

    testWidgets('ソースが 0 件なら空表示を出し、開始できない', (tester) async {
      when(() => controller.listScreenShareSources())
          .thenAnswer((_) async => const []);
      await pumpPicker(tester);

      expect(
        find.byKey(const Key('screenSharePicker.emptyScreens')),
        findsOneWidget,
      );
      expect(find.text(l10n.voiceScreenShareEmptyScreens), findsOneWidget);
      expect(startButton(tester).onPressed, isNull);

      await tester.tap(find.byKey(const Key('screenSharePicker.tabWindow')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('screenSharePicker.emptyWindows')),
        findsOneWidget,
      );
    });

    testWidgets('解像度・FPS・ビットレート・コーデック・音声の変更が設定へ保存される', (tester) async {
      final container = await pumpPicker(tester);

      // 解像度はプリセットのみで、カスタム解像度の入力は無い。
      expect(
        find.byKey(const Key('screenSharePicker.resolution.custom')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('screenSharePicker.customWidth')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('screenSharePicker.customHeight')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('screenSharePicker.fpsSlider')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('screenSharePicker.bitrateInput')),
        findsNothing,
      );

      await tester.tap(
        find.byKey(const Key('screenSharePicker.resolution.p480')),
      );
      await tester.pumpAndSettle();
      expect(
        container.read(broadcastSettingsProvider).value?.screenShareResolution,
        ScreenShareResolution.p480,
      );

      await tester.tap(
        find.byKey(const Key('screenSharePicker.resolution.p2160')),
      );
      await tester.pumpAndSettle();
      expect(
        container.read(broadcastSettingsProvider).value?.screenShareResolution,
        ScreenShareResolution.p2160,
      );

      await tester.tap(
        find.byKey(const Key('screenSharePicker.resolution.p720')),
      );
      await tester.pumpAndSettle();
      expect(
        container.read(broadcastSettingsProvider).value?.screenShareResolution,
        ScreenShareResolution.p720,
      );
      verify(
        () => controller.updateBroadcastSettings(
          const BroadcastSettings(
            screenShareResolution: ScreenShareResolution.p720,
          ),
        ),
      ).called(1);

      // FPS は 5 / 30 / 60 のボタンのみ。
      for (final fps in [5, 30, 60]) {
        expect(find.byKey(Key('screenSharePicker.fps.$fps')), findsOneWidget);
      }
      final fps60 = find.byKey(const Key('screenSharePicker.fps.60'));
      await reveal(tester, fps60);
      await tester.tap(fps60);
      await tester.pumpAndSettle();
      expect(
        container.read(broadcastSettingsProvider).value?.screenShareFps,
        60,
      );
      final fps5 = find.byKey(const Key('screenSharePicker.fps.5'));
      await reveal(tester, fps5);
      await tester.tap(fps5);
      await tester.pumpAndSettle();
      expect(
        container.read(broadcastSettingsProvider).value?.screenShareFps,
        5,
      );

      final bitrateSlider = find.byKey(
        const Key('screenSharePicker.bitrateSlider'),
      );
      await reveal(tester, bitrateSlider);
      final bitrateRect = tester.getRect(bitrateSlider);
      await tester.tapAt(Offset(bitrateRect.right - 4, bitrateRect.center.dy));
      await tester.pumpAndSettle();
      expect(
        container.read(broadcastSettingsProvider).value?.screenShareBitrateKbps,
        kMaxScreenShareBitrateKbps,
      );
      expect(kMaxScreenShareBitrateKbps, 20000);

      expect(ScreenShareCodec.values, [
        ScreenShareCodec.vp9,
        ScreenShareCodec.h264,
      ]);
      for (final codec in ScreenShareCodec.values) {
        expect(
          find.byKey(Key('screenSharePicker.codec.${codec.name}')),
          findsOneWidget,
        );
      }
      expect(
        find.byKey(const Key('screenSharePicker.codec.vp8')),
        findsNothing,
      );
      expect(
        container.read(broadcastSettingsProvider).value?.screenShareCodec,
        ScreenShareCodec.vp9,
      );
      final h264 = find.byKey(const Key('screenSharePicker.codec.h264'));
      await reveal(tester, h264);
      await tester.tap(h264);
      await tester.pumpAndSettle();
      expect(
        container.read(broadcastSettingsProvider).value?.screenShareCodec,
        ScreenShareCodec.h264,
      );
      final vp9 = find.byKey(const Key('screenSharePicker.codec.vp9'));
      await reveal(tester, vp9);
      await tester.tap(vp9);
      await tester.pumpAndSettle();
      expect(
        container.read(broadcastSettingsProvider).value?.screenShareCodec,
        ScreenShareCodec.vp9,
      );

      final autoBitrate = find.byKey(
        const Key('screenSharePicker.bitrateAutoButton'),
      );
      await reveal(tester, autoBitrate);
      await tester.tap(autoBitrate);
      await tester.pumpAndSettle();
      // 現時点の設定は 720p / 5fps / VP9 -> 700 kbps。
      expect(
        container.read(broadcastSettingsProvider).value?.screenShareBitrateKbps,
        700,
      );

      final audioSwitch = find.descendant(
        of: find.byKey(const Key('screenSharePicker.audioToggle')),
        matching: find.byType(Switch),
      );
      await reveal(tester, audioSwitch);
      await tester.tap(audioSwitch);
      await tester.pumpAndSettle();
      expect(
        container
            .read(broadcastSettingsProvider)
            .value
            ?.screenShareAudioEnabled,
        isTrue,
      );
    });

    testWidgets('キャンセルすると null を返す', (tester) async {
      ScreenSharePickerResult? result;
      var completed = false;
      await pumpPicker(
        tester,
        onResult: (value) {
          result = value;
          completed = true;
        },
      );

      await tester.tap(find.byKey(const Key('screenSharePicker.cancelButton')));
      await tester.pumpAndSettle();

      expect(completed, isTrue);
      expect(result, isNull);
    });

    testWidgets(
      'ネイティブポータル環境（Wayland）ではボタンから画面を選択して開始でき、選び直し・キャンセル時は旧トラックを破棄する',
      (tester) async {
        final firstPrepared = PreparedScreenShare(
          videoTrack: _MockLocalVideoTrack(),
        );
        final secondPrepared = PreparedScreenShare(
          videoTrack: _MockLocalVideoTrack(),
        );
        var prepareCount = 0;
        when(() => controller.prepareScreenShare(captureScreenAudio: true))
            .thenAnswer((_) async {
              prepareCount++;
              return prepareCount == 1 ? firstPrepared : secondPrepared;
            });
        when(() => controller.discardPreparedScreenShare(firstPrepared))
            .thenAnswer((_) async {});
        when(() => controller.discardPreparedScreenShare(secondPrepared))
            .thenAnswer((_) async {});

        ScreenSharePickerResult? result;
        await pumpPicker(
          tester,
          nativePicker: true,
          nativePreviewBuilder: (_) =>
              const SizedBox(key: Key('test.nativePreview')),
          onResult: (value) => result = value,
        );

        verifyNever(() => controller.listScreenShareSources());
        expect(
          find.byKey(const Key('screenSharePicker.tabScreen')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('screenSharePicker.tabWindow')),
          findsNothing,
        );
        expect(
          find.byKey(const Key('screenSharePicker.reloadButton')),
          findsNothing,
        );
        // 未選択の間は「共有を開始」を押せない。
        expect(
          tester
              .widget<FilledButton>(
                find.byKey(const Key('screenSharePicker.startButton')),
              )
              .onPressed,
          isNull,
        );

        // 1 回目の選択で OS ポータル（prepareScreenShare）が呼ばれプレビューが出る。
        await tester.tap(
          find.byKey(const Key('screenSharePicker.selectNativeButton')),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('test.nativePreview')), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(
                find.byKey(const Key('screenSharePicker.startButton')),
              )
              .onPressed,
          isNotNull,
        );

        // 選び直すと 1 回目の準備トラックが破棄され、2 回目の準備トラックに切り替わる。
        await tester.tap(
          find.byKey(const Key('screenSharePicker.selectNativeButton')),
        );
        await tester.pumpAndSettle();
        verify(() => controller.discardPreparedScreenShare(firstPrepared))
            .called(1);

        // 「共有を開始」を押すと 2 回目の準備トラックが返り、破棄されない。
        await tester.tap(
          find.byKey(const Key('screenSharePicker.startButton')),
        );
        await tester.pumpAndSettle();
        expect(result?.prepared, same(secondPrepared));
        verifyNever(
          () => controller.discardPreparedScreenShare(secondPrepared),
        );
      },
    );

    testWidgets('ネイティブポータルで選択後にキャンセルすると事前取得済みトラックを破棄する', (tester) async {
      final prepared = PreparedScreenShare(videoTrack: _MockLocalVideoTrack());
      when(() => controller.prepareScreenShare(captureScreenAudio: true))
          .thenAnswer((_) async => prepared);
      when(() => controller.discardPreparedScreenShare(prepared))
          .thenAnswer((_) async {});

      await pumpPicker(
        tester,
        nativePicker: true,
        nativePreviewBuilder: (_) => const SizedBox.shrink(),
      );

      await tester.tap(
        find.byKey(const Key('screenSharePicker.selectNativeButton')),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('screenSharePicker.cancelButton')));
      await tester.pumpAndSettle();

      verify(() => controller.discardPreparedScreenShare(prepared)).called(1);
    });

    testWidgets('ネイティブポータル待機中にダイアログを閉じても取得完了後にトラックを破棄する', (tester) async {
      final completer = Completer<PreparedScreenShare>();
      final prepared = PreparedScreenShare(videoTrack: _MockLocalVideoTrack());
      when(() => controller.prepareScreenShare(captureScreenAudio: true))
          .thenAnswer((_) => completer.future);
      when(() => controller.discardPreparedScreenShare(prepared))
          .thenAnswer((_) async {});

      await pumpPicker(
        tester,
        nativePicker: true,
        nativePreviewBuilder: (_) => const SizedBox.shrink(),
      );

      await tester.tap(
        find.byKey(const Key('screenSharePicker.selectNativeButton')),
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('screenSharePicker.cancelButton')));
      await tester.pumpAndSettle();

      // ダイアログ（autoDispose のコントローラー）が破棄されたあとに
      // ポータルからの取得が完了しても例外にならず、トラックを破棄する。
      completer.complete(prepared);
      await tester.pumpAndSettle();

      verify(() => controller.discardPreparedScreenShare(prepared)).called(1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('音声トラック無しの事前取得でシステム音声を ON にすると選び直しになる', (tester) async {
      final prepared = PreparedScreenShare(videoTrack: _MockLocalVideoTrack());
      when(() => controller.prepareScreenShare(captureScreenAudio: true))
          .thenAnswer((_) async => prepared);
      when(() => controller.discardPreparedScreenShare(prepared))
          .thenAnswer((_) async {});

      await pumpPicker(
        tester,
        nativePicker: true,
        nativePreviewBuilder: (_) => const SizedBox.shrink(),
      );
      await tester.tap(
        find.byKey(const Key('screenSharePicker.selectNativeButton')),
      );
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('screenSharePicker.startButton')),
            )
            .onPressed,
        isNotNull,
      );

      final audioSwitch = find.descendant(
        of: find.byKey(const Key('screenSharePicker.audioToggle')),
        matching: find.byType(Switch),
      );
      await reveal(tester, audioSwitch);
      await tester.tap(audioSwitch);
      await tester.pumpAndSettle();

      verify(() => controller.discardPreparedScreenShare(prepared)).called(1);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('screenSharePicker.startButton')),
            )
            .onPressed,
        isNull,
      );
    });

    testWidgets(
      'ネイティブポータルで選択後に解像度を変更すると旧トラックを破棄し、FPS・ビットレート・コーデック・音声変更では維持する',
      (tester) async {
        final firstPrepared = PreparedScreenShare(
          videoTrack: _MockLocalVideoTrack(),
          audioTrack: _MockLocalAudioTrack(),
        );
        final secondPrepared = PreparedScreenShare(
          videoTrack: _MockLocalVideoTrack(),
          audioTrack: _MockLocalAudioTrack(),
        );
        var prepareCount = 0;
        when(() => controller.prepareScreenShare(captureScreenAudio: true))
            .thenAnswer((_) async {
              prepareCount++;
              return prepareCount == 1 ? firstPrepared : secondPrepared;
            });
        when(() => controller.discardPreparedScreenShare(firstPrepared))
            .thenAnswer((_) async {});
        when(() => controller.discardPreparedScreenShare(secondPrepared))
            .thenAnswer((_) async {});

        await pumpPicker(
          tester,
          nativePicker: true,
          nativePreviewBuilder: (_) => const SizedBox.shrink(),
        );

        // 1 回目の選択。
        await tester.tap(
          find.byKey(const Key('screenSharePicker.selectNativeButton')),
        );
        await tester.pumpAndSettle();

        // ビットレート・FPS・コーデック変更では prepared は維持され、
        // 「共有を開始」も有効のまま。
        final bitrateSlider = find.byKey(
          const Key('screenSharePicker.bitrateSlider'),
        );
        await reveal(tester, bitrateSlider);
        final bitrateRect = tester.getRect(bitrateSlider);
        await tester.tapAt(
          Offset(bitrateRect.right - 4, bitrateRect.center.dy),
        );
        await tester.pumpAndSettle();
        final fps60 = find.byKey(const Key('screenSharePicker.fps.60'));
        await reveal(tester, fps60);
        await tester.tap(fps60);
        await tester.pumpAndSettle();
        final vp9 = find.byKey(const Key('screenSharePicker.codec.vp9'));
        await reveal(tester, vp9);
        await tester.tap(vp9);
        await tester.pumpAndSettle();
        verifyNever(() => controller.discardPreparedScreenShare(firstPrepared));
        expect(
          tester
              .widget<FilledButton>(
                find.byKey(const Key('screenSharePicker.startButton')),
              )
              .onPressed,
          isNotNull,
        );

        // システム音声トグルは ON・OFF どちらに切り替えても prepared を維持し、
        // 「共有を開始」も有効のまま（開始時に設定へ従って音声トラックを扱う）。
        final audioSwitch = find.descendant(
          of: find.byKey(const Key('screenSharePicker.audioToggle')),
          matching: find.byType(Switch),
        );
        await reveal(tester, audioSwitch);
        await tester.tap(audioSwitch);
        await tester.pumpAndSettle();
        verifyNever(() => controller.discardPreparedScreenShare(firstPrepared));
        expect(
          tester
              .widget<FilledButton>(
                find.byKey(const Key('screenSharePicker.startButton')),
              )
              .onPressed,
          isNotNull,
        );
        await tester.tap(audioSwitch);
        await tester.pumpAndSettle();
        verifyNever(() => controller.discardPreparedScreenShare(firstPrepared));
        expect(
          tester
              .widget<FilledButton>(
                find.byKey(const Key('screenSharePicker.startButton')),
              )
              .onPressed,
          isNotNull,
        );

        // 解像度変更で firstPrepared が破棄され未選択に戻る。
        final p720 = find.byKey(const Key('screenSharePicker.resolution.p720'));
        await reveal(tester, p720);
        await tester.tap(p720);
        await tester.pumpAndSettle();
        verify(() => controller.discardPreparedScreenShare(firstPrepared))
            .called(1);
        expect(
          tester
              .widget<FilledButton>(
                find.byKey(const Key('screenSharePicker.startButton')),
              )
              .onPressed,
          isNull,
        );

        // 再選択後にシステム音声トグルを変更しても secondPrepared は破棄されない。
        final selectNative = find.byKey(
          const Key('screenSharePicker.selectNativeButton'),
        );
        await reveal(tester, selectNative);
        await tester.tap(selectNative);
        await tester.pumpAndSettle();
        await reveal(tester, audioSwitch);
        await tester.tap(audioSwitch);
        await tester.pumpAndSettle();
        verifyNever(
          () => controller.discardPreparedScreenShare(secondPrepared),
        );
        expect(
          tester
              .widget<FilledButton>(
                find.byKey(const Key('screenSharePicker.startButton')),
              )
              .onPressed,
          isNotNull,
        );
      },
    );

    testWidgets('ネイティブポータル選択中に音声を変更しても完了したトラックを維持し、解像度変更では破棄する', (
      tester,
    ) async {
      final firstCompleter = Completer<PreparedScreenShare>();
      final secondCompleter = Completer<PreparedScreenShare>();
      final firstPrepared = PreparedScreenShare(
        videoTrack: _MockLocalVideoTrack(),
        audioTrack: _MockLocalAudioTrack(),
      );
      final secondPrepared = PreparedScreenShare(
        videoTrack: _MockLocalVideoTrack(),
        audioTrack: _MockLocalAudioTrack(),
      );
      var callCount = 0;
      when(
        () => controller.prepareScreenShare(captureScreenAudio: true),
      ).thenAnswer((_) {
        callCount++;
        return callCount == 1 ? firstCompleter.future : secondCompleter.future;
      });
      when(() => controller.discardPreparedScreenShare(firstPrepared))
          .thenAnswer((_) async {});
      when(() => controller.discardPreparedScreenShare(secondPrepared))
          .thenAnswer((_) async {});

      await pumpPicker(
        tester,
        nativePicker: true,
        nativePreviewBuilder: (_) => const SizedBox.shrink(),
      );

      // 1 回目: ポータル選択中にシステム音声を ON に変更しても、完了したトラックは
      // 音声付きで事前取得済みのため破棄されずにプレビューへ進む。
      await tester.tap(
        find.byKey(const Key('screenSharePicker.selectNativeButton')),
      );
      await tester.pump();
      final audioSwitch = find.descendant(
        of: find.byKey(const Key('screenSharePicker.audioToggle')),
        matching: find.byType(Switch),
      );
      await reveal(tester, audioSwitch, settle: false);
      await tester.tap(audioSwitch);
      await tester.pump();
      firstCompleter.complete(firstPrepared);
      await tester.pumpAndSettle();

      verifyNever(() => controller.discardPreparedScreenShare(firstPrepared));
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('screenSharePicker.startButton')),
            )
            .onPressed,
        isNotNull,
      );

      // 2 回目: ポータル選択中に解像度を 720p に変更 → 完了したトラックは破棄される。
      await tester.tap(
        find.byKey(const Key('screenSharePicker.selectNativeButton')),
      );
      await tester.pump();
      await tester.pump();
      final p720 = find.byKey(const Key('screenSharePicker.resolution.p720'));
      await reveal(tester, p720, settle: false);
      await tester.tap(p720);
      await tester.pump();
      secondCompleter.complete(secondPrepared);
      await tester.pumpAndSettle();

      verify(() => controller.discardPreparedScreenShare(secondPrepared))
          .called(1);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('screenSharePicker.startButton')),
            )
            .onPressed,
        isNull,
      );
    });
  });

  group('設定画面の画面共有節', () {
    testWidgets('非対応環境では節ごと隠す', (tester) async {
      await pumpSettingsPage(tester, screenShareUiSupported: false);

      expect(find.text(l10n.settingsSectionScreenShare), findsNothing);
      expect(find.byType(ScreenShareSettingsPage), findsNothing);
    });

    testWidgets('対応環境ではナビに出て、開くと設定項目が並ぶ', (tester) async {
      await pumpSettingsPage(tester, screenShareUiSupported: true);
      expect(find.text(l10n.settingsSectionScreenShare), findsOneWidget);

      await tester.tap(find.text(l10n.settingsSectionScreenShare));
      await tester.pumpAndSettle();

      expect(find.byType(ScreenShareSettingsPage), findsOneWidget);
      expect(find.text(l10n.voiceScreenShareSettingsTitle), findsNothing);
      for (final key in [
        'screenShareSettings.resolution.source',
        'screenShareSettings.resolution.p480',
        'screenShareSettings.resolution.p720',
        'screenShareSettings.resolution.p1080',
        'screenShareSettings.resolution.p1440',
        'screenShareSettings.resolution.p2160',
        'screenShareSettings.fps.5',
        'screenShareSettings.fps.30',
        'screenShareSettings.fps.60',
        'screenShareSettings.bitrateSlider',
        'screenShareSettings.codec.vp9',
        'screenShareSettings.codec.h264',
        'screenShareSettings.audioToggle',
        'screenShareSettings.cursorToggle',
      ]) {
        await tester.scrollUntilVisible(
          find.byKey(Key(key)),
          200,
          scrollable: screenShareSettingsScrollable(),
        );
        expect(find.byKey(Key(key)), findsOneWidget);
      }
      // VP8 は選択肢から外れている。
      expect(
        find.byKey(const Key('screenShareSettings.codec.vp8')),
        findsNothing,
      );
      // カスタム解像度・FPS スライダー・ビットレートの数値入力は無い。
      for (final key in [
        'screenShareSettings.resolution.custom',
        'screenShareSettings.customWidth',
        'screenShareSettings.customHeight',
        'screenShareSettings.fpsSlider',
        'screenShareSettings.bitrateInput',
      ]) {
        expect(find.byKey(Key(key)), findsNothing);
      }
      final codecNote = find.text(l10n.voiceScreenShareCodecNote);
      await tester.scrollUntilVisible(
        codecNote,
        200,
        scrollable: screenShareSettingsScrollable(),
      );
      expect(codecNote, findsOneWidget);
      expect(l10n.voiceScreenShareCodecNote, contains('VP9'));
      expect(l10n.voiceScreenShareCodecNote, contains('H.264'));
      expect(l10n.voiceScreenShareCodecNote, isNot(contains('VP8')));
      final note = find.text(l10n.voiceScreenShareApplyNote);
      await tester.scrollUntilVisible(
        note,
        200,
        scrollable: screenShareSettingsScrollable(),
      );
      expect(note, findsOneWidget);
    });

    testWidgets('解像度・システム音声・カーソルの操作が保存される', (tester) async {
      final container = await pumpSettingsPage(
        tester,
        screenShareUiSupported: true,
        directScreenSharePage: true,
      );

      await tester.tap(
        find.byKey(const Key('screenShareSettings.resolution.p720')),
      );
      await tester.pumpAndSettle();
      expect(
        container.read(broadcastSettingsProvider).value?.screenShareResolution,
        ScreenShareResolution.p720,
      );

      final audioToggle = find.byKey(
        const Key('screenShareSettings.audioToggle'),
      );
      await tester.scrollUntilVisible(
        audioToggle,
        200,
        scrollable: screenShareSettingsScrollable(),
      );
      await tester.tap(
        find.descendant(of: audioToggle, matching: find.byType(Switch)),
      );
      await tester.pumpAndSettle();
      expect(
        container
            .read(broadcastSettingsProvider)
            .value
            ?.screenShareAudioEnabled,
        isTrue,
      );

      final cursorToggle = find.byKey(
        const Key('screenShareSettings.cursorToggle'),
      );
      await tester.scrollUntilVisible(
        cursorToggle,
        200,
        scrollable: screenShareSettingsScrollable(),
      );
      await tester.tap(
        find.descendant(of: cursorToggle, matching: find.byType(Switch)),
      );
      await tester.pumpAndSettle();
      expect(
        container.read(broadcastSettingsProvider).value?.screenShareShowCursor,
        isFalse,
      );

      // 変更のたびに、それまでの変更を含む設定がコントローラへ渡る。
      verify(
        () => controller.updateBroadcastSettings(
          const BroadcastSettings(
            screenShareResolution: ScreenShareResolution.p720,
            screenShareAudioEnabled: true,
            screenShareShowCursor: false,
          ),
        ),
      ).called(1);
    });

    testWidgets('解像度プリセット・FPS ボタン・ビットレート・コーデックの操作が保存される', (tester) async {
      final container = await pumpSettingsPage(
        tester,
        screenShareUiSupported: true,
        directScreenSharePage: true,
      );

      await tester.tap(
        find.byKey(const Key('screenShareSettings.resolution.p480')),
      );
      await tester.pumpAndSettle();
      expect(
        container.read(broadcastSettingsProvider).value?.screenShareResolution,
        ScreenShareResolution.p480,
      );
      await tester.tap(
        find.byKey(const Key('screenShareSettings.resolution.p2160')),
      );
      await tester.pumpAndSettle();
      expect(
        container.read(broadcastSettingsProvider).value?.screenShareResolution,
        ScreenShareResolution.p2160,
      );

      final fps60 = find.byKey(const Key('screenShareSettings.fps.60'));
      await tester.scrollUntilVisible(
        fps60,
        200,
        scrollable: screenShareSettingsScrollable(),
      );
      await tester.tap(fps60);
      await tester.pumpAndSettle();
      expect(
        container.read(broadcastSettingsProvider).value?.screenShareFps,
        60,
      );
      await tester.tap(find.byKey(const Key('screenShareSettings.fps.5')));
      await tester.pumpAndSettle();
      expect(
        container.read(broadcastSettingsProvider).value?.screenShareFps,
        5,
      );

      final bitrateSlider = find.byKey(
        const Key('screenShareSettings.bitrateSlider'),
      );
      await tester.scrollUntilVisible(
        bitrateSlider,
        200,
        scrollable: screenShareSettingsScrollable(),
      );
      final bitrateRect = tester.getRect(bitrateSlider);
      await tester.tapAt(Offset(bitrateRect.right - 4, bitrateRect.center.dy));
      await tester.pumpAndSettle();
      expect(
        container.read(broadcastSettingsProvider).value?.screenShareBitrateKbps,
        kMaxScreenShareBitrateKbps,
      );
      expect(kMaxScreenShareBitrateKbps, 20000);

      // 既定のコーデックは VP9。
      expect(
        container.read(broadcastSettingsProvider).value?.screenShareCodec,
        ScreenShareCodec.vp9,
      );
      final h264 = find.byKey(const Key('screenShareSettings.codec.h264'));
      await tester.scrollUntilVisible(
        h264,
        200,
        scrollable: screenShareSettingsScrollable(),
      );
      await tester.tap(h264);
      await tester.pumpAndSettle();
      expect(
        container.read(broadcastSettingsProvider).value?.screenShareCodec,
        ScreenShareCodec.h264,
      );
      final vp9 = find.byKey(const Key('screenShareSettings.codec.vp9'));
      await tester.scrollUntilVisible(
        vp9,
        200,
        scrollable: screenShareSettingsScrollable(),
      );
      await tester.tap(vp9);
      await tester.pumpAndSettle();
      expect(
        container.read(broadcastSettingsProvider).value?.screenShareCodec,
        ScreenShareCodec.vp9,
      );
    });

    testWidgets('おまかせボタンで解像度・FPS・コーデックに応じた推奨ビットレートが設定される', (tester) async {
      final container = await pumpSettingsPage(
        tester,
        screenShareUiSupported: true,
        directScreenSharePage: true,
      );

      // 既定は 1080p / 30fps / VP9。まず H.264 を選んでおまかせ -> 5000 kbps。
      final h264 = find.byKey(const Key('screenShareSettings.codec.h264'));
      await tester.scrollUntilVisible(
        h264,
        200,
        scrollable: screenShareSettingsScrollable(),
      );
      await tester.tap(h264);
      await tester.pumpAndSettle();

      final autoButton = find.byKey(
        const Key('screenShareSettings.bitrateAutoButton'),
      );
      await tester.scrollUntilVisible(
        autoButton,
        -200,
        scrollable: screenShareSettingsScrollable(),
      );
      final autoTooltip = find.ancestor(
        of: autoButton,
        matching: find.byType(Tooltip),
      );
      expect(
        tester.widget<Tooltip>(autoTooltip).message,
        l10n.voiceScreenShareBitrateAutoTooltip(5000),
      );
      await tester.tap(autoButton);
      await tester.pumpAndSettle();
      expect(
        container.read(broadcastSettingsProvider).value?.screenShareBitrateKbps,
        5000,
      );
      // 推奨値と一致していてもボタンは引き続き押下可能で、再押下しても値が維持される。
      expect(tester.widget<ButtonStyleButton>(autoButton).onPressed, isNotNull);
      await tester.tap(autoButton);
      await tester.pumpAndSettle();
      expect(
        container.read(broadcastSettingsProvider).value?.screenShareBitrateKbps,
        5000,
      );

      // 1440p / 60fps / VP9 にしておまかせ -> 8400 kbps。
      final p1440 = find.byKey(
        const Key('screenShareSettings.resolution.p1440'),
      );
      await tester.scrollUntilVisible(
        p1440,
        -200,
        scrollable: screenShareSettingsScrollable(),
      );
      await tester.tap(p1440);
      await tester.pumpAndSettle();

      final fps60 = find.byKey(const Key('screenShareSettings.fps.60'));
      await tester.tap(fps60);
      await tester.pumpAndSettle();

      final vp9 = find.byKey(const Key('screenShareSettings.codec.vp9'));
      await tester.scrollUntilVisible(
        vp9,
        200,
        scrollable: screenShareSettingsScrollable(),
      );
      await tester.tap(vp9);
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        autoButton,
        -200,
        scrollable: screenShareSettingsScrollable(),
      );
      expect(
        tester.widget<Tooltip>(autoTooltip).message,
        l10n.voiceScreenShareBitrateAutoTooltip(8400),
      );
      await tester.tap(autoButton);
      await tester.pumpAndSettle();
      expect(
        container.read(broadcastSettingsProvider).value?.screenShareBitrateKbps,
        8400,
      );
    });

    testWidgets('狭い画面でも画面共有を開いて操作できる', (tester) async {
      await pumpSettingsPage(
        tester,
        screenShareUiSupported: true,
        size: const Size(500, 800),
      );

      await tester.tap(find.text(l10n.settingsSectionScreenShare));
      await tester.pumpAndSettle();

      expect(
        find.widgetWithText(AppBar, l10n.settingsSectionScreenShare),
        findsOneWidget,
      );
      expect(find.byType(ScreenShareSettingsPage), findsOneWidget);
      expect(find.text(l10n.voiceScreenShareSettingsTitle), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('WHIP プレビューと通話タイル配線', () {
    const whipShare = WhipRuntimeState(
      shareActive: true,
      previewSource: WhipPreviewSource(trackId: 'track-video'),
    );
    Widget marker(WhipPreviewSource source) =>
        SizedBox(key: ValueKey('whipPreviewMarker:${source.trackId}'));

    testWidgets('WhipPreviewView は待機・描画・設定オフと参照カウント取得/解放を切り替える', (
      tester,
    ) async {
      final runtime = FakeWhipRuntime(
        initial: const WhipRuntimeState(shareActive: true),
      );
      await pumpWhipWidget(
        tester,
        child: const SizedBox(height: 200, child: WhipPreviewView()),
        whipRuntime: runtime,
        whipPreviewBuilder: marker,
      );
      expect(find.text(l10n.voiceWhipPreviewWaiting), findsOneWidget);
      expect(runtime.previewAcquires, 0);

      runtime.pushState(whipShare);
      await tester.pump();
      expect(
        find.byKey(const ValueKey('whipPreviewMarker:track-video')),
        findsOneWidget,
      );
      expect(runtime.previewAcquires, 1);

      // 破棄で参照カウントを解放する。
      await tester.pumpWidget(const SizedBox.shrink());
      expect(runtime.previewReleases, 1);

      // プレビュー設定オフならオーナー登録しない。
      final offRuntime = FakeWhipRuntime(initial: whipShare);
      await pumpWhipWidget(
        tester,
        child: const SizedBox(height: 200, child: WhipPreviewView()),
        whipRuntime: offRuntime,
        whipPreviewBuilder: marker,
        whipPreviewEnabled: false,
      );
      expect(find.text(l10n.voiceWhipPreviewOff), findsOneWidget);
      expect(
        find.byKey(const ValueKey('whipPreviewMarker:track-video')),
        findsNothing,
      );
      expect(offRuntime.previewAcquires, 0);
    });

    testWidgets('通話画面では WHIP 共有タイルのみプレビューを使い、カメラや通常共有は従来どおり', (tester) async {
      final runtime = FakeWhipRuntime(initial: whipShare);
      await pumpCall(
        tester,
        callState: joinedState(
          cameraEnabled: true,
          screenShareEnabled: true,
          streams: [localScreenShare(), localCamera()],
          watched: {localScreenShareId, localCameraId},
        ),
        whipRuntime: runtime,
        whipPreviewBuilder: marker,
      );

      expect(find.byType(WhipPreviewView), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey(localScreenShareId)),
          matching: find.byKey(const ValueKey('whipPreviewMarker:track-video')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey(localCameraId)),
          matching: find.byType(WhipPreviewView),
        ),
        findsNothing,
      );

      // 非 WHIP 共有タイルには WhipPreviewView を使わない。
      await pumpCall(
        tester,
        callState: joinedState(
          screenShareEnabled: true,
          streams: [localScreenShare()],
          watched: {localScreenShareId},
        ),
        whipPreviewBuilder: marker,
      );
      expect(find.byType(WhipPreviewView), findsNothing);
    });
  });

  group('画面共有ピッカー (OBS WHIP タブ)', () {
    FilledButton startButton(WidgetTester tester) =>
        tester.widget<FilledButton>(
          find.byKey(const Key('screenSharePicker.startButton')),
        );

    testWidgets('非対応ならタブを出さず、対応時は開閉・配信中開始・ハンドオフ・プレビュー解放が動く', (tester) async {
      await pumpPicker(tester);
      expect(find.byKey(const Key('screenSharePicker.tabWhip')), findsNothing);
      await tester.tap(find.byKey(const Key('screenSharePicker.cancelButton')));
      await tester.pumpAndSettle();

      ScreenSharePickerResult? result;
      final runtime = FakeWhipRuntime();
      await pumpPicker(
        tester,
        whipSupported: true,
        whipRuntime: runtime,
        whipPreviewBuilder: (s) =>
            SizedBox(key: ValueKey('whipPreviewMarker:${s.trackId}')),
        onResult: (r) => result = r,
      );

      await tester.tap(find.byKey(const Key('screenSharePicker.tabWhip')));
      await tester.pumpAndSettle();
      expect(runtime.opened, 1);
      expect(startButton(tester).onPressed, isNull);

      // 別タブへ戻ると closeTab が呼ばれる。
      await tester.tap(find.byKey(const Key('screenSharePicker.tabScreen')));
      await tester.pumpAndSettle();
      expect(runtime.closed, 1);

      await tester.tap(find.byKey(const Key('screenSharePicker.tabWhip')));
      await tester.pumpAndSettle();
      expect(runtime.opened, 2);

      // 配信中になるとプレビューと状態が表示され、統計やキーフレームボタンは出ない。
      runtime.pushState(
        const WhipRuntimeState(
          server: WhipServerListening(kDefaultWhipPort),
          session: WhipStateStreaming(
            width: 1920,
            height: 1080,
            codec: WhipVideoCodec.h264,
            hasAudio: true,
          ),
          previewSource: WhipPreviewSource(trackId: 'track-video'),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text(l10n.voiceWhipStreaming), findsOneWidget);
      expect(find.text(l10n.voiceWhipStatFrames), findsNothing);
      expect(
        find.byKey(const Key('screenShareWhip.requestKeyFrameButton')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('whipPreviewMarker:track-video')),
        findsOneWidget,
      );
      expect(runtime.previewAcquires, 1);
      expect(startButton(tester).onPressed, isNotNull);

      await tester.tap(find.byKey(const Key('screenSharePicker.startButton')));
      await tester.pumpAndSettle();
      expect(result?.whip, isTrue);
      expect(result?.source, isNull);
      expect(runtime.handoffs, 1);
      expect(runtime.previewReleases, 1);
    });

    testWidgets('Wayland ネイティブポータルでは WHIP タブと画面選択を往復でき、リロードボタンを出さない', (
      tester,
    ) async {
      final runtime = FakeWhipRuntime();
      await pumpPicker(
        tester,
        nativePicker: true,
        whipSupported: true,
        whipRuntime: runtime,
      );
      expect(
        find.byKey(const Key('screenSharePicker.nativePickerHint')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('screenSharePicker.tabWindow')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('screenSharePicker.reloadButton')),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('screenSharePicker.tabWhip')));
      await tester.pumpAndSettle();
      expect(runtime.opened, 1);

      await tester.tap(find.byKey(const Key('screenSharePicker.tabScreen')));
      await tester.pumpAndSettle();
      expect(runtime.closed, 1);
      expect(
        find.byKey(const Key('screenSharePicker.nativePickerHint')),
        findsOneWidget,
      );
    });
  });

  group('WHIP 設定節と統計カード (直接マウント + 表示条件)', () {
    testWidgets('WhipSettingsSection はトークン伏せ字・表示切替・再生成・ポート保存・プレビュートグルを操作できる', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({'voice_whip.port.v1': 3456});
      final container = await pumpWhipWidget(
        tester,
        child: const WhipSettingsSection(),
      );
      final config = await container.read(whipConfigProvider.future);
      expect(config.port, 3456);
      expect(find.text('http://127.0.0.1:3456/whip'), findsOneWidget);

      // 既定はマスク表示、表示ボタンで切り替え、再生成すると再びマスクされる。
      expect(find.text(config.token), findsNothing);
      expect(find.text('••••••••••••'), findsOneWidget);
      final reveal = find.byKey(
        const Key('screenShareSettings.whipToggleTokenVisibility'),
      );
      await tester.tap(reveal);
      await tester.pump();
      expect(find.text(config.token), findsOneWidget);

      // 非既定ポートのまま保存しても上書きされず、変更すれば更新される。
      await tester.tap(
        find.byKey(const Key('screenShareSettings.whipPortSave')),
      );
      await tester.pumpAndSettle();
      expect((await container.read(whipConfigProvider.future)).port, 3456);

      await tester.enterText(
        find.byKey(const Key('screenShareSettings.whipPortField')),
        '4567',
      );
      await tester.tap(
        find.byKey(const Key('screenShareSettings.whipPortSave')),
      );
      await tester.pumpAndSettle();
      expect((await container.read(whipConfigProvider.future)).port, 4567);
      expect(find.text('http://127.0.0.1:4567/whip'), findsOneWidget);

      await tester.tap(
        find.byKey(const Key('screenShareSettings.whipRegenerateToken')),
      );
      await tester.pumpAndSettle();
      final regenerated = await container.read(whipConfigProvider.future);
      expect(regenerated.token, isNot(config.token));
      expect(find.text(regenerated.token), findsNothing);

      // プレビュートグル操作で設定が反転する。
      final toggle = find.descendant(
        of: find.byKey(const Key('screenShareSettings.whipPreviewToggle')),
        matching: find.byType(Switch),
      );
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(await container.read(whipPreviewEnabledProvider.future), isFalse);
    });

    testWidgets('トークンをコピーすると一定時間後にクリップボードから自動消去される', (tester) async {
      String? clipboardText;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          clipboardText =
              (call.arguments as Map<dynamic, dynamic>)['text'] as String?;
          return null;
        }
        if (call.method == 'Clipboard.getData') {
          return <String, dynamic>{'text': clipboardText};
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      final container = await pumpWhipWidget(
        tester,
        child: const WhipSettingsSection(),
      );
      final config = await container.read(whipConfigProvider.future);
      await tester.tap(
        find.byKey(const Key('screenShareSettings.whipCopyToken')),
      );
      await tester.pump();
      expect(clipboardText, config.token);
      await tester.pump(kWhipTokenClipboardClearDelay);
      await tester.pump();
      expect(clipboardText, '');
    });

    testWidgets('WhipStatsSection は待機時・統計表示・配信統計欠落・キーフレーム要求を正しく描画する', (
      tester,
    ) async {
      final runtime = FakeWhipRuntime();
      await pumpWhipWidget(
        tester,
        child: const WhipStatsSection(),
        whipRuntime: runtime,
      );
      // 待機時は voiceWhipIdle が重複描画されない。
      expect(find.text(l10n.voiceWhipIdle), findsOneWidget);

      // 配信中: 受信・配信統計・ドロップ警告・キーフレーム要求ボタン。
      runtime.stats = const WhipRelayStats(
        frames: 120,
        keyFrames: 4,
        dropped: 7,
      );
      when(() => controller.refreshWhipSendStats()).thenAnswer(
        (_) async => const WhipSendStats(
          codecMime: 'video/H264',
          encoderImplementation: 'PassthroughH264',
          framesSent: 80,
          framesPerSecond: 20.5,
          pliCount: 3,
          firCount: 1,
          nackCount: 12,
          retransmittedPacketsSent: 5,
          hugeFramesSent: 2,
          targetBitrate: 9000000,
        ),
      );
      runtime.pushState(
        const WhipRuntimeState(
          server: WhipServerListening(kDefaultWhipPort),
          session: WhipStateStreaming(
            width: 1920,
            height: 1080,
            codec: WhipVideoCodec.h264,
            hasAudio: true,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('PassthroughH264'), findsOneWidget);
      expect(find.text('9.0 Mbps'), findsOneWidget);
      expect(
        find.byKey(const Key('screenShareSettings.whipDroppedWarning')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const Key('screenShareSettings.whipRequestKeyFrameButton')),
      );
      await tester.pump();
      expect(runtime.keyFrameRequests, 1);

      // 配信側統計が取れないときは補足を表示する。
      when(() => controller.refreshWhipSendStats())
          .thenAnswer((_) async => null);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(
        find.byKey(const Key('screenShareSettings.whipSendStatsMissing')),
        findsOneWidget,
      );
    });

    testWidgets('WhipStatsSection は TickerMode 無効・バックグラウンドでポーリングを止め、復帰で再開する', (
      tester,
    ) async {
      final runtime = FakeWhipRuntime(
        initial: const WhipRuntimeState(
          server: WhipServerListening(kDefaultWhipPort),
          session: WhipStateStreaming(
            width: 1920,
            height: 1080,
            codec: WhipVideoCodec.h264,
            hasAudio: true,
          ),
        ),
      );
      runtime.stats = const WhipRelayStats(frames: 120, keyFrames: 4);
      var calls = 0;
      when(() => controller.refreshWhipSendStats()).thenAnswer((_) async {
        calls++;
        return null;
      });
      final ticker = ValueNotifier<bool>(true);
      addTearDown(ticker.dispose);
      await pumpWhipWidget(
        tester,
        child: const WhipStatsSection(),
        whipRuntime: runtime,
        tickerEnabled: ticker,
        settle: false,
      );
      expect(calls, greaterThan(0));

      ticker.value = false;
      await tester.pump();
      final tickerPaused = calls;
      await tester.pump(const Duration(seconds: 5));
      expect(calls, tickerPaused);

      ticker.value = true;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(calls, greaterThan(tickerPaused));

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      final bgPaused = calls;
      await tester.pump(const Duration(seconds: 5));
      expect(calls, bgPaused);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(calls, greaterThan(bgPaused));
    });

    testWidgets('ScreenShareSettingsPage は WHIP 対応可否に応じて設定節と統計節を出し分ける', (
      tester,
    ) async {
      await pumpSettingsPage(
        tester,
        screenShareUiSupported: true,
        directScreenSharePage: true,
      );
      expect(
        find.byKey(const Key('screenShareSettings.whipSection')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('screenShareSettings.whipStatsSection')),
        findsNothing,
      );

      await pumpSettingsPage(
        tester,
        screenShareUiSupported: true,
        directScreenSharePage: true,
        whipSupported: true,
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('screenShareSettings.whipStatsSection')),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.byKey(const Key('screenShareSettings.whipSection')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('screenShareSettings.whipStatsSection')),
        findsOneWidget,
      );
    });
  });
}
