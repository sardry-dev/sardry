// WHIP ランタイム・設定永続化・ネイティブ初期化・配信側統計/監視のテスト。
// ignore_for_file: invalid_use_of_internal_member

import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:livekit_client/livekit_client.dart' as lk;
// ignore: implementation_imports
import 'package:livekit_client/src/core/engine.dart' as lk_engine;
// ignore: implementation_imports
import 'package:livekit_client/src/core/transport.dart' as lk_transport;
import 'package:mocktail/mocktail.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_models.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/features/voice/whip/whip_models.dart';
import 'package:sardry/features/voice/whip/whip_providers.dart';
import 'package:sardry/features/voice/whip/whip_publish_monitor.dart';
import 'package:sardry/features/voice/whip/whip_send_stats.dart';
import 'package:sardry/features/voice/whip/whip_session.dart';
import 'package:sardry/features/voice/whip/whip_settings.dart';
import 'package:sardry/features/voice/whip/whip_webrtc_init.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'whip_test_support.dart';

class _MockRoom extends Mock implements lk.Room {}

class _MockEngine extends Mock implements lk_engine.Engine {}

class _MockTransport extends Mock implements lk_transport.Transport {}

class _MockPeerConnection extends Mock implements rtc.RTCPeerConnection {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const token = 'test-token';

  setUpAll(() => registerFallbackValue(FallbackWhipScreenShareSource()));

