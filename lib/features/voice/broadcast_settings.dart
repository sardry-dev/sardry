// 配信設定のモデルと永続化。
//
// カメラ配信の有効な向き・初期向きと、画面共有の解像度・フレームレート・
// ビットレート・コーデックなどを保持する。カメラ画質のモデルは
// `camera_quality.dart` に分け、既存の import パスでも使えるよう export する。
// 画面共有のオプション構築は `screen_share_options.dart` に置く。

import 'dart:convert';

import 'package:freezed_annotation/freezed_annotation.dart';

import '../../core/logging.dart';
import 'camera_quality.dart';
import 'voice_models.dart';

export 'broadcast_settings_store.dart';
export 'camera_options.dart';
export 'camera_quality.dart';

part 'broadcast_settings.freezed.dart';

const Object _unsetDesktopCameraDeviceId = Object();

String? _normalizeDeviceId(Object? value) {
  if (value is String && value.isNotEmpty) return value;
  return null;
}

/// 画面共有の解像度。
///
/// [source] はキャプチャ元の解像度をそのまま使い、制限をかけない。
/// UI 向けのラベルは l10n 側で用意するため、ここには文言を持たない。
enum ScreenShareResolution {
  /// 元の解像度（制限なし）。
  source,

  /// 854x480。
  p480,

  /// 1280x720。
  p720,

  /// 1920x1080。
  p1080,

  /// 2560x1440。
  p1440,

  /// 3840x2160。
  p2160;

  /// 送信解像度の上限（幅）。[source] は制限なしで null。
  int? get maxWidth => switch (this) {
    ScreenShareResolution.source => null,
    ScreenShareResolution.p480 => 854,
    ScreenShareResolution.p720 => 1280,
    ScreenShareResolution.p1080 => 1920,
    ScreenShareResolution.p1440 => 2560,
    ScreenShareResolution.p2160 => 3840,
  };

  /// 送信解像度の上限（高さ）。[source] は制限なしで null。
  int? get maxHeight => switch (this) {
    ScreenShareResolution.source => null,
    ScreenShareResolution.p480 => 480,
    ScreenShareResolution.p720 => 720,
    ScreenShareResolution.p1080 => 1080,
    ScreenShareResolution.p1440 => 1440,
    ScreenShareResolution.p2160 => 2160,
  };
}

/// 画面共有の映像コーデック。
///
/// [name] は LiveKit の `VideoPublishOptions.videoCodec` にそのまま渡せる。
/// 同梱の libwebrtc ではどれもソフトウェア（CPU）でエンコードする（VP9 は libvpx、
/// H.264 は OpenH264）。視聴側の全プラットフォームで再生できるものに限り、
/// ハードウェアデコーダーの普及していない AV1 と、エンコーダーが Windows にしか無い
/// H.265 は扱わない。既定は画質の良い VP9、互換性重視なら H.264 を選べる。
enum ScreenShareCodec {
  vp9,
  h264;

  /// 表示用のコーデック名（固有名詞なので翻訳しない）。
  String get label => switch (this) {
    ScreenShareCodec.vp9 => 'VP9',
    ScreenShareCodec.h264 => 'H.264',
  };
}

/// 画面共有のフレームレートの最小値。
const int kMinScreenShareFps = 5;

/// 画面共有のフレームレートの既定値。
const int kDefaultScreenShareFps = 30;

/// 画面共有のフレームレートの最大値。
const int kMaxScreenShareFps = 60;

/// 画面共有で選べるフレームレート。5 / 30 / 60 fps のみ。
const List<int> kScreenShareFpsOptions = [
  kMinScreenShareFps,
  kDefaultScreenShareFps,
  kMaxScreenShareFps,
];

/// 画面共有のビットレートの最小値（kbps）。
const int kMinScreenShareBitrateKbps = 500;

/// 画面共有のビットレートの既定値（kbps）。
const int kDefaultScreenShareBitrateKbps = 3000;

/// 画面共有のビットレートの最大値（kbps）。
const int kMaxScreenShareBitrateKbps = 20000;

/// 画面共有の推奨ビットレートの基準値（1080p / 30fps / H.264 相当、kbps）。
const int kRecommendedScreenShareBaseBitrateKbps = 5000;

/// 画面共有ビットレートスライダーの刻み幅（kbps）。
const int kScreenShareBitrateStepKbps = 100;

