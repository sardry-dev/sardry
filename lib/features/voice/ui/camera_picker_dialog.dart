// デスクトップ向けカメラ配信の開始前ピッカー（案 B: 1 カラム縦積み・maxWidth 540）。
//
// 16:9 ライブプレビュー・映像デバイス・配信音声デバイス・開始前クイック設定を
// 1 カラムで表示する。ヘッダー／フッターは固定、本文はスクロールする。
// ダイアログを閉じたときは未ハンドオフのプレビュートラックを確実に解放する。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/mv_card.dart';
import '../broadcast_settings.dart';
import '../voice_error_format.dart';
import '../voice_providers.dart';
import 'camera_device_dropdown.dart';
import 'camera_picker_controller.dart';
import 'camera_picker_state.dart';
import 'camera_quality_controls.dart';

/// [showCameraPickerDialog] の戻り値。
class CameraPickerResult {
  const CameraPickerResult({
    required this.videoDeviceId,
    required this.videoDeviceName,
    required this.audioDeviceId,
    required this.preparedVideoTrack,
  });

  final String? videoDeviceId;
  final String? videoDeviceName;
  final String? audioDeviceId;
  final lk.LocalVideoTrack preparedVideoTrack;
}

/// テスト差し替え用: プレビュートラックの描画ビルダー。
///
/// ダイアログへ直接 [CameraPickerDialog.previewBuilder] を渡す場合はそちらが優先される。
final cameraPickerPreviewBuilderProvider =
    Provider<Widget Function(lk.LocalVideoTrack track)?>((_) => null);

/// デスクトップカメラ配信の開始前ピッカーを表示する。
///
/// キャンセル・バリアタップ・Esc では null を返し、プレビュートラックは破棄される。
/// 閉鎖直後の再オープン時に旧ダイアログの逆トランジション中のコントローラーと
/// 競合しないよう、ダイアログごとに独立した [ProviderScope] を張る。
Future<CameraPickerResult?> showCameraPickerDialog(
  BuildContext context, {
  Widget Function(lk.LocalVideoTrack track)? previewBuilder,
}) => showDialog<CameraPickerResult>(
  context: context,
  builder: (_) => ProviderScope(
    overrides: [
      cameraPickerControllerProvider.overrideWith(CameraPickerController.new),
    ],
    child: CameraPickerDialog(previewBuilder: previewBuilder),
  ),
);

class CameraPickerDialog extends ConsumerWidget {
  const CameraPickerDialog({super.key, this.previewBuilder});

  /// テスト差し替え用: プレビュートラックの描画ビルダー。
  final Widget Function(lk.LocalVideoTrack track)? previewBuilder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final text = context.appText;

    final l10n = context.l10n;
    final settings =
        ref.watch(broadcastSettingsProvider).value ?? const BroadcastSettings();
    final picker = ref.watch(cameraPickerControllerProvider);
    final controller = ref.read(cameraPickerControllerProvider.notifier);
    final previewWidgetBuilder =
        previewBuilder ?? ref.watch(cameraPickerPreviewBuilderProvider);

    final devicesState = picker.devicesState;
    final videoDevices = devicesState.videoDevices;
    final audioDevices = devicesState.audioDevices;
    final devicesLoading = devicesState.isLoading;
    final previewState = picker.previewState;
    final readyTrack = previewState.track;
    final effectiveVideo = effectiveVideoDevice(
      videoDevices,
      settings.desktopCameraDeviceId,
    );
    // プレビュー準備完了時は、そのトラックを取得したデバイスを選択表示・開始結果の
    // デバイスとして使う（設定とプレビューのデバイスがずれないようにする）。
    final displayedVideo = previewState.device ?? effectiveVideo;
    final effectiveAudioId = effectiveAudioDeviceId(
      audioDevices,
      settings.desktopCameraAudioDeviceId,
    );

    final maxHeight = MediaQuery.sizeOf(context).height * 0.85;