  // ---------------------------------------------------------------------------
  // WhipRuntime ライフサイクル
  // ---------------------------------------------------------------------------
  group('WhipRuntime', () {
    late ProviderContainer container;
    late StreamController<VoiceCallState> callState;
    late FakeWhipSessionFactory sessionFactory;
    late MockWhipVoiceController voiceController;
    HttpOverrides? savedHttpOverrides;

    VoiceCallState call({bool connected = true, bool sharing = false}) =>
        VoiceCallState(
          roomId: '!room:example.org',
          status: connected
              ? VoiceConnectionStatus.connected
              : VoiceConnectionStatus.disconnected,
          screenShareEnabled: sharing,
        );

    ProviderContainer createContainer({
      required StreamController<VoiceCallState> states,
      required WhipConfigNotifier configNotifier,
      FakeWhipSessionFactory? factory,
    }) {
      final local = ProviderContainer(
        overrides: [
          voiceCallStateProvider.overrideWith((ref) => states.stream),
          whipConfigProvider.overrideWith(() => configNotifier),
          whipPreviewEnabledProvider.overrideWith(
            () => MutableWhipPreviewNotifier(true),
          ),
          whipSessionFactoryProvider.overrideWithValue(
            factory ?? FakeWhipSessionFactory(),
          ),
          voiceControllerProvider.overrideWithValue(voiceController),
        ],
      );
      addTearDown(local.dispose);
      return local;
    }

    WhipRuntime runtime() => container.read(whipRuntimeProvider.notifier);

    Future<void> postOffer() async {
      final state = container.read(whipRuntimeProvider);
      final port = (state.server as WhipServerListening).port;
      final client = HttpClient();
      try {
        final request = await client.postUrl(
          Uri.parse('http://127.0.0.1:$port/whip'),
        );
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
        request.headers.contentType = ContentType('application', 'sdp');
        request.write('v=0\r\n');
        final response = await request.close();
        await response.drain<void>();
        expect(response.statusCode, HttpStatus.created);
      } finally {
        client.close(force: true);
      }
      await pumpEventQueue();
    }

    setUp(() async {
      // TestWidgetsFlutterBinding がインストールするモック HttpOverrides を外し、
      // 127.0.0.1 のローカル WhipServer へ実 HTTP リクエストを送れるようにする。
      savedHttpOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      callState = StreamController<VoiceCallState>.broadcast();
      sessionFactory = FakeWhipSessionFactory();
      voiceController = MockWhipVoiceController();
      when(() => voiceController.stopScreenShare()).thenAnswer((_) async {});
      when(
        () => voiceController.startWhipScreenShare(
          any(),
          sourceName: any(named: 'sourceName'),
        ),
      ).thenAnswer((_) async {});

      container = createContainer(
        states: callState,
        configNotifier: FakeWhipConfigNotifier(
          initial: const WhipConfig(port: 0, token: token),
        ),
        factory: sessionFactory,
      );
      await container.read(whipConfigProvider.future);
      container.read(whipPreviewEnabledProvider);
      container.listen(voiceCallStateProvider, (_, _) {});
      callState.add(call());
      await pumpEventQueue();
    });

    tearDown(() async {
      await callState.close();
      HttpOverrides.global = savedHttpOverrides;
    });

    test('通話中のタブ開閉・通話外・連続開閉で待受けを正しく制御する', () async {
      await runtime().openTab();
      final listening = container.read(whipRuntimeProvider).server;
      expect(listening, isA<WhipServerListening>());
      expect((listening as WhipServerListening).port, greaterThan(0));

      await runtime().closeTab();
      expect(
        container.read(whipRuntimeProvider).server,
        isA<WhipServerStopped>(),
      );

      // 連続 open/close でもサーバーを残さない。
      await Future.wait([runtime().openTab(), runtime().closeTab()]);
      await pumpEventQueue();
      expect(
        container.read(whipRuntimeProvider).server,
        isA<WhipServerStopped>(),
      );

      // 通話中でなければ待受けしない。
      callState.add(call(connected: false));
      await pumpEventQueue();
      await runtime().openTab();
      expect(
        container.read(whipRuntimeProvider).server,
        isA<WhipServerStopped>(),
      );
    });

    test('共有なし閉タブで終了、ハンドオフ維持→解除で終了、通話切断で全停止する', () async {
      await runtime().openTab();
      await postOffer();
      await runtime().closeTab();
      expect(sessionFactory.created.single.closed, isTrue);
      expect(
        container.read(whipRuntimeProvider).server,
        isA<WhipServerStopped>(),
      );

      // ハンドオフ中はタブを閉じても維持し、解除で閉じる。
      await runtime().openTab();
      await postOffer();
      final second = sessionFactory.created.last;
      runtime().beginHandoff();
      await runtime().closeTab();
      expect(
        container.read(whipRuntimeProvider).server,
        isA<WhipServerListening>(),
      );
      expect(second.closed, isFalse);

      runtime().releaseHandoff();
      await pumpEventQueue();
      expect(second.closed, isTrue);
      expect(
        container.read(whipRuntimeProvider).server,
        isA<WhipServerStopped>(),
      );

      // 通話切断でハンドオフ中セッションも停止する。
      await runtime().openTab();
      await postOffer();
      final third = sessionFactory.created.last;
      runtime().beginHandoff();
      callState.add(call(connected: false));
      await pumpEventQueue();
      expect(third.closed, isTrue);
      expect(
        container.read(whipRuntimeProvider).server,
        isA<WhipServerStopped>(),
      );
    });

    test('プロバイダ破棄で待受けサーバーも停止する', () async {
      await runtime().openTab();
      final listening =
          container.read(whipRuntimeProvider).server as WhipServerListening;
      final probe = HttpClient();
      addTearDown(() => probe.close(force: true));
      container.dispose();
      await pumpEventQueue(times: 50);
      await expectLater(
        probe
            .openUrl(
              'POST',
              Uri.parse('http://127.0.0.1:${listening.port}/whip'),
            )
            .then((request) => request.close()),
        throwsA(isA<SocketException>()),
      );
    });

    test('遅延設定読み込みで起動し、ポート競合後のポート変更で再試行する', () async {
      final states = StreamController<VoiceCallState>.broadcast();
      addTearDown(states.close);
      final configCompleter = Completer<WhipConfig>();
      final deferred = createContainer(
        states: states,
        configNotifier: FakeWhipConfigNotifier(deferred: configCompleter),
      );
      deferred.listen(voiceCallStateProvider, (_, _) {});
      states.add(call());
      await pumpEventQueue();
      await deferred.read(whipRuntimeProvider.notifier).openTab();
      expect(
        deferred.read(whipRuntimeProvider).server,
        isA<WhipServerStopped>(),
      );
      configCompleter.complete(const WhipConfig(port: 0, token: token));
      await pumpEventQueue();
      expect(
        deferred.read(whipRuntimeProvider).server,
        isA<WhipServerListening>(),
      );
      await deferred.read(whipRuntimeProvider.notifier).closeTab();

      // ポート使用中失敗 -> ポート変更で自動再試行。
      final squatter = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(squatter.close);
      final mutableConfig = FakeWhipConfigNotifier(
        initial: WhipConfig(port: squatter.port, token: token),
      );
      final retry = createContainer(
        states: states,
        configNotifier: mutableConfig,
      );
      retry.listen(voiceCallStateProvider, (_, _) {});
      await retry.read(whipConfigProvider.future);
      states.add(call());
      await pumpEventQueue();
      await retry.read(whipRuntimeProvider.notifier).openTab();
      expect(
        retry.read(whipRuntimeProvider).server,
        isA<WhipServerStartFailed>(),
      );
      await squatter.close();
      await mutableConfig.setPort(0);
      await pumpEventQueue();
      expect(
        retry.read(whipRuntimeProvider).server,
        isA<WhipServerListening>(),
      );
      await retry.read(whipRuntimeProvider.notifier).closeTab();
    });

    test('共有開始・停止後の再共有・OBS 配信終了による共有停止と状態通知', () async {
      await runtime().openTab();
      await postOffer();
      final session = sessionFactory.created.single;
      session.emit(
        const WhipStateStreaming(
          width: 1920,
          height: 1080,
          codec: WhipVideoCodec.h264,
          hasAudio: true,
        ),
      );
      await pumpEventQueue();
      expect(container.read(whipRuntimeProvider).canStartShare, isTrue);

      await runtime().startShare(voiceController, sourceName: 'OBS (WHIP)');
      expect(container.read(whipRuntimeProvider).shareActive, isTrue);
      verify(
        () => voiceController.startWhipScreenShare(
          any(that: isA<WhipScreenShareSource>()),
          sourceName: 'OBS (WHIP)',
        ),
      ).called(1);

      // ダイアログ閉鎖後に共有だけ止めても OBS 配信が続く限りセッションは残る。
      await runtime().closeTab();
      callState.add(call(sharing: true));
      await pumpEventQueue();
      callState.add(call(sharing: false));
      await pumpEventQueue();
      expect(container.read(whipRuntimeProvider).shareActive, isFalse);
      expect(session.closed, isFalse);
      expect(
        container.read(whipRuntimeProvider).server,
        isA<WhipServerListening>(),
      );

      // そのまま再共有でき、OBS 終了で共有停止＋待受け停止＋endedReason 通知。
      await runtime().startShare(voiceController);
      callState.add(call(sharing: true));
      await pumpEventQueue();
      session.end(WhipEndReason.clientClosed);
      await pumpEventQueue();

      verify(() => voiceController.stopScreenShare()).called(1);
      final state = container.read(whipRuntimeProvider);
      expect(state.endedReason, WhipEndReason.clientClosed);
      expect(state.endedSeq, 1);
      expect(state.session, isNull);
      expect(state.server, isA<WhipServerStopped>());
    });

    test('終了処理中の新セッション採用と、プロバイダ破棄競合時の採用取り消し', () async {
      await runtime().openTab();
      await postOffer();
      final first = sessionFactory.created.single;
      final stopStarted = Completer<void>();
      final stopGate = Completer<void>();
      when(() => voiceController.stopScreenShare()).thenAnswer((_) async {
        if (!stopStarted.isCompleted) stopStarted.complete();
        await stopGate.future;
      });
      await runtime().startShare(voiceController);
      first.end(WhipEndReason.clientClosed);
      await stopStarted.future;

      await postOffer();
      final second = sessionFactory.created.last;
      expect(second, isNot(same(first)));
      stopGate.complete();
      await pumpEventQueue();
      expect(container.read(whipRuntimeProvider).session, isA<WhipStateIdle>());
      expect(second.closed, isFalse);

      // 破棄競合: 新セッション採用中に container.dispose すると新セッションも閉じる。
      final closeGate = Completer<void>();
      second.closeGate = closeGate;
      final third = FakeWhipSession();
      final adopting = runtime().debugAdoptSessionForTest(third);
      await pumpEventQueue();
      container.dispose();
      closeGate.complete();
      expect(await adopting, isFalse);
      expect(second.closed, isTrue);
      expect(third.closed, isTrue);
    });

    test('プレビュー参照カウント・設定トグル・セッション採用時の引き継ぎとトラック変化', () async {
      final preOwner = Object();
      runtime().acquirePreview(preOwner);
      await runtime().openTab();
      await postOffer();
      final session = sessionFactory.created.single;
      await pumpEventQueue();
      // 採用前からいたオーナーが即座に適用される。
      expect(session.previewSetCalls, 1);
      expect(session.previewEnabled, isTrue);

      // 重複 acquire と複数オーナー参照カウント。
      runtime().acquirePreview(preOwner);
      final owner2 = Object();
      runtime().acquirePreview(owner2);
      await pumpEventQueue();
      expect(session.previewSetCalls, 1);

      // 設定オフでオーナーが残っていても無効化、オンで復帰。
      await container
          .read(whipPreviewEnabledProvider.notifier)
          .setEnabled(false);
      await pumpEventQueue();
      expect(session.previewEnabled, isFalse);
      await container
          .read(whipPreviewEnabledProvider.notifier)
          .setEnabled(true);
      await pumpEventQueue();
      expect(session.previewEnabled, isTrue);

      // 最後のオーナー解除でデコード停止。
      runtime().releasePreview(preOwner);
      await pumpEventQueue();
      expect(session.previewEnabled, isTrue);
      runtime().releasePreview(owner2);
      await pumpEventQueue();
      expect(session.previewEnabled, isFalse);

      // プレビュートラック変化の反映。
      session.setPreviewSource(const WhipPreviewSource(trackId: 'track-video'));
      await pumpEventQueue();
      expect(
        container.read(whipRuntimeProvider).previewSource?.trackId,
        'track-video',
      );
      session.setPreviewSource(null);
      await pumpEventQueue();
      expect(container.read(whipRuntimeProvider).previewSource, isNull);
    });
  });

