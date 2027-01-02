// デスクトップ向けカメラ配信のトラック取得と publish の協調。

import 'package:livekit_client/livekit_client.dart' as lk;

import '../broadcast_settings.dart';
import '../voice_error_format.dart';
import 'voice_capture.dart';
import 'voice_track_utils.dart';

/// デスクトップカメラ配信の映像トラック生成関数。
typedef DesktopCameraVideoTrackFactory = Future<lk.LocalVideoTrack> Function(
  lk.CameraCaptureOptions? options,
);

/// デスクトップカメラ配信の音声トラック生成関数。
typedef DesktopCameraAudioTrackFactory = Future<lk.LocalAudioTrack> Function(
  MvCameraAudioCaptureOptions options,
);

/// デスクトップカメラ配信で publish 済みの映像・音声トラックと publication。
class DesktopCameraPublishResult {
  const DesktopCameraPublishResult({
    required this.videoTrack,
    required this.publication,
    required this.audioTrack,
    required this.audioPublication,
  });

  final lk.LocalVideoTrack videoTrack;
  final lk.LocalTrackPublication<lk.LocalVideoTrack> publication;
  final lk.LocalAudioTrack? audioTrack;
  final lk.LocalTrackPublication<lk.LocalAudioTrack>? audioPublication;
}

/// 映像（必要なら配信音声も）トラックを取得して publish する。
///
/// 途中で停止要求・世代変更が起きた場合は publish 済みトラックを外して解放し、
/// null を返す。失敗時は取得済みのトラックをすべて破棄して
/// [VoiceCameraException] を投げる。
Future<DesktopCameraPublishResult?> publishDesktopCameraTracks({
  required lk.Room room,
  required int gen,
  required int Function() generation,
  required bool Function() stopRequested,
  required BroadcastSettings settings,
  required String? deviceId,
  required String? audioDeviceId,
  required lk.LocalVideoTrack? preparedVideoTrack,
  required DesktopCameraVideoTrackFactory trackFactory,
  required DesktopCameraAudioTrackFactory audioTrackFactory,
}) async {
  bool shouldAbort() => gen != generation() || stopRequested();

  var videoTrack = preparedVideoTrack;
  if (videoTrack == null) {
    try {
      videoTrack = await trackFactory(
        buildDesktopCameraCaptureOptions(settings, deviceId: deviceId),
      );
    } on Object catch (e) {
      if (shouldAbort()) return null;
      throw VoiceCameraException(
        isCameraPermissionDeniedError(e)
            ? VoiceCameraErrorCode.permissionDenied
            : VoiceCameraErrorCode.unavailable,
        e,
      );
    }
  }
  if (shouldAbort()) {
    await disposeLocalTrack(videoTrack);
    return null;
  }
  final local = room.localParticipant;
  if (local == null) {
    await disposeLocalTrack(videoTrack);
    throw const VoiceCameraException(VoiceCameraErrorCode.unavailable);
  }

  lk.LocalAudioTrack? audioTrack;
  if (audioDeviceId != null && audioDeviceId.isNotEmpty) {
    try {
      audioTrack = await audioTrackFactory(
        buildCameraAudioCaptureOptions(audioDeviceId),
      );
    } on Object catch (e) {
      await disposeLocalTrack(videoTrack);
      if (shouldAbort()) return null;
      throw VoiceCameraException(VoiceCameraErrorCode.audioUnavailable, e);
    }
  }
  if (shouldAbort()) {
    await disposeLocalTrack(videoTrack);
    await disposeLocalTrack(audioTrack);
    return null;
  }

  lk.LocalTrackPublication<lk.LocalVideoTrack> publication;
  try {
    publication = await local.publishVideoTrack(
      videoTrack,
      publishOptions: buildDesktopCameraPublishOptions(settings),
    );
  } on Object catch (e) {
    await disposeLocalTrack(videoTrack);
    await disposeLocalTrack(audioTrack);
    if (shouldAbort()) return null;
    throw VoiceCameraException(VoiceCameraErrorCode.publishFailed, e);
  }
  if (shouldAbort()) {
    await _removePublication(local, publication.sid);
    await disposeLocalTrack(videoTrack);
    await disposeLocalTrack(audioTrack);
    return null;
  }

  lk.LocalTrackPublication<lk.LocalAudioTrack>? audioPublication;
  if (audioTrack != null) {
    try {
      audioPublication = await local.publishAudioTrack(
        audioTrack,
        publishOptions: buildCameraAudioPublishOptions(settings),
      );
    } on Object catch (e) {
      await _removePublication(local, publication.sid);
      await disposeLocalTrack(videoTrack);
      await disposeLocalTrack(audioTrack);
      if (shouldAbort()) return null;
      throw VoiceCameraException(VoiceCameraErrorCode.publishFailed, e);
    }
  }
  if (shouldAbort()) {
    await _removePublication(local, publication.sid);
    if (audioPublication != null) {
      await _removePublication(local, audioPublication.sid);
    }
    await disposeLocalTrack(videoTrack);
    await disposeLocalTrack(audioTrack);
    return null;
  }
  return DesktopCameraPublishResult(
    videoTrack: videoTrack,
    publication: publication,
    audioTrack: audioTrack,
    audioPublication: audioPublication,
  );
}

Future<void> _removePublication(lk.LocalParticipant local, String sid) async {
  try {
    await local.removePublishedTrack(sid);
  } on Object {
    // 既に外れている。
  }
}
