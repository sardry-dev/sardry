// ルーム参加失敗の例外をユーザー向け文言へ変換するテスト。

import 'dart:async';
import 'dart:io';
import 'dart:ui' show Locale;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:matrix/matrix.dart';
import 'package:sardry/features/spaces/join_diagnostics.dart';
import 'package:sardry/features/spaces/join_error_format.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

import 'join_room_test_helpers.dart';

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

    test('Matrix エラーコードを保持し本文中の機密を伏せ字化する', () {
      final unauthorized = formatMatrixJoinErrorSummary(
        matrixError(
          'M_UNAUTHORIZED',
          'M_UNAUTHORIZED: denied Authorization: Bearer tok-abc '
              '{"access_token":"tok-def","client_secret":"sec-ghi","other":"ok"}',
        ),
        maxLength: 400,
      );
      expect(unauthorized, startsWith('M_UNAUTHORIZED: denied'));
      expect(unauthorized, isNot(contains('tok-abc')));
      expect(unauthorized, isNot(contains('tok-def')));
      expect(unauthorized, isNot(contains('sec-ghi')));
      expect(unauthorized, contains('Bearer ***'));
      expect(unauthorized, contains('"access_token":"***"'));
      expect(unauthorized, contains('"client_secret":"***"'));
      expect(unauthorized, contains('"other":"ok"'));

      final unable = formatMatrixJoinErrorSummary(
        matrixError(
          'M_UNABLE_TO_AUTHORISE_JOIN',
          'M_UNABLE_TO_AUTHORISE_JOIN: no origin access_token=secret',
        ),
      );
      expect(unable, startsWith('M_UNABLE_TO_AUTHORISE_JOIN: no origin'));
      expect(unable, isNot(contains('secret')));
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

  group('診断ログのサニタイズ', () {
    test('sanitizeDiagnosticValue は引用符・JSON・接頭辞付きキーを伏せ字化する', () {
      const token = 'tok-SECRET-123';
      const secret = 'sec-456';
      const apiKey = 'key-789';
      final inputs = <String>[
        'Authorization: Bearer $token',
        '"Authorization": "Bearer $token"',
        '{"access_token":"$token","client_secret":"$secret","other":"ok"}',
        "'auth_token': '$token'",
        'client_secret=$secret',
        'auth_token=$token',
        'my_api_key=$apiKey',
        'device_password=pw-1 signing_key=sk-1 x-auth: xa-1 proxy_auth: pa-1',
      ];
      for (final input in inputs) {
        final sanitized = sanitizeDiagnosticValue(input);
        for (final secretValue in [
          token,
          secret,
          apiKey,
          'pw-1',
          'sk-1',
          'xa-1',
          'pa-1',
        ]) {
          expect(sanitized, isNot(contains(secretValue)), reason: input);
        }
        expect(sanitized, contains('***'), reason: input);
      }
      final json = sanitizeDiagnosticValue(
        '{"access_token":"$token","client_secret":"$secret","other":"ok"}',
      );
      expect(json, contains('"access_token":"***"'));
      expect(json, contains('"client_secret":"***"'));
      expect(json, contains('"other":"ok"'));
      final quoted = sanitizeDiagnosticValue('Authorization: Bearer $token');
      expect(quoted, contains('Bearer ***'));
      const matrixErrors =
          'M_UNAUTHORIZED: nope M_UNABLE_TO_AUTHORISE_JOIN: no origin '
          'M_THREEPID_AUTH_FAILED: failed authorise unauthorized';
      expect(sanitizeDiagnosticValue(matrixErrors), matrixErrors);
    });

    test('機密キーはセグメント単位で判定し誤マスクしない', () {
      const safeInputs = <String>[
        'keyboard: foo',
        'monkey: foo',
        'author: foo',
        'unauthorized: foo',
        'authorise: foo',
        'secretary: foo',
        'tokenizer: foo',
        'M_UNAUTHORIZED: nope',
        'M_UNABLE_TO_AUTHORISE_JOIN: no origin',
        'M_THREEPID_AUTH_FAILED: failed',
        'm_threepid_auth_failed: failed',
      ];
      for (final input in safeInputs) {
        expect(sanitizeDiagnosticValue(input), input, reason: input);
      }
      const sensitiveInputs = <(String, String)>[
        ('primary_key=pk-1', 'pk-1'),
        ('signing_key=sk-1', 'sk-1'),
        ('my_api_key=ak-1', 'ak-1'),
        ('accessToken=at-1', 'at-1'),
        ('x-auth: xa-1', 'xa-1'),
        ('client_secret=cs-1', 'cs-1'),
        ('credentials=cred-1', 'cred-1'),
        ('tokens=tok-1', 'tok-1'),
        ('oauth=oa-1', 'oa-1'),
        ('Authorization: auth-1', 'auth-1'),
      ];
      for (final (input, secret) in sensitiveInputs) {
        final sanitized = sanitizeDiagnosticValue(input);
        expect(sanitized, isNot(contains(secret)), reason: input);
        expect(sanitized, contains('***'), reason: input);
      }
      final uri = Uri.parse(
        'https://hs.example.org/_matrix/client/v3/join/!room:example.org'
        '?author=alice&keyboard=foo&client_secret=secret&via=hs.example.org',
      );
      expect(
        sanitizeDiagnosticUri(uri),
        '/_matrix/client/v3/join/!room:example.org'
        '?author=alice&keyboard=foo&via=hs.example.org',
      );
    });

    test('非クォート値の末尾デリミタと Basic 認証を保持しつつマスクする', () {
      expect(sanitizeDiagnosticValue('token=abc}'), 'token=***}');
      expect(sanitizeDiagnosticValue('token=abc]'), 'token=***]');
      expect(sanitizeDiagnosticValue('token=abc)'), 'token=***)');
      expect(
        sanitizeDiagnosticValue('token=abc,other=ok'),
        'token=***,other=ok',
      );
      expect(
        sanitizeDiagnosticValue('Authorization: Basic dXNlcjpwYXNz'),
        'Authorization: ***',
      );
      expect(
        sanitizeDiagnosticValue('Authorization: Basic dXNlcjpwYXNz=='),
        'Authorization: ***',
      );
      expect(
        sanitizeDiagnosticValue('token=abc=def&via=hs'),
        'token=***&via=hs',
      );
    });

    test('等号始まりの値と入れ子のエスケープ引用符もマスクする', () {
      expect(sanitizeDiagnosticValue('token==abc'), 'token=***');
      expect(sanitizeDiagnosticValue('password==secret'), 'password=***');
      final nested = sanitizeDiagnosticValue('"note": "password=\\"secret\\""');
      expect(nested, isNot(contains('secret')));
      expect(nested, contains('password=***'));
      expect(nested, '"note": "password=***"');
    });

    test('エスケープ引用符・クォート内スペース・URL クエリを正しくマスクする', () {
      expect(
        sanitizeDiagnosticValue('"password": "my \\"secret\\" value"'),
        '"password": "***"',
      );
      expect(
        sanitizeDiagnosticValue('"Authorization": "Bearer syt_123"'),
        '"Authorization": "Bearer ***"',
      );
      expect(sanitizeDiagnosticValue('password="my secret"'), 'password="***"');
      expect(
        sanitizeDiagnosticValue("'password': \"my secret\""),
        "'password': \"***\"",
      );
      expect(
        sanitizeDiagnosticValue('"password": \'my secret\''),
        '"password": \'***\'',
      );
      expect(
        sanitizeDiagnosticValue('{"token":"abc","other":"ok"}'),
        '{"token":"***","other":"ok"}',
      );
      expect(
        sanitizeDiagnosticValue('https://x/y?client_secret=abc&via=hs'),
        'https://x/y?client_secret=***&via=hs',
      );
      expect(sanitizeDiagnosticValue('x=password=secret'), 'x=password=***');
      expect(
        sanitizeDiagnosticValue('"note": "password=secret"'),
        '"note": "password=***"',
      );
    });

    test('引用符・括弧・区切り始まりや Bearer 引用符の機密値を漏らさずマスクする', () {
      final cases = <(String, String, String)>[
        ('token=<secret>', 'token=***', 'secret'),
        ('password="secret', 'password=***', 'secret'),
        ('{"token":["secret"]}', '{"token":***}', 'secret'),
        ('token=&secret', 'token=***', 'secret'),
        (
          '"note": "password=\\"my secret\\""',
          '"note": "password=***"',
          'secret',
        ),
        (
          'Authorization: Bearer "syt_123"',
          'Authorization: Bearer ***',
          'syt_123',
        ),
        ('Bearer "syt_123"', 'Bearer ***', 'syt_123'),
        ('Bearer \\"syt_123\\"', 'Bearer ***', 'syt_123'),
      ];
      for (final (input, expected, secret) in cases) {
        final sanitized = sanitizeDiagnosticValue(input);
        expect(sanitized, isNot(contains(secret)), reason: input);
        expect(sanitized, contains('***'), reason: input);
        expect(sanitized, expected, reason: input);
      }
    });

    test('バックスラッシュ・閉じ括弧・二重エスケープ・単独 Bearer の機密も漏らさない', () {
      final cases = <(String, String, String)>[
        (r'token=\\secret', 'token=***', 'secret'),
        (r'token=\&secret', 'token=***', 'secret'),
        (r'token=abc\secret', 'token=***', 'secret'),
        (r'token=\<secret>', 'token=***>', 'secret'),
        (r'token=\\"secret\\"', 'token=***', 'secret'),
        (
          r'"note": "password=\\"my secret\\""',
          '"note": "password=***"',
          'my secret',
        ),
        (r'token=)secret', 'token=***', 'secret'),
        (r'token=}secret', 'token=***', 'secret'),
        (r'token=<secret>tail', 'token=***', 'secret'),
        (r'token=[a][secret]', 'token=***', 'secret'),
        ("Bearer 'syt_123'", 'Bearer ***', 'syt_123'),
        ('Bearer "syt_123', 'Bearer ***', 'syt_123'),
        ('Bearer "syt_123"secret', 'Bearer ***', 'secret'),
        ("Bearer 'syt_123", 'Bearer ***', 'syt_123'),
      ];
      for (final (input, expected, secret) in cases) {
        final sanitized = sanitizeDiagnosticValue(input);
        expect(sanitized, isNot(contains(secret)), reason: input);
        expect(sanitized, expected, reason: input);
      }
      expect(sanitizeDiagnosticValue('Bearer ***'), 'Bearer ***');
    });

    test('長大・敵対的入力でもマスキングが線形時間で完了する', () {
      final inputs = <String>['a' * 20000, '"${'a' * 20000}', 'a=' * 5000];
      for (final input in inputs) {
        final stopwatch = Stopwatch()..start();
        final sanitized = sanitizeDiagnosticValue(input);
        stopwatch.stop();
        expect(
          stopwatch.elapsed,
          lessThan(const Duration(seconds: 2)),
          reason: 'len=${input.length}',
        );
        expect(sanitized, isNotEmpty);
      }
    });

    test('formatJoinErrorDetail は非 MatrixException の type と message を含める', () {
      final state = formatJoinErrorDetail(StateError('sync failed'));
      expect(state, contains('type=StateError'));
      expect(state, contains('message='));
      expect(state, contains('sync failed'));
      final sanitized = formatJoinErrorDetail(
        StateError('failed client_secret=secret123\nsecond'),
      );
      expect(sanitized.contains('\n'), isFalse);
      expect(sanitized.contains('\r'), isFalse);
      expect(sanitized, isNot(contains('secret123')));
      expect(sanitized, contains('client_secret=***'));
      expect(sanitized, contains('second'));
      expect(formatJoinErrorDetail(EmptyToString()), 'type=EmptyToString');
      expect(
        formatJoinErrorDetail(WhitespaceToString()),
        'type=WhitespaceToString',
      );
      expect(
        formatJoinErrorDetail(ControlOnlyToString()),
        'type=ControlOnlyToString',
      );
      final long = formatJoinErrorDetail(LongToString());
      expect(long, startsWith('type=LongToString message='));
      expect(long.contains('\n'), isFalse);
      expect(long.contains('\r'), isFalse);
      expect(long.length, lessThanOrEqualTo(maxDiagnosticLineLength));
      expect(long, contains('...'));
      final throwing = formatJoinErrorDetail(ThrowingToString());
      expect(throwing, 'type=ThrowingToString');
    });

    test('sanitizeDiagnosticUri は複数 via を保持し機密クエリを除去する', () {
      final uri = Uri.parse(
        'https://hs.example.org/_matrix/client/v3/join/!room:example.org'
        '?via=a.example.org&access_token=secret&Via=b.example.org'
        '&TOKEN=x&secret=y&Password=z&server_name=hs.example.org',
      );
      expect(
        sanitizeDiagnosticUri(uri),
        '/_matrix/client/v3/join/!room:example.org'
        '?via=a.example.org&Via=b.example.org&server_name=hs.example.org',
      );
    });

    test('sanitizeDiagnosticUri は userInfo・fragment・機密キーの揺れを除去する', () {
      final uri = Uri.parse(
        'https://user:pass@hs.example.org:8448/_matrix/client/v3/join/'
        '!room:example.org?api_key=k1&Api-Key=k2&apikey=k3&auth=a1'
        '&Authorization=a2&x-api-key=k4&TOKEN=t1&secret=s1&password=p1'
        '&via=hs.example.org&via=b.example.org#access_token=frag',
      );
      final sanitized = sanitizeDiagnosticUri(uri);
      expect(
        sanitized,
        '/_matrix/client/v3/join/!room:example.org'
        '?via=hs.example.org&via=b.example.org',
      );
      expect(sanitized, isNot(contains('user')));
      expect(sanitized, isNot(contains('pass')));
      expect(sanitized, isNot(contains('frag')));
      expect(sanitized, isNot(contains('api')));
      expect(sanitized, isNot(contains('#')));
    });

    test('sanitizeDiagnosticUri はパーセントエンコードされたキーと不正なパーセントを扱う', () {
      final encoded = Uri.parse(
        'https://hs.example.org/_matrix/client/v3/join/!room:example.org'
        '?%61ccess_token=secret&%74oken=x&via=hs.example.org',
      );
      expect(
        sanitizeDiagnosticUri(encoded),
        '/_matrix/client/v3/join/!room:example.org?via=hs.example.org',
      );
      final invalid = RawUri(
        path: '/_matrix/client/v3/join/!room:example.org',
        query: '%zz=1&via=hs.example.org',
      );
      expect(
        sanitizeDiagnosticUri(invalid),
        '/_matrix/client/v3/join/!room:example.org?%zz=1&via=hs.example.org',
      );
    });

    test('sanitizeDiagnosticUri の出力は 1 行で上限内に収まる', () {
      final uri = Uri.parse(
        'https://hs.example.org/_matrix/client/v3/join/${'a' * 1000}'
        '?via=${'b' * 1000}&token=secret',
      );
      final sanitized = sanitizeDiagnosticUri(uri);
      expect(sanitized.contains('\n'), isFalse);
      expect(sanitized.contains('\r'), isFalse);
      expect(sanitized.length, lessThanOrEqualTo(maxDiagnosticUriLength));
      expect(sanitized, isNot(contains('secret')));
    });

    test('formatJoinErrorDetail は raw とネスト内の機密キーを除外する', () {
      final error = MatrixException.fromJson({
        'errcode': 'M_FORBIDDEN',
        'error': 'denied',
        'access_token': 'tok-1',
        'api_key': 'key-1',
        'auth': 'auth-1',
        'session': 'sess-1',
        'nested': {
          'password': 'pw-1',
          'Authorization': 'Bearer nested-token',
          'safe': 'visible',
          'list': [
            {'token': 'tok-2', 'name': 'list-visible'},
          ],
        },
      });
      final detail = formatJoinErrorDetail(error);
      expect(detail, contains('errcode=M_FORBIDDEN'));
      expect(detail, contains('session=sess-1'));
      expect(detail, contains('visible'));
      expect(detail, contains('list-visible'));
      expect(detail, isNot(contains('access_token')));
      expect(detail, isNot(contains('api_key')));
      expect(detail, isNot(contains('tok-1')));
      expect(detail, isNot(contains('key-1')));
      expect(detail, isNot(contains('auth-1')));
      expect(detail, isNot(contains('pw-1')));
      expect(detail, isNot(contains('nested-token')));
      expect(detail, isNot(contains('tok-2')));
    });

    test('formatJoinErrorDetail は改行・制御文字・長大値を 1 行・上限内に抑える', () {
      final error = MatrixException.fromJson({
        'errcode': 'M_BAD\nSTATE',
        'error':
            'line1\nline2\r\tcontrol access_token=secret123 '
            'api_key=k1 ${'x' * 500}',
        'huge_key\nname': 'value\nwith\rbreaks',
        'long_value': 'y' * 2000,
        'list': [for (var i = 0; i < 30; i++) 'item$i'],
      });
      final detail = formatJoinErrorDetail(error);
      expect(detail.contains('\n'), isFalse);
      expect(detail.contains('\r'), isFalse);
      expect(detail.contains('\t'), isFalse);
      expect(detail.length, lessThanOrEqualTo(maxDiagnosticLineLength));
      expect(detail, isNot(contains('secret123')));
      expect(detail, isNot(contains('k1')));
      expect(detail, isNot(contains('x' * 300)));
      expect(detail, isNot(contains('y' * 300)));
    });

    test('formatDiagnosticLogLine は上限を超えず詳細を優先して残す', () {
      final context = 'context=${'c' * 3000}';
      final detail = 'errcode=M_FORBIDDEN error=${'e' * 3000}';
      final line = formatDiagnosticLogLine(
        '失敗:',
        context: context,
        detail: detail,
      );
      expect(line.length, lessThanOrEqualTo(maxDiagnosticLineLength));
      expect(line, startsWith('失敗: '));
      expect(line, contains('detail=errcode=M_FORBIDDEN'));
      expect(line, contains('...'));

      final detailOnly = formatDiagnosticLogLine('失敗:', detail: detail);
      expect(detailOnly.length, lessThanOrEqualTo(maxDiagnosticLineLength));
      expect(detailOnly, contains('detail=errcode=M_FORBIDDEN'));

      expect(
        formatDiagnosticLogLine('x' * 3000).length,
        lessThanOrEqualTo(maxDiagnosticLineLength),
      );
    });

    test('formatJoinAttemptLog は改行注入と長大値を 1 行・上限内に抑える', () {
      final log = formatJoinAttemptLog(
        roomId: '!room\n:example.org',
        roomIdHasDomain: true,
        canonicalAlias: '#general\r:example.org',
        localMembership: 'join\n',
        homeserver: 'https://hs.example.org\n',
        rawVia: ['hs\n.example.org', 'b' * 1000],
        resolvedVia: [for (var i = 0; i < 20; i++) 'v$i'],
        viaSource: JoinViaSource.spaceChild,
        parentSpaceId: '!sub\n:example.org',
        parentSpaceJoined: false,
        parentRawVia: ['sub\r.example.org'],
        parentResolvedVia: ['sub\n.example.org'],
        parentViaSource: JoinViaSource.spaceChild,
      );
      expect(log.contains('\n'), isFalse);
      expect(log.contains('\r'), isFalse);
      expect(log.length, lessThanOrEqualTo(maxDiagnosticLineLength));
      expect(log, contains('roomId=!room :example.org'));
      expect(log, contains('canonicalAlias=#general :example.org'));
      expect(log, contains('parentSpaceId=!sub :example.org'));
      expect(log, isNot(contains('b' * 300)));
      expect(log, contains('...'));
    });
  });
}
