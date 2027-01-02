import 'dart:io' show Platform;

import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:logger/logger.dart' as pkg_logger;
import 'package:meta/meta.dart';

import '../../../core/logging.dart';

/// 環境変数 `SARDRY_WEBRTC_LOG` でネイティブログが明示設定されているか。
@visibleForTesting
bool isWhipNativeLogConfigured({Map<String, String>? environment}) {
  final env = environment ?? Platform.environment;
  final severity = env['SARDRY_WEBRTC_LOG'];
  return severity != null && severity.isNotEmpty;
}

/// libwebrtc のネイティブログをアプリのログへ送る。
///
/// `SARDRY_WEBRTC_LOG` を `verbose|info|warning|error` のいずれかに設定したときだけ
/// 有効にする。`Helper.setLogger` は未初期化の WebRTC を既定オプションで
/// 初期化してしまうため、初期化済みのときだけ呼ぶ。
void enableWhipNativeLogs({Map<String, String>? environment}) {
  final env = environment ?? Platform.environment;
  if (!isWhipNativeLogConfigured(environment: env)) return;
  if (!rtc.WebRTC.initialized) return;
  final severity = env['SARDRY_WEBRTC_LOG']!;
  rtc.Helper.setLogger(pkg_logger.Logger(output: _WebrtcLogOutput()), severity);
}

/// エンコード済みリレーのパススルーエンコーダーを切り替える。
///
/// libwebrtc のプロセスグローバルなスイッチを操作するため、通常の H.264 配信へ
/// 影響しないよう WHIP パススルー共有の開始・終了で切り替える。
Future<bool> setWhipPassthroughEnabled(bool enabled) async {
  try {
    if (!await rtc.EncodedRelay.isSupported()) return false;
    await rtc.EncodedRelay.setPassthroughEnabled(enabled);
    return true;
  } on Object catch (_) {
    return false;
  }
}

/// flutter_webrtc が要求する package:logger の出力先を、アプリのロガーへ橋渡しする。
class _WebrtcLogOutput extends pkg_logger.LogOutput {
  _WebrtcLogOutput();

  @override
  void output(pkg_logger.OutputEvent event) {
    for (final line in event.lines) {
      log('webrtc').info(line);
    }
  }
}
