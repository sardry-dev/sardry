// Android のエコー除去（AEC）診断用の状態取得とログ出力。

// ignore_for_file: experimental_member_use

import 'dart:io';

import 'package:livekit_client/livekit_client.dart' as lk;

import '../../../core/logging.dart';
import '../voice_models.dart';

String _formatComponent(
  String name,
  lk.AudioProcessingComponentState component,
) {
  final requested = component.requested;
  final requestedText = requested == null
      ? 'null'
      : '${requested.enabled}/${requested.mode.name}';
  return '$name(req=$requestedText '
      'sw=${component.isSoftwareResolved}/${component.isSoftwareActive} '
      'hw=${component.isPlatformAvailable}/${component.isPlatformResolved}/'
      '${component.isPlatformActive} eff=${component.effective.value})';
}

/// ネイティブの音声処理状態を診断ログ向けの 1 行文字列へ整形する。
String formatAudioProcessingState(lk.AudioProcessingState state) {
  final parts = [
    'hasAudioProcessingModule=${state.hasAudioProcessingModule}',
    _formatComponent('echoCancellation', state.echoCancellation),
    _formatComponent('noiseSuppression', state.noiseSuppression),
    _formatComponent('autoGainControl', state.autoGainControl),
  ];
  return parts.join(' ');
}

/// Android の音声処理状態（AEC / NS / AGC）を取得してログへ残す。
class VoiceAecDiagnostics {
  VoiceAecDiagnostics({bool? isAndroid}) : _isAndroidOverride = isAndroid;

  final bool? _isAndroidOverride;

  bool get _isAndroid => _isAndroidOverride ?? Platform.isAndroid;

  /// 現在の音声処理状態を整形して返す。Android 以外や取得失敗時は null。
  Future<String?> captureFormattedState() async {
    if (!_isAndroid) return null;
    try {
      final state = await lk.AudioManager.instance.getAudioProcessingState();
      if (state == null) return null;
      return formatAudioProcessingState(state);
    } on Object catch (e, s) {
      log('voice.aec').warning('音声処理状態の取得に失敗しました', e, s);
      return null;
    }
  }

  /// 現在の設定と実効状態を 1 行の診断ログとして出力する。
  Future<void> logSnapshot(
    String reason, {
    required int remoteNsTracks,
    required EchoCancellationMode aecMode,
    required bool aecEnabled,
    required bool agcEnabled,
    String? outputDevice,
  }) async {
    if (!_isAndroid) return;
    final formatted = await captureFormattedState();
    log('voice.aec').info(
      '[$reason] mode=${aecMode.name} aec=$aecEnabled agc=$agcEnabled '
      'remoteNs=$remoteNsTracks out=${outputDevice ?? "(default)"} '
      '${formatted ?? "unavailable"}',
    );
  }
}