    return PopScope(
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop || result != null) return;
        unawaited(
          ref.read(cameraPickerControllerProvider.notifier).discardPreview(),
        );
      },
      child: Dialog(
        insetPadding: const EdgeInsets.all(24),
        clipBehavior: Clip.antiAlias,
        backgroundColor: colors.card,
        shape: RoundedRectangleBorder(
          borderRadius: MvRadius.brCard,
          side: BorderSide(color: colors.border),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 540, maxHeight: maxHeight),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 10, 6),
                child: Row(
                  children: [
                    Icon(
                      Icons.videocam_outlined,
                      size: 18,
                      color: colors.accentBright,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.voiceCameraPickerTitle,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: colors.textStrong,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const Key('cameraPicker.closeButton'),
                      tooltip: l10n.commonClose,
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
                  children: [
                    ClipRRect(
                      borderRadius: MvRadius.brLg,
                      child: AspectRatio(
                        aspectRatio: 16 / 9,
                        child: Container(
                          decoration: BoxDecoration(
                            color: colors.background,
                            border: Border.all(color: colors.border),
                            borderRadius: MvRadius.brLg,
                          ),
                          child: _buildPreview(
                            context,
                            devicesState: devicesState,
                            previewState: previewState,
                            readyTrack: readyTrack,
                            previewBuilder: previewWidgetBuilder,
                            onRetry: () => unawaited(controller.reload()),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: CameraVideoDeviceDropdown(
                            title: l10n.voiceCameraDeviceTitle,
                            devices: videoDevices,
                            value: displayedVideo?.id,
                            fieldKey: const Key('cameraPicker.videoDevice'),
                            fallbackToFirstDevice: true,
                            onChanged: devicesLoading || videoDevices.isEmpty
                                ? null
                                : controller.selectVideoDevice,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Opacity(
                          opacity: devicesLoading ? 0.4 : 1,
                          child: MvRoundButton(
                            key: const Key('cameraPicker.reloadDevicesButton'),
                            icon: Icons.refresh,
                            tooltip: l10n.voiceCameraDeviceReload,
                            onPressed: devicesLoading
                                ? null
                                : () => unawaited(controller.reload()),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    CameraAudioDeviceDropdown(
                      title: l10n.voiceCameraAudioDeviceTitle,
                      devices: audioDevices,
                      value: effectiveAudioId,
                      fieldKey: const Key('cameraPicker.audioDevice'),
                      noneLabel: l10n.voiceCameraAudioDeviceNone,
                      onChanged: devicesLoading
                          ? null
                          : controller.selectAudioDevice,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.voiceCameraAudioDeviceNote,
                      style: TextStyle(fontSize: 11, color: colors.textMuted),
                    ),
                    const SizedBox(height: 12),
                    Divider(height: 1, color: colors.border),
                    const SizedBox(height: 14),
                    DesktopCameraQualityControls(
                      keyPrefix: 'cameraPicker',
                      settings: settings,
                      labelStyle: text.dim,
                      sliderHeaderPadding: const EdgeInsets.symmetric(
                        horizontal: 2,
                      ),
                      onResolutionChanged: (resolution) =>
                          controller.updateBroadcastSettings(
                            (s) =>
                                s.copyWith(desktopCameraResolution: resolution),
                            invalidatesPreview:
                                resolution != settings.desktopCameraResolution,
                          ),
                      onFpsChanged: (fps) => controller.updateBroadcastSettings(
                        (s) => s.copyWith(desktopCameraFps: fps),
                        invalidatesPreview: fps != settings.desktopCameraFps,
                      ),
                      onBitrateChanged: (bitrate) =>
                          controller.updateBroadcastSettings(
                            (s) =>
                                s.copyWith(desktopCameraBitrateKbps: bitrate),
                          ),
                    ),
                    const SizedBox(height: 14),
                    CameraCodecControls(
                      keyPrefix: 'cameraPicker',
                      value: settings.desktopCameraCodec,
                      labelStyle: text.dim,
                      onChanged: (codec) => controller.updateBroadcastSettings(
                        (s) => s.copyWith(desktopCameraCodec: codec),
                      ),
                    ),
                    const SizedBox(height: 12),
                    CameraAudioBitrateControls(
                      keyPrefix: 'cameraPicker',
                      value: settings.desktopCameraAudioBitrateKbps,
                      enabled: effectiveAudioId != null,
                      labelStyle: text.dim,
                      onChanged: (kbps) => controller.updateBroadcastSettings(
                        (s) => s.copyWith(desktopCameraAudioBitrateKbps: kbps),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.voiceCameraAudioBitratePickerNote,
                      style: TextStyle(fontSize: 11, color: colors.textMuted),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      key: const Key('cameraPicker.cancelButton'),
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(l10n.commonCancel),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      key: const Key('cameraPicker.startButton'),
                      onPressed: readyTrack == null || displayedVideo == null
                          ? null
                          : () {
                              controller.releasePrepared(readyTrack);
                              Navigator.of(context).pop(
                                CameraPickerResult(
                                  videoDeviceId: displayedVideo.id,
                                  videoDeviceName: displayedVideo.label,
                                  audioDeviceId: effectiveAudioId,
                                  preparedVideoTrack: readyTrack,
                                ),
                              );
                            },
                      child: Text(l10n.voiceCameraPickerStartAction),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPreview(
    BuildContext context, {
    required CameraDevicesState devicesState,
    required CameraPreviewState previewState,
    required lk.LocalVideoTrack? readyTrack,
    required Widget Function(lk.LocalVideoTrack track)? previewBuilder,
    required VoidCallback onRetry,
  }) {
    final colors = context.appColors;

    final l10n = context.l10n;
    if (devicesState.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (devicesState.error != null) {
      return _previewMessage(
        context,
        icon: Icons.error_outline,
        message: formatVoiceError(devicesState.error!, l10n),
        onRetry: onRetry,
      );
    }
    if (devicesState.videoDevices.isEmpty) {
      return _previewMessage(
        context,
        icon: Icons.videocam_off_outlined,
        message: l10n.voiceCameraPickerEmpty,
        onRetry: onRetry,
      );
    }
    if (previewState.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (previewState.error != null) {
      return _previewMessage(
        context,
        icon: Icons.error_outline,
        message: formatVoiceError(previewState.error!, l10n),
        onRetry: onRetry,
      );
    }
    if (readyTrack == null) {
      return Center(
        child: Icon(
          Icons.videocam_off_outlined,
          size: 28,
          color: colors.textDim,
        ),
      );
    }
    return previewBuilder?.call(readyTrack) ??
        lk.VideoTrackRenderer(
          readyTrack,
          fit: lk.VideoViewFit.contain,
          mirrorMode: lk.VideoViewMirrorMode.off,
        );
  }

  Widget _previewMessage(
    BuildContext context, {
    required IconData icon,
    required String message,
    required VoidCallback onRetry,
  }) {
    final colors = context.appColors;

    final l10n = context.l10n;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 28, color: colors.danger),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: colors.textMuted),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              key: const Key('cameraPicker.retryButton'),
              onPressed: onRetry,
              child: Text(l10n.voiceCameraPickerRetry),
            ),
          ],
        ),
      ),
    );
  }
}
