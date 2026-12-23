// ビデオ配信の表示と右クリックメニューを、通常表示とフルスクリーン表示で共用する。

import 'dart:async';

import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../voice_controller.dart';
import '../voice_models.dart';
import 'video_stream_tile.dart';

/// 配信のミラー表示を決める。
///
/// ローカルカメラのフロント（自撮り）だけ左右反転し、背面カメラとリモート配信、
/// 画面共有は正像のまま表示する。
lk.VideoViewMirrorMode resolveVideoMirrorMode(VoiceVideoStream stream) =>
    stream.isLocal &&
        stream.source == VoiceVideoSource.camera &&
        stream.cameraFacing == VoiceCameraFacing.front
    ? lk.VideoViewMirrorMode.mirror
    : lk.VideoViewMirrorMode.off;

/// 配信の LiveKit 映像トラックを描画する。購読完了前はローディングを表示する。
///
/// [loadingColor] は購読完了前に表示するローディングスピナーの色。
/// null の場合はテーマの `context.appColors.textSoft` を使う。
Widget buildLivekitVideo(
  BuildContext context,
  VoiceController controller,
  VoiceVideoStream stream, {
  Color? loadingColor,
}) {
  final track = controller.videoTrackFor(stream.streamId);
  if (track == null) {
    return Center(
      child: SizedBox(
        width: 28,
        height: 28,
        child: CircularProgressIndicator(
          strokeWidth: 2.5,
          color: loadingColor ?? context.appColors.textSoft,
        ),
      ),
    );
  }
  return lk.VideoTrackRenderer(
    track,
    key: ValueKey('${stream.streamId}:${track.sid ?? track.hashCode}'),
    fit: lk.VideoViewFit.contain,
    mirrorMode: resolveVideoMirrorMode(stream),
  );
}

/// 配信音量・ミュート・フルスクリーンを調整するポップオーバーを開く。
///
/// フルスクリーン表示中に開いたメニューでは [isFullscreen] を true にして
/// チェック済みで表示し、チェックを外すと [onFullscreenChanged] に false が届く。
Future<void> openStreamAudioMenu(
  BuildContext context,
  VoiceController controller,
  VoiceVideoStream stream,
  Offset position, {
  bool isFullscreen = false,
  ValueChanged<bool>? onFullscreenChanged,
}) => showStreamAudioVolumePopover(
  context,
  stream: stream,
  position: position,
  onVolumeChanged: (v) =>
      unawaited(controller.setStreamAudioVolume(stream.streamId, v)),
  onMuteChanged: (m) =>
      unawaited(controller.setStreamAudioMuted(stream.streamId, m)),
  isFullscreen: isFullscreen,
  onFullscreenChanged: onFullscreenChanged,
);
