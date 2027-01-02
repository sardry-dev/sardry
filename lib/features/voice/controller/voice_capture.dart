// 音声キャプチャのオプション組み立てと、入出力デバイスのモデル。

import 'dart:io';

import 'package:livekit_client/livekit_client.dart' as lk;

import '../audio_settings.dart';
import '../voice_models.dart';

/// マイク入力で RNNoise・入力ゲインが利用可能かどうか（Linux / Windows / Android）。
bool get rnnoiseSupported =>
    Platform.isLinux || Platform.isWindows || Platform.isAndroid;

/// RNNoise / 入力ゲイン使用時に外部キャプチャ（miniaudio）を使うため
/// WebRTC AEC が無効になるプラットフォームかどうか。
///
/// Android は WebRTC の Capture Post-Processing（ExternalAudioProcessingFactory）
/// 上で動作するため WebRTC AEC と併用できる。
bool get rnnoiseDisablesAec => Platform.isLinux || Platform.isWindows;

/// RNNoise カスタムキャプチャ制約（`rnnoise: true`）を運ぶ [lk.AudioCaptureOptions]。
///
/// 全モードで同一の `runtimeType` に揃えることで、`LocalAudioTrack.restartTrack`
/// による通話中のモード切替（オフ ↔ RNNoise）を安全に行う。
class MvAudioCaptureOptions extends lk.AudioCaptureOptions {
  const MvAudioCaptureOptions({
    super.deviceId,
    super.noiseSuppression = true,
    super.echoCancellation = true,
    super.autoGainControl = true,
    super.voiceIsolation = true,
    super.typingNoiseDetection = true,
    this.rnnoise = false,
    this.inputGainDb = kDefaultMicInputGainDb,
  });

  final bool rnnoise;
  final double inputGainDb;

  /// カスタムキャプチャ（RNNoise または入力ゲイン適用）を使うかどうか。
  bool get usesCustomCapturer => rnnoise || inputGainDb.abs() > 0.05;

  @override
  Map<String, dynamic> toMediaConstraintsMap() {
    final map = super.toMediaConstraintsMap();
    if (rnnoise) map['rnnoise'] = true;
    if (inputGainDb.abs() > 0.05) map['inputGainDb'] = inputGainDb;
    return map;
  }
}

/// デスクトップカメラ配信の指定オーディオデバイス入力用キャプチャ制約。
///
/// 通話マイクとは完全に独立した `miniaudio` カスタムキャプチャ
/// （`customCapture: true`）として扱い、WebRTC の音声処理（AEC / NS / AGC 等）は
/// すべて無効にする。`deviceId` は親の `AudioCaptureOptions` が
/// `optional: [{'sourceId': deviceId}]` へ載せる。
class MvCameraAudioCaptureOptions extends lk.AudioCaptureOptions {
  const MvCameraAudioCaptureOptions({
    super.deviceId,
    this.channelCount = 2,
    super.noiseSuppression = false,
    super.echoCancellation = false,
    super.autoGainControl = false,
    super.highPassFilter = false,
    super.voiceIsolation = false,
    super.typingNoiseDetection = false,
  });

  /// 取得チャンネル数（1 または 2。既定はステレオ 2ch）。
  final int channelCount;

  @override
  Map<String, dynamic> toMediaConstraintsMap() {
    final map = super.toMediaConstraintsMap();
    map['customCapture'] = true;
    map['channelCount'] = channelCount;
    return map;
  }
}

