// OBS を受け付ける WHIP HTTP サーバーのテスト。
//
// 認証、メソッド、Content-Type、ボディサイズ、同時セッション数、
// 待受けの開始と停止、トークン/セッション ID/SDP をログへ出さないことを確かめる。

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:sardry/features/voice/whip/whip_models.dart';
import 'package:sardry/features/voice/whip/whip_sdp.dart';
import 'package:sardry/features/voice/whip/whip_server.dart';

import 'whip_test_support.dart';

const _token = 'Zm9vYmFyLWJhc2U2NGxpa2UtdG9rZW4';

class _Client {
  _Client._(this._http, this._port);

  static Future<_Client> connect(int port) async =>
      _Client._(HttpClient(), port);

  final HttpClient _http;
  final int _port;

  Future<HttpClientResponse> request(
    String method,
    String path, {
    String? token,
    String scheme = 'Bearer',
    String contentType = 'application/sdp',
    String body = 'v=0\r\noffer\r\n',
  }) async {
    final request = await _http.openUrl(
      method,
      Uri.parse('http://127.0.0.1:$_port$path'),
    );
    if (token != null) {
      request.headers.set(HttpHeaders.authorizationHeader, '$scheme $token');
    }
    if (body.isNotEmpty) {
      request.headers.contentType = ContentType.parse(contentType);
      request.write(body);
    }
    return request.close();
  }

  Future<void> close() async => _http.close(force: true);
}

Future<String> _bodyOf(HttpClientResponse response) =>
    response.transform(utf8.decoder).join();

