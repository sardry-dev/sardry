// カメラ配信ピッカーのローカル UI 状態を管理するコントローラー。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:livekit_client/livekit_client.dart' as lk;

import '../broadcast_settings.dart';
import '../voice_controller.dart';
import '../voice_providers.dart';
import 'camera_picker_state.dart';

// VoiceVideoDevice は voice_controller.dart 経由で re-export される。

class CameraPickerController extends Notifier<CameraPickerState> {
  late VoiceController _controller;

  /// 古いデバイス列挙結果が新しい結果を上書きしないための世代番号。
  int _loadSeq = 0;

  /// 連続したデバイス切替時に古いプレビュー取得結果を破棄するための世代番号。
  int _previewSeq = 0;

  /// dispose 時に破棄すべき未ハンドオフのプレビュートラック。
  lk.LocalVideoTrack? _ownedPreview;

  @override
  CameraPickerState build() {
    _controller = ref.read(voiceControllerProvider);
    ref.onDispose(() {
      ++_loadSeq;
      ++_previewSeq;
      final track = _ownedPreview;
      _ownedPreview = null;
      if (track != null) {
        unawaited(_controller.discardPreparedCameraPreview(track));
      }
    });
    unawaited(_loadDevices(initial: true));
    return const CameraPickerState(
      devicesState: CameraDevicesState.loading(),
      previewState: CameraPreviewState.loading(),
    );
  }

  BroadcastSettings _currentSettings() =>
      ref.read(broadcastSettingsProvider).value ?? const BroadcastSettings();

  /// 映像・配信音声デバイスを読み込み直し、プレビューも取り直す。
  Future<void> reload() => _loadDevices(initial: false);

  Future<void> _loadDevices({required bool initial}) async {
    final token = ++_loadSeq;
    final previous = _ownedPreview;
    _ownedPreview = null;
    if (!initial) {
      ++_previewSeq;
      state = state.copyWith(
        devicesState: const CameraDevicesState.loading(),
        previewState: const CameraPreviewState.loading(),
      );
    }
    if (previous != null) {
      ++_previewSeq;
      await _controller.discardPreparedCameraPreview(previous);
      if (!ref.mounted || token != _loadSeq) return;
    }

    List<VoiceVideoDevice> videoDevices;
    try {
      videoDevices = await _controller.listVideoDevices();
    } on Object catch (e) {
      if (!ref.mounted || token != _loadSeq) return;
      state = state.copyWith(devicesState: CameraDevicesState.failed(e));
      return;
    }
    if (!ref.mounted || token != _loadSeq) return;

    List<VoiceVideoDevice> audioDevices;
    try {
      final audio = await _controller.listAudioDevices();
      audioDevices = [
        for (final d in audio)
          if (d.isInput) VoiceVideoDevice(id: d.id, label: d.label),
      ];
    } on Object {
      audioDevices = const [];
    }
    if (!ref.mounted || token != _loadSeq) return;

    state = state.copyWith(
      devicesState: CameraDevicesState.ready(videoDevices, audioDevices),
    );
    if (videoDevices.isEmpty) {
      ++_previewSeq;
      final track = _ownedPreview;
      _ownedPreview = null;
      if (track != null) {
        await _controller.discardPreparedCameraPreview(track);
      }
      if (!ref.mounted) return;
      state = state.copyWith(previewState: const CameraPreviewState.loading());
      return;
    }
    final device = effectiveVideoDevice(
      videoDevices,
      _currentSettings().desktopCameraDeviceId,
    );
    if (device != null) {
      await _preparePreview(deviceId: device.id, device: device);
    }
  }

  /// プレビュー用の映像トラックを取得し直す。
  Future<void> _preparePreview({
    required String? deviceId,
    VoiceVideoDevice? device,
  }) async {
    final seq = ++_previewSeq;
    final previous = _ownedPreview;
    _ownedPreview = null;
    if (ref.mounted) {
      state = state.copyWith(previewState: const CameraPreviewState.loading());
    }
    if (previous != null) {
      await _controller.discardPreparedCameraPreview(previous);
    }
    if (!ref.mounted || seq != _previewSeq) return;

    lk.LocalVideoTrack track;
    try {
      track = await _controller.prepareDesktopCameraPreview(deviceId: deviceId);
    } on Object catch (e) {
      if (!ref.mounted || seq != _previewSeq) return;
      state = state.copyWith(previewState: CameraPreviewState.failed(e));
      return;
    }
    if (!ref.mounted || seq != _previewSeq) {
      await _controller.discardPreparedCameraPreview(track);
      return;
    }
    _ownedPreview = track;
    state = state.copyWith(
      previewState: CameraPreviewState.ready(track, device: device),
    );
  }

  /// 映像デバイスを選択して設定へ保存し、プレビューを取り直す。
  void selectVideoDevice(String? deviceId) {
    final normalized = (deviceId == null || deviceId.isEmpty) ? null : deviceId;
    final device = effectiveVideoDevice(
      state.devicesState.videoDevices,
      normalized,
    );
    unawaited(
      ref
          .read(broadcastSettingsProvider.notifier)
          .change((s) => s.copyWith(desktopCameraDeviceId: normalized)),
    );
    unawaited(
      _preparePreview(deviceId: device?.id ?? normalized, device: device),
    );
  }

  /// 配信音声デバイスを選択して設定へ保存する。
  void selectAudioDevice(String? deviceId) {
    final normalized = (deviceId == null || deviceId.isEmpty) ? null : deviceId;
    unawaited(
      ref
          .read(broadcastSettingsProvider.notifier)
          .change((s) => s.copyWith(desktopCameraAudioDeviceId: normalized)),
    );
  }

  /// 配信設定を更新する。
  ///
  /// [invalidatesPreview] が true のとき（解像度・FPS の変更）は
  /// プレビュートラックを取得し直す。
  void updateBroadcastSettings(
    BroadcastSettings Function(BroadcastSettings) change, {
    bool invalidatesPreview = false,
  }) {
    unawaited(ref.read(broadcastSettingsProvider.notifier).change(change));
    if (!invalidatesPreview) return;
    final devices = state.devicesState.videoDevices;
    final device = effectiveVideoDevice(
      devices,
      _currentSettings().desktopCameraDeviceId,
    );
    if (device != null) {
      unawaited(_preparePreview(deviceId: device.id, device: device));
    }
  }

  /// 未ハンドオフのプレビュートラックを破棄する（キャンセル・クローズ時）。
  Future<void> discardPreview() async {
    ++_loadSeq;
    ++_previewSeq;
    final track = _ownedPreview;
    _ownedPreview = null;
    if (ref.mounted) {
      state = state.copyWith(previewState: const CameraPreviewState.loading());
    }
    if (track != null) {
      await _controller.discardPreparedCameraPreview(track);
    }
  }

  /// 呼び出し側へ所有権を渡すため、プレビュートラックを破棄対象から外す。
  void releasePrepared(lk.LocalVideoTrack track) {
    if (identical(_ownedPreview, track)) {
      _ownedPreview = null;
    }
  }
}

final cameraPickerControllerProvider =
    NotifierProvider.autoDispose<CameraPickerController, CameraPickerState>(
      CameraPickerController.new,
    );