/// [AudioSettings] から LiveKit の音声キャプチャオプションを組み立てる。
///
/// - Linux / Windows: `rnnoise` 時は `rnnoise: true` を付け WebRTC NS を無効にする。
///   外部キャプチャ（miniaudio）を使うため RNNoise または入力ゲイン != 0 dB の間は
///   WebRTC AEC を無効にする。
/// - Android: `rnnoise` 時は `rnnoise: true` を付け WebRTC NS を無効にする。
///   WebRTC APM の Capture Post-Processing 上で動作するため WebRTC AEC は維持する。
/// - その他の非対応環境: `rnnoise` 選択時は WebRTC 標準 NS にフォールバックし、
///   ノイズ抑制の退行を防ぐ。
MvAudioCaptureOptions buildAudioCaptureOptions(
  AudioSettings settings, {
  bool? rnnoiseAvailable,
  bool? disablesAec,
}) {
  final canCustom = rnnoiseAvailable ?? rnnoiseSupported;
  final wantNs = settings.noiseSuppressionMode == NoiseSuppressionMode.rnnoise;
  final useRnnoise = wantNs && canCustom;
  final useWebRtcNs = wantNs && !canCustom;
  final gainDb = canCustom
      ? clampMicInputGainDb(settings.inputGainDb)
      : kDefaultMicInputGainDb;
  final usesCustom = useRnnoise || gainDb.abs() > 0.05;
  final aecDisabled = (disablesAec ?? rnnoiseDisablesAec) && usesCustom;
  return MvAudioCaptureOptions(
    deviceId: settings.inputDeviceId,
    noiseSuppression: useWebRtcNs,
    echoCancellation: aecDisabled ? false : settings.echoCancellation,
    autoGainControl: settings.autoGainControl,
    voiceIsolation: useWebRtcNs,
    typingNoiseDetection: useWebRtcNs,
    rnnoise: useRnnoise,
    inputGainDb: gainDb,
  );
}

/// 入力レベル（VAD・マイクテスト）のメーター用キャプチャオプション。
///
/// デスクトップ（Linux / Windows）では、設定にかかわらず常にカスタムキャプチャ
/// （RNNoise）を使う。WebRTC 標準の取り込みは、送信中の音声トラックがすべて無効に
/// なると録音ごと止まる（webrtc-sdk の WebRtcVoiceEngine::OnChannelMuteStateChange）。
/// メーターも同じ録音から音を受け取るので、VAD でゲートを閉じた途端にレベルが
/// 届かなくなり、二度と開かなくなる。カスタムキャプチャはこの録音を通らない。
/// メーターのトラックは送信しないので、RNNoise やエコー除去なしでも通話には影響しない。
///
/// Android は WebRTC の標準録音パイプライン（Capture Post-Processing）を使い、
/// 録音の継続をアプリ側から要求する（android_recording.dart）ため、送信用と同じ
/// オプションをそのまま使う。
MvAudioCaptureOptions buildMeterCaptureOptions(
  AudioSettings settings, {
  bool? rnnoiseAvailable,
  bool? disablesAec,
}) {
  final opts = buildAudioCaptureOptions(
    settings,
    rnnoiseAvailable: rnnoiseAvailable,
    disablesAec: disablesAec,
  );
  final canCustom = rnnoiseAvailable ?? rnnoiseSupported;
  final usesExternalCapturer = disablesAec ?? rnnoiseDisablesAec;
  if (!canCustom || !usesExternalCapturer || opts.usesCustomCapturer) {
    return opts;
  }
  return MvAudioCaptureOptions(
    deviceId: opts.deviceId,
    noiseSuppression: false,
    echoCancellation: false,
    autoGainControl: opts.autoGainControl,
    voiceIsolation: false,
    typingNoiseDetection: false,
    rnnoise: true,
    inputGainDb: opts.inputGainDb,
  );
}

/// 自分の参加者タイルで「発話中」表示にするかどうかの判定。
///
/// 送信中かつ実際に音声が検出されているときだけ発話中とする（PTT キー押下のみの無音では光らせない）。
bool resolveLocalSpeaking({
  required bool transmitting,
  required bool livekitSpeaking,
  required double lastLevelDb,
  required double vadThresholdDb,
}) => transmitting && (livekitSpeaking || lastLevelDb >= vadThresholdDb);

/// 映像入力デバイス（Web カメラ・仮想カメラ・キャプチャボードなど）。
class VoiceVideoDevice {
  const VoiceVideoDevice({required this.id, required this.label});

  final String id;
  final String label;

  @override
  bool operator ==(Object other) =>
      other is VoiceVideoDevice && other.id == id && other.label == label;

  @override
  int get hashCode => Object.hash(id, label);

  @override
  String toString() => 'VoiceVideoDevice($id $label)';
}

/// 入出力デバイス。
class VoiceAudioDevice {
  const VoiceAudioDevice({
    required this.id,
    required this.label,
    required this.isInput,
  });

  final String id;
  final String label;
  final bool isInput;

  @override
  bool operator ==(Object other) =>
      other is VoiceAudioDevice &&
      other.id == id &&
      other.label == label &&
      other.isInput == isInput;

  @override
  int get hashCode => Object.hash(id, label, isInput);

  @override
  String toString() => 'VoiceAudioDevice(${isInput ? 'in' : 'out'} $id $label)';
}