void main() {
  WhipServer? server;
  FakeWhipSessionFactory? factory;
  _Client? client;

  Future<FakeWhipSessionFactory> startServer({
    WhipConfig config = const WhipConfig(port: 0, token: _token),
    WhipSessionFactory? whipFactory,
    Duration bodyTimeout = const Duration(seconds: 5),
    Duration sessionCreateTimeout = const Duration(seconds: 10),
    int maxConcurrentRequests = 16,
    Future<bool> Function(WhipServerSession)? onSessionAccepted,
  }) async {
    await client?.close();
    await server?.stop();
    final localFactory = FakeWhipSessionFactory();
    final localServer = WhipServer(
      config: config,
      sessionFactory: whipFactory ?? localFactory,
      bodyTimeout: bodyTimeout,
      sessionCreateTimeout: sessionCreateTimeout,
      maxConcurrentRequests: maxConcurrentRequests,
      onSessionAccepted: onSessionAccepted,
    );
    await localServer.start();
    server = localServer;
    factory = localFactory;
    client = await _Client.connect(localServer.boundPort!);
    return localFactory;
  }

  tearDown(() async {
    await client?.close();
    client = null;
    await server?.stop();
    server = null;
    factory = null;
  });

  group('POST /whip', () {
    test('トークンが正しければ 201 と Location を返し、Bearer scheme は大文字小文字を区別しない', () async {
      await startServer();
      for (final scheme in ['Bearer', 'bearer', 'BEARER']) {
        final response = await client!.request(
          'POST',
          '/whip',
          token: _token,
          scheme: scheme,
        );
        expect(response.statusCode, HttpStatus.created, reason: scheme);
        final location = response.headers.value(HttpHeaders.locationHeader)!;
        expect(location, startsWith('/whip/'));
        expect(response.headers.contentType?.mimeType, 'application/sdp');
        expect(await _bodyOf(response), contains('answer'));
        final deleted = await client!.request(
          'DELETE',
          location,
          token: _token,
        );
        expect(deleted.statusCode, HttpStatus.ok);
        await _bodyOf(deleted);
      }
      expect(factory!.offers, hasLength(3));
    });

    test('認証なし・トークン違い・長さ違いは 401 と WWW-Authenticate を返す', () async {
      await startServer();
      final missing = await client!.request('POST', '/whip');
      expect(missing.statusCode, HttpStatus.unauthorized);
      expect(
        missing.headers.value(HttpHeaders.wwwAuthenticateHeader),
        contains('Bearer'),
      );
      await _bodyOf(missing);

      for (final bad in [_token.substring(0, 10), '${_token}XX', '']) {
        final response = await client!.request('POST', '/whip', token: bad);
        expect(response.statusCode, HttpStatus.unauthorized, reason: bad);
        await _bodyOf(response);
      }
      expect(factory!.offers, isEmpty);
    });

    test('Content-Type 不正は 415、ボディ 64 KiB 超過は 413', () async {
      await startServer();
      final wrongType = await client!.request(
        'POST',
        '/whip',
        token: _token,
        contentType: 'application/json',
      );
      expect(wrongType.statusCode, HttpStatus.unsupportedMediaType);
      await _bodyOf(wrongType);

      final tooLarge = await client!.request(
        'POST',
        '/whip',
        token: _token,
        body: 'a' * (kWhipMaxBodyBytes + 1),
      );
      expect(tooLarge.statusCode, HttpStatus.requestEntityTooLarge);
      await _bodyOf(tooLarge);
      expect(factory!.offers, isEmpty);
    });

    test('ボディがタイムアウトすると 408 を返して接続を閉じる', () async {
      await startServer(bodyTimeout: const Duration(milliseconds: 50));
      final socket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        server!.boundPort!,
      );
      addTearDown(socket.destroy);
      socket.write(
        'POST /whip HTTP/1.1\r\n'
        'Host: 127.0.0.1\r\n'
        'Authorization: Bearer $_token\r\n'
        'Content-Type: application/sdp\r\n'
        'Content-Length: 10\r\n'
        '\r\n'
        'v',
      );
      await socket.flush();
      final response = await utf8.decoder
          .bind(socket)
          .join()
          .timeout(const Duration(seconds: 2));
      expect(response, contains('408'));
      expect(factory!.offers, isEmpty);
    });

    test('セッション作成タイムアウトは 504、遅延完了したセッションは閉じ既存セッションを壊さない', () async {
      final secondStarted = Completer<void>();
      final deferred = FakeWhipSessionFactory(
        deferred: true,
        onCreateStarted: (count) {
          if (count == 2 && !secondStarted.isCompleted) {
            secondStarted.complete();
          }
        },
      );
      final accepted = <WhipServerSession>[];
      await startServer(
        whipFactory: deferred,
        sessionCreateTimeout: const Duration(milliseconds: 50),
        onSessionAccepted: (session) async {
          accepted.add(session);
          return true;
        },
      );

      final timedOut = await client!.request('POST', '/whip', token: _token);
      expect(timedOut.statusCode, HttpStatus.gatewayTimeout);
      await _bodyOf(timedOut);
      expect(accepted, isEmpty);

      final secondFuture = client!.request('POST', '/whip', token: _token);
      await secondStarted.future;
      final active = FakeWhipSession();
      deferred.pendingCreates[1].complete(active);
      final second = await secondFuture;
      expect(second.statusCode, HttpStatus.created);
      final location = second.headers.value(HttpHeaders.locationHeader)!;
      await _bodyOf(second);
      expect(accepted, [same(active)]);

      final lateClosed = Completer<void>();
      final late = FakeWhipSession(
        onClose: () {
          if (!lateClosed.isCompleted) lateClosed.complete();
        },
      );
      deferred.pendingCreates[0].complete(late);
      await lateClosed.future;
      expect(late.closeCalls, 1);
      expect(active.closeCalls, 0);
      expect(accepted, [same(active)]);

      final deleted = await client!.request('DELETE', location, token: _token);
      expect(deleted.statusCode, HttpStatus.ok);
      await _bodyOf(deleted);
      expect(active.closeCalls, 1);
    });

    test('セッション使用中・作成中の 2 本目は 409、終了後は再受付する', () async {
      await startServer();
      final first = await client!.request('POST', '/whip', token: _token);
      expect(first.statusCode, HttpStatus.created);
      await _bodyOf(first);
      final conflict = await client!.request('POST', '/whip', token: _token);
      expect(conflict.statusCode, HttpStatus.conflict);
      await _bodyOf(conflict);

      factory!.created.single.end(WhipEndReason.clientClosed);
      await factory!.created.single.done;
      await pumpEventQueue();
      final second = await client!.request('POST', '/whip', token: _token);
      expect(second.statusCode, HttpStatus.created);
      await _bodyOf(second);

      // 作成中の同時 POST も 409。
      final createStarted = Completer<void>();
      final deferred = FakeWhipSessionFactory(
        deferred: true,
        onCreateStarted: (_) {
          if (!createStarted.isCompleted) createStarted.complete();
        },
      );
      await startServer(whipFactory: deferred);
      final inFlight = client!.request('POST', '/whip', token: _token);
      await createStarted.future;
      final concurrent = await client!.request('POST', '/whip', token: _token);
      expect(concurrent.statusCode, HttpStatus.conflict);
      await _bodyOf(concurrent);
      deferred.pendingCreates.single.complete(FakeWhipSession());
      final ok = await inFlight;
      expect(ok.statusCode, HttpStatus.created);
      await _bodyOf(ok);
    });

    test('オファーエラーを 400 / 406 へマップし 500 にしない', () async {
      for (final error in <Object>[
        const FormatException('bad sdp'),
        PlatformException(code: 'negotiation', message: 'bad offer'),
        StateError('negotiation failed'),
      ]) {
        await startServer(whipFactory: FakeWhipSessionFactory(error: error));
        final response = await client!.request('POST', '/whip', token: _token);
        expect(
          response.statusCode,
          HttpStatus.badRequest,
          reason: '${error.runtimeType}',
        );
        await _bodyOf(response);
      }

      await startServer(
        whipFactory: FakeWhipSessionFactory(
          error: WhipUnsupportedVideoCodecException(),
        ),
      );
      final notAcceptable = await client!.request(
        'POST',
        '/whip',
        token: _token,
      );
      expect(notAcceptable.statusCode, HttpStatus.notAcceptable);
      await _bodyOf(notAcceptable);
    });
  });

  group('DELETE / GET / OPTIONS / PATCH', () {
    test('DELETE は認証必須・不明 ID は 404・正常終了でセッションを閉じる', () async {
      await startServer();
      final created = await client!.request('POST', '/whip', token: _token);
      final location = created.headers.value(HttpHeaders.locationHeader)!;
      await _bodyOf(created);

      final unauth = await client!.request('DELETE', location);
      expect(unauth.statusCode, HttpStatus.unauthorized);
      await _bodyOf(unauth);
      expect(factory!.created.single.closeCalls, 0);

      final missing = await client!.request(
        'DELETE',
        '/whip/deadbeef',
        token: _token,
      );
      expect(missing.statusCode, HttpStatus.notFound);
      await _bodyOf(missing);

      final deleted = await client!.request('DELETE', location, token: _token);
      expect(deleted.statusCode, HttpStatus.ok);
      await _bodyOf(deleted);
      expect(factory!.created.single.closeCalls, 1);
    });

    test('PATCH は 405+Allow、不明パスは 404、GET は 204/401/404 を返す', () async {
      await startServer();
      final unknown = await client!.request('POST', '/whip/x/y', token: _token);
      expect(unknown.statusCode, HttpStatus.notFound);
      await _bodyOf(unknown);

      final endpointGet = await client!.request('GET', '/whip', body: '');
      expect(endpointGet.statusCode, HttpStatus.noContent);
      expect(await _bodyOf(endpointGet), isEmpty);

      final created = await client!.request('POST', '/whip', token: _token);
      final location = created.headers.value(HttpHeaders.locationHeader)!;
      await _bodyOf(created);

      final patched = await client!.request('PATCH', location, token: _token);
      expect(patched.statusCode, HttpStatus.methodNotAllowed);
      expect(
        patched.headers.value(HttpHeaders.allowHeader),
        'DELETE, GET, OPTIONS',
      );
      await _bodyOf(patched);

      final unauthGet = await client!.request('GET', location, body: '');
      expect(unauthGet.statusCode, HttpStatus.unauthorized);
      await _bodyOf(unauthGet);

      final sessionGet = await client!.request(
        'GET',
        location,
        token: _token,
        body: '',
      );
      expect(sessionGet.statusCode, HttpStatus.noContent);
      await _bodyOf(sessionGet);

      final missingGet = await client!.request(
        'GET',
        '/whip/unknown',
        token: _token,
        body: '',
      );
      expect(missingGet.statusCode, HttpStatus.notFound);
      await _bodyOf(missingGet);
    });

    test('OPTIONS は適切な Allow を返し CORS ヘッダーを返さない', () async {
      await startServer();
      final root = await client!.request('OPTIONS', '/whip', body: '');
      expect(root.statusCode, HttpStatus.ok);
      expect(root.headers.value(HttpHeaders.allowHeader), 'GET, OPTIONS, POST');
      expect(root.headers.value('Accept-Post'), 'application/sdp');
      expect(root.headers.value('Access-Control-Allow-Origin'), isNull);
      expect(root.headers.value('Access-Control-Allow-Methods'), isNull);
      await _bodyOf(root);

      final missing = await client!.request('OPTIONS', '/whip/abc', body: '');
      expect(missing.statusCode, HttpStatus.notFound);
      await _bodyOf(missing);

      final created = await client!.request('POST', '/whip', token: _token);
      final location = created.headers.value(HttpHeaders.locationHeader)!;
      await _bodyOf(created);

      final session = await client!.request('OPTIONS', location, body: '');
      expect(session.statusCode, HttpStatus.ok);
      expect(
        session.headers.value(HttpHeaders.allowHeader),
        'DELETE, GET, OPTIONS',
      );
      // セッション URL では POST が 405 のため Accept-Post は返さない。
      expect(session.headers.value('Accept-Post'), isNull);
      expect(session.headers.value('Access-Control-Allow-Origin'), isNull);
      await _bodyOf(session);
    });
  });

  group('待受けの開始・停止・同時実行制御', () {
    test('ポート使用中なら WhipPortInUseException、停止後は接続拒否する', () async {
      final squatter = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(squatter.close);
      final whip = WhipServer(
        config: WhipConfig(port: squatter.port, token: _token),
        sessionFactory: FakeWhipSessionFactory(),
      );
      addTearDown(whip.stop);
      await expectLater(whip.start(), throwsA(isA<WhipPortInUseException>()));

      await startServer();
      final port = server!.boundPort!;
      final created = await client!.request('POST', '/whip', token: _token);
      await _bodyOf(created);
      await server!.stop();
      expect(server!.boundPort, isNull);
      expect(factory!.created.single.closeCalls, 1);

      final probe = HttpClient();
      addTearDown(() => probe.close(force: true));
      await expectLater(
        probe
            .openUrl('POST', Uri.parse('http://127.0.0.1:$port/whip'))
            .then((request) => request.close()),
        throwsA(isA<SocketException>()),
      );
    });

    test('stop は作成中 POST 完了後のセッションを閉じ、停止中の POST は 503 にする', () async {
      final createStarted = Completer<void>();
      final deferred = FakeWhipSessionFactory(
        deferred: true,
        onCreateStarted: (_) {
          if (!createStarted.isCompleted) createStarted.complete();
        },
      );
      await startServer(whipFactory: deferred);
      final post = client!.request('POST', '/whip', token: _token);
      await createStarted.future;

      await server!.stop();
      final lateSession = FakeWhipSession();
      deferred.pendingCreates.single.complete(lateSession);
      try {
        await _bodyOf(await post);
      } on Object {
        // 停止による切断は想定どおり。
      }
      await pumpEventQueue();
      expect(lateSession.closeCalls, 1);

      // 停止処理中の POST は 503、停止中に呼んだ start は完了後に待ち受ける。
      final closeGate = Completer<void>();
      final slowSession = FakeWhipSession(closeGate: closeGate);
      await startServer(
        whipFactory: FakeWhipSessionFactory(fixedSession: slowSession),
      );
      await _bodyOf(await client!.request('POST', '/whip', token: _token));

      final stopping = server!.stop();
      expect(server!.boundPort, isNull);
      final duringStop = await client!.request('POST', '/whip', token: _token);
      expect(duringStop.statusCode, HttpStatus.serviceUnavailable);
      await _bodyOf(duringStop);

      final restarting = server!.start();
      closeGate.complete();
      await stopping;
      await restarting;
      expect(server!.boundPort, isNotNull);
    });

    test('bind 中の stop はバインドしたサーバーを残さない', () async {
      final squatter = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = squatter.port;
      await squatter.close();
      final localServer = WhipServer(
        config: WhipConfig(port: port, token: _token),
        sessionFactory: FakeWhipSessionFactory(),
      );
      final starting = localServer.start();
      final stopping = localServer.stop();
      await stopping;
      await starting;
      expect(localServer.boundPort, isNull);
      final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, port);
      await probe.close();
    });

    test('同時処理リクエスト数が上限を超えると 503', () async {
      final createStarted = Completer<void>();
      final deferred = FakeWhipSessionFactory(
        deferred: true,
        onCreateStarted: (_) {
          if (!createStarted.isCompleted) createStarted.complete();
        },
      );
      await startServer(whipFactory: deferred, maxConcurrentRequests: 1);
      final first = client!.request('POST', '/whip', token: _token);
      await createStarted.future;
      final second = await client!.request('POST', '/whip', token: _token);
      expect(second.statusCode, HttpStatus.serviceUnavailable);
      await _bodyOf(second);
      deferred.pendingCreates.single.complete(FakeWhipSession());
      await _bodyOf(await first);
    });

    test('localhost 以外では待ち受けない', () async {
      await startServer();
      final port = server!.boundPort!;
      final others = (await NetworkInterface.list())
          .expand((i) => i.addresses)
          .where((a) => !a.isLoopback)
          .toList();
      if (others.isEmpty) return;
      final probe = HttpClient()
        ..connectionTimeout = const Duration(seconds: 2);
      addTearDown(() => probe.close(force: true));
      for (final address in others) {
        await expectLater(
          probe
              .openUrl(
                'POST',
                Uri.parse('http://${address.address}:$port/whip'),
              )
              .then((request) => request.close()),
          throwsA(isA<SocketException>()),
        );
      }
    });
  });

  group('ログのシークレット保護', () {
    test('トークン・セッション ID・SDP 本文はログへ出さない', () async {
      final records = <String>[];
      Logger.root.level = Level.ALL;
      final subscription = Logger.root.onRecord.listen((r) {
        records.add(
          '${r.level.name} ${r.loggerName}: ${r.message} ${r.error ?? ''}',
        );
      });
      addTearDown(subscription.cancel);

      await startServer();
      await _bodyOf(await client!.request('POST', '/whip'));
      final created = await client!.request('POST', '/whip', token: _token);
      final location = created.headers.value(HttpHeaders.locationHeader)!;
      await _bodyOf(created);
      await _bodyOf(await client!.request('DELETE', location, token: _token));
      await server!.stop();

      await startServer(
        whipFactory: FakeWhipSessionFactory(
          error: const FormatException('bad SDP SECRET-SDP-MARKER'),
        ),
      );
      final bad = await client!.request(
        'POST',
        '/whip',
        token: _token,
        body: 'v=0\r\nSECRET-SDP-MARKER\r\n',
      );
      expect(bad.statusCode, HttpStatus.badRequest);
      await _bodyOf(bad);

      expect(records, isNotEmpty);
      final joined = records.join('\n');
      expect(joined, isNot(contains(_token)));
      expect(joined, isNot(contains(location.substring('/whip/'.length))));
      expect(joined, isNot(contains('SECRET-SDP-MARKER')));
    });
  });
}
