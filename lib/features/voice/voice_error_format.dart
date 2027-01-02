// 音声通話まわりの例外を、ユーザー向けのローカライズ済み文言へ変換する。

import '../../l10n/generated/app_localizations.dart';
import 'audio_backend.dart';
import 'rtc/livekit_token.dart';
import 'rtc/transport_discovery.dart';

/// ログイン情報（userID / deviceID / homeserver）が揃っておらず通話を開始できない。
class VoiceNotLoggedInException implements Exception {
  const VoiceNotLoggedInException();

  @override
  String toString() => 'VoiceNotLoggedInException';
}

/// カメラ配信の失敗理由。
enum VoiceCameraErrorCode {
  /// 設定ですべてのカメラが無効になっている。
  disabled,

  /// カメラ権限が拒否された。
  permissionDenied,

  /// 利用可能なカメラがない、またはカメラを開けなかった。
  unavailable,

  /// 指定された配信音声デバイスを開けなかった。
  audioUnavailable,

  /// 映像トラックの publish に失敗した。
  publishFailed,

  /// 配信中カメラの切り替えに失敗した。
  switchFailed,
}

/// カメラ配信まわりの例外（通話自体は切断しない）。
class VoiceCameraException implements Exception {
  const VoiceCameraException(this.code, [this.detail]);

  final VoiceCameraErrorCode code;

  /// 診断用の元例外など。UI には出さない。
  final Object? detail;

  @override
  String toString() =>
      'VoiceCameraException(${code.name}'
      '${detail == null ? '' : ': $detail'})';
}

/// 画面共有の失敗理由。
enum VoiceScreenShareErrorCode {
  /// キャンセル通知用（将来、ピッカーがキャンセルを例外で伝える場合に使う）。
  ///
  /// 現状のピッカーはキャンセル時に null を返し、コントローラもこのコードを
  /// 生成しないため未使用。
  cancelled,

  /// 画面キャプチャの権限が拒否された。
  permissionDenied,

  /// 指定された共有元が見つからない、または既に閉じられている。
  sourceNotFound,

  /// 画面共有を開始できなかった（キャプチャ元の列挙失敗・非対応環境など）。
  unavailable,

  /// 映像トラックの publish に失敗した。
  publishFailed,
}

/// 画面共有まわりの例外（通話自体は切断しない）。
class VoiceScreenShareException implements Exception {
  const VoiceScreenShareException(this.code, [this.detail]);

  final VoiceScreenShareErrorCode code;

  /// 診断用の元例外など。UI には出さない。
  final Object? detail;

  @override
  String toString() =>
      'VoiceScreenShareException(${code.name}'
      '${detail == null ? '' : ': $detail'})';
}

/// [error] を [l10n] の文言にする。未知の例外はそのまま文字列化する。
String formatVoiceError(Object error, AppLocalizations l10n) {
  if (error is LivekitTokenException) {
    return switch (error.code) {
      LivekitTokenErrorCode.openIdFailed => l10n.voiceErrorOpenIdFailed,
      LivekitTokenErrorCode.jwtUnavailable => l10n.voiceErrorJwtUnavailable,
      LivekitTokenErrorCode.homeserverUrlMissing =>
        l10n.voiceErrorHomeserverUrlMissing,
      LivekitTokenErrorCode.invalidResponse => l10n.voiceErrorInvalidResponse,
      LivekitTokenErrorCode.requestFailed => l10n.voiceErrorRequestFailed,
      LivekitTokenErrorCode.endpointUnsupported =>
        l10n.voiceErrorEndpointUnsupported,
      LivekitTokenErrorCode.httpError => l10n.voiceErrorHttp(
        error.statusCode ?? 0,
      ),
    };
  }
  if (error is RtcTransportDiscoveryException) {
    return switch (error.code) {
      RtcTransportDiscoveryErrorCode.noLivekitTransport =>
        l10n.voiceErrorNoTransport,
    };
  }
  if (error is NoAudioBackendException) {
    return l10n.voiceErrorNoAudioBackend;
  }
  if (error is VoiceNotLoggedInException) {
    return l10n.voiceErrorNotLoggedIn;
  }
  if (error is VoiceCameraException) {
    return switch (error.code) {
      VoiceCameraErrorCode.disabled => l10n.voiceErrorCameraDisabled,
      VoiceCameraErrorCode.permissionDenied =>
        l10n.voiceErrorCameraPermissionDenied,
      VoiceCameraErrorCode.unavailable => l10n.voiceErrorCameraUnavailable,
      VoiceCameraErrorCode.audioUnavailable =>
        l10n.voiceErrorCameraAudioUnavailable,
      VoiceCameraErrorCode.publishFailed => l10n.voiceErrorCameraPublishFailed,
      VoiceCameraErrorCode.switchFailed => l10n.voiceErrorCameraSwitchFailed,
    };
  }
  if (error is VoiceScreenShareException) {
    return switch (error.code) {
      VoiceScreenShareErrorCode.cancelled =>
        l10n.voiceErrorScreenShareCancelled,
      VoiceScreenShareErrorCode.permissionDenied =>
        l10n.voiceErrorScreenSharePermissionDenied,
      VoiceScreenShareErrorCode.sourceNotFound =>
        l10n.voiceErrorScreenShareSourceNotFound,
      VoiceScreenShareErrorCode.unavailable =>
        l10n.voiceErrorScreenShareUnavailable,
      VoiceScreenShareErrorCode.publishFailed =>
        l10n.voiceErrorScreenSharePublishFailed,
    };
  }
  return error.toString();
}