/// 画面共有のフレームレートを 5 / 30 / 60 fps のいずれかに正規化する。
///
/// 最も近い値へ丸め、距離が同じときは小さい方を選ぶ。
int clampScreenShareFps(int fps) {
  var best = kScreenShareFpsOptions.first;
  var bestDistance = (fps - best).abs();
  for (final option in kScreenShareFpsOptions.skip(1)) {
    final distance = (fps - option).abs();
    if (distance < bestDistance) {
      best = option;
      bestDistance = distance;
    }
  }
  return best;
}

/// 画面共有のビットレートを許容範囲（500〜20000 kbps）に丸める。
int clampScreenShareBitrateKbps(int kbps) =>
    kbps.clamp(kMinScreenShareBitrateKbps, kMaxScreenShareBitrateKbps).toInt();

/// 選択中の解像度・フレームレート・コーデックから、
/// 1080p / 30fps / H.264 で 5000 kbps 相当の画質になる推奨ビットレート（kbps）を返す。
///
/// [ScreenShareResolution.source] は設定時点でキャプチャ元の実解像度が不明なため
/// 1080p 相当として算出する。結果は [kScreenShareBitrateStepKbps] 単位に丸め、
/// [kMinScreenShareBitrateKbps]〜[kMaxScreenShareBitrateKbps] に収める。
int recommendedScreenShareBitrateKbps({
  required ScreenShareResolution resolution,
  required int fps,
  required ScreenShareCodec codec,
}) {
  final resolutionFactor = switch (resolution) {
    ScreenShareResolution.p480 => 0.30,
    ScreenShareResolution.p720 => 0.50,
    ScreenShareResolution.source || ScreenShareResolution.p1080 => 1.00,
    ScreenShareResolution.p1440 => 1.60,
    ScreenShareResolution.p2160 => 2.80,
  };
  final fpsFactor = switch (clampScreenShareFps(fps)) {
    kMinScreenShareFps => 0.40,
    kDefaultScreenShareFps => 1.00,
    kMaxScreenShareFps => 1.50,
    _ => 1.00,
  };
  final codecFactor = switch (codec) {
    ScreenShareCodec.h264 => 1.00,
    ScreenShareCodec.vp9 => 0.70,
  };
  final raw =
      kRecommendedScreenShareBaseBitrateKbps *
      resolutionFactor *
      fpsFactor *
      codecFactor;
  final stepped =
      (raw / kScreenShareBitrateStepKbps).round() * kScreenShareBitrateStepKbps;
  return clampScreenShareBitrateKbps(stepped);
}

@Freezed(copyWith: false)
class BroadcastSettings with _$BroadcastSettings {
  const BroadcastSettings({
    this.backCameraEnabled = true,
    this.frontCameraEnabled = true,
    this.defaultCameraFacing = VoiceCameraFacing.back,
    this.cameraWifiQuality = kDefaultCameraWifiQuality,
    this.cameraMobileQuality = kDefaultCameraMobileQuality,
    this.screenShareResolution = ScreenShareResolution.p1080,
    this.screenShareFps = kDefaultScreenShareFps,
    this.screenShareBitrateKbps = kDefaultScreenShareBitrateKbps,
    this.screenShareAudioEnabled = false,
    this.screenShareShowCursor = true,
    this.screenShareCodec = ScreenShareCodec.vp9,
    String? desktopCameraDeviceId,
    String? desktopCameraAudioDeviceId,
    this.desktopCameraResolution = CameraResolution.p1080,
    this.desktopCameraFps = kDefaultDesktopCameraFps,
    this.desktopCameraBitrateKbps = kDefaultDesktopCameraBitrateKbps,
    this.desktopCameraCodec = ScreenShareCodec.vp9,
    this.desktopCameraAudioBitrateKbps = kDefaultDesktopCameraAudioBitrateKbps,
  }) : desktopCameraDeviceId =
           (desktopCameraDeviceId == null || desktopCameraDeviceId == '')
           ? null
           : desktopCameraDeviceId,
       desktopCameraAudioDeviceId =
           (desktopCameraAudioDeviceId == null ||
               desktopCameraAudioDeviceId == '')
           ? null
           : desktopCameraAudioDeviceId;

  /// リアカメラ（背面カメラ）での配信を許可するか。
  final bool backCameraEnabled;

  /// フロントカメラ（前面カメラ）での配信を許可するか。
  final bool frontCameraEnabled;

