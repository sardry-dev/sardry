// カメラ配信の画質設定（解像度・回線種別・ビットレート）。
//
// UI から切り離した純粋な Dart として保ち、文言は持たない。
// `broadcast_settings.dart` から export され、既存の import パスでも使える。

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:meta/meta.dart';

import '../../core/logging.dart';

/// カメラ配信の解像度。
///
/// UI 向けのラベルは l10n 側で用意するため、ここには文言を持たない。
enum CameraResolution {
  /// 854x480。
  p480,

  /// 1280x720。
  p720,

  /// 1920x1080。
  p1080,

  /// 2560x1440（デスクトップ専用）。
  p1440;

  /// キャプチャ解像度（幅）。
  int get width => switch (this) {
    CameraResolution.p480 => 854,
    CameraResolution.p720 => 1280,
    CameraResolution.p1080 => 1920,
    CameraResolution.p1440 => 2560,
  };

  /// キャプチャ解像度（高さ）。
  int get height => switch (this) {
    CameraResolution.p480 => 480,
    CameraResolution.p720 => 720,
    CameraResolution.p1080 => 1080,
    CameraResolution.p1440 => 1440,
  };

  /// LiveKit の [lk.VideoDimensions] 表現。
  lk.VideoDimensions get dimensions => lk.VideoDimensions(width, height);
}

/// モバイルカメラ配信で選べる解像度。
const List<CameraResolution> kMobileCameraResolutions = [
  CameraResolution.p480,
  CameraResolution.p720,
  CameraResolution.p1080,
];

/// デスクトップカメラ配信で選べる解像度。
const List<CameraResolution> kDesktopCameraResolutions = [
  CameraResolution.p480,
  CameraResolution.p720,
  CameraResolution.p1080,
  CameraResolution.p1440,
];

/// モバイル画質プロファイル用に解像度をモバイル対応の範囲へ丸める。
CameraResolution clampMobileCameraResolution(CameraResolution resolution) =>
    kMobileCameraResolutions.contains(resolution)
    ? resolution
    : CameraResolution.p1080;

/// カメラ配信の回線種別（モバイルでの Wi-Fi / モバイル回線切替用）。
enum CameraNetworkType { wifi, mobile }

/// `connectivity_plus` の結果からカメラ配信用の回線種別を判定する。
///
/// Wi-Fi / 有線を含む場合は（VPN やモバイル回線併用でも）Wi-Fi 扱いとし、
/// それを含まずモバイル回線を含む場合にモバイル回線扱いとする。
/// 一時的な切断（`none` や空リスト）など判別不能な場合は null を返す。
CameraNetworkType? tryClassifyCameraNetwork(List<ConnectivityResult> results) {
  if (results.contains(ConnectivityResult.wifi) ||
      results.contains(ConnectivityResult.ethernet)) {
    return CameraNetworkType.wifi;
  }
  if (results.contains(ConnectivityResult.mobile)) {
    return CameraNetworkType.mobile;
  }
  return null;
}

/// `connectivity_plus` の結果からカメラ配信用の回線種別を判定する（不明時は Wi-Fi）。
CameraNetworkType classifyCameraNetwork(List<ConnectivityResult> results) =>
    tryClassifyCameraNetwork(results) ?? CameraNetworkType.wifi;

/// カメラ配信のフレームレート（固定）。
///
/// `livekit_client` の `VideoEncoding.maxFramerate` は `int` 型のため 29.97 は
/// 指定できない。30 を指定しても実際のカメラ出力は 29.97fps になることが多い。
const int kCameraFps = 30;

/// カメラ配信ビットレートの最小値（kbps）。Wi-Fi / モバイル回線で共通。
const int kMinCameraBitrateKbps = 500;

/// Wi-Fi 時のカメラ配信ビットレートの既定値（kbps）。
const int kDefaultCameraWifiBitrateKbps = 3000;

/// モバイル回線時のカメラ配信ビットレートの既定値（kbps）。
const int kDefaultCameraMobileBitrateKbps = 1200;

/// カメラ配信ビットレートの最大値（kbps）。Wi-Fi / モバイル回線で共通。
const int kMaxCameraBitrateKbps = 10000;

/// カメラ配信のビットレートを許容範囲に丸める。
int clampCameraBitrateKbps(int kbps) =>
    kbps.clamp(kMinCameraBitrateKbps, kMaxCameraBitrateKbps).toInt();

/// デスクトップカメラ配信のフレームレート最小値。
const int kMinDesktopCameraFps = 5;

/// デスクトップカメラ配信のフレームレート既定値。
const int kDefaultDesktopCameraFps = 30;

/// デスクトップカメラ配信のフレームレート最大値。
const int kMaxDesktopCameraFps = 60;

/// デスクトップカメラ配信で選べるフレームレート。5 / 30 / 60 fps のみ。
const List<int> kDesktopCameraFpsOptions = [
  kMinDesktopCameraFps,
  kDefaultDesktopCameraFps,
  kMaxDesktopCameraFps,
];

