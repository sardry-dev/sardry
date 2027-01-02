// カメラ配信のキャプチャ・配信オプション構築（モバイル・デスクトップ）。
//
// `broadcast_settings.dart` から export され、既存の import パスでも使える。
// 循環 import を避けるため、`broadcast_settings.dart` を import する。

import 'package:livekit_client/livekit_client.dart' as lk;

import 'broadcast_settings.dart';
import 'controller/voice_capture.dart';
import 'controller/voice_track_utils.dart';
import 'voice_models.dart';

/// デスクトップカメラ配信の推奨ビットレートの基準値（1080p / 30fps / H.264 相当、kbps）。
const int kRecommendedDesktopCameraBaseBitrateKbps = 5000;

/// 選択中の解像度・フレームレート・コーデックから、デスクトップカメラ配信の
/// 推奨ビットレート（kbps）を返す。
///
/// 画面共有と同じ係数（基準 5000 kbps、1080p / 30fps / H.264）で算出し、
/// [kDesktopCameraBitrateStepKbps] 単位に丸めて許容範囲へ収める。
int recommendedDesktopCameraBitrateKbps({
  required CameraResolution resolution,
  required int fps,
  required ScreenShareCodec codec,
}) {
  final resolutionFactor = switch (resolution) {
    CameraResolution.p480 => 0.30,
    CameraResolution.p720 => 0.50,
    CameraResolution.p1080 => 1.00,
    CameraResolution.p1440 => 1.60,
  };
  final fpsFactor = switch (clampDesktopCameraFps(fps)) {
    kMinDesktopCameraFps => 0.40,
    kDefaultDesktopCameraFps => 1.00,
    kMaxDesktopCameraFps => 1.50,
    _ => 1.00,
  };
  final codecFactor = switch (codec) {
    ScreenShareCodec.h264 => 1.00,
    ScreenShareCodec.vp9 => 0.70,
  };
  final raw =
      kRecommendedDesktopCameraBaseBitrateKbps *
      resolutionFactor *
      fpsFactor *
      codecFactor;
  final stepped =
      (raw / kDesktopCameraBitrateStepKbps).round() *
      kDesktopCameraBitrateStepKbps;
  return clampDesktopCameraBitrateKbps(stepped);
}

/// [BroadcastSettings] からカメラのキャプチャオプションを組み立てる。
///
/// Android の flutter-webrtc は `frameRate: {'max': ...}`（Map 形式）の解析に
/// 不具合があるため、[lk.CameraCaptureOptions.maxFrameRate] は指定せず、
/// [lk.VideoParameters.encoding] の `maxFramerate`（数値）経由で渡す。
lk.CameraCaptureOptions buildCameraCaptureOptions(
  BroadcastSettings settings, {
  required VoiceCameraFacing facing,
  CameraNetworkType network = CameraNetworkType.wifi,
}) {
  final quality = settings.cameraQualityFor(network);
  final bitrate = clampCameraBitrateKbps(quality.bitrateKbps) * 1000;
  return lk.CameraCaptureOptions(
    cameraPosition: facing == VoiceCameraFacing.front
        ? lk.CameraPosition.front
        : lk.CameraPosition.back,
    params: lk.VideoParameters(
      dimensions: quality.resolution.dimensions,
      encoding: lk.VideoEncoding(maxBitrate: bitrate, maxFramerate: kCameraFps),
    ),
  );
}

/// [BroadcastSettings] からカメラの配信オプションを組み立てる。
///
/// シムキャストを無効にして 1 本のストリームへ指定ビットレートを割り当て、
/// 帯域低下時は解像度とフレームレートのバランスを取る `balanced` を指定する。
lk.VideoPublishOptions buildCameraPublishOptions(
  BroadcastSettings settings, {
  CameraNetworkType network = CameraNetworkType.wifi,
}) {
  final quality = settings.cameraQualityFor(network);
  return lk.VideoPublishOptions(
    simulcast: false,
    videoEncoding: lk.VideoEncoding(
      maxBitrate: clampCameraBitrateKbps(quality.bitrateKbps) * 1000,
      maxFramerate: kCameraFps,
    ),
    degradationPreference: lk.DegradationPreference.balanced,
  );
}

/// [BroadcastSettings] からデスクトップカメラのキャプチャオプションを組み立てる。
///
/// [deviceId] が指定されれば設定のデバイス ID より優先する。空文字・null は
/// OS 既定のカメラを使う。
lk.CameraCaptureOptions buildDesktopCameraCaptureOptions(
  BroadcastSettings settings, {
  String? deviceId,
}) {
  final effectiveId = deviceId ?? settings.desktopCameraDeviceId;
  final fps = clampDesktopCameraFps(settings.desktopCameraFps);
  final bitrate =
      clampDesktopCameraBitrateKbps(settings.desktopCameraBitrateKbps) * 1000;
  return lk.CameraCaptureOptions(
    deviceId: (effectiveId != null && effectiveId.isNotEmpty)
        ? effectiveId
        : null,
    params: lk.VideoParameters(
      dimensions: settings.desktopCameraResolution.dimensions,
      encoding: lk.VideoEncoding(maxBitrate: bitrate, maxFramerate: fps),
    ),
  );
}

/// [BroadcastSettings] からデスクトップカメラの配信オプションを組み立てる。
///
/// 二重 CPU エンコードを防ぐため backup codec は無効にする。
lk.VideoPublishOptions buildDesktopCameraPublishOptions(
  BroadcastSettings settings,
) {
  final fps = clampDesktopCameraFps(settings.desktopCameraFps);
  final bitrate =
      clampDesktopCameraBitrateKbps(settings.desktopCameraBitrateKbps) * 1000;
  return lk.VideoPublishOptions(
    simulcast: false,
    videoCodec: settings.desktopCameraCodec.name,
    backupVideoCodec: const lk.BackupVideoCodec(enabled: false),
    videoEncoding: lk.VideoEncoding(maxBitrate: bitrate, maxFramerate: fps),
    degradationPreference: lk.DegradationPreference.balanced,
  );
}

/// デスクトップカメラ配信の指定オーディオデバイス入力オプションを組み立てる。
MvCameraAudioCaptureOptions buildCameraAudioCaptureOptions(String deviceId) =>
    MvCameraAudioCaptureOptions(deviceId: deviceId, channelCount: 2);

/// デスクトップカメラ配信音声の配信オプションを組み立てる。
lk.AudioPublishOptions buildCameraAudioPublishOptions(
  BroadcastSettings settings,
) {
  final bitrate =
      clampDesktopCameraAudioBitrateKbps(
        settings.desktopCameraAudioBitrateKbps,
      ) *
      1000;
  return lk.AudioPublishOptions(
    name: kCameraAudioTrackName,
    dtx: false,
    encoding: lk.AudioEncoding(maxBitrate: bitrate),
  );
}