  /// カメラ配信開始時の初期カメラ向き。
  final VoiceCameraFacing defaultCameraFacing;

  /// Wi-Fi 接続時のカメラ配信画質。
  final CameraQualityProfile cameraWifiQuality;

  /// モバイル回線接続時のカメラ配信画質。
  final CameraQualityProfile cameraMobileQuality;

  /// 画面共有の送信解像度。
  final ScreenShareResolution screenShareResolution;

  /// 画面共有のフレームレート（5 / 30 / 60 fps）。
  final int screenShareFps;

  /// 画面共有のビットレート（500〜20000 kbps）。
  final int screenShareBitrateKbps;

  /// 画面共有でシステム音声（ループバック）も送信するか。
  final bool screenShareAudioEnabled;

  /// 画面共有にマウスカーソルを含めるか。
  final bool screenShareShowCursor;

  /// 画面共有の映像コーデック。
  final ScreenShareCodec screenShareCodec;

  /// デスクトップカメラ配信で使う映像デバイス ID。null は OS 既定デバイス。
  final String? desktopCameraDeviceId;

  /// デスクトップカメラ配信で同時に取り込む音声入力デバイス ID。null は音声なし。
  final String? desktopCameraAudioDeviceId;

  /// デスクトップカメラ配信の解像度。
  final CameraResolution desktopCameraResolution;

  /// デスクトップカメラ配信のフレームレート（5 / 30 / 60 fps）。
  final int desktopCameraFps;

  /// デスクトップカメラ配信の映像ビットレート（500〜20000 kbps）。
  final int desktopCameraBitrateKbps;

  /// デスクトップカメラ配信の映像コーデック。
  final ScreenShareCodec desktopCameraCodec;

  /// デスクトップカメラ配信音声のビットレート（64 / 128 / 192 / 256 / 320 kbps）。
  final int desktopCameraAudioBitrateKbps;

  /// [facing] のカメラが設定で有効になっているか。
  bool isCameraFacingEnabled(VoiceCameraFacing facing) => switch (facing) {
    VoiceCameraFacing.back => backCameraEnabled,
    VoiceCameraFacing.front => frontCameraEnabled,
  };

  /// 有効なカメラが 1 つでもあるか。
  bool get anyCameraEnabled => backCameraEnabled || frontCameraEnabled;

  /// 通話中にカメラを切り替えられるか（両方のカメラが有効か）。
  bool get canSwitchCamera => backCameraEnabled && frontCameraEnabled;

  /// 有効なカメラを考慮した実効の初期カメラ向き。両方無効なら null。
  VoiceCameraFacing? get effectiveDefaultCameraFacing {
    if (isCameraFacingEnabled(defaultCameraFacing)) return defaultCameraFacing;
    if (backCameraEnabled) return VoiceCameraFacing.back;
    if (frontCameraEnabled) return VoiceCameraFacing.front;
    return null;
  }

  /// 回線種別に対応するカメラ画質設定を返す。
  CameraQualityProfile cameraQualityFor(CameraNetworkType network) =>
      switch (network) {
        CameraNetworkType.wifi => cameraWifiQuality,
        CameraNetworkType.mobile => cameraMobileQuality,
      };

  /// 指定回線のカメラ画質設定を更新したコピーを返す。
  BroadcastSettings withCameraQuality(
    CameraNetworkType network,
    CameraQualityProfile profile,
  ) => switch (network) {
    CameraNetworkType.wifi => copyWith(cameraWifiQuality: profile),
    CameraNetworkType.mobile => copyWith(cameraMobileQuality: profile),
  };