  // ---------------------------------------------------------------------------
  // WhipSettingsStore 永続化・セキュリティ
  // ---------------------------------------------------------------------------
  group('WhipSettingsStore', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
    });

    test('トークンはキーストア専用・クラッシュログ秘匿登録・旧平文非移行・toString 伏せ字', () async {
      SharedPreferences.setMockInitialValues({
        'voice_whip.v1': '{"port":3456,"token":"legacy-plaintext-token"}',
      });
      final config = await WhipSettingsStore().load();
      expect(config.port, kDefaultWhipPort);
      expect(config.token.length, 43);
      expect(config.token, isNot(contains('=')));
      expect(config.token, isNot('legacy-plaintext-token'));
      expect(config.toString(), isNot(contains(config.token)));
      expect(whipCrashLogSecrets(), contains(config.token));

      final again = await WhipSettingsStore().load();
      expect(again, config);
      final secure = await const FlutterSecureStorage().read(
        key: 'sardry.voice_whip.token.v1',
      );
      expect(secure, config.token);
      final prefs = await SharedPreferences.getInstance();
      for (final key in prefs.getKeys()) {
        expect(prefs.get(key).toString(), isNot(contains(config.token)));
      }
    });

    test('ポート丸め・不正型フォールバック・プレビュー設定保存・トークン再生成', () async {
      SharedPreferences.setMockInitialValues({'voice_whip.port.v1': '15944'});
      final store = WhipSettingsStore();
      final initial = await store.load();
      expect(initial.port, kDefaultWhipPort);

      expect((await store.savePort(16000)).port, 16000);
      expect((await store.savePort(1)).port, kMinWhipPort);
      expect((await store.savePort(99999)).port, kMaxWhipPort);

      final regenerated = await store.regenerateToken();
      expect(regenerated.token, isNot(initial.token));
      expect((await WhipSettingsStore().load()).token, regenerated.token);

      expect(await store.loadPreviewEnabled(), kDefaultWhipPreviewEnabled);
      expect(await store.savePreviewEnabled(false), isFalse);
      expect(await store.loadPreviewEnabled(), isFalse);
    });

    test('キーストア不可・書き込み失敗・読み込み失敗時はメモリ保持し保存済みトークンを上書きしない', () async {
      // キーストア不可
      final unavailable = WhipSettingsStore(
        secureStore: FakeSecureStore(available: false),
      );
      final m1 = await unavailable.load();
      expect((await unavailable.load()).token, m1.token);
      expect((await unavailable.regenerateToken()).token, isNot(m1.token));

      // 書き込み失敗
      final writeFail = FakeSecureStore(failWrite: true);
      final wfStore = WhipSettingsStore(secureStore: writeFail);
      final wf1 = await wfStore.load();
      expect(writeFail.writeCalls, 1);
      expect((await wfStore.load()).token, wf1.token);
      expect(writeFail.writeCalls, 1);
      expect((await wfStore.savePort(16000)).token, wf1.token);

      // 読み込み失敗: 保存済みトークンを上書きせずメモリトークンを使う
      final readFail = FakeSecureStore(
        failRead: true,
        initialValues: {'voice_whip.token.v1': 'stored-token-value'},
      );
      final rfStore = WhipSettingsStore(secureStore: readFail);
      final rf1 = await rfStore.load();
      expect(rf1.token, isNot('stored-token-value'));
      expect(readFail.writeCalls, 0);
      expect(readFail.values['voice_whip.token.v1'], 'stored-token-value');
      expect((await rfStore.load()).token, rf1.token);
      expect(readFail.readCalls, 1);
    });

    test('ポートとトークンの同時更新が競合せず、rotateTokenIfStored は未使用時に新規作成しない', () async {
      final emptyStore = FakeSecureStore();
      expect(
        await WhipSettingsStore(secureStore: emptyStore).rotateTokenIfStored(),
        isFalse,
      );
      expect(emptyStore.writeCalls, 0);

      final secure = FakeSecureStore();
      final store = WhipSettingsStore(secureStore: secure);
      final initial = await store.load();
      final gate = Completer<void>();
      secure.writeGate = gate;
      final savePort = store.savePort(16000);
      final regenerate = store.regenerateToken();
      gate.complete();
      secure.writeGate = null;
      final results = await Future.wait([savePort, regenerate]);
      expect(results[0].port, 16000);
      expect(results[1].port, 16000);
      expect(results[1].token, isNot(initial.token));

      expect(await store.rotateTokenIfStored(), isTrue);
      expect((await store.load()).token, isNot(results[1].token));
    });
  });

  // ---------------------------------------------------------------------------
  // ネイティブログ & パススルー切り替え (whip_webrtc_init.dart)
  // ---------------------------------------------------------------------------
  group('WHIP ネイティブ初期化・パススルー切り替え', () {
    const channel = MethodChannel('FlutterWebRTC.Method');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];

    setUp(() {
      calls.clear();
      rtc.WebRTC.initialized = false;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return null;
      });
    });

    tearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      rtc.WebRTC.initialized = false;
    });

    test('SARDRY_WEBRTC_LOG 未設定や WebRTC 未初期化時は初期化せず、初期化済みのみ設定する', () async {
      expect(
        isWhipNativeLogConfigured(
          environment: const {'SARDRY_WEBRTC_LOG': 'info'},
        ),
        isTrue,
      );
      expect(
        isWhipNativeLogConfigured(environment: const {'SARDRY_WEBRTC_LOG': ''}),
        isFalse,
      );

      enableWhipNativeLogs(environment: const {});
      enableWhipNativeLogs(environment: const {'SARDRY_WEBRTC_LOG': 'warning'});
      await pumpEventQueue();
      expect(calls, isEmpty);
      expect(rtc.WebRTC.initialized, isFalse);

      rtc.WebRTC.initialized = true;
      enableWhipNativeLogs(environment: const {'SARDRY_WEBRTC_LOG': 'warning'});
      await pumpEventQueue();
      expect(calls.where((c) => c.method == 'initialize'), isEmpty);
      expect(calls.where((c) => c.method == 'setLogSeverity'), hasLength(1));
      expect(
        (calls.last.arguments as Map<dynamic, dynamic>)['severity'],
        'warning',
      );
    });

    test('setWhipPassthroughEnabled は対応環境で有効化し、未対応・失敗時は false を返す', () async {
      rtc.WebRTC.initialized = true;
      expect(await setWhipPassthroughEnabled(true), isFalse);

      calls.clear();
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        if (call.method == 'encodedRelayIsSupported') return true;
        return null;
      });
      expect(await setWhipPassthroughEnabled(true), isTrue);
      expect(
        calls.where((c) => c.method == 'encodedRelaySetPassthroughEnabled'),
        hasLength(1),
      );
      expect(
        (calls.last.arguments as Map<dynamic, dynamic>)['enabled'],
        isTrue,
      );

      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'encodedRelayIsSupported') return true;
        throw PlatformException(code: 'missing', message: 'not implemented');
      });
      expect(await setWhipPassthroughEnabled(true), isFalse);
    });
  });

  // ---------------------------------------------------------------------------
  // 配信側統計パース・コーデック不一致検査・WhipPublishMonitor
  // ---------------------------------------------------------------------------
  group('WHIP 配信側統計と監視', () {
    rtc.StatsReport report(
      String id,
      String type,
      Map<String, Object?> values,
    ) => rtc.StatsReport(id, type, 0, values);

    test('parseWhipSendStats は映像 outbound-rtp を抽出し、欠落項目を既定値で埋める', () {
      expect(
        parseWhipSendStats([
          report('out-audio', 'outbound-rtp', {
            'kind': 'audio',
            'framesSent': 9,
          }),
        ]),
        isNull,
      );

      final full = parseWhipSendStats([
        report('codec-1', 'codec', {'mimeType': 'video/H264'}),
        report('out-vid', 'outbound-rtp', {
          'kind': 'video',
          'codecId': 'codec-1',
          'encoderImplementation': 'PassthroughH264',
          'framesSent': 120,
          'framesPerSecond': 29.5,
          'pliCount': 7,
          'firCount': 1,
          'nackCount': 23,
          'retransmittedPacketsSent': 15,
          'hugeFramesSent': 4,
          'targetBitrate': 8500000,
        }),
      ]);
      expect(full?.codecName, 'h264');
      expect(full?.encoderImplementation, 'PassthroughH264');
      expect(full?.framesSent, 120);
      expect(full?.framesPerSecond, 29.5);
      expect(full?.pliCount, 7);
      expect(full?.nackCount, 23);
      expect(full?.targetBitrate, 8500000);

      // mediaType 形式 & 欠落フィールドの既定値。
      final minimal = parseWhipSendStats([
        report('out-vid', 'outbound-rtp', {
          'mediaType': 'video',
          'framesSent': 3,
        }),
      ]);
      expect(minimal?.codecName, isNull);
      expect(minimal?.framesSent, 3);
      expect(minimal?.pliCount, 0);
      expect(minimal?.targetBitrate, isNull);
    });

    test('whipCodecMismatch は統計コーデックを優先して不一致を検出する', () {
      expect(
        whipCodecMismatch(
          trackCodec: null,
          statsCodecName: null,
          requested: WhipVideoCodec.h264,
        ),
        isNull,
      );
      expect(
        whipCodecMismatch(
          trackCodec: 'H264',
          statsCodecName: 'H264',
          requested: WhipVideoCodec.h264,
        ),
        isNull,
      );
      expect(
        whipCodecMismatch(
          trackCodec: 'h264',
          statsCodecName: 'vp8',
          requested: WhipVideoCodec.h264,
        ),
        'vp8',
      );
      expect(
        whipCodecMismatch(
          trackCodec: 'vp8',
          statsCodecName: 'h264',
          requested: WhipVideoCodec.h264,
        ),
        isNull,
      );
      expect(
        whipCodecMismatch(
          trackCodec: 'vp8',
          statsCodecName: null,
          requested: WhipVideoCodec.h264,
        ),
        'vp8',
      );
    });

    test('WhipPublishMonitor は停止→再開始を挟んだ古い in-flight 検査結果を無視する', () {
      fakeAsync((async) {
        final room = _MockRoom();
        final engine = _MockEngine();
        final transport = _MockTransport();
        final pc = _MockPeerConnection();
        when(() => room.engine).thenReturn(engine);
        when(() => engine.publisher).thenReturn(transport);
        when(() => transport.pc).thenReturn(pc);

        final statsCompleters = <Completer<List<rtc.StatsReport>>>[];
        when(() => pc.getStats()).thenAnswer((_) {
          final completer = Completer<List<rtc.StatsReport>>();
          statsCompleters.add(completer);
          return completer.future;
        });

        var stopCalls = 0;
        final monitor = WhipPublishMonitor(
          room: () => room,
          generation: () => 1,
          isSharing: () => true,
          codec: () => WhipVideoCodec.h264,
          trackCodec: () => 'h264',
          stopShare: () async => stopCalls++,
        );

        monitor.begin(1);
        async.elapse(const Duration(seconds: 2));
        expect(statsCompleters, hasLength(1));

        // 1 本目の getStats 待ちのまま停止→再開始。
        monitor.cancel();
        monitor.begin(1);
        async.flushMicrotasks();

        // 古い検査が VP8 (不一致) を返しても新しい共有を止めない。
        statsCompleters[0].complete([
          report('codec-1', 'codec', {'mimeType': 'video/VP8'}),
          report('out-vid', 'outbound-rtp', {
            'kind': 'video',
            'codecId': 'codec-1',
            'framesSent': 1,
          }),
        ]);
        async.flushMicrotasks();
        expect(stopCalls, 0);
        expect(monitor.stats, isNull);

        // 新しい共有の検査結果が反映される。
        async.elapse(const Duration(seconds: 2));
        expect(statsCompleters, hasLength(2));
        statsCompleters[1].complete([
          report('codec-1', 'codec', {'mimeType': 'video/H264'}),
          report('out-vid', 'outbound-rtp', {
            'kind': 'video',
            'codecId': 'codec-1',
            'encoderImplementation': 'PassthroughH264',
            'framesSent': 5,
            'framesPerSecond': 30.0,
          }),
        ]);
        async.flushMicrotasks();
        expect(stopCalls, 0);
        expect(monitor.stats?.framesSent, 5);
      });
    });
  });
}