/// デスクトップカメラのフレームレートを 5 / 30 / 60 fps のいずれかに正規化する。
///
/// 最も近い値へ丸め、距離が同じときは小さい方を選ぶ。
int clampDesktopCameraFps(int fps) {
  var best = kDesktopCameraFpsOptions.first;
  var bestDistance = (fps - best).abs();
  for (final option in kDesktopCameraFpsOptions.skip(1)) {
    final distance = (fps - option).abs();
    if (distance < bestDistance) {
      best = option;
      bestDistance = distance;
    }
  }
  return best;
}

/// デスクトップカメラ配信ビットレートの最小値（kbps）。
const int kMinDesktopCameraBitrateKbps = 500;

/// デスクトップカメラ配信ビットレートの既定値（kbps）。
const int kDefaultDesktopCameraBitrateKbps = 3000;

/// デスクトップカメラ配信ビットレートの最大値（kbps）。
const int kMaxDesktopCameraBitrateKbps = 20000;

/// デスクトップカメラ配信ビットレートの刻み幅（kbps）。
const int kDesktopCameraBitrateStepKbps = 100;

/// デスクトップカメラ配信ビットレートを許容範囲（500〜20000 kbps）に丸める。
int clampDesktopCameraBitrateKbps(int kbps) => kbps
    .clamp(kMinDesktopCameraBitrateKbps, kMaxDesktopCameraBitrateKbps)
    .toInt();

/// デスクトップカメラ配信音声で選べるビットレート（kbps）。
const List<int> kDesktopCameraAudioBitrateOptionsKbps = [
  64,
  128,
  192,
  256,
  320,
];

/// デスクトップカメラ配信音声の既定ビットレート（kbps）。
const int kDefaultDesktopCameraAudioBitrateKbps = 256;

/// デスクトップカメラ配信音声のビットレートを許容選択肢のいずれかに丸める。
///
/// 最も近い値へ丸め、距離が同じときは小さい方を選ぶ。
int clampDesktopCameraAudioBitrateKbps(int kbps) {
  var best = kDesktopCameraAudioBitrateOptionsKbps.first;
  var bestDistance = (kbps - best).abs();
  for (final option in kDesktopCameraAudioBitrateOptionsKbps.skip(1)) {
    final distance = (kbps - option).abs();
    if (distance < bestDistance) {
      best = option;
      bestDistance = distance;
    }
  }
  return best;
}

/// 回線種別ごとのカメラ配信画質設定（解像度・ビットレート）。
@immutable
class CameraQualityProfile {
  const CameraQualityProfile({
    this.resolution = CameraResolution.p720,
    this.bitrateKbps = kDefaultCameraWifiBitrateKbps,
  });

  final CameraResolution resolution;
  final int bitrateKbps;

  CameraQualityProfile copyWith({
    CameraResolution? resolution,
    int? bitrateKbps,
  }) => CameraQualityProfile(
    resolution: clampMobileCameraResolution(resolution ?? this.resolution),
    bitrateKbps: clampCameraBitrateKbps(bitrateKbps ?? this.bitrateKbps),
  );

  CameraQualityProfile clamped() => CameraQualityProfile(
    resolution: clampMobileCameraResolution(resolution),
    bitrateKbps: clampCameraBitrateKbps(bitrateKbps),
  );

  Map<String, Object?> toJson() => {
    'resolution': resolution.name,
    'bitrateKbps': bitrateKbps,
  };

  factory CameraQualityProfile.fromJson(
    Map<String, Object?> json, {
    required CameraQualityProfile defaults,
  }) {
    T? field<T>(String key) {
      final v = json[key];
      if (v == null || v is T) return v as T?;
      log('voice').fine('カメラ画質設定の $key の型が不正なため既定値を使います: ${v.runtimeType}');
      return null;
    }

    return CameraQualityProfile(
      resolution: clampMobileCameraResolution(
        CameraResolution.values.firstWhere(
          (r) => r.name == json['resolution'],
          orElse: () => defaults.resolution,
        ),
      ),
      bitrateKbps: clampCameraBitrateKbps(
        field<int>('bitrateKbps') ?? defaults.bitrateKbps,
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CameraQualityProfile &&
      other.resolution == resolution &&
      other.bitrateKbps == bitrateKbps;

  @override
  int get hashCode => Object.hash(resolution, bitrateKbps);

  @override
  String toString() =>
      'CameraQualityProfile(resolution: $resolution, '
      'bitrateKbps: $bitrateKbps)';
}

/// Wi-Fi 時の既定カメラ画質。
const CameraQualityProfile kDefaultCameraWifiQuality = CameraQualityProfile(
  resolution: CameraResolution.p720,
  bitrateKbps: kDefaultCameraWifiBitrateKbps,
);

/// モバイル回線時の既定カメラ画質。
const CameraQualityProfile kDefaultCameraMobileQuality = CameraQualityProfile(
  resolution: CameraResolution.p720,
  bitrateKbps: kDefaultCameraMobileBitrateKbps,
);