  BroadcastSettings copyWith({
    bool? backCameraEnabled,
    bool? frontCameraEnabled,
    VoiceCameraFacing? defaultCameraFacing,
    CameraQualityProfile? cameraWifiQuality,
    CameraQualityProfile? cameraMobileQuality,
    ScreenShareResolution? screenShareResolution,
    int? screenShareFps,
    int? screenShareBitrateKbps,
    bool? screenShareAudioEnabled,
    bool? screenShareShowCursor,
    ScreenShareCodec? screenShareCodec,
    Object? desktopCameraDeviceId = _unsetDesktopCameraDeviceId,
    Object? desktopCameraAudioDeviceId = _unsetDesktopCameraDeviceId,
    CameraResolution? desktopCameraResolution,
    int? desktopCameraFps,
    int? desktopCameraBitrateKbps,
    ScreenShareCodec? desktopCameraCodec,
    int? desktopCameraAudioBitrateKbps,
  }) {
    final back = backCameraEnabled ?? this.backCameraEnabled;
    final front = frontCameraEnabled ?? this.frontCameraEnabled;
    final facing = _normalizeCameraFacing(
      defaultCameraFacing ?? this.defaultCameraFacing,
      backEnabled: back,
      frontEnabled: front,
    );
    return BroadcastSettings(
      backCameraEnabled: back,
      frontCameraEnabled: front,
      defaultCameraFacing: facing,
      cameraWifiQuality: (cameraWifiQuality ?? this.cameraWifiQuality)
          .clamped(),
      cameraMobileQuality: (cameraMobileQuality ?? this.cameraMobileQuality)
          .clamped(),
      screenShareResolution:
          screenShareResolution ?? this.screenShareResolution,
      screenShareFps: clampScreenShareFps(
        screenShareFps ?? this.screenShareFps,
      ),
      screenShareBitrateKbps: clampScreenShareBitrateKbps(
        screenShareBitrateKbps ?? this.screenShareBitrateKbps,
      ),
      screenShareAudioEnabled:
          screenShareAudioEnabled ?? this.screenShareAudioEnabled,
      screenShareShowCursor:
          screenShareShowCursor ?? this.screenShareShowCursor,
      screenShareCodec: screenShareCodec ?? this.screenShareCodec,
      desktopCameraDeviceId:
          identical(desktopCameraDeviceId, _unsetDesktopCameraDeviceId)
          ? this.desktopCameraDeviceId
          : _normalizeDeviceId(desktopCameraDeviceId),
      desktopCameraAudioDeviceId:
          identical(desktopCameraAudioDeviceId, _unsetDesktopCameraDeviceId)
          ? this.desktopCameraAudioDeviceId
          : _normalizeDeviceId(desktopCameraAudioDeviceId),
      desktopCameraResolution:
          desktopCameraResolution ?? this.desktopCameraResolution,
      desktopCameraFps: clampDesktopCameraFps(
        desktopCameraFps ?? this.desktopCameraFps,
      ),
      desktopCameraBitrateKbps: clampDesktopCameraBitrateKbps(
        desktopCameraBitrateKbps ?? this.desktopCameraBitrateKbps,
      ),
      desktopCameraCodec: desktopCameraCodec ?? this.desktopCameraCodec,
      desktopCameraAudioBitrateKbps: clampDesktopCameraAudioBitrateKbps(
        desktopCameraAudioBitrateKbps ?? this.desktopCameraAudioBitrateKbps,
      ),
    );
  }

  /// 無効な向きが初期カメラ向きに残らないよう、有効な側へ寄せる。
  ///
  /// 両方無効のときは選択状態を保持する（UI 側で「選択なし」として表示する）。
  static VoiceCameraFacing _normalizeCameraFacing(
    VoiceCameraFacing facing, {
    required bool backEnabled,
    required bool frontEnabled,
  }) {
    if (facing == VoiceCameraFacing.back && !backEnabled) {
      return frontEnabled ? VoiceCameraFacing.front : facing;
    }
    if (facing == VoiceCameraFacing.front && !frontEnabled) {
      return backEnabled ? VoiceCameraFacing.back : facing;
    }
    return facing;
  }

  Map<String, Object?> toJson() => {
    'backCameraEnabled': backCameraEnabled,
    'frontCameraEnabled': frontCameraEnabled,
    'defaultCameraFacing': defaultCameraFacing.name,
    'cameraWifiQuality': cameraWifiQuality.toJson(),
    'cameraMobileQuality': cameraMobileQuality.toJson(),
    'screenShareResolution': screenShareResolution.name,
    'screenShareFps': screenShareFps,
    'screenShareBitrateKbps': screenShareBitrateKbps,
    'screenShareAudioEnabled': screenShareAudioEnabled,
    'screenShareShowCursor': screenShareShowCursor,
    'screenShareCodec': screenShareCodec.name,
    'desktopCameraDeviceId': desktopCameraDeviceId,
    'desktopCameraAudioDeviceId': desktopCameraAudioDeviceId,
    'desktopCameraResolution': desktopCameraResolution.name,
    'desktopCameraFps': desktopCameraFps,
    'desktopCameraBitrateKbps': desktopCameraBitrateKbps,
    'desktopCameraCodec': desktopCameraCodec.name,
    'desktopCameraAudioBitrateKbps': desktopCameraAudioBitrateKbps,
  };

