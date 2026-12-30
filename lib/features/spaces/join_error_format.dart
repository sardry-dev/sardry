// ルーム参加失敗の例外を、ユーザー向けのローカライズ済み文言へ変換する。

import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';

import '../../l10n/generated/app_localizations.dart';
import 'join_diagnostics.dart';

/// [MatrixException] のエラーコードとメッセージを 1 行の要約へ整形する。
///
/// `errorMessage` 先頭に `errcode: ` が重複していれば 1 重に正規化し、
/// メッセージが空・`Unknown error` ならエラーコードだけを返す。
String formatMatrixJoinErrorSummary(
  MatrixException error, {
  int maxLength = 120,
}) {
  final errcode = error.errcode.trim();
  var message = error.errorMessage.trim();
  if (errcode.isNotEmpty) {
    final prefix = RegExp(
      '^${RegExp.escape(errcode)}\\s*:\\s*',
      caseSensitive: false,
    );
    while (message.isNotEmpty) {
      final match = prefix.firstMatch(message);
      if (match == null) break;
      message = message.substring(match.end).trim();
    }
  }
  if (message.isEmpty || message.toLowerCase() == 'unknown error') {
    return sanitizeDiagnosticValue(errcode, maxLength: maxLength);
  }
  final combined = errcode.isEmpty ? message : '$errcode: $message';
  return sanitizeDiagnosticValue(combined, maxLength: maxLength);
}

/// ルーム参加時の [error] を [l10n] のユーザー向け文言へ変換する。
String formatJoinRoomError(Object error, AppLocalizations l10n) {
  if (error is MatrixException) {
    if (error.error == MatrixError.M_LIMIT_EXCEEDED ||
        error.response?.statusCode == 429) {
      final retryAfterMs = error.retryAfterMs;
      if (retryAfterMs != null && retryAfterMs > 0) {
        final seconds = ((retryAfterMs - 1) ~/ 1000 + 1).clamp(1, 3600).toInt();
        return l10n.spacesJoinErrorRateLimitedSeconds(seconds);
      }
      return l10n.spacesJoinErrorRateLimited;
    }
    switch (error.error) {
      case MatrixError.M_FORBIDDEN:
        return l10n.spacesJoinErrorForbidden;
      case MatrixError.M_NOT_FOUND:
        return l10n.spacesJoinErrorNotFound;
      case MatrixError.M_UNSUPPORTED_ROOM_VERSION:
      case MatrixError.M_INCOMPATIBLE_ROOM_VERSION:
        return l10n.spacesJoinErrorUnsupportedRoomVersion;
      case MatrixError.M_BAD_JSON:
      case MatrixError.M_NOT_JSON:
      case MatrixError.M_BAD_STATE:
      case MatrixError.M_INVALID_ROOM_STATE:
      case MatrixError.M_SERVER_NOT_TRUSTED:
        return l10n.spacesJoinErrorServerCompat(
          formatMatrixJoinErrorSummary(error),
        );
      default:
        break;
    }
    if (error.errcode == 'M_UNABLE_TO_AUTHORISE_JOIN') {
      return l10n.spacesJoinErrorServerCompat(
        formatMatrixJoinErrorSummary(error),
      );
    }
    final summary = formatMatrixJoinErrorSummary(error);
    if (summary.isNotEmpty) {
      return l10n.spacesJoinErrorWithReason(summary);
    }
    return l10n.shellJoinRoomFailed;
  }
  if (error is SocketException ||
      error is TimeoutException ||
      error is http.ClientException) {
    return l10n.spacesJoinErrorNetwork;
  }
  return l10n.shellJoinRoomFailed;
}
