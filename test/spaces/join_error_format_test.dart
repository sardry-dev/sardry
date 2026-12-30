// ルーム参加失敗の例外をユーザー向け文言へ変換するテスト。

import 'dart:async';
import 'dart:io';
import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';
import 'package:sardry/features/spaces/join_error_format.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));

  MatrixException matrixError(
    String errcode,
    String error, {
    int? retryAfterMs,
    int? statusCode,
  }) {
    final raw = <String, Object?>{'errcode': errcode, 'error': error};
    if (retryAfterMs != null) raw['retry_after_ms'] = retryAfterMs;
    final exception = MatrixException.fromJson(raw);
    if (statusCode != null) {
      exception.response = http.Response('{}', statusCode);
    }
    return exception;
  }

  group('formatMatrixJoinErrorSummary', () {
    test('二重プレフィックスを 1 重に正規化する', () {
      final error = matrixError(
        'M_BAD_JSON',
        'M_BAD_JSON: M_BAD_JSON: Event does not have an origin server name.',
      );
      expect(
        formatMatrixJoinErrorSummary(error),
        'M_BAD_JSON: Event does not have an origin server name.',
      );
    });

    test('大文字小文字やコロン前後の空白揺れを吸収する', () {
      expect(
        formatMatrixJoinErrorSummary(
          matrixError('M_BAD_JSON', 'm_bad_json: detail'),
        ),
        'M_BAD_JSON: detail',
      );
      expect(
        formatMatrixJoinErrorSummary(
          matrixError('M_BAD_JSON', 'M_BAD_JSON:M_BAD_JSON: detail'),
        ),
        'M_BAD_JSON: detail',
      );
      expect(
        formatMatrixJoinErrorSummary(
          matrixError('M_BAD_JSON', 'M_BAD_JSON:   M_BAD_JSON: detail'),
        ),
        'M_BAD_JSON: detail',
      );
      expect(
        formatMatrixJoinErrorSummary(
          matrixError('M_BAD_JSON', 'm_bad_json :  m_bad_json :  detail'),
        ),
        'M_BAD_JSON: detail',
      );
    });

    test('errcode の正規表現メタ文字をそのまま扱う', () {
      expect(
        formatMatrixJoinErrorSummary(
          matrixError('M_BAD.JSON', 'm_bad.json: detail'),
        ),
        'M_BAD.JSON: detail',
      );
      expect(
        formatMatrixJoinErrorSummary(
          matrixError('M_BAD.JSON', 'M_BADXJSON: detail'),
        ),
        'M_BAD.JSON: M_BADXJSON: detail',
      );
    });

    test('プレフィックスのみ・空・空白のみ・Unknown error なら errcode のみ', () {
      expect(
        formatMatrixJoinErrorSummary(matrixError('M_BAD_JSON', 'M_BAD_JSON:')),
        'M_BAD_JSON',
      );
      expect(
        formatMatrixJoinErrorSummary(
          matrixError('M_BAD_JSON', 'M_BAD_JSON:   '),
        ),
        'M_BAD_JSON',
      );
      expect(
        formatMatrixJoinErrorSummary(
          matrixError('M_BAD_JSON', 'M_BAD_JSON: M_BAD_JSON: '),
        ),
        'M_BAD_JSON',
      );
      expect(
        formatMatrixJoinErrorSummary(
          matrixError('M_BAD_JSON', 'M_BAD_JSON: Unknown error'),
        ),
        'M_BAD_JSON',
      );
      expect(
        formatMatrixJoinErrorSummary(matrixError('M_FORBIDDEN', '')),
        'M_FORBIDDEN',
      );
      expect(
        formatMatrixJoinErrorSummary(matrixError('M_FORBIDDEN', '   ')),
        'M_FORBIDDEN',
      );
      expect(
        formatMatrixJoinErrorSummary(
          matrixError('M_FORBIDDEN', 'Unknown error'),
        ),
        'M_FORBIDDEN',
      );
      expect(
        formatMatrixJoinErrorSummary(
          matrixError('M_FORBIDDEN', 'unknown ERROR'),
        ),
        'M_FORBIDDEN',
      );
      expect(
        formatMatrixJoinErrorSummary(
          matrixError('M_FORBIDDEN', 'M_FORBIDDEN: unknown ERROR'),
        ),
        'M_FORBIDDEN',
      );
    });

    test('空 errcode ではメッセージのみを返す', () {
      expect(formatMatrixJoinErrorSummary(matrixError('', 'boom')), 'boom');
      expect(formatMatrixJoinErrorSummary(matrixError('', '')), '');
    });

    test('機密を伏せ字化し 1 行・長さ上限に収める', () {
      final error = matrixError(
        'M_BAD_JSON',
        'M_BAD_JSON: line1\nline2 access_token=secret-value ${'x' * 200}',
      );
      final summary = formatMatrixJoinErrorSummary(error, maxLength: 60);
      expect(summary.contains('\n'), isFalse);
      expect(summary, isNot(contains('secret-value')));
      expect(summary, contains('access_token=***'));
      expect(summary.length, lessThanOrEqualTo(60));
      expect(summary, contains('...'));
    });
  });

  group('formatJoinRoomError', () {
    test('M_LIMIT_EXCEEDED は待ち秒数を切り上げて表示する', () {
      expect(
        formatJoinRoomError(
          matrixError('M_LIMIT_EXCEEDED', 'Too Many Requests', retryAfterMs: 1),
          l10n,
        ),
        l10n.spacesJoinErrorRateLimitedSeconds(1),
      );
      expect(
        formatJoinRoomError(
          matrixError(
            'M_LIMIT_EXCEEDED',
            'Too Many Requests',
            retryAfterMs: 1500,
          ),
          l10n,
        ),
        l10n.spacesJoinErrorRateLimitedSeconds(2),
      );
    });

    test('retryAfterMs の境界値（1/1000/1001ms）を切り上げる', () {
      expect(
        formatJoinRoomError(
          matrixError('M_LIMIT_EXCEEDED', 'Too Many Requests', retryAfterMs: 1),
          l10n,
        ),
        l10n.spacesJoinErrorRateLimitedSeconds(1),
      );
      expect(
        formatJoinRoomError(
          matrixError(
            'M_LIMIT_EXCEEDED',
            'Too Many Requests',
            retryAfterMs: 1000,
          ),
          l10n,
        ),
        l10n.spacesJoinErrorRateLimitedSeconds(1),
      );
      expect(
        formatJoinRoomError(
          matrixError(
            'M_LIMIT_EXCEEDED',
            'Too Many Requests',
            retryAfterMs: 1001,
          ),
          l10n,
        ),
        l10n.spacesJoinErrorRateLimitedSeconds(2),
      );
    });

    test('M_LIMIT_EXCEEDED は待ち秒数を 1〜3600 秒にクランプする', () {
      expect(
        formatJoinRoomError(
          matrixError(
            'M_LIMIT_EXCEEDED',
            'Too Many Requests',
            retryAfterMs: 999999999,
          ),
          l10n,
        ),
        l10n.spacesJoinErrorRateLimitedSeconds(3600),
      );
      expect(
        formatJoinRoomError(
          matrixError(
            'M_LIMIT_EXCEEDED',
            'Too Many Requests',
            retryAfterMs: 0x7fffffffffffffff,
          ),
          l10n,
        ),
        l10n.spacesJoinErrorRateLimitedSeconds(3600),
      );
    });

    test('M_LIMIT_EXCEEDED で retry_after_ms が無い・0 以下なら秒数なし', () {
      expect(
        formatJoinRoomError(
          matrixError('M_LIMIT_EXCEEDED', 'Too Many Requests'),
          l10n,
        ),
        l10n.spacesJoinErrorRateLimited,
      );
      expect(
        formatJoinRoomError(
          matrixError('M_LIMIT_EXCEEDED', 'Too Many Requests', retryAfterMs: 0),
          l10n,
        ),
        l10n.spacesJoinErrorRateLimited,
      );
      expect(
        formatJoinRoomError(
          matrixError(
            'M_LIMIT_EXCEEDED',
            'Too Many Requests',
            retryAfterMs: -100,
          ),
          l10n,
        ),
        l10n.spacesJoinErrorRateLimited,
      );
    });

    test('HTTP 429 は errcode が別でもレート制限として扱う', () {
      expect(
        formatJoinRoomError(
          matrixError('M_UNKNOWN', 'slow down', statusCode: 429),
          l10n,
        ),
        l10n.spacesJoinErrorRateLimited,
      );
      expect(
        formatJoinRoomError(
          matrixError(
            'M_UNKNOWN',
            'slow down',
            retryAfterMs: 2500,
            statusCode: 429,
          ),
          l10n,
        ),
        l10n.spacesJoinErrorRateLimitedSeconds(3),
      );
      expect(
        formatJoinRoomError(
          matrixError('M_FORBIDDEN', 'slow down', statusCode: 429),
          l10n,
        ),
        l10n.spacesJoinErrorRateLimited,
      );
      expect(
        formatJoinRoomError(
          matrixError(
            'M_FORBIDDEN',
            'slow down',
            retryAfterMs: 1001,
            statusCode: 429,
          ),
          l10n,
        ),
        l10n.spacesJoinErrorRateLimitedSeconds(2),
      );
    });

    test('M_FORBIDDEN は権限エラーを表示する', () {
      expect(
        formatJoinRoomError(matrixError('M_FORBIDDEN', 'not allowed'), l10n),
        l10n.spacesJoinErrorForbidden,
      );
    });

    test('M_NOT_FOUND はルーム未検出を表示する', () {
      expect(
        formatJoinRoomError(matrixError('M_NOT_FOUND', 'not found'), l10n),
        l10n.spacesJoinErrorNotFound,
      );
    });

    test('Room バージョン非対応のエラーコードは専用文言を表示する', () {
      expect(
        formatJoinRoomError(
          matrixError('M_UNSUPPORTED_ROOM_VERSION', 'unsupported'),
          l10n,
        ),
        l10n.spacesJoinErrorUnsupportedRoomVersion,
      );
      expect(
        formatJoinRoomError(
          matrixError('M_INCOMPATIBLE_ROOM_VERSION', 'incompatible'),
          l10n,
        ),
        l10n.spacesJoinErrorUnsupportedRoomVersion,
      );
    });

    test('M_BAD_JSON 系と M_UNABLE_TO_AUTHORISE_JOIN は互換エラー文言を表示する', () {
      final badJson = matrixError(
        'M_BAD_JSON',
        'M_BAD_JSON: Event does not have an origin server name.',
      );
      expect(
        formatJoinRoomError(badJson, l10n),
        l10n.spacesJoinErrorServerCompat(
          'M_BAD_JSON: Event does not have an origin server name.',
        ),
      );
      for (final errcode in [
        'M_NOT_JSON',
        'M_BAD_STATE',
        'M_INVALID_ROOM_STATE',
        'M_SERVER_NOT_TRUSTED',
      ]) {
        final error = matrixError(errcode, 'detail');
        expect(
          formatJoinRoomError(error, l10n),
          l10n.spacesJoinErrorServerCompat(formatMatrixJoinErrorSummary(error)),
        );
      }
      final unable = matrixError('M_UNABLE_TO_AUTHORISE_JOIN', 'no origin');
      expect(
        formatJoinRoomError(unable, l10n),
        l10n.spacesJoinErrorServerCompat(
          'M_UNABLE_TO_AUTHORISE_JOIN: no origin',
        ),
      );
    });

    test('M_BAD_JSON の詳細は機密マスキングと長さ制限を経て表示される', () {
      final error = matrixError(
        'M_BAD_JSON',
        'line1\naccess_token=secret-value ${'x' * 500}',
      );
      final message = formatJoinRoomError(error, l10n);
      expect(message.contains('\n'), isFalse);
      expect(message, isNot(contains('secret-value')));
      expect(
        message,
        l10n.spacesJoinErrorServerCompat(formatMatrixJoinErrorSummary(error)),
      );
    });

    test('その他の MatrixException は理由付き文言を表示する', () {
      final error = matrixError('M_UNKNOWN', 'boom');
      expect(
        formatJoinRoomError(error, l10n),
        l10n.spacesJoinErrorWithReason('M_UNKNOWN: boom'),
      );
      final unknownMessage = matrixError('M_UNKNOWN', 'Unknown error');
      expect(
        formatJoinRoomError(unknownMessage, l10n),
        l10n.spacesJoinErrorWithReason('M_UNKNOWN'),
      );
    });

    test('要約が空になる MatrixException は既定の失敗文言を表示する', () {
      expect(
        formatJoinRoomError(matrixError('', ''), l10n),
        l10n.shellJoinRoomFailed,
      );
    });

    test('通信系の例外はネットワーク文言を表示する', () {
      expect(
        formatJoinRoomError(const SocketException('offline'), l10n),
        l10n.spacesJoinErrorNetwork,
      );
      expect(
        formatJoinRoomError(TimeoutException('timeout'), l10n),
        l10n.spacesJoinErrorNetwork,
      );
      expect(
        formatJoinRoomError(http.ClientException('connection failed'), l10n),
        l10n.spacesJoinErrorNetwork,
      );
    });

    test('未知の例外は既定の失敗文言を表示する', () {
      expect(
        formatJoinRoomError(Exception('unknown'), l10n),
        l10n.shellJoinRoomFailed,
      );
      expect(
        formatJoinRoomError(StateError('unexpected'), l10n),
        l10n.shellJoinRoomFailed,
      );
    });
  });
}
