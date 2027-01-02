// デスクトップ向けカメラ設定画面（デバイス・配信音声・画質・コーデック）。
//
// 画面共有設定ページと同一のカード階層・幅で構成する。値は
// [broadcastSettingsProvider] と同期し、変更のたびに保存する。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/mv_card.dart';
import '../broadcast_settings.dart';
import '../controller/voice_capture.dart';
import '../voice_error_format.dart';
import '../voice_providers.dart';
import 'camera_device_dropdown.dart';
import 'camera_quality_controls.dart';

class CameraDesktopSettingsPage extends ConsumerStatefulWidget {
  const CameraDesktopSettingsPage({super.key, this.embedded = false});

  /// true のときはスクロール領域だけを返す（設定画面のサブページ用）。
  final bool embedded;

  @override
  ConsumerState<CameraDesktopSettingsPage> createState() =>
      _CameraDesktopSettingsPageState();
}

class _CameraDesktopSettingsPageState
    extends ConsumerState<CameraDesktopSettingsPage> {
  List<VoiceVideoDevice> _videoDevices = const [];
  List<VoiceVideoDevice> _audioDevices = const [];
  bool _loadingDevices = true;
  Object? _devicesError;

  @override
  void initState() {
    super.initState();
    unawaited(_loadDevices());
  }

  Future<void> _loadDevices() async {
    if (mounted && !_loadingDevices) {
      setState(() {
        _loadingDevices = true;
        _devicesError = null;
      });
    }
    final controller = ref.read(voiceControllerProvider);
    List<VoiceVideoDevice> videoDevices;
    Object? devicesError;
    try {
      videoDevices = await controller.listVideoDevices();
    } on Object catch (e) {
      videoDevices = const [];
      devicesError = e;
    }
    List<VoiceVideoDevice> audioDevices;
    try {
      final audio = await controller.listAudioDevices();
      audioDevices = [
        for (final d in audio)
          if (d.isInput) VoiceVideoDevice(id: d.id, label: d.label),
      ];
    } on Object {
      audioDevices = const [];
    }
    if (!mounted) return;
    setState(() {
      _videoDevices = videoDevices;
      _audioDevices = audioDevices;
      _devicesError = devicesError;
      _loadingDevices = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    final l10n = context.l10n;
    final settings =
        ref.watch(broadcastSettingsProvider).value ?? const BroadcastSettings();
    void update(BroadcastSettings Function(BroadcastSettings) change) {
      unawaited(ref.read(broadcastSettingsProvider.notifier).change(change));
    }

    final reloadButton = Opacity(
      opacity: _loadingDevices ? 0.4 : 1,
      child: MvRoundButton(
        key: const Key('cameraSettings.reloadDevicesButton'),
        icon: Icons.refresh,
        tooltip: l10n.voiceCameraDeviceReload,
        onPressed: _loadingDevices ? null : () => unawaited(_loadDevices()),
      ),
    );

    final videoDropdown = CameraVideoDeviceDropdown(
      title: l10n.voiceCameraDefaultDeviceTitle,
      devices: _videoDevices,
      value: settings.desktopCameraDeviceId,
      fieldKey: const Key('cameraSettings.videoDevice'),
      includeDefaultOption: true,
      defaultOptionLabel: l10n.voiceDefaultDevice,
      onChanged: _loadingDevices
          ? null
          : (v) => update((s) => s.copyWith(desktopCameraDeviceId: v)),
    );
    final audioDropdown = CameraAudioDeviceDropdown(
      title: l10n.voiceCameraDefaultAudioDeviceTitle,
      devices: _audioDevices,
      value: settings.desktopCameraAudioDeviceId,
      fieldKey: const Key('cameraSettings.audioDevice'),
      noneLabel: l10n.voiceCameraAudioDeviceNone,
      onChanged: _loadingDevices
          ? null
          : (v) => update((s) => s.copyWith(desktopCameraAudioDeviceId: v)),
    );

    final body = ListView(
      padding: const EdgeInsets.all(24),
      children: [
        if (!widget.embedded) ...[
          Text(
            l10n.voiceCameraSettingsTitle,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 20),
        ],
        MvCard(
          shadow: false,
          color: colors.cardRaised,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxWidth >= 520) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(child: videoDropdown),
                        const SizedBox(width: 12),
                        Expanded(child: audioDropdown),
                        const SizedBox(width: 8),
                        reloadButton,
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      videoDropdown,
                      const SizedBox(height: 10),
                      audioDropdown,
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: reloadButton,
                      ),
                    ],
                  );
                },
              ),
              if (_devicesError != null) ...[
                const SizedBox(height: 8),
                Row(
                  key: const Key('cameraSettings.devicesError'),
                  children: [
                    Icon(Icons.error_outline, size: 16, color: colors.danger),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        formatVoiceError(_devicesError!, l10n),
                        style: TextStyle(fontSize: 11.5, color: colors.danger),
                      ),
                    ),
                  ],
                ),
              ],
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Divider(height: 1, color: colors.border),
              ),
              CameraAudioBitrateControls(
                keyPrefix: 'cameraSettings',
                value: settings.desktopCameraAudioBitrateKbps,
                title: l10n.voiceCameraDefaultAudioBitrateTitle,
                onChanged: (kbps) => update(
                  (s) => s.copyWith(desktopCameraAudioBitrateKbps: kbps),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                l10n.voiceCameraAudioBitrateNote,
                style: TextStyle(fontSize: 11, color: colors.textMuted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        MvCard(
          shadow: false,
          color: colors.cardRaised,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: DesktopCameraQualityControls(
            keyPrefix: 'cameraSettings',
            settings: settings,
            onResolutionChanged: (resolution) =>
                update((s) => s.copyWith(desktopCameraResolution: resolution)),
            onFpsChanged: (fps) =>
                update((s) => s.copyWith(desktopCameraFps: fps)),
            onBitrateChanged: (bitrate) =>
                update((s) => s.copyWith(desktopCameraBitrateKbps: bitrate)),
          ),
        ),
        const SizedBox(height: 10),
        MvCard(
          shadow: false,
          color: colors.cardRaised,
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: CameraCodecControls(
            keyPrefix: 'cameraSettings',
            value: settings.desktopCameraCodec,
            onChanged: (codec) =>
                update((s) => s.copyWith(desktopCameraCodec: codec)),
          ),
        ),
        const SizedBox(height: 12),
        MvCard(
          shadow: false,
          color: colors.cardRaised,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Text(
            l10n.voiceCameraApplyNote,
            style: TextStyle(fontSize: 11, color: colors.textMuted),
          ),
        ),
      ],
    );
    return widget.embedded
        ? body
        : Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: body,
            ),
          );
  }
}
