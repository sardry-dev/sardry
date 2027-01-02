// カメラ配信ピッカーの UI 状態。
//
// デバイス取得状態とプレビュー取得状態を sealed union で表し、
// それらをまとめた不変状態を持つ。

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:livekit_client/livekit_client.dart' as lk;

import '../controller/voice_capture.dart';

part 'camera_picker_state.freezed.dart';

/// カメラ配信ピッカーのデバイス列挙状態。
@freezed
sealed class CameraDevicesState with _$CameraDevicesState {
  /// 取得中。
  const factory CameraDevicesState.loading() = CameraDevicesLoading;

  /// 取得済み。
  const factory CameraDevicesState.ready(
    List<VoiceVideoDevice> videoDevices,
    List<VoiceVideoDevice> audioDevices,
  ) = CameraDevicesReady;

  /// 取得に失敗した。
  const factory CameraDevicesState.failed(Object error) = CameraDevicesFailed;
}

extension CameraDevicesStateX on CameraDevicesState {
  bool get isLoading => this is CameraDevicesLoading;

  List<VoiceVideoDevice> get videoDevices => switch (this) {
    CameraDevicesReady(:final videoDevices) => videoDevices,
    _ => const <VoiceVideoDevice>[],
  };

  List<VoiceVideoDevice> get audioDevices => switch (this) {
    CameraDevicesReady(:final audioDevices) => audioDevices,
    _ => const <VoiceVideoDevice>[],
  };

  Object? get error => switch (this) {
    CameraDevicesFailed(:final error) => error,
    _ => null,
  };
}

/// カメラ配信ピッカーのライブプレビュー取得状態。
@freezed
sealed class CameraPreviewState with _$CameraPreviewState {
  /// 取得中。
  const factory CameraPreviewState.loading() = CameraPreviewLoading;

  /// プレビュー準備完了。
  ///
  /// [device] はこのプレビュートラックを取得した映像デバイス。設定変更などで
  /// 表示中の選択肢とプレビューのデバイスがずれないよう保持する。
  const factory CameraPreviewState.ready(
    lk.LocalVideoTrack track, {
    VoiceVideoDevice? device,
  }) = CameraPreviewReady;

  /// 取得に失敗した。
  const factory CameraPreviewState.failed(Object error) = CameraPreviewFailed;
}

extension CameraPreviewStateX on CameraPreviewState {
  bool get isLoading => this is CameraPreviewLoading;

  lk.LocalVideoTrack? get track => switch (this) {
    CameraPreviewReady(:final track) => track,
    _ => null,
  };

  VoiceVideoDevice? get device => switch (this) {
    CameraPreviewReady(:final device) => device,
    _ => null,
  };

  Object? get error => switch (this) {
    CameraPreviewFailed(:final error) => error,
    _ => null,
  };
}

/// カメラ配信ピッカーのローカル UI 状態。
@freezed
class CameraPickerState with _$CameraPickerState {
  const CameraPickerState({
    required this.devicesState,
    required this.previewState,
  });

  /// 映像・配信音声デバイスの取得状態。
  final CameraDevicesState devicesState;

  /// ライブプレビューの取得状態。
  final CameraPreviewState previewState;
}

/// 設定値 [preferredId] を優先し、一覧に無ければ先頭デバイスを返す。
VoiceVideoDevice? effectiveVideoDevice(
  List<VoiceVideoDevice> devices,
  String? preferredId,
) {
  if (devices.isEmpty) return null;
  if (preferredId != null && preferredId.isNotEmpty) {
    for (final d in devices) {
      if (d.id == preferredId) return d;
    }
  }
  return devices.first;
}

/// 設定値 [preferredId] が一覧に存在すればそのまま、無ければ null（なし）を返す。
String? effectiveAudioDeviceId(
  List<VoiceVideoDevice> devices,
  String? preferredId,
) {
  if (preferredId == null || preferredId.isEmpty) return null;
  for (final d in devices) {
    if (d.id == preferredId) return preferredId;
  }
  return null;
}