  /// 保存済み JSON から復元する。型が合わないフィールドは例外にせず既定値を使う。
  factory BroadcastSettings.fromJson(Map<String, Object?> json) {
    const d = BroadcastSettings();
    T? field<T>(String key) {
      final v = json[key];
      if (v == null || v is T) return v as T?;
      log('voice').fine('配信設定の $key の型が不正なため既定値を使います: ${v.runtimeType}');
      return null;
    }

    CameraQualityProfile qualityField(
      String key,
      CameraQualityProfile defaults,
    ) {
      final v = json[key];
      if (v == null) return defaults;
      if (v is! Map) {
        log('voice').fine('配信設定の $key の型が不正なため既定値を使います: ${v.runtimeType}');
        return defaults;
      }
      return CameraQualityProfile.fromJson(
        v.cast<String, Object?>(),
        defaults: defaults,
      );
    }

    final backCameraEnabled =
        field<bool>('backCameraEnabled') ?? d.backCameraEnabled;
    final frontCameraEnabled =
        field<bool>('frontCameraEnabled') ?? d.frontCameraEnabled;
    final defaultCameraFacing = _normalizeCameraFacing(
      VoiceCameraFacing.values.firstWhere(
        (f) => f.name == json['defaultCameraFacing'],
        orElse: () => d.defaultCameraFacing,
      ),
      backEnabled: backCameraEnabled,
      frontEnabled: frontCameraEnabled,
    );
    return BroadcastSettings(
      backCameraEnabled: backCameraEnabled,
      frontCameraEnabled: frontCameraEnabled,
      defaultCameraFacing: defaultCameraFacing,
      cameraWifiQuality: qualityField('cameraWifiQuality', d.cameraWifiQuality),
      cameraMobileQuality: qualityField(
        'cameraMobileQuality',
        d.cameraMobileQuality,
      ),
      screenShareResolution: ScreenShareResolution.values.firstWhere(
        (r) => r.name == json['screenShareResolution'],
        orElse: () => d.screenShareResolution,
      ),
      // 旧 JSON（画面共有キーなし）や型不正は既定値を使い、範囲外はクランプする。
      screenShareFps: clampScreenShareFps(
        field<int>('screenShareFps') ?? d.screenShareFps,
      ),
      screenShareBitrateKbps: clampScreenShareBitrateKbps(
        field<int>('screenShareBitrateKbps') ?? d.screenShareBitrateKbps,
      ),
      screenShareAudioEnabled:
          field<bool>('screenShareAudioEnabled') ?? d.screenShareAudioEnabled,
      screenShareShowCursor:
          field<bool>('screenShareShowCursor') ?? d.screenShareShowCursor,
      screenShareCodec: ScreenShareCodec.values.firstWhere(
        (c) => c.name == json['screenShareCodec'],
        orElse: () => d.screenShareCodec,
      ),
      desktopCameraDeviceId: _normalizeDeviceId(
        field<String>('desktopCameraDeviceId'),
      ),
      desktopCameraAudioDeviceId: _normalizeDeviceId(
        field<String>('desktopCameraAudioDeviceId'),
      ),
      desktopCameraResolution: CameraResolution.values.firstWhere(
        (r) => r.name == json['desktopCameraResolution'],
        orElse: () => d.desktopCameraResolution,
      ),
      desktopCameraFps: clampDesktopCameraFps(
        field<int>('desktopCameraFps') ?? d.desktopCameraFps,
      ),
      desktopCameraBitrateKbps: clampDesktopCameraBitrateKbps(
        field<int>('desktopCameraBitrateKbps') ?? d.desktopCameraBitrateKbps,
      ),
      desktopCameraCodec: ScreenShareCodec.values.firstWhere(
        (c) => c.name == json['desktopCameraCodec'],
        orElse: () => d.desktopCameraCodec,
      ),
      desktopCameraAudioBitrateKbps: clampDesktopCameraAudioBitrateKbps(
        field<int>('desktopCameraAudioBitrateKbps') ??
            d.desktopCameraAudioBitrateKbps,
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is BroadcastSettings &&
      jsonEncode(other.toJson()) == jsonEncode(toJson());

  @override
  int get hashCode => jsonEncode(toJson()).hashCode;
}
