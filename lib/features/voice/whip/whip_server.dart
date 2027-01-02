// WHIP の HTTP サーバー。
//
// 127.0.0.1 だけで待ち受け、OBS から届く SDP オファーをセッションへ渡す。
// 待受けは、通話中に画面共有ピッカーの WHIP タブを開いている間だけ行う。
// トークンとセッション ID はログへ記録しない。

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../../core/logging.dart';
import 'whip_models.dart';
import 'whip_sdp.dart';

/// リクエストボディの上限 (64 KiB)。SDP オファーはこれを越えない。
const int kWhipMaxBodyBytes = 64 * 1024;

const Duration _kWhipBodyTimeout = Duration(seconds: 5);
const Duration _kWhipSessionCreateTimeout = Duration(seconds: 10);
const Duration _kWhipRequestTimeout = Duration(seconds: 15);
const int _kWhipMaxConcurrentRequests = 16;

/// セッションの作成を担う口。実装は flutter-webrtc のピア接続と
/// エンコード済みリレーを使う。
abstract interface class WhipSessionFactory {
  /// SDP オファーからセッションを作る。オファーが不正なら
  /// [FormatException] を投げる。
  Future<WhipServerSession> create(String offerSdp);
}

/// 作られたセッション。SDP アンサーと、終了を待つ Future を公開する。
abstract interface class WhipServerSession {
  /// SDP アンサー。
  String get answerSdp;

  /// セッションが終わるまで待つ。OBS の DELETE か接続断で終わる。
  Future<void> get done;

  /// セッションを閉じる。二重に閉じても例外は投げない。
  Future<void> close();
}

/// 既定ポートが他のサービスに使われている。
class WhipPortInUseException implements Exception {
  const WhipPortInUseException(this.port);

  final int port;

  @override
  String toString() => 'WHIP のポート $port はすでに使われています';
}

/// OBS を受け付ける WHIP のエンドポイント。
///
/// セッションは同時に 1 つだけ (使用中は 409)。トリクル ICE には対応せず、
/// PATCH は 405 を返す。CORS ヘッダーは返さない。
class WhipServer {
  WhipServer({
    required this.config,
    required this.sessionFactory,
    this.bodyTimeout = _kWhipBodyTimeout,
    this.sessionCreateTimeout = _kWhipSessionCreateTimeout,
    this.maxConcurrentRequests = _kWhipMaxConcurrentRequests,
    this.onSessionAccepted,
  });

  /// 待ち受けポートとベアラートークン。
  final WhipConfig config;

  /// セッションの作成を担う実装。
  final WhipSessionFactory sessionFactory;

  /// ボディ読み取りのタイムアウト。
  final Duration bodyTimeout;

  /// セッション作成のタイムアウト。
  final Duration sessionCreateTimeout;

  /// 同時に処理するリクエスト数の上限。
  final int maxConcurrentRequests;

  /// セッションを受理した後にランタイムへ引き渡すコールバック。
  ///
  /// タイムアウトや停止で破棄したセッションは受理しないため呼ばれない。
  /// `false` を返した場合は受理を取り消してセッションを閉じる。
  final Future<bool> Function(WhipServerSession session)? onSessionAccepted;

  HttpServer? _server;
  String? _sessionId;
  WhipServerSession? _session;
  Future<void>? _closing;
  Future<void>? _starting;

  /// 停止処理中か。停止中は新しい POST を拒否し、start は完了を待つ。
  bool _stopping = false;

  /// セッション作成中 (POST を待機中) の予約。同時に 1 本だけ許可する。
  bool _creating = false;

  /// 停止ごとに進める世代。作成中のセッションを停止後に採用しないため。
  int _generation = 0;

  /// 現在処理中の HTTP リクエスト数。
  int _activeRequests = 0;

  /// バインドしたポート。待受けしていなければ null。
  int? get boundPort => _server?.port;

