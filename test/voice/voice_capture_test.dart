// 音声キャプチャオプション・ノイズ抑制モード・発話判定の単体テスト。

// ignore_for_file: experimental_member_use

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:sardry/features/voice/audio_settings.dart';
import 'package:sardry/features/voice/controller/voice_mic_meter_controller.dart';
import 'package:sardry/features/voice/rtc/call_membership.dart';
import 'package:sardry/features/voice/vad_gate.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/voice_models.dart';

class _FakeMicLevelMeter implements MicLevelMeter {
  _FakeMicLevelMeter({this.failStart = false});

  final bool failStart;
  int startCalls = 0;
  int stopCalls = 0;

  @override
  bool receivedFrame = false;

  @override
  int? lastFrameMs;

  @override
  Future<void> start() async {
    startCalls++;
    if (failStart) throw StateError('start failed');
  }

  @override
  Future<void> stop() async {
    stopCalls++;
  }
}

bool? _findOptionalFlag(Map<String, dynamic> constraints, String key) {
  final optional = (constraints['optional'] as List)
      .cast<Map<String, dynamic>>();
  for (final entry in optional) {
    if (entry.containsKey(key)) return entry[key] as bool?;
  }
  return null;
}

void main() {
  group('AudioSettings noiseSuppressionMode', () {
    test('全モードを JSON 往復できる', () {
      for (final mode in NoiseSuppressionMode.values) {
        final s = AudioSettings(noiseSuppressionMode: mode);
        final restored = AudioSettings.fromJson(s.toJson());
        expect(restored.noiseSuppressionMode, mode);
      }
    });

    test('旧形式（bool / webrtc）から互換読み込みできる', () {
      expect(
        AudioSettings.fromJson(const {'noiseSuppression': true})
            .noiseSuppressionMode,
        NoiseSuppressionMode.rnnoise,
      );
      expect(
        AudioSettings.fromJson(const {'noiseSuppression': false})
            .noiseSuppressionMode,
        NoiseSuppressionMode.off,
      );
      expect(
        AudioSettings.fromJson(const {'noiseSuppressionMode': 'webrtc'})
            .noiseSuppressionMode,
        NoiseSuppressionMode.rnnoise,
      );
    });

    test('inputGainDb を -24〜+24 dB にクランプして JSON 往復できる', () {
      expect(clampMicInputGainDb(double.nan), 0.0);
      expect(clampMicInputGainDb(-40.0), -24.0);
      expect(clampMicInputGainDb(36.0), 24.0);
      expect(clampMicInputGainDb(6.5), 6.5);

      final s = const AudioSettings().copyWith(inputGainDb: 12.5);
      final restored = AudioSettings.fromJson(s.toJson());
      expect(restored.inputGainDb, 12.5);

      final over = AudioSettings.fromJson(const {'inputGainDb': 99.0});
      expect(over.inputGainDb, 24.0);

      final abnormal = AudioSettings.fromJson(const {
        'inputGainDb': null,
        'noiseSuppressionMode': 'unknown_mode',
      });
      expect(abnormal.inputGainDb, 0.0);
      expect(abnormal.noiseSuppressionMode, NoiseSuppressionMode.rnnoise);

      final nanGain = AudioSettings.fromJson(const {'inputGainDb': double.nan});
      expect(nanGain.inputGainDb, 0.0);
    });
  });

  group('buildMeterCaptureOptions', () {
    test('デスクトップでは NS オフ・ゲイン 0 dB でもカスタムキャプチャ（RNNoise）を使う', () {
      const settings = AudioSettings(
        inputDeviceId: 'mic-1',
        noiseSuppressionMode: NoiseSuppressionMode.off,
        echoCancellation: true,
        autoGainControl: false,
      );
      // 送信用は WebRTC 標準の取り込み。
      expect(
        buildAudioCaptureOptions(
          settings,
          rnnoiseAvailable: true,
        ).usesCustomCapturer,
        isFalse,
      );
      final opts = buildMeterCaptureOptions(settings, rnnoiseAvailable: true);
      expect(opts.usesCustomCapturer, isTrue);
      expect(opts.rnnoise, isTrue);
      expect(opts.deviceId, 'mic-1');
      expect(opts.autoGainControl, isFalse);
      expect(opts.toMediaConstraintsMap()['rnnoise'], isTrue);
    });

    test('デスクトップで送信用が既にカスタムキャプチャなら同じオプションを使う', () {
      const settings = AudioSettings(
        noiseSuppressionMode: NoiseSuppressionMode.off,
        inputGainDb: 6,
      );
      final send = buildAudioCaptureOptions(settings, rnnoiseAvailable: true);
      final meter = buildMeterCaptureOptions(settings, rnnoiseAvailable: true);
      expect(meter.rnnoise, send.rnnoise);
      expect(meter.inputGainDb, send.inputGainDb);
      expect(meter.toMediaConstraintsMap(), send.toMediaConstraintsMap());
    });

    test('カスタムキャプチャがない環境（非対応 OS 等）では送信用と同じ', () {
      const settings = AudioSettings(
        noiseSuppressionMode: NoiseSuppressionMode.off,
      );
      final send = buildAudioCaptureOptions(settings, rnnoiseAvailable: false);
      final meter = buildMeterCaptureOptions(settings, rnnoiseAvailable: false);
      expect(meter.usesCustomCapturer, isFalse);
      expect(meter.toMediaConstraintsMap(), send.toMediaConstraintsMap());
    });

    test('Android（AEC 併用型 RNNoise）では NS オフ時にメータートラックで RNNoise を強制しない', () {
      const settings = AudioSettings(
        noiseSuppressionMode: NoiseSuppressionMode.off,
        echoCancellation: true,
      );
      final send = buildAudioCaptureOptions(
        settings,
        rnnoiseAvailable: true,
        disablesAec: false,
      );
      final meter = buildMeterCaptureOptions(
        settings,
        rnnoiseAvailable: true,
        disablesAec: false,
      );
      expect(meter.rnnoise, isFalse);
      expect(meter.echoCancellation, isTrue);
      expect(meter.toMediaConstraintsMap(), send.toMediaConstraintsMap());
    });
  });

  group('buildAudioCaptureOptions', () {
    test('off 時は NS・voiceIsolation・typingNoiseDetection・rnnoise がすべて無効', () {
      const settings = AudioSettings(
        inputDeviceId: 'mic-1',
        noiseSuppressionMode: NoiseSuppressionMode.off,
        echoCancellation: true,
        autoGainControl: false,
      );
      final opts = buildAudioCaptureOptions(settings, rnnoiseAvailable: true);
      expect(opts.deviceId, 'mic-1');
      expect(opts.rnnoise, isFalse);
      expect(opts.noiseSuppression, isFalse);
      expect(opts.voiceIsolation, isFalse);
      expect(opts.typingNoiseDetection, isFalse);
      expect(opts.echoCancellation, isTrue);
      expect(opts.autoGainControl, isFalse);

      final constraints = opts.toMediaConstraintsMap();
      expect(constraints.containsKey('rnnoise'), isFalse);
      expect(_findOptionalFlag(constraints, 'noiseSuppression'), isFalse);
      expect(_findOptionalFlag(constraints, 'googNoiseSuppression'), isFalse);
      expect(_findOptionalFlag(constraints, 'googNoiseSuppression2'), isFalse);
      expect(_findOptionalFlag(constraints, 'voiceIsolation'), isFalse);
      expect(
        _findOptionalFlag(constraints, 'googTypingNoiseDetection'),
        isFalse,
      );
      expect(_findOptionalFlag(constraints, 'echoCancellation'), isTrue);
      expect(_findOptionalFlag(constraints, 'autoGainControl'), isFalse);
    });

    test('rnnoise 時（デスクトップ）は rnnoise=true になり WebRTC NS/AEC は無効', () {
      const settings = AudioSettings(
        inputDeviceId: 'mic-1',
        noiseSuppressionMode: NoiseSuppressionMode.rnnoise,
        echoCancellation: true,
        autoGainControl: true,
      );
      final opts = buildAudioCaptureOptions(
        settings,
        rnnoiseAvailable: true,
        disablesAec: true,
      );
      expect(opts.rnnoise, isTrue);
      expect(opts.noiseSuppression, isFalse);
      expect(opts.echoCancellation, isFalse);
      expect(opts.autoGainControl, isTrue);

      final constraints = opts.toMediaConstraintsMap();
      expect(constraints['rnnoise'], isTrue);
      expect(_findOptionalFlag(constraints, 'noiseSuppression'), isFalse);
      expect(_findOptionalFlag(constraints, 'echoCancellation'), isFalse);
    });

    test(
      'rnnoise 時（Android: disablesAec=false）は WebRTC AEC を維持しつつ rnnoise=true',
      () {
        const settings = AudioSettings(
          noiseSuppressionMode: NoiseSuppressionMode.rnnoise,
          echoCancellation: true,
          autoGainControl: true,
          inputGainDb: 6.0,
        );
        final opts = buildAudioCaptureOptions(
          settings,
          rnnoiseAvailable: true,
          disablesAec: false,
        );
        expect(opts.rnnoise, isTrue);
        expect(opts.noiseSuppression, isFalse);
        expect(opts.echoCancellation, isTrue);
        expect(opts.inputGainDb, 6.0);

        final constraints = opts.toMediaConstraintsMap();
        expect(constraints['rnnoise'], isTrue);
        expect(constraints['inputGainDb'], 6.0);
        expect(_findOptionalFlag(constraints, 'noiseSuppression'), isFalse);
        expect(_findOptionalFlag(constraints, 'echoCancellation'), isTrue);
      },
    );

    test('rnnoise 時（非対応環境）は WebRTC NS にフォールバックする', () {
      const settings = AudioSettings(
        noiseSuppressionMode: NoiseSuppressionMode.rnnoise,
        echoCancellation: true,
      );
      final opts = buildAudioCaptureOptions(settings, rnnoiseAvailable: false);
      expect(opts.rnnoise, isFalse);
      expect(opts.noiseSuppression, isTrue);
      expect(opts.voiceIsolation, isTrue);
      expect(opts.typingNoiseDetection, isTrue);
      expect(opts.echoCancellation, isTrue);
      expect(opts.toMediaConstraintsMap().containsKey('rnnoise'), isFalse);
    });

    test('全モードで runtimeType が一致する（restartTrack 互換）', () {
      final a = buildAudioCaptureOptions(
        const AudioSettings(noiseSuppressionMode: NoiseSuppressionMode.off),
        rnnoiseAvailable: true,
      );
      final b = buildAudioCaptureOptions(
        const AudioSettings(noiseSuppressionMode: NoiseSuppressionMode.rnnoise),
        rnnoiseAvailable: true,
      );
      expect(a.runtimeType, b.runtimeType);
    });

    test('RNNoise オフでも inputGainDb != 0 ならカスタムキャプチャ制約が付く', () {
      const settings = AudioSettings(
        noiseSuppressionMode: NoiseSuppressionMode.off,
        inputGainDb: 6.0,
        echoCancellation: true,
      );
      final opts = buildAudioCaptureOptions(settings, rnnoiseAvailable: true);
      expect(opts.rnnoise, isFalse);
      expect(opts.inputGainDb, 6.0);
      expect(opts.usesCustomCapturer, isTrue);
      expect(opts.echoCancellation, isFalse);
      final constraints = opts.toMediaConstraintsMap();
      expect(constraints.containsKey('rnnoise'), isFalse);
      expect(constraints['inputGainDb'], 6.0);
    });

    test('inputGainDb の ±0.05 境界と非対応環境でのフォールバック', () {
      expect(
        buildAudioCaptureOptions(
          const AudioSettings(
            noiseSuppressionMode: NoiseSuppressionMode.off,
            inputGainDb: 0.05,
          ),
          rnnoiseAvailable: true,
        ).usesCustomCapturer,
        isFalse,
      );
      expect(
        buildAudioCaptureOptions(
          const AudioSettings(
            noiseSuppressionMode: NoiseSuppressionMode.off,
            inputGainDb: 0.06,
          ),
          rnnoiseAvailable: true,
        ).usesCustomCapturer,
        isTrue,
      );
      expect(
        buildAudioCaptureOptions(
          const AudioSettings(
            noiseSuppressionMode: NoiseSuppressionMode.off,
            inputGainDb: -0.5,
          ),
          rnnoiseAvailable: true,
        ).usesCustomCapturer,
        isTrue,
      );

      final unsupported = buildAudioCaptureOptions(
        const AudioSettings(
          noiseSuppressionMode: NoiseSuppressionMode.off,
          inputGainDb: 12.0,
          echoCancellation: true,
        ),
        rnnoiseAvailable: false,
      );
      expect(unsupported.inputGainDb, 0.0);
      expect(unsupported.usesCustomCapturer, isFalse);
      expect(unsupported.echoCancellation, isTrue);
    });
  });

  group('MvAudioCaptureOptions.copyWith', () {
    test('processing を渡しても型と rnnoise / inputGainDb を保持する', () {
      const opts = MvAudioCaptureOptions(
        rnnoise: true,
        inputGainDb: 6.0,
        echoCancellationMode: lk.AudioProcessingMode.software,
      );
      final updated = opts.copyWith(
        processing: const lk.AudioProcessingOptions(
          echoCancellation: false,
          noiseSuppression: true,
          autoGainControl: false,
          highPassFilter: true,
          echoCancellationMode: lk.AudioProcessingMode.platform,
        ),
      );
      expect(updated, isA<MvAudioCaptureOptions>());
      expect(updated.rnnoise, isTrue);
      expect(updated.inputGainDb, 6.0);
      expect(updated.echoCancellation, isFalse);
      expect(updated.noiseSuppression, isTrue);
      expect(updated.autoGainControl, isFalse);
      expect(updated.highPassFilter, isTrue);
      expect(updated.echoCancellationMode, lk.AudioProcessingMode.platform);
    });

    test('rnnoise / inputGainDb の個別更新も保持する', () {
      const opts = MvAudioCaptureOptions(
        rnnoise: true,
        inputGainDb: 3.0,
        echoCancellationMode: lk.AudioProcessingMode.platform,
      );
      final updated = opts.copyWith(rnnoise: false, inputGainDb: -2.0);
      expect(updated, isA<MvAudioCaptureOptions>());
      expect(updated.rnnoise, isFalse);
      expect(updated.inputGainDb, -2.0);
      expect(updated.echoCancellationMode, lk.AudioProcessingMode.platform);
    });
  });

  group('buildAudioCaptureOptions echoCancellationMode', () {
    test('EchoCancellationMode を LiveKit の AudioProcessingMode へ変換する', () {
      expect(
        toLiveKitAudioProcessingMode(EchoCancellationMode.auto),
        lk.AudioProcessingMode.automatic,
      );
      expect(
        toLiveKitAudioProcessingMode(EchoCancellationMode.platform),
        lk.AudioProcessingMode.platform,
      );
      expect(
        toLiveKitAudioProcessingMode(EchoCancellationMode.software),
        lk.AudioProcessingMode.software,
      );
    });

    test('設定の echoCancellationMode がキャプチャオプションへ反映される', () {
      for (final mode in EchoCancellationMode.values) {
        final opts = buildAudioCaptureOptions(
          AudioSettings(echoCancellationMode: mode),
          rnnoiseAvailable: true,
          disablesAec: false,
        );
        expect(opts.echoCancellationMode, toLiveKitAudioProcessingMode(mode));
      }
      const settings = AudioSettings(
        echoCancellationMode: EchoCancellationMode.software,
      );
      final meter = buildMeterCaptureOptions(
        settings,
        rnnoiseAvailable: true,
        disablesAec: true,
      );
      expect(meter.echoCancellationMode, lk.AudioProcessingMode.software);
    });
  });

  group('resolveLocalSpeaking', () {
    test('送信していないときは音声があっても false', () {
      expect(
        resolveLocalSpeaking(
          transmitting: false,
          livekitSpeaking: true,
          lastLevelDb: -10,
          vadThresholdDb: -42,
        ),
        isFalse,
      );
    });

    test('送信中でも無音（しきい値未満かつ livekitSpeaking=false）なら false', () {
      expect(
        resolveLocalSpeaking(
          transmitting: true,
          livekitSpeaking: false,
          lastLevelDb: kSilenceDb,
          vadThresholdDb: -42,
        ),
        isFalse,
      );
      expect(
        resolveLocalSpeaking(
          transmitting: true,
          livekitSpeaking: false,
          lastLevelDb: -60,
          vadThresholdDb: -42,
        ),
        isFalse,
      );
    });

    test('送信中かつしきい値以上または livekitSpeaking=true のときだけ true', () {
      expect(
        resolveLocalSpeaking(
          transmitting: true,
          livekitSpeaking: false,
          lastLevelDb: -42,
          vadThresholdDb: -42,
        ),
        isTrue,
      );
      expect(
        resolveLocalSpeaking(
          transmitting: true,
          livekitSpeaking: true,
          lastLevelDb: kSilenceDb,
          vadThresholdDb: -42,
        ),
        isTrue,
      );
    });
  });

  group('VoiceMicMeterController の setKeepRecording', () {
    test('Android で失敗しても true に固定せず再試行する', () async {
      final calls = <bool>[];
      var keepRequests = 0;
      final meters = <_FakeMicLevelMeter>[];
      final controller = VoiceMicMeterController(
        settings: () => const AudioSettings(),
        isNeeded: () => true,
        isTransmitting: () => false,
        onTransmitStateChanged: () {},
        onSpeakingChanged: () {},
        isAndroid: true,
        setKeepRecording: (keep) async {
          calls.add(keep);
          if (!keep) return true;
          keepRequests++;
          // 最初の要求は失敗し、次の要求で成功する。
          return keepRequests >= 2;
        },
        meterFactory: (_, _) {
          final meter = _FakeMicLevelMeter(failStart: meters.isEmpty);
          meters.add(meter);
          return meter;
        },
      );
      addTearDown(controller.dispose);

      await controller.update();
      expect(calls, [true]);
      expect(meters.single.startCalls, 1);

      await controller.update();
      expect(calls, [true, true]);
      expect(meters, hasLength(2));
      expect(meters.last.startCalls, 1);

      // 成功後は同じ要求を繰り返さない。
      await controller.update();
      expect(calls, [true, true]);
    });

    test('meter.start が失敗したら true を解除し、次の update で再要求する', () async {
      final calls = <bool>[];
      var keepRequests = 0;
      final meters = <_FakeMicLevelMeter>[];
      final controller = VoiceMicMeterController(
        settings: () => const AudioSettings(),
        isNeeded: () => true,
        isTransmitting: () => false,
        onTransmitStateChanged: () {},
        onSpeakingChanged: () {},
        isAndroid: true,
        setKeepRecording: (keep) async {
          calls.add(keep);
          if (!keep) return true;
          keepRequests++;
          return true;
        },
        meterFactory: (_, _) {
          final meter = _FakeMicLevelMeter(failStart: meters.isEmpty);
          meters.add(meter);
          return meter;
        },
      );
      addTearDown(controller.dispose);

      await controller.update();
      expect(calls, [true, false]);
      expect(keepRequests, 1);

      await controller.update();
      expect(calls, [true, false, true]);
      expect(keepRequests, 2);
    });

    test('最初の true 要求が未完了のまま stop しても、次の update で再度 true を要求する', () async {
      final calls = <bool>[];
      final firstTrue = Completer<bool>();
      var trueRequests = 0;
      final controller = VoiceMicMeterController(
        settings: () => const AudioSettings(),
        isNeeded: () => true,
        isTransmitting: () => false,
        onTransmitStateChanged: () {},
        onSpeakingChanged: () {},
        isAndroid: true,
        setKeepRecording: (keep) {
          calls.add(keep);
          if (!keep) return Future.value(true);
          trueRequests++;
          if (trueRequests == 1) return firstTrue.future;
          return Future.value(true);
        },
        meterFactory: (_, _) => _FakeMicLevelMeter(),
      );
      addTearDown(controller.dispose);

      final firstUpdate = controller.update();
      expect(calls, [true]);
      await controller.stop();
      expect(calls, [true, false]);

      // stop 後に古い true 要求が成功しても false 状態を上書きしない。
      firstTrue.complete(true);
      await firstUpdate;

      calls.clear();
      await controller.update();
      expect(calls, [true]);
      expect(trueRequests, 2);
    });

    test('restart 中に meter.start 後の true 要求が遅れて完了しても最新の状態を上書きしない', () async {
      final calls = <bool>[];
      final secondTrue = Completer<bool>();
      final secondTrueStarted = Completer<void>();
      final falseGate = Completer<bool>();
      final falseStarted = Completer<void>();
      var trueRequests = 0;
      final meters = <_FakeMicLevelMeter>[];
      final controller = VoiceMicMeterController(
        settings: () => const AudioSettings(),
        isNeeded: () => true,
        isTransmitting: () => false,
        onTransmitStateChanged: () {},
        onSpeakingChanged: () {},
        isAndroid: true,
        setKeepRecording: (keep) {
          calls.add(keep);
          if (!keep) {
            if (!falseStarted.isCompleted) falseStarted.complete();
            return falseGate.future;
          }
          trueRequests++;
          if (trueRequests == 1) return Future.value(false);
          if (trueRequests == 2) {
            secondTrueStarted.complete();
            return secondTrue.future;
          }
          return Future.value(true);
        },
        meterFactory: (_, _) {
          final meter = _FakeMicLevelMeter();
          meters.add(meter);
          return meter;
        },
      );
      addTearDown(controller.dispose);

      final firstUpdate = controller.update();
      await secondTrueStarted.future;
      expect(calls, [true, true]);

      final restartFuture = controller.restart();
      await falseStarted.future;
      expect(calls, [true, true, false]);
      secondTrue.complete(true);
      await firstUpdate;
      falseGate.complete(true);
      await restartFuture;

      expect(calls, [true, true, false, true]);
      expect(trueRequests, 3);
      expect(meters, hasLength(2));
    });

    test('Android で keep を解除すると false を要求して状態を戻す', () async {
      final calls = <bool>[];
      final controller = VoiceMicMeterController(
        settings: () => const AudioSettings(),
        isNeeded: () => true,
        isTransmitting: () => false,
        onTransmitStateChanged: () {},
        onSpeakingChanged: () {},
        isAndroid: true,
        setKeepRecording: (keep) async {
          calls.add(keep);
          return true;
        },
        meterFactory: (_, _) => _FakeMicLevelMeter(),
      );
      addTearDown(controller.dispose);

      await controller.update();
      expect(calls, contains(true));

      calls.clear();
      await controller.stop();
      expect(calls, [false]);
    });
  });

  group('VoiceController.resolveIdentityKey', () {
    test('レガシー ID と MSC4195 ハッシュ化 ID の両方を userId|deviceId に解決できる', () {
      final m = parseRtcMembershipsStrict(
        type: kCallMemberEventType,
        content: buildSessionMembershipContent(
          userId: '@alice:matrix.org',
          deviceId: 'ALICE1',
          transports: [
            RtcTransport.livekit(
              livekitServiceUrl: 'https://livekit-jwt.call.matrix.org',
            ),
          ],
          expires: 600000,
        ),
        sender: '@alice:matrix.org',
        originServerTs: 1000,
      ).single;

      expect(
        VoiceController.resolveIdentityKey('@alice:matrix.org:ALICE1', [m]),
        '@alice:matrix.org|ALICE1',
      );
      expect(
        VoiceController.resolveIdentityKey(m.hashedBackendIdentity, [m]),
        '@alice:matrix.org|ALICE1',
      );
      // メンバーシップ未到着でもレガシー形式なら解決できる。
      expect(
        VoiceController.resolveIdentityKey('@bob:other.org:BOB2', const []),
        '@bob:other.org|BOB2',
      );
    });
  });
}
