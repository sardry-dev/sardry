// ローカルトラックと LiveKit ルームの解放ユーティリティ。

import 'package:flutter/services.dart' show PlatformException;
import 'package:livekit_client/livekit_client.dart' as lk;

import '../voice_models.dart';

/// デスクトップカメラ配信の指定オーディオ入力トラックの LiveKit 上の名前。
///
/// `TrackSource.unknown` と組み合わせて、参加者マイク（`microphone`）・
/// 画面共有音声（`screenShareAudio`）と衝突しない専用音声として識別する。
const String kCameraAudioTrackName = 'camera_audio';

/// 音声 publication が配信専用音声（画面共有音声・カメラ配信音声）なら
/// 対応する [VoiceVideoSource] を返す。参加者マイク音声なら null。
VoiceVideoSource? streamSourceForAudioPublication({
  required lk.TrackSource source,
  required String name,
}) {
  if (source == lk.TrackSource.screenShareAudio) {
    return VoiceVideoSource.screenShare;
  }
  if (source == lk.TrackSource.unknown && name == kCameraAudioTrackName) {
    return VoiceVideoSource.camera;
  }
  return null;
}

/// 配信 ID（`'$participantKey|${source.name}'`）から参加者キーと配信種別を取り出す。
///
/// 画面共有（`|screenShare`）とカメラ（`|camera`）の両方に対応する。
/// 該当しない形式なら null。
({String participantKey, VoiceVideoSource source})? parseStreamId(
  String streamId,
) {
  final index = streamId.lastIndexOf('|');
  if (index <= 0) return null;
  final sourceName = streamId.substring(index + 1);
  final source = switch (sourceName) {
    'screenShare' => VoiceVideoSource.screenShare,
    'camera' => VoiceVideoSource.camera,
    _ => null,
  };
  if (source == null) return null;
  return (participantKey: streamId.substring(0, index), source: source);
}

/// カメラ権限拒否とみなせる例外か。
///
/// flutter_webrtc の `getUserMedia` は `PlatformException` を握りつぶして
/// `"Unable to getUserMedia: DOMException, NotAllowedError"` のような **String** を
/// throw することがあるため、文字列表現も併せて判定する。
bool isCameraPermissionDeniedError(Object error) => error is PlatformException
    ? (error.message ?? '').contains('NotAllowedError')
    : '$error'.contains('NotAllowedError');

/// [track] を止めて解放する（ローカルカメラ・画面共有の共通処理）。
Future<void> disposeLocalTrack(lk.LocalTrack? track) async {
  if (track == null) return;
  try {
    await track.stop();
  } on Object {
    // 既に止まっている。
  }
  try {
    await track.dispose();
  } on Object {
    // 破棄済み。
  }
}

/// [keepVideo] と共有している `MediaStream` を壊さずに [track] だけを止める。
///
/// `createScreenShareTracksWithAudio` が返す映像・音声は同一の `MediaStream` に属し、
/// `LocalTrack.stop()` は `mediaStream.dispose()` まで呼ぶ。映像を継続したい経路では
/// 共有ストリームを破棄せず `mediaStreamTrack.stop()` だけを呼ぶ。
Future<void> stopTrackKeepingSharedStream(
  lk.LocalTrack track, {
  required lk.LocalVideoTrack keepVideo,
}) async {
  var sharesStream = true;
  try {
    final trackStream = track.mediaStream;
    final videoStream = keepVideo.mediaStream;
    sharesStream =
        identical(trackStream, videoStream) || trackStream.id == videoStream.id;
  } on Object {
    // モック等で mediaStream が未設定の場合は安全側（共有扱い）に倒す。
    sharesStream = true;
  }
  if (!sharesStream) {
    await disposeLocalTrack(track);
    return;
  }
  try {
    await track.mediaStreamTrack.stop();
  } on Object {
    // 既に止まっている。
  }
}

/// LiveKit のイベントリスナーとルームを順に破棄する。
Future<void> disposeLivekitPair(
  lk.EventsListener<lk.RoomEvent>? listener,
  lk.Room? lkRoom,
) async {
  try {
    await listener?.dispose();
  } on Object {
    // 破棄済み。
  }
  try {
    await lkRoom?.disconnect();
  } on Object {
    // 既に切断されている。
  }
  try {
    await lkRoom?.dispose();
  } on Object {
    // 破棄済み。
  }
}