  /// 待受けを始める。ポートが使用中なら [WhipPortInUseException] を投げる。
  Future<void> start() async {
    while (true) {
      // 停止処理が進行中なら終わるまで待ってからバインドする。
      while (_stopping) {
        final closing = _closing;
        if (closing == null) {
          await Future<void>.delayed(Duration.zero);
        } else {
          try {
            await closing;
          } on Object {
            // 停止の失敗で start を妨げない。
          }
        }
      }
      if (_server != null) return;
      final existing = _starting;
      if (existing == null) break;
      try {
        await existing;
      } on Object {
        // 先行する start の失敗で後続を止めない。
      }
    }
    final generation = _generation;
    final task = _bindAndInstall(generation);
    _starting = task;
    try {
      await task;
    } finally {
      if (identical(_starting, task)) _starting = null;
    }
  }

  Future<void> _bindAndInstall(int generation) async {
    final HttpServer server;
    try {
      // ループバック ONLY: never accept connections from other hosts.
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, config.port);
    } on SocketException catch (e) {
      if (_isAddressInUse(e)) {
        throw WhipPortInUseException(config.port);
      }
      rethrow;
    }
    if (_stopping || generation != _generation) {
      // bind 中に stop が始まった。バインドしたソケットは残さず閉じる。
      try {
        await server.close(force: true);
      } on Object catch (e) {
        log('voice').fine('bind 中の WHIP サーバーを閉じられませんでした (${e.runtimeType})');
      }
      return;
    }
    server.idleTimeout = _kWhipRequestTimeout;
    _server = server;
    log('voice').info('WHIP サーバーを 127.0.0.1:${server.port} で開始しました');
    unawaited(_accept(server));
  }

  /// 待受けとセッションを閉じる。
  Future<void> stop() {
    final closing = _closing;
    if (closing != null) return closing;
    final task = _stop();
    _closing = task;
    return task.whenComplete(() {
      if (identical(_closing, task)) _closing = null;
    });
  }

  Future<void> _stop() async {
    // await より前に同期的に停止状態へ入り、新しいリクエストや
    // セッション作成を採用しないようにする。
    _stopping = true;
    _generation++;
    final server = _server;
    _server = null;
    final session = _session;
    _sessionId = null;
    _session = null;
    try {
      if (session != null) {
        await _closeSessionQuietly(session);
      }
      final starting = _starting;
      if (starting != null) {
        // bind 中の start が世代違いで自分自身を閉じるのを待つ。
        try {
          await starting;
        } on Object {
          // start の失敗は stop を妨げない。
        }
      }
      if (server != null) {
        await server.close(force: true);
        log('voice').info('WHIP サーバーを停止しました');
      }
    } finally {
      _stopping = false;
    }
  }

  Future<void> _closeSessionQuietly(WhipServerSession session) async {
    try {
      await session.close();
    } on Object catch (e) {
      log('voice').fine('WHIP セッションのクローズに失敗しました (${e.runtimeType})');
    }
  }

  Future<void> _accept(HttpServer server) async {
    try {
      await for (final request in server) {
        unawaited(_handle(request));
      }
    } on Object catch (e) {
      // force で閉じたときに飛ぶため、停止中は期待どおりの動作。
      if (identical(_server, server)) {
        log('voice').warning('WHIP サーバーのリクエスト受信でエラー (${e.runtimeType})');
      }
    }
  }

  Future<void> _handle(HttpRequest request) async {
    final path = request.uri.path;
    final method = request.method;
    final response = request.response;
    if (_activeRequests >= maxConcurrentRequests) {
      response
        ..statusCode = HttpStatus.serviceUnavailable
        ..persistentConnection = false;
      try {
        await response.close();
      } on Object catch (_) {
        // すでに閉じている。
      }
      return;
    }
    _activeRequests++;
    var status = HttpStatus.notFound;
    String? answerBody;
    try {
      final isRoot = path == '/whip';
      final sessionPath = _sessionIdOf(path);
      if (!isRoot && sessionPath == null) {
        status = HttpStatus.notFound;
        return;
      }
      if (method == 'GET') {
        // RFC 9725 4.1: GET on an endpoint returns 2xx with no content.
        if (isRoot) {
          status = HttpStatus.noContent;
          return;
        }
        if (!_authorized(request)) {
          _challenge(response);
          status = HttpStatus.unauthorized;
          return;
        }
        status = _sessionMatches(sessionPath)
            ? HttpStatus.noContent
            : HttpStatus.notFound;
        return;
      }
      if (method == 'OPTIONS') {
        // RFC 9725 4.2: OPTIONS は Allow と Accept-Post だけを返す。
        // 不明なセッション URL は 404。
        if (isRoot) {
          status = HttpStatus.ok;
          response.headers
            ..set(HttpHeaders.allowHeader, _allowedMethods(true))
            ..set('Accept-Post', 'application/sdp');
          return;
        }
        if (!_sessionMatches(sessionPath)) {
          status = HttpStatus.notFound;
          return;
        }
        status = HttpStatus.ok;
        response.headers.set(HttpHeaders.allowHeader, _allowedMethods(false));
        return;
      }
      switch (method) {
        case 'POST':
          if (!isRoot) {
            status = HttpStatus.methodNotAllowed;
            response.headers.set(
              HttpHeaders.allowHeader,
              _allowedMethods(isRoot),
            );
            return;
          }
          final created = await _handlePost(request);
          status = created.status;
          if (created.sessionId != null) {
            response.headers
              ..set(HttpHeaders.locationHeader, '/whip/${created.sessionId}')
              ..contentType = ContentType('application', 'sdp');
            answerBody = created.answerSdp;
          }
        case 'DELETE':
          status = await _handleDelete(request, sessionPath);
        case 'PATCH':
          // トリクル ICE には対応しない。
          status = HttpStatus.methodNotAllowed;
          response.headers.set(
            HttpHeaders.allowHeader,
            _allowedMethods(isRoot),
          );
        default:
          status = HttpStatus.methodNotAllowed;
          response.headers.set(
            HttpHeaders.allowHeader,
            _allowedMethods(isRoot),
          );
      }
    } catch (e) {
      // 例外文字列には SDP が含まれ得るため型だけを記録する。
      log('voice').warning('WHIP リクエストの処理に失敗しました (${e.runtimeType})');
      status = HttpStatus.internalServerError;
      answerBody = null;
    } finally {
      _activeRequests--;
      response.statusCode = status;
      if (answerBody != null) {
        response.write(answerBody);
      }
      log('voice').fine('WHIP $method ${_safeLogPath(path)} -> $status');
      try {
        await response.close();
      } on Object catch (_) {
        // すでに閉じている (destroy 済みなど)。
      }
    }
  }

  Future<_WhipPostResult> _handlePost(HttpRequest request) async {
    final response = request.response;
    if (!_authorized(request)) {
      _challenge(response);
      response.persistentConnection = false;
      return const _WhipPostResult(HttpStatus.unauthorized);
    }
    if (_stopping || _server == null) {
      response.persistentConnection = false;
      return const _WhipPostResult(HttpStatus.serviceUnavailable);
    }
    final contentType = request.headers.contentType;
    if (contentType == null || contentType.mimeType != 'application/sdp') {
      response.persistentConnection = false;
      return const _WhipPostResult(HttpStatus.unsupportedMediaType);
    }
    // 使用中のセッションがあればボディを読まずに 409 にする。
    if (_sessionId != null || _creating) {
      response.persistentConnection = false;
      return const _WhipPostResult(HttpStatus.conflict);
    }
    if (request.contentLength > kWhipMaxBodyBytes) {
      response.persistentConnection = false;
      return const _WhipPostResult(HttpStatus.requestEntityTooLarge);
    }
    final bodyResult = await _readBody(request);
    if (bodyResult.tooLarge) {
      response.persistentConnection = false;
      return const _WhipPostResult(HttpStatus.requestEntityTooLarge);
    }
    if (bodyResult.timedOut) {
      response.persistentConnection = false;
      return const _WhipPostResult(HttpStatus.requestTimeout);
    }
    if (_stopping || _server == null) {
      response.persistentConnection = false;
      return const _WhipPostResult(HttpStatus.serviceUnavailable);
    }
    if (_sessionId != null || _creating) {
      response.persistentConnection = false;
      return const _WhipPostResult(HttpStatus.conflict);
    }
    final body = bodyResult.body ?? '';
    // セッション作成を待つ前に枠を予約し、同時 POST が 2 本作らないようにする。
    _creating = true;
    final generation = _generation;
    try {
      final WhipServerSession session;
      final createFuture = sessionFactory.create(body);
      try {
        session = await createFuture.timeout(sessionCreateTimeout);
      } on WhipUnsupportedVideoCodecException {
        // H.264 が無いオファー (OBS のエンコーダー設定ミス)。
        return const _WhipPostResult(HttpStatus.notAcceptable);
      } on TimeoutException {
        // timeout は Future をキャンセルしない。遅れて解決したセッションは
        // 受理せず、確実に閉じる (ランタイムへも採用しない)。
        unawaited(
          createFuture.then<void>(
            (lateSession) => _closeSessionQuietly(lateSession),
            onError: (Object _) {},
          ),
        );
        return const _WhipPostResult(HttpStatus.gatewayTimeout);
      } on Object catch (e) {
        // 不正 SDP やプラグインのネゴシエーション失敗は 400 にまとめる。
        // 例外文字列には SDP が含まれ得るため型だけを記録する。
        log('voice').fine('WHIP セッション作成に失敗しました (${e.runtimeType})');
        return const _WhipPostResult(HttpStatus.badRequest);
      }
      if (generation != _generation || _server == null || _stopping) {
        // 作成中にサーバーが停止した。作られたセッションは漏らさず閉じる。
        await _closeSessionQuietly(session);
        return const _WhipPostResult(HttpStatus.serviceUnavailable);
      }
      final id = _newSessionId();
      _sessionId = id;
      _session = session;
      unawaited(
        session.done.whenComplete(() {
          if (_sessionId == id) {
            _sessionId = null;
            _session = null;
            log('voice').fine('WHIP セッションが終了しました');
          }
        }),
      );
      final onAccepted = onSessionAccepted;
      if (onAccepted != null) {
        var accepted = false;
        try {
          accepted = await onAccepted(session);
        } on Object catch (e) {
          log('voice').fine('受理後の WHIP セッション通知に失敗しました (${e.runtimeType})');
        }
        if (!accepted ||
            generation != _generation ||
            _server == null ||
            _stopping ||
            _sessionId != id ||
            !identical(_session, session)) {
          if (_sessionId == id) {
            _sessionId = null;
            _session = null;
          }
          await _closeSessionQuietly(session);
          return const _WhipPostResult(HttpStatus.serviceUnavailable);
        }
      }
      return _WhipPostResult(
        HttpStatus.created,
        sessionId: id,
        answerSdp: session.answerSdp,
      );
    } finally {
      _creating = false;
    }
  }

  Future<int> _handleDelete(HttpRequest request, String? sessionId) async {
    if (!_authorized(request)) {
      _challenge(request.response);
      return HttpStatus.unauthorized;
    }
    if (!_sessionMatches(sessionId)) {
      return HttpStatus.notFound;
    }
    final session = _session;
    _sessionId = null;
    _session = null;
    if (session != null) {
      await _closeSessionQuietly(session);
    }
    return HttpStatus.ok;
  }

  void _challenge(HttpResponse response) {
    response.headers.set(
      HttpHeaders.wwwAuthenticateHeader,
      'Bearer error="invalid_token"',
    );
  }

  bool _authorized(HttpRequest request) {
    final header = request.headers.value(HttpHeaders.authorizationHeader);
    if (header == null) return false;
    final space = header.indexOf(' ');
    if (space <= 0) return false;
    // HTTP authentication schemes are case-insensitive (RFC 9110).
    if (header.substring(0, space).toLowerCase() != 'bearer') return false;
    final token = header.substring(space + 1).trim();
    if (token.isEmpty) return false;
    return _constantTimeEquals(utf8.encode(token), utf8.encode(config.token));
  }

  /// セッション ID が現在のセッションと一致するか (定数時間で比較)。
  bool _sessionMatches(String? id) {
    final current = _sessionId;
    if (id == null || current == null) return false;
    return _constantTimeEquals(utf8.encode(id), utf8.encode(current));
  }

  /// 405 と OPTIONS で返す Allow ヘッダの値。
  ///
  /// PATCH (Trickle ICE / ICE restart) は意図的に非対応なので含めない。
  String _allowedMethods(bool isRoot) =>
      isRoot ? 'GET, OPTIONS, POST' : 'DELETE, GET, OPTIONS';

  /// ベアラトークンを定数時間で比較する。長さが違っても早期に戻らない。
  bool _constantTimeEquals(List<int> a, List<int> b) {
    var diff = a.length ^ b.length;
    final max = a.length > b.length ? a.length : b.length;
    for (var i = 0; i < max; i++) {
      diff |= (i < a.length ? a[i] : 0) ^ (i < b.length ? b[i] : 0);
    }
    return diff == 0;
  }

  /// ボディを読む。上限超過・タイムアウト時は読み続けず、接続を閉じる。
  Future<_WhipBodyResult> _readBody(HttpRequest request) {
    final builder = BytesBuilder(copy: false);
    final completer = Completer<_WhipBodyResult>();
    StreamSubscription<List<int>>? subscription;
    Timer? timer;
    var finished = false;

    void finish(_WhipBodyResult result) {
      if (finished) return;
      finished = true;
      timer?.cancel();
      if (!completer.isCompleted) completer.complete(result);
    }

    // 応答を送り終えてから購読を止める。読んでいる最中に cancel すると
    // 接続ごと落ちて 408/413 を返せないことがある。
    void cancelAfterResponse() {
      if (subscription == null) return;
      unawaited(() async {
        try {
          await request.response.done;
        } on Object catch (_) {
          // 接続がすでに切れている。
        }
        final future = subscription?.cancel();
        subscription = null;
        await future;
      }());
    }

    timer = Timer(bodyTimeout, () {
      builder.clear();
      request.response.persistentConnection = false;
      finish(const _WhipBodyResult(timedOut: true));
      cancelAfterResponse();
    });
    subscription = request.listen(
      (chunk) {
        if (finished) return;
        builder.add(chunk);
        if (builder.length > kWhipMaxBodyBytes) {
          builder.clear();
          // 上限超過: これ以上読まずに接続ごと閉じる。
          request.response.persistentConnection = false;
          finish(const _WhipBodyResult(tooLarge: true));
          cancelAfterResponse();
        }
      },
      onError: (Object e) {
        if (finished) return;
        log('voice').fine('WHIP リクエストのボディ読み取りに失敗しました (${e.runtimeType})');
        finish(
          _WhipBodyResult(
            body: utf8.decode(builder.takeBytes(), allowMalformed: true),
          ),
        );
      },
      onDone: () {
        finish(
          _WhipBodyResult(
            body: utf8.decode(builder.takeBytes(), allowMalformed: true),
          ),
        );
      },
      cancelOnError: true,
    );
    return completer.future;
  }

  /// `/whip/<id>` なら id、それ以外は null。
  String? _sessionIdOf(String path) {
    if (!path.startsWith('/whip/')) return null;
    final id = path.substring('/whip/'.length);
    if (id.isEmpty || id.contains('/')) return null;
    return id;
  }

  /// ログ用のパス。セッション ID と制御文字を出さない。
  String _safeLogPath(String path) {
    if (path == '/whip') return path;
    if (_sessionIdOf(path) != null) return '/whip/<session>';
    final buffer = StringBuffer();
    for (final rune in path.runes) {
      if (buffer.length >= 80) {
        buffer.write('…');
        break;
      }
      if (rune < 0x20 || rune == 0x7f) {
        buffer.write('?');
      } else {
        buffer.writeCharCode(rune);
      }
    }
    return buffer.toString();
  }

  String _newSessionId() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// ポートが他のプロセスに使われているかどうか。
  ///
  /// Dart は shared=false のバインド失敗を独自メッセージで返すため、
  /// エラーコードと文言の両方を見る。
  bool _isAddressInUse(SocketException e) {
    final code = e.osError?.errorCode ?? 0;
    // Linux の EADDRINUSE (WHIP は Linux x64 専用)。
    if (code == 98) return true;
    final message = e.osError?.message ?? '';
    return message.contains('Address already in use') ||
        message.contains('shared flag');
  }
}

final math.Random _random = math.Random.secure();

/// POST の結果。セッションを作れたときだけ ID と SDP アンサーを添える。
class _WhipPostResult {
  const _WhipPostResult(this.status, {this.sessionId, this.answerSdp});

  final int status;
  final String? sessionId;
  final String? answerSdp;
}

/// ボディ読み取りの結果。
class _WhipBodyResult {
  const _WhipBodyResult({
    this.body,
    this.tooLarge = false,
    this.timedOut = false,
  });

  final String? body;
  final bool tooLarge;
  final bool timedOut;
}
