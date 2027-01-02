// 配信設定（カメラの有効な向き・初期カメラ向き・画面共有）のモデルと JSON
// 後方互換、画面共有のキャプチャ／配信オプション構築のテスト。

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:sardry/features/voice/broadcast_settings.dart';
import 'package:sardry/features/voice/controller/voice_capture.dart';
import 'package:sardry/features/voice/screen_share_options.dart';
import 'package:sardry/features/voice/voice_models.dart';

void main() {
  group('BroadcastSettings カメラ既定値', () {
    test('既定ではリア・フロントとも有効で初期はリア', () {
      const s = BroadcastSettings();
      expect(s.backCameraEnabled, isTrue);
      expect(s.frontCameraEnabled, isTrue);
      expect(s.defaultCameraFacing, VoiceCameraFacing.back);
      expect(s.anyCameraEnabled, isTrue);
      expect(s.canSwitchCamera, isTrue);
      expect(s.effectiveDefaultCameraFacing, VoiceCameraFacing.back);
    });
  });

  group('BroadcastSettings カメラ getter の全組み合わせ', () {
    void expectCase({
      required bool back,
      required bool front,
      required VoiceCameraFacing defaultFacing,
      required bool any,
      required bool canSwitch,
      required VoiceCameraFacing? effective,
    }) {
      final s = BroadcastSettings(
        backCameraEnabled: back,
        frontCameraEnabled: front,
        defaultCameraFacing: defaultFacing,
      );
      expect(s.anyCameraEnabled, any, reason: 'any $back/$front');
      expect(s.canSwitchCamera, canSwitch, reason: 'switch $back/$front');
      expect(
        s.effectiveDefaultCameraFacing,
        effective,
        reason: 'effective $back/$front/$defaultFacing',
      );
      expect(s.isCameraFacingEnabled(VoiceCameraFacing.back), back);
      expect(s.isCameraFacingEnabled(VoiceCameraFacing.front), front);
    }

    test('両方有効', () {
      expectCase(
        back: true,
        front: true,
        defaultFacing: VoiceCameraFacing.front,
        any: true,
        canSwitch: true,
        effective: VoiceCameraFacing.front,
      );
    });

    test('リアのみ有効（初期がフロントでも実効はリア）', () {
      expectCase(
        back: true,
        front: false,
        defaultFacing: VoiceCameraFacing.front,
        any: true,
        canSwitch: false,
        effective: VoiceCameraFacing.back,
      );
    });

    test('フロントのみ有効（初期がリアでも実効はフロント）', () {
      expectCase(
        back: false,
        front: true,
        defaultFacing: VoiceCameraFacing.back,
        any: true,
        canSwitch: false,
        effective: VoiceCameraFacing.front,
      );
    });

    test('両方無効', () {
      expectCase(
        back: false,
        front: false,
        defaultFacing: VoiceCameraFacing.back,
        any: false,
        canSwitch: false,
        effective: null,
      );
    });
  });

  group('BroadcastSettings.copyWith のフォールバック', () {
    test('初期がリアのときフロントだけ無効にしてもリアのまま', () {
      final s = const BroadcastSettings().copyWith(frontCameraEnabled: false);
      expect(s.defaultCameraFacing, VoiceCameraFacing.back);
    });

    test('初期がフロントのときフロントを無効にするとリアへ寄せる', () {
      final s = const BroadcastSettings()
          .copyWith(defaultCameraFacing: VoiceCameraFacing.front)
          .copyWith(frontCameraEnabled: false);
      expect(s.defaultCameraFacing, VoiceCameraFacing.back);
    });

    test('初期がリアのときリアを無効にするとフロントへ寄せる', () {
      final s = const BroadcastSettings().copyWith(backCameraEnabled: false);
      expect(s.defaultCameraFacing, VoiceCameraFacing.front);
    });

    test('両方無効にしても最後の向きは保持する（UI では選択なし表示）', () {
      final s = const BroadcastSettings()
          .copyWith(defaultCameraFacing: VoiceCameraFacing.front)
          .copyWith(backCameraEnabled: false, frontCameraEnabled: false);
      expect(s.defaultCameraFacing, VoiceCameraFacing.front);
      expect(s.effectiveDefaultCameraFacing, isNull);
    });

    test('無効な向きを明示指定しても有効な側へ寄せる', () {
      final s = const BroadcastSettings().copyWith(
        backCameraEnabled: true,
        frontCameraEnabled: false,
        defaultCameraFacing: VoiceCameraFacing.front,
      );
      expect(s.defaultCameraFacing, VoiceCameraFacing.back);
    });
  });

  group('BroadcastSettings JSON', () {
    test('toJson / fromJson を往復できる', () {
      const s = BroadcastSettings(
        backCameraEnabled: false,
        frontCameraEnabled: true,
        defaultCameraFacing: VoiceCameraFacing.front,
      );
      final json = s.toJson();
      expect(json['backCameraEnabled'], isFalse);
      expect(json['frontCameraEnabled'], isTrue);
      expect(json['defaultCameraFacing'], 'front');
      expect(BroadcastSettings.fromJson(json), s);
    });

    test('未知の enum 名は既定値になる', () {
      final s = BroadcastSettings.fromJson(const {
        'defaultCameraFacing': 'sideways',
      });
      expect(s.defaultCameraFacing, VoiceCameraFacing.back);
    });

    test('不正な型のカメラ設定は既定値になる', () {
      final s = BroadcastSettings.fromJson(const {
        'backCameraEnabled': 'yes',
        'frontCameraEnabled': 1,
      });
      expect(s.backCameraEnabled, isTrue);
      expect(s.frontCameraEnabled, isTrue);
    });

    test('fromJson でも無効側の初期向きを有効な側へ正規化する', () {
      final s = BroadcastSettings.fromJson(const {
        'backCameraEnabled': true,
        'frontCameraEnabled': false,
        'defaultCameraFacing': 'front',
      });
      expect(s.defaultCameraFacing, VoiceCameraFacing.back);
    });
  });

  group('BroadcastSettings 画面共有の既定値', () {
    test('既定は 1080p / 30fps / 3000kbps / 音声なし / カーソルあり / VP9', () {
      const s = BroadcastSettings();
      expect(s.screenShareResolution, ScreenShareResolution.p1080);
      expect(s.screenShareFps, 30);
      expect(s.screenShareBitrateKbps, 3000);
      expect(s.screenShareAudioEnabled, isFalse);
      expect(s.screenShareShowCursor, isTrue);
      expect(s.screenShareCodec, ScreenShareCodec.vp9);
    });

    test('画面共有コーデックは VP9 と H.264 のみで、VP9 が先頭', () {
      expect(ScreenShareCodec.values, [
        ScreenShareCodec.vp9,
        ScreenShareCodec.h264,
      ]);
      expect(ScreenShareCodec.vp9.label, 'VP9');
      expect(ScreenShareCodec.h264.label, 'H.264');
    });

    test('範囲定数とクランプ関数の範囲が一致する', () {
      expect(kMinScreenShareFps, 5);
      expect(kMaxScreenShareFps, 60);
      expect(kScreenShareFpsOptions, [5, 30, 60]);
      expect(kMinScreenShareBitrateKbps, 500);
      expect(kMaxScreenShareBitrateKbps, 20000);
      expect(clampScreenShareFps(0), kMinScreenShareFps);
      expect(clampScreenShareFps(1000), kMaxScreenShareFps);
      expect(clampScreenShareBitrateKbps(0), kMinScreenShareBitrateKbps);
      expect(clampScreenShareBitrateKbps(999999), kMaxScreenShareBitrateKbps);
    });

    test('fps は 5 / 30 / 60 のうち最も近い値へ正規化し、同距離なら小さい方', () {
      expect(clampScreenShareFps(-10), 5);
      expect(clampScreenShareFps(4), 5);
      expect(clampScreenShareFps(5), 5);
      expect(clampScreenShareFps(17), 5);
      expect(clampScreenShareFps(18), 30);
      expect(clampScreenShareFps(24), 30);
      expect(clampScreenShareFps(30), 30);
      expect(clampScreenShareFps(44), 30);
      expect(clampScreenShareFps(45), 30);
      expect(clampScreenShareFps(46), 60);
      expect(clampScreenShareFps(60), 60);
      expect(clampScreenShareFps(120), 60);
    });
  });

  group('BroadcastSettings 画面共有の JSON', () {
    test('toJson / fromJson を往復できる', () {
      const s = BroadcastSettings(
        screenShareResolution: ScreenShareResolution.p2160,
        screenShareFps: 60,
        screenShareBitrateKbps: 20000,
        screenShareAudioEnabled: true,
        screenShareShowCursor: false,
        screenShareCodec: ScreenShareCodec.vp9,
      );
      final json = s.toJson();
      expect(json['screenShareResolution'], 'p2160');
      expect(json['screenShareFps'], 60);
      expect(json['screenShareBitrateKbps'], 20000);
      expect(json['screenShareAudioEnabled'], isTrue);
      expect(json['screenShareShowCursor'], isFalse);
      expect(json['screenShareCodec'], 'vp9');
      expect(json.containsKey('screenShareCustomWidth'), isFalse);
      expect(json.containsKey('screenShareCustomHeight'), isFalse);
      expect(BroadcastSettings.fromJson(json), s);
    });

    test('画面共有キーの無い旧 JSON は既定値で補完する', () {
      final s = BroadcastSettings.fromJson(const {
        'backCameraEnabled': false,
        'frontCameraEnabled': true,
        'defaultCameraFacing': 'front',
      });
      expect(s.backCameraEnabled, isFalse);
      expect(s.screenShareResolution, ScreenShareResolution.p1080);
      expect(s.screenShareFps, 30);
      expect(s.screenShareBitrateKbps, 3000);
      expect(s.screenShareAudioEnabled, isFalse);
      expect(s.screenShareShowCursor, isTrue);
      expect(s.screenShareCodec, ScreenShareCodec.vp9);
    });

    test('未知の名前・型不正は既定値になる', () {
      final unknown = BroadcastSettings.fromJson(const {
        'screenShareResolution': 'custom',
        'screenShareCodec': 'mpeg2',
      });
      expect(unknown.screenShareResolution, ScreenShareResolution.p1080);
      expect(unknown.screenShareCodec, ScreenShareCodec.vp9);
      // 扱わないコーデック（AV1・H.265）も既定の VP9 になる。
      for (final name in ['av1', 'h265']) {
        expect(
          BroadcastSettings.fromJson({'screenShareCodec': name})
              .screenShareCodec,
          ScreenShareCodec.vp9,
        );
      }
      // 廃止した VP8 の保存値も既定の VP9 へフォールバックする。
      expect(
        BroadcastSettings.fromJson(const {'screenShareCodec': 'vp8'})
            .screenShareCodec,
        ScreenShareCodec.vp9,
      );
      expect(
        BroadcastSettings.fromJson(const {'screenShareCodec': 'h264'})
            .screenShareCodec,
        ScreenShareCodec.h264,
      );

      final wrongTypes = BroadcastSettings.fromJson(const {
        'screenShareFps': '60',
        'screenShareBitrateKbps': 3000.0,
        'screenShareAudioEnabled': 'yes',
        'screenShareShowCursor': 1,
      });
      expect(wrongTypes.screenShareFps, 30);
      expect(wrongTypes.screenShareBitrateKbps, 3000);
      expect(wrongTypes.screenShareAudioEnabled, isFalse);
      expect(wrongTypes.screenShareShowCursor, isTrue);
    });

    test('保存済みの任意 fps は 5 / 30 / 60 に正規化する', () {
      expect(
        BroadcastSettings.fromJson(const {'screenShareFps': 24}).screenShareFps,
        30,
      );
      expect(
        BroadcastSettings.fromJson(const {'screenShareFps': 45}).screenShareFps,
        30,
      );
      expect(
        BroadcastSettings.fromJson(const {'screenShareFps': 50}).screenShareFps,
        60,
      );
    });

    test('範囲外の fps・ビットレートはクランプする', () {
      final low = BroadcastSettings.fromJson(const {
        'screenShareFps': 1,
        'screenShareBitrateKbps': 100,
      });
      expect(low.screenShareFps, kMinScreenShareFps);
      expect(low.screenShareBitrateKbps, kMinScreenShareBitrateKbps);

      final high = BroadcastSettings.fromJson(const {
        'screenShareFps': 240,
        'screenShareBitrateKbps': 100000,
      });
      expect(high.screenShareFps, kMaxScreenShareFps);
      expect(high.screenShareBitrateKbps, kMaxScreenShareBitrateKbps);
    });

    test('保存済みの 20000 kbps 超は 20000 にクランプする', () {
      final s = BroadcastSettings.fromJson(const {
        'screenShareBitrateKbps': 50000,
      });
      expect(s.screenShareBitrateKbps, 20000);
    });

    test('copyWith で範囲外を指定してもクランプ・正規化する', () {
      final low = const BroadcastSettings().copyWith(
        screenShareFps: -1,
        screenShareBitrateKbps: 0,
      );
      expect(low.screenShareFps, kMinScreenShareFps);
      expect(low.screenShareBitrateKbps, kMinScreenShareBitrateKbps);

      final high = const BroadcastSettings().copyWith(
        screenShareFps: 120,
        screenShareBitrateKbps: 50000,
      );
      expect(high.screenShareFps, kMaxScreenShareFps);
      expect(high.screenShareBitrateKbps, kMaxScreenShareBitrateKbps);

      expect(
        const BroadcastSettings().copyWith(screenShareFps: 45).screenShareFps,
        30,
      );
      expect(
        const BroadcastSettings().copyWith(screenShareFps: 24).screenShareFps,
        30,
      );
      expect(
        const BroadcastSettings().copyWith(screenShareFps: 50).screenShareFps,
        60,
      );
    });
  });

  group('recommendedScreenShareBitrateKbps', () {
    int recommended(
      ScreenShareResolution resolution,
      int fps,
      ScreenShareCodec codec,
    ) => recommendedScreenShareBitrateKbps(
      resolution: resolution,
      fps: fps,
      codec: codec,
    );

    test('1080p / 30fps / H.264 を基準 5000 kbps とし、source は 1080p 相当として扱う', () {
      const p1080 = ScreenShareResolution.p1080;
      expect(recommended(p1080, 30, ScreenShareCodec.h264), 5000);
      expect(
        recommended(ScreenShareResolution.source, 30, ScreenShareCodec.h264),
        5000,
      );
    });

    test('代表ケースで推奨値・刻み丸め・クランプ境界・範囲外 FPS 正規化を返す', () {
      const p1080 = ScreenShareResolution.p1080;
      expect(
        recommended(ScreenShareResolution.p480, 30, ScreenShareCodec.h264),
        1500,
      );
      expect(
        recommended(ScreenShareResolution.p720, 30, ScreenShareCodec.h264),
        2500,
      );
      // 1080p / 30fps のコーデック差。
      expect(recommended(p1080, 30, ScreenShareCodec.vp9), 3500);
      expect(recommended(p1080, 60, ScreenShareCodec.h264), 7500);
      // 100 kbps 刻み丸め境界（5250 -> 5300, 2625 -> 2600）。
      expect(recommended(p1080, 60, ScreenShareCodec.vp9), 5300);
      expect(
        recommended(ScreenShareResolution.p720, 60, ScreenShareCodec.vp9),
        2600,
      );
      expect(
        recommended(ScreenShareResolution.p1440, 60, ScreenShareCodec.vp9),
        8400,
      );
      // 上限・下限へクランプする。
      expect(
        recommended(ScreenShareResolution.p2160, 60, ScreenShareCodec.h264),
        kMaxScreenShareBitrateKbps,
      );
      expect(
        recommended(ScreenShareResolution.p480, 5, ScreenShareCodec.vp9),
        kMinScreenShareBitrateKbps,
      );
      // 範囲外 FPS も 30fps に正規化して計算する。
      expect(recommended(p1080, 24, ScreenShareCodec.h264), 5000);
    });

    test('全組み合わせが刻み幅と許容範囲に収まり、コーデック・FPS・解像度の順に単調性を持つ', () {
      const orderedResolutions = [
        ScreenShareResolution.p480,
        ScreenShareResolution.p720,
        ScreenShareResolution.p1080,
        ScreenShareResolution.p1440,
        ScreenShareResolution.p2160,
      ];
      for (final r in ScreenShareResolution.values) {
        for (final fps in kScreenShareFpsOptions) {
          for (final codec in ScreenShareCodec.values) {
            final v = recommended(r, fps, codec);
            expect(
              v,
              inInclusiveRange(
                kMinScreenShareBitrateKbps,
                kMaxScreenShareBitrateKbps,
              ),
            );
            expect(v % kScreenShareBitrateStepKbps, 0);
          }
          final vp9 = recommended(r, fps, ScreenShareCodec.vp9);
          final h264 = recommended(r, fps, ScreenShareCodec.h264);
          expect(vp9, lessThanOrEqualTo(h264));
        }
      }
      for (final codec in ScreenShareCodec.values) {
        for (final r in ScreenShareResolution.values) {
          for (var i = 1; i < kScreenShareFpsOptions.length; i++) {
            final prev = recommended(r, kScreenShareFpsOptions[i - 1], codec);
            final next = recommended(r, kScreenShareFpsOptions[i], codec);
            expect(next, greaterThanOrEqualTo(prev));
          }
        }
        for (final fps in kScreenShareFpsOptions) {
          for (var i = 1; i < orderedResolutions.length; i++) {
            final prev = recommended(orderedResolutions[i - 1], fps, codec);
            final next = recommended(orderedResolutions[i], fps, codec);
            expect(next, greaterThanOrEqualTo(prev));
          }
        }
      }
    });
  });

  group('ScreenShareResolution の上限解像度', () {
    test('source は制限なしで null', () {
      expect(ScreenShareResolution.source.maxWidth, isNull);
      expect(ScreenShareResolution.source.maxHeight, isNull);
    });

    test('480p〜2160p の幅・高さ', () {
      expect(ScreenShareResolution.p480.maxWidth, 854);
      expect(ScreenShareResolution.p480.maxHeight, 480);
      expect(ScreenShareResolution.p720.maxWidth, 1280);
      expect(ScreenShareResolution.p720.maxHeight, 720);
      expect(ScreenShareResolution.p1080.maxWidth, 1920);
      expect(ScreenShareResolution.p1080.maxHeight, 1080);
      expect(ScreenShareResolution.p1440.maxWidth, 2560);
      expect(ScreenShareResolution.p1440.maxHeight, 1440);
      expect(ScreenShareResolution.p2160.maxWidth, 3840);
      expect(ScreenShareResolution.p2160.maxHeight, 2160);
    });

    test('プリセットのみでカスタム解像度は無い', () {
      expect(ScreenShareResolution.values, [
        ScreenShareResolution.source,
        ScreenShareResolution.p480,
        ScreenShareResolution.p720,
        ScreenShareResolution.p1080,
        ScreenShareResolution.p1440,
        ScreenShareResolution.p2160,
      ]);
    });
  });

  group('buildScreenShareCaptureOptions', () {
    test('deviceId は exact 指定、カーソルは always になる', () {
      final options = buildScreenShareCaptureOptions(
        const BroadcastSettings(),
        sourceId: 'screen:1',
      );
      expect(options.sourceId, 'screen:1');
      expect(options.deviceId, 'screen:1');
      expect(options.showCursor, isTrue);

      final map = options.toMediaConstraintsMap();
      expect(map['deviceId'], {'exact': 'screen:1'});
      expect(map['cursor'], 'always');
    });

    test('カーソル無効なら never を渡す', () {
      final options = buildScreenShareCaptureOptions(
        const BroadcastSettings(screenShareShowCursor: false),
        sourceId: 'window:2',
      );
      expect(options.toMediaConstraintsMap()['cursor'], 'never');
    });

    test('mandatory に frameRate と解像度上限が入る', () {
      final options = buildScreenShareCaptureOptions(
        const BroadcastSettings(),
        sourceId: 'screen:1',
      );
      final mandatory =
          options.toMediaConstraintsMap()['mandatory'] as Map<String, dynamic>;
      expect(mandatory['frameRate'], 30.0);
      expect(mandatory['maxWidth'], 1920);
      expect(mandatory['maxHeight'], 1080);
    });

    test('元の解像度では解像度上限を付けない', () {
      final options = buildScreenShareCaptureOptions(
        const BroadcastSettings(
          screenShareResolution: ScreenShareResolution.source,
          screenShareFps: 60,
        ),
        sourceId: 'screen:1',
      );
      expect(options.maxWidth, isNull);
      expect(options.maxHeight, isNull);
      final mandatory =
          options.toMediaConstraintsMap()['mandatory'] as Map<String, dynamic>;
      expect(mandatory['frameRate'], 60.0);
      expect(mandatory.containsKey('maxWidth'), isFalse);
      expect(mandatory.containsKey('maxHeight'), isFalse);
    });

    test('プリセット解像度ごとに maxWidth / maxHeight の制約が入る', () {
      for (final resolution in ScreenShareResolution.values) {
        final options = buildScreenShareCaptureOptions(
          BroadcastSettings(screenShareResolution: resolution),
          sourceId: 'screen:1',
        );
        expect(options.maxWidth, resolution.maxWidth, reason: resolution.name);
        expect(
          options.maxHeight,
          resolution.maxHeight,
          reason: resolution.name,
        );
        final mandatory =
            options.toMediaConstraintsMap()['mandatory']
                as Map<String, dynamic>;
        expect(
          mandatory['maxWidth'],
          resolution.maxWidth,
          reason: resolution.name,
        );
        expect(
          mandatory['maxHeight'],
          resolution.maxHeight,
          reason: resolution.name,
        );
      }
    });

    test('システム音声とフレームレートの設定が反映される', () {
      final options = buildScreenShareCaptureOptions(
        const BroadcastSettings(
          screenShareResolution: ScreenShareResolution.p720,
          screenShareFps: 60,
          screenShareAudioEnabled: true,
        ),
        sourceId: 'screen:1',
      );
      expect(options.captureScreenAudio, isTrue);
      expect(options.maxFrameRate, 60.0);
      expect(options.maxWidth, 1280);
      expect(options.maxHeight, 720);
    });

    test('captureScreenAudio の指定は設定より優先される', () {
      final forcedOn = buildScreenShareCaptureOptions(
        const BroadcastSettings(screenShareAudioEnabled: false),
        sourceId: 'screen:1',
        captureScreenAudio: true,
      );
      expect(forcedOn.captureScreenAudio, isTrue);

      final forcedOff = buildScreenShareCaptureOptions(
        const BroadcastSettings(screenShareAudioEnabled: true),
        sourceId: 'screen:1',
        captureScreenAudio: false,
      );
      expect(forcedOff.captureScreenAudio, isFalse);

      // 未指定なら設定に従う。
      final fromSettings = buildScreenShareCaptureOptions(
        const BroadcastSettings(screenShareAudioEnabled: true),
        sourceId: 'screen:1',
      );
      expect(fromSettings.captureScreenAudio, isTrue);
    });

    test('fps は 5 / 30 / 60 に正規化してから渡す', () {
      final low = buildScreenShareCaptureOptions(
        const BroadcastSettings(screenShareFps: 1),
        sourceId: 'screen:1',
      );
      expect(low.maxFrameRate, kMinScreenShareFps.toDouble());

      final middle = buildScreenShareCaptureOptions(
        const BroadcastSettings(screenShareFps: 45),
        sourceId: 'screen:1',
      );
      expect(middle.maxFrameRate, 30.0);

      final high = buildScreenShareCaptureOptions(
        const BroadcastSettings(screenShareFps: 120),
        sourceId: 'screen:1',
      );
      expect(high.maxFrameRate, kMaxScreenShareFps.toDouble());
    });

    test('copyWith(captureScreenAudio: true) が型と制約を保持する', () {
      final options = buildScreenShareCaptureOptions(
        const BroadcastSettings(
          screenShareResolution: ScreenShareResolution.p1440,
          screenShareFps: 60,
          screenShareShowCursor: false,
        ),
        sourceId: 'screen:7',
      );
      final copied = options.copyWith(captureScreenAudio: true);

      expect(copied, isA<MvScreenShareCaptureOptions>());
      expect(copied.captureScreenAudio, isTrue);
      expect(copied.sourceId, 'screen:7');
      expect(copied.maxFrameRate, 60.0);
      expect(copied.maxWidth, 2560);
      expect(copied.maxHeight, 1440);
      expect(copied.showCursor, isFalse);
      expect(copied.toMediaConstraintsMap()['cursor'], 'never');
      final mandatory =
          copied.toMediaConstraintsMap()['mandatory'] as Map<String, dynamic>;
      expect(mandatory['maxWidth'], 2560);
      expect(mandatory['maxHeight'], 1440);
    });
  });

  group('buildScreenSharePublishOptions', () {
    test('simulcast なし・ビットレートと FPS・解像度優先を設定する', () {
      final options = buildScreenSharePublishOptions(
        const BroadcastSettings(
          screenShareFps: 60,
          screenShareBitrateKbps: 4500,
        ),
      );
      expect(options.simulcast, isFalse);
      expect(
        options.degradationPreference,
        lk.DegradationPreference.maintainResolution,
      );
      final encoding = options.screenShareEncoding;
      expect(encoding, isNotNull);
      expect(encoding!.maxBitrate, 4500000);
      expect(encoding.maxFramerate, 60);
    });

    test('範囲外の fps・ビットレートはクランプする', () {
      final low = buildScreenSharePublishOptions(
        const BroadcastSettings(screenShareFps: 0, screenShareBitrateKbps: 1),
      );
      expect(
        low.screenShareEncoding!.maxBitrate,
        kMinScreenShareBitrateKbps * 1000,
      );
      expect(low.screenShareEncoding!.maxFramerate, kMinScreenShareFps);

      final high = buildScreenSharePublishOptions(
        const BroadcastSettings(
          screenShareFps: 999,
          screenShareBitrateKbps: 999999,
        ),
      );
      expect(
        high.screenShareEncoding!.maxBitrate,
        kMaxScreenShareBitrateKbps * 1000,
      );
      expect(high.screenShareEncoding!.maxBitrate, 20000 * 1000);
      expect(high.screenShareEncoding!.maxFramerate, kMaxScreenShareFps);
    });

    test('任意 fps は 5 / 30 / 60 に正規化する', () {
      expect(
        buildScreenSharePublishOptions(
          const BroadcastSettings(screenShareFps: 45),
        ).screenShareEncoding!.maxFramerate,
        30,
      );
      expect(
        buildScreenSharePublishOptions(
          const BroadcastSettings(screenShareFps: 50),
        ).screenShareEncoding!.maxFramerate,
        60,
      );
    });

    test('既定は VP9 で配信し、backup codec は無効にする', () {
      final options = buildScreenSharePublishOptions(const BroadcastSettings());
      expect(options.videoCodec, 'vp9');
      expect(options.backupVideoCodec.enabled, isFalse);
    });

    test('選んだコーデックで配信し、どのコーデックでも backup codec は使わない', () {
      for (final codec in ScreenShareCodec.values) {
        final options = buildScreenSharePublishOptions(
          BroadcastSettings(screenShareCodec: codec),
        );
        expect(options.videoCodec, codec.name);
        expect(options.backupVideoCodec.enabled, isFalse, reason: codec.name);
      }
    });
  });

  group('classifyCameraNetwork', () {
    test('Wi-Fi や有線を含む場合は Wi-Fi 扱いになる', () {
      expect(
        classifyCameraNetwork([ConnectivityResult.wifi]),
        CameraNetworkType.wifi,
      );
      expect(
        classifyCameraNetwork([ConnectivityResult.ethernet]),
        CameraNetworkType.wifi,
      );
      expect(
        classifyCameraNetwork([
          ConnectivityResult.wifi,
          ConnectivityResult.vpn,
        ]),
        CameraNetworkType.wifi,
      );
      expect(
        classifyCameraNetwork([
          ConnectivityResult.wifi,
          ConnectivityResult.mobile,
        ]),
        CameraNetworkType.wifi,
      );
    });

    test('Wi-Fi を含まずモバイル回線を含む場合はモバイル扱いになる', () {
      expect(
        classifyCameraNetwork([ConnectivityResult.mobile]),
        CameraNetworkType.mobile,
      );
      expect(
        classifyCameraNetwork([
          ConnectivityResult.mobile,
          ConnectivityResult.vpn,
        ]),
        CameraNetworkType.mobile,
      );
    });

    test('空や none の場合は tryClassify が null、classify は Wi-Fi にフォールバックする', () {
      expect(tryClassifyCameraNetwork(const []), isNull);
      expect(tryClassifyCameraNetwork([ConnectivityResult.none]), isNull);
      expect(classifyCameraNetwork(const []), CameraNetworkType.wifi);
      expect(
        classifyCameraNetwork([ConnectivityResult.none]),
        CameraNetworkType.wifi,
      );
    });
  });

  group('BroadcastSettings カメラ画質設定', () {
    test('既定では Wi-Fi 720p/3000kbps、モバイル 720p/1200kbps', () {
      const s = BroadcastSettings();
      expect(s.cameraWifiQuality, kDefaultCameraWifiQuality);
      expect(s.cameraWifiQuality.resolution, CameraResolution.p720);
      expect(s.cameraWifiQuality.bitrateKbps, 3000);

      expect(s.cameraMobileQuality, kDefaultCameraMobileQuality);
      expect(s.cameraMobileQuality.resolution, CameraResolution.p720);
      expect(s.cameraMobileQuality.bitrateKbps, 1200);
    });

    test('withCameraQuality と copyWith が回線別にクランプして更新する', () {
      final s = const BroadcastSettings()
          .withCameraQuality(
            CameraNetworkType.wifi,
            const CameraQualityProfile(
              resolution: CameraResolution.p1080,
              bitrateKbps: 100,
            ),
          )
          .withCameraQuality(
            CameraNetworkType.mobile,
            const CameraQualityProfile(
              resolution: CameraResolution.p480,
              bitrateKbps: 20000,
            ),
          );

      expect(s.cameraWifiQuality.resolution, CameraResolution.p1080);
      expect(s.cameraWifiQuality.bitrateKbps, kMinCameraBitrateKbps);

      expect(s.cameraMobileQuality.resolution, CameraResolution.p480);
      expect(s.cameraMobileQuality.bitrateKbps, kMaxCameraBitrateKbps);

      // モバイル回線でも下限は Wi-Fi と同じ kMinCameraBitrateKbps にクランプされる。
      final low = const BroadcastSettings().withCameraQuality(
        CameraNetworkType.mobile,
        const CameraQualityProfile(bitrateKbps: 100),
      );
      expect(low.cameraMobileQuality.bitrateKbps, kMinCameraBitrateKbps);
      expect(kMinCameraBitrateKbps, 500);
      expect(kMaxCameraBitrateKbps, 10000);
    });

    test('JSON 往復と旧 JSON・型不正時のフォールバック', () {
      final original = const BroadcastSettings()
          .withCameraQuality(
            CameraNetworkType.wifi,
            const CameraQualityProfile(
              resolution: CameraResolution.p1080,
              bitrateKbps: 5000,
            ),
          )
          .withCameraQuality(
            CameraNetworkType.mobile,
            const CameraQualityProfile(
              resolution: CameraResolution.p480,
              bitrateKbps: 800,
            ),
          );
      final restored = BroadcastSettings.fromJson(original.toJson());
      expect(restored, original);
      // フレームレートは固定値のためカメラ画質の JSON に含めない。
      final wifiJson =
          original.toJson()['cameraWifiQuality'] as Map<String, Object?>;
      expect(wifiJson.containsKey('fps'), isFalse);

      // 旧 JSON（カメラ画質キーなし）は既定値にフォールバックする。
      final legacy = BroadcastSettings.fromJson({
        'backCameraEnabled': true,
        'frontCameraEnabled': false,
      });
      expect(legacy.cameraWifiQuality, kDefaultCameraWifiQuality);
      expect(legacy.cameraMobileQuality, kDefaultCameraMobileQuality);

      // 型不正・範囲外は安全にフォールバック／クランプする。
      final broken = BroadcastSettings.fromJson({
        'cameraWifiQuality': 'invalid',
        'cameraMobileQuality': {'resolution': 'unknown', 'bitrateKbps': 50},
      });
      expect(broken.cameraWifiQuality, kDefaultCameraWifiQuality);
      expect(broken.cameraMobileQuality.resolution, CameraResolution.p720);
      expect(broken.cameraMobileQuality.bitrateKbps, kMinCameraBitrateKbps);
    });
  });

  group('buildCameraCaptureOptions / buildCameraPublishOptions', () {
    test('回線種別に応じた解像度・ビットレートと固定 30fps・simulcast:false を組み立てる', () {
      final settings = const BroadcastSettings()
          .withCameraQuality(
            CameraNetworkType.wifi,
            const CameraQualityProfile(
              resolution: CameraResolution.p1080,
              bitrateKbps: 6000,
            ),
          )
          .withCameraQuality(
            CameraNetworkType.mobile,
            const CameraQualityProfile(
              resolution: CameraResolution.p480,
              bitrateKbps: 900,
            ),
          );

      final wifiCapture = buildCameraCaptureOptions(
        settings,
        facing: VoiceCameraFacing.front,
        network: CameraNetworkType.wifi,
      );
      expect(wifiCapture.cameraPosition, lk.CameraPosition.front);
      expect(wifiCapture.maxFrameRate, isNull);
      expect(
        wifiCapture.params.dimensions,
        const lk.VideoDimensions(1920, 1080),
      );
      expect(wifiCapture.params.encoding?.maxFramerate, 30);
      expect(wifiCapture.params.encoding?.maxBitrate, 6000000);

      final wifiPublish = buildCameraPublishOptions(
        settings,
        network: CameraNetworkType.wifi,
      );
      expect(wifiPublish.simulcast, isFalse);
      expect(
        wifiPublish.degradationPreference,
        lk.DegradationPreference.balanced,
      );
      expect(wifiPublish.videoEncoding?.maxBitrate, 6000000);
      expect(wifiPublish.videoEncoding?.maxFramerate, kCameraFps);
      // カメラ配信は LiveKit の既定（VP8・backup codec 有効）のまま変更しない。
      const defaultPublish = lk.VideoPublishOptions();
      expect(wifiPublish.videoCodec, defaultPublish.videoCodec);
      expect(wifiPublish.videoCodec, 'vp8');
      expect(
        wifiPublish.backupVideoCodec.enabled,
        defaultPublish.backupVideoCodec.enabled,
      );
      expect(wifiPublish.backupVideoCodec.enabled, isTrue);
      expect(
        wifiPublish.backupVideoCodec.codec,
        defaultPublish.backupVideoCodec.codec,
      );

      final mobileCapture = buildCameraCaptureOptions(
        settings,
        facing: VoiceCameraFacing.back,
        network: CameraNetworkType.mobile,
      );
      expect(mobileCapture.cameraPosition, lk.CameraPosition.back);
      expect(
        mobileCapture.params.dimensions,
        const lk.VideoDimensions(854, 480),
      );
      expect(mobileCapture.params.encoding?.maxFramerate, kCameraFps);

      final mobilePublish = buildCameraPublishOptions(
        settings,
        network: CameraNetworkType.mobile,
      );
      expect(mobilePublish.simulcast, isFalse);
      expect(mobilePublish.videoEncoding?.maxBitrate, 900000);
      expect(mobilePublish.videoEncoding?.maxFramerate, kCameraFps);
      expect(mobilePublish.videoCodec, 'vp8');
      expect(mobilePublish.backupVideoCodec.enabled, isTrue);
    });
  });

  group('BroadcastSettings デスクトップカメラ既定値とクランプ', () {
    test('既定値とクランプ境界が一致する', () {
      const s = BroadcastSettings();
      expect(s.desktopCameraDeviceId, isNull);
      expect(s.desktopCameraAudioDeviceId, isNull);
      expect(s.desktopCameraResolution, CameraResolution.p1080);
      expect(s.desktopCameraFps, kDefaultDesktopCameraFps);
      expect(s.desktopCameraBitrateKbps, kDefaultDesktopCameraBitrateKbps);
      expect(s.desktopCameraCodec, ScreenShareCodec.vp9);
      expect(
        s.desktopCameraAudioBitrateKbps,
        kDefaultDesktopCameraAudioBitrateKbps,
      );

      expect(
        clampMobileCameraResolution(CameraResolution.p1440),
        CameraResolution.p1080,
      );

      expect(clampDesktopCameraFps(-1), 5);
      expect(clampDesktopCameraFps(17), 5);
      expect(clampDesktopCameraFps(18), 30);
      expect(clampDesktopCameraFps(45), 30);
      expect(clampDesktopCameraFps(46), 60);
      expect(clampDesktopCameraFps(999), 60);

      expect(clampDesktopCameraBitrateKbps(0), kMinDesktopCameraBitrateKbps);
      expect(clampDesktopCameraBitrateKbps(3500), 3500);
      expect(
        clampDesktopCameraBitrateKbps(999999),
        kMaxDesktopCameraBitrateKbps,
      );

      expect(clampDesktopCameraAudioBitrateKbps(0), 64);
      expect(clampDesktopCameraAudioBitrateKbps(96), 64);
      expect(clampDesktopCameraAudioBitrateKbps(97), 128);
      expect(clampDesktopCameraAudioBitrateKbps(224), 192);
      expect(clampDesktopCameraAudioBitrateKbps(225), 256);
      expect(clampDesktopCameraAudioBitrateKbps(400), 320);
    });

    test('recommendedDesktopCameraBitrateKbps は係数・刻み丸め・クランプを適用する', () {
      int recommended(
        CameraResolution resolution,
        int fps,
        ScreenShareCodec codec,
      ) => recommendedDesktopCameraBitrateKbps(
        resolution: resolution,
        fps: fps,
        codec: codec,
      );

      expect(
        recommended(CameraResolution.p1080, 30, ScreenShareCodec.h264),
        5000,
      );
      expect(
        recommended(CameraResolution.p1080, 30, ScreenShareCodec.vp9),
        3500,
      );
      expect(
        recommended(CameraResolution.p1440, 60, ScreenShareCodec.vp9),
        8400,
      );
      expect(
        recommended(CameraResolution.p1440, 60, ScreenShareCodec.h264),
        12000,
      );
      expect(
        recommended(CameraResolution.p720, 60, ScreenShareCodec.vp9),
        2600,
      );
      expect(
        recommended(CameraResolution.p480, 5, ScreenShareCodec.vp9),
        kMinDesktopCameraBitrateKbps,
      );
      expect(
        recommended(CameraResolution.p1440, 60, ScreenShareCodec.h264),
        inInclusiveRange(
          kMinDesktopCameraBitrateKbps,
          kMaxDesktopCameraBitrateKbps,
        ),
      );
      for (final r in kDesktopCameraResolutions) {
        for (final fps in kDesktopCameraFpsOptions) {
          for (final codec in ScreenShareCodec.values) {
            final v = recommended(r, fps, codec);
            expect(v % kDesktopCameraBitrateStepKbps, 0);
            expect(
              v,
              inInclusiveRange(
                kMinDesktopCameraBitrateKbps,
                kMaxDesktopCameraBitrateKbps,
              ),
            );
          }
        }
      }
    });

    test('デスクトップカメラ設定の JSON 往復・旧 JSON・型不正・null クリア', () {
      const original = BroadcastSettings(
        desktopCameraDeviceId: 'cam-obs',
        desktopCameraAudioDeviceId: 'audio-cable',
        desktopCameraResolution: CameraResolution.p1440,
        desktopCameraFps: 60,
        desktopCameraBitrateKbps: 8000,
        desktopCameraCodec: ScreenShareCodec.h264,
        desktopCameraAudioBitrateKbps: 320,
      );
      final json = original.toJson();
      expect(json['desktopCameraDeviceId'], 'cam-obs');
      expect(json['desktopCameraAudioDeviceId'], 'audio-cable');
      expect(json['desktopCameraResolution'], 'p1440');
      expect(json['desktopCameraFps'], 60);
      expect(json['desktopCameraBitrateKbps'], 8000);
      expect(json['desktopCameraCodec'], 'h264');
      expect(json['desktopCameraAudioBitrateKbps'], 320);
      expect(BroadcastSettings.fromJson(json), original);

      // 旧 JSON（デスクトップカメラキーなし）は既定値で補完する。
      final legacy = BroadcastSettings.fromJson(const {
        'backCameraEnabled': true,
      });
      expect(legacy.desktopCameraDeviceId, isNull);
      expect(legacy.desktopCameraAudioDeviceId, isNull);
      expect(legacy.desktopCameraResolution, CameraResolution.p1080);
      expect(legacy.desktopCameraFps, 30);
      expect(legacy.desktopCameraBitrateKbps, 3000);
      expect(legacy.desktopCameraCodec, ScreenShareCodec.vp9);
      expect(legacy.desktopCameraAudioBitrateKbps, 256);

      // 型不正・範囲外・未知の enum はフォールバック／クランプする。
      final broken = BroadcastSettings.fromJson(const {
        'desktopCameraDeviceId': 123,
        'desktopCameraAudioDeviceId': '',
        'desktopCameraResolution': 'unknown',
        'desktopCameraFps': 999,
        'desktopCameraBitrateKbps': 1,
        'desktopCameraCodec': 'av1',
        'desktopCameraAudioBitrateKbps': 999,
      });
      expect(broken.desktopCameraDeviceId, isNull);
      expect(broken.desktopCameraAudioDeviceId, isNull);
      expect(broken.desktopCameraResolution, CameraResolution.p1080);
      expect(broken.desktopCameraFps, kMaxDesktopCameraFps);
      expect(broken.desktopCameraBitrateKbps, kMinDesktopCameraBitrateKbps);
      expect(broken.desktopCameraCodec, ScreenShareCodec.vp9);
      expect(broken.desktopCameraAudioBitrateKbps, 320);

      // copyWith で null クリア・空文字の null 正規化・範囲クランプができる。
      final cleared = original.copyWith(
        desktopCameraDeviceId: null,
        desktopCameraAudioDeviceId: '',
        desktopCameraFps: 1,
        desktopCameraBitrateKbps: 999999,
        desktopCameraAudioBitrateKbps: 1,
      );
      expect(cleared.desktopCameraDeviceId, isNull);
      expect(cleared.desktopCameraAudioDeviceId, isNull);
      expect(cleared.desktopCameraFps, kMinDesktopCameraFps);
      expect(cleared.desktopCameraBitrateKbps, kMaxDesktopCameraBitrateKbps);
      expect(cleared.desktopCameraAudioBitrateKbps, 64);

      // 未指定のフィールドは保持される。
      final kept = original.copyWith(desktopCameraFps: 30);
      expect(kept.desktopCameraDeviceId, 'cam-obs');
      expect(kept.desktopCameraAudioDeviceId, 'audio-cable');

      // コンストラクタでも空文字は null に正規化する。
      const normalized = BroadcastSettings(
        desktopCameraDeviceId: '',
        desktopCameraAudioDeviceId: '',
      );
      expect(normalized.desktopCameraDeviceId, isNull);
      expect(normalized.desktopCameraAudioDeviceId, isNull);
    });
  });

  group('デスクトップカメラのキャプチャ／配信オプション', () {
    test('buildDesktopCameraCaptureOptions はデバイス・解像度・FPS・ビットレートを反映する', () {
      const settings = BroadcastSettings(
        desktopCameraDeviceId: 'cam-1',
        desktopCameraResolution: CameraResolution.p1440,
        desktopCameraFps: 60,
        desktopCameraBitrateKbps: 8000,
      );
      final options = buildDesktopCameraCaptureOptions(settings);
      expect(options.deviceId, 'cam-1');
      expect(options.params.dimensions, const lk.VideoDimensions(2560, 1440));
      expect(options.params.encoding?.maxBitrate, 8000000);
      expect(options.params.encoding?.maxFramerate, 60);

      // deviceId 引数が設定より優先され、null なら OS 既定を使う。
      final override = buildDesktopCameraCaptureOptions(
        settings,
        deviceId: 'cam-2',
      );
      expect(override.deviceId, 'cam-2');
      final fallback = buildDesktopCameraCaptureOptions(
        const BroadcastSettings(),
      );
      expect(fallback.deviceId, isNull);

      final clamped = buildDesktopCameraCaptureOptions(
        const BroadcastSettings(
          desktopCameraFps: 999,
          desktopCameraBitrateKbps: 999999,
        ),
      );
      expect(clamped.params.encoding?.maxFramerate, kMaxDesktopCameraFps);
      expect(
        clamped.params.encoding?.maxBitrate,
        kMaxDesktopCameraBitrateKbps * 1000,
      );
    });

    test('buildDesktopCameraPublishOptions はコーデック・backup 無効・エンコーディングを設定する', () {
      final options = buildDesktopCameraPublishOptions(
        const BroadcastSettings(
          desktopCameraCodec: ScreenShareCodec.h264,
          desktopCameraFps: 60,
          desktopCameraBitrateKbps: 4500,
        ),
      );
      expect(options.simulcast, isFalse);
      expect(options.videoCodec, 'h264');
      expect(options.backupVideoCodec.enabled, isFalse);
      expect(options.degradationPreference, lk.DegradationPreference.balanced);
      expect(options.videoEncoding?.maxBitrate, 4500000);
      expect(options.videoEncoding?.maxFramerate, 60);

      final defaultOptions = buildDesktopCameraPublishOptions(
        const BroadcastSettings(),
      );
      expect(defaultOptions.videoCodec, 'vp9');
      expect(defaultOptions.backupVideoCodec.enabled, isFalse);

      final clamped = buildDesktopCameraPublishOptions(
        const BroadcastSettings(
          desktopCameraFps: 0,
          desktopCameraBitrateKbps: 1,
        ),
      );
      expect(clamped.videoEncoding?.maxFramerate, kMinDesktopCameraFps);
      expect(
        clamped.videoEncoding?.maxBitrate,
        kMinDesktopCameraBitrateKbps * 1000,
      );
    });

    test('buildCameraAudioCaptureOptions は customCapture 用オプションを返す', () {
      final options = buildCameraAudioCaptureOptions('audio-1');
      expect(options, isA<MvCameraAudioCaptureOptions>());
      expect(options.deviceId, 'audio-1');
      expect(options.channelCount, 2);
      expect(options.noiseSuppression, isFalse);
      expect(options.echoCancellation, isFalse);
      expect(options.autoGainControl, isFalse);
      expect(options.voiceIsolation, isFalse);
      expect(options.typingNoiseDetection, isFalse);
    });

    test(
      'buildCameraAudioPublishOptions は camera_audio・dtx 無効・既定 256 kbps を設定する',
      () {
        final options = buildCameraAudioPublishOptions(
          const BroadcastSettings(),
        );
        expect(options.name, 'camera_audio');
        expect(options.dtx, isFalse);
        expect(options.encoding?.maxBitrate, 256000);

        final clamped = buildCameraAudioPublishOptions(
          const BroadcastSettings(desktopCameraAudioBitrateKbps: 999999),
        );
        expect(clamped.encoding?.maxBitrate, 320000);

        final low = buildCameraAudioPublishOptions(
          const BroadcastSettings(desktopCameraAudioBitrateKbps: 1),
        );
        expect(low.encoding?.maxBitrate, 64000);
      },
    );
  });
}
