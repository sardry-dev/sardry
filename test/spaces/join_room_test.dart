// サイドバーからのルーム参加（Issue #99）のテスト。

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart' as lg;
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/features/spaces/space_actions.dart';
import 'package:sardry/features/spaces/space_tree.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _FakeDb extends Fake implements DatabaseApi {}

/// 正規化されていない生の query を持つ URI（不正な `%` の検証用）。
class _RawUri implements Uri {
  _RawUri({required this.path, required this.query});

  @override
  final String path;

  @override
  final String query;

  @override
  bool get hasQuery => query.isNotEmpty;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _roomId = '!room:example.org';

/// join として扱う同期イベント。
SyncUpdate joinedSync(String roomId) => SyncUpdate(
  nextBatch: 'x',
  rooms: RoomsUpdate(join: {roomId: JoinedRoomUpdate()}),
);

void main() {
  late _MockClient client;
  late Client syncClient;

  setUpAll(() {
    registerFallbackValue(<String>[]);
    registerFallbackValue(const RoomId('!fallback:example.org'));
  });

  setUp(() {
    client = _MockClient();
    // onSync は本物のブロードキャストストリームを使う。
    syncClient = Client('join-room-test', database: _FakeDb());
    when(() => client.onSync).thenReturn(syncClient.onSync);
    when(() => client.getRoomById(any())).thenReturn(null);
  });

  /// joinRoom の呼び出しを記録し、参加後に同期イベントを流す。
  List<({String id, List<String>? via})> recordJoins() {
    final calls = <({String id, List<String>? via})>[];
    when(() => client.joinRoom(any(), via: any(named: 'via')))
        .thenAnswer((inv) async {
          final id = inv.positionalArguments.first as String;
          calls.add((id: id, via: inv.namedArguments[#via] as List<String>?));
          syncClient.onSync.add(joinedSync(id));
          return RoomId(id);
        });
    return calls;
  }

  test('未参加ルームへの参加時に m.space.child の via を渡す', () async {
    recordJoins();
    const entry = RoomEntry(
      roomId: _roomId,
      name: 'room',
      kind: RoomKind.text,
      joined: false,
      via: ['hs.example.org', 'hs.example.org'],
    );

    await joinRoom(client, entry);

    final via =
        verify(() => client.joinRoom(_roomId, via: captureAny(named: 'via')))
                .captured
                .single
            as List<String>?;
    expect(via, ['hs.example.org']);
  });

  test('via が空なら `!id:server` のドメイン部を via に使う', () async {
    recordJoins();
    const entry = RoomEntry(
      roomId: _roomId,
      name: 'room',
      kind: RoomKind.text,
      joined: false,
    );

    await joinRoom(client, entry);

    final via =
        verify(() => client.joinRoom(_roomId, via: captureAny(named: 'via')))
                .captured
                .single
            as List<String>?;
    expect(via, ['example.org']);
  });

  test('Room v12 形式（`:` なし）の ID では via を渡さない', () async {
    recordJoins();
    const id = '!opaqueRoomId';
    const entry = RoomEntry(
      roomId: id,
      name: 'room',
      kind: RoomKind.text,
      joined: false,
    );

    await joinRoom(client, entry);

    final via =
        verify(() => client.joinRoom(id, via: captureAny(named: 'via')))
                .captured
                .single
            as List<String>?;
    expect(via, isNull);
  });

  test('未参加の子スペース配下では親スペース → ルームの順に参加する', () async {
    final calls = recordJoins();
    const entry = RoomEntry(
      roomId: _roomId,
      name: 'room',
      kind: RoomKind.text,
      joined: false,
      via: ['child.example.org'],
      parentSpaceId: '!sub:example.org',
      parentSpaceJoined: false,
      parentSpaceVia: ['sub.example.org'],
    );

    await joinRoom(client, entry);

    expect(calls.map((c) => c.id), ['!sub:example.org', _roomId]);
    expect(calls.map((c) => c.via), [
      ['sub.example.org'],
      ['child.example.org'],
    ]);
  });

  test('親スペースの参加が失敗しても子ルームの参加は試みる', () async {
    recordJoins();
    when(() => client.joinRoom('!sub:example.org', via: any(named: 'via')))
        .thenThrow(Exception('forbidden'));
    const entry = RoomEntry(
      roomId: _roomId,
      name: 'room',
      kind: RoomKind.text,
      joined: false,
      via: ['child.example.org'],
      parentSpaceId: '!sub:example.org',
      parentSpaceJoined: false,
      parentSpaceVia: ['sub.example.org'],
    );

    await joinRoom(client, entry);

    verify(() => client.joinRoom(_roomId, via: any(named: 'via'))).called(1);
  });

  test('join 後にローカルで参加済みなら同期を待たずに完了する', () async {
    final room = _MockRoom();
    when(() => room.membership).thenReturn(Membership.join);
    var joined = false;
    when(() => client.getRoomById(any()))
        .thenAnswer((_) => joined ? room : null);
    when(() => client.joinRoom(any(), via: any(named: 'via')))
        .thenAnswer((inv) async {
          joined = true;
          return RoomId(inv.positionalArguments.first as String);
        });
    // 同期は流さない。参加済みならこれを待ってはいけない。
    const entry = RoomEntry(
      roomId: _roomId,
      name: 'room',
      kind: RoomKind.text,
      joined: false,
      via: ['example.org'],
    );

    await expectLater(
      joinRoom(client, entry).timeout(const Duration(seconds: 2)),
      completes,
    );
  });

  test('同期の購読は joinRoom より前に行われる', () async {
    final startedAt = DateTime.now();
    when(() => client.joinRoom(any(), via: any(named: 'via')))
        .thenAnswer((inv) async {
          final id = inv.positionalArguments.first as String;
          // join の応答より先に sync が届いた状況を再現する。
          syncClient.onSync.add(joinedSync(id));
          return RoomId(id);
        });

    await joinRoomAndWait(
      client,
      _roomId,
      // 購読が join 後だとこのイベントを取りこぼし、タイムアウトまで待つ。
      syncTimeout: const Duration(seconds: 10),
    );

    expect(
      DateTime.now().difference(startedAt),
      lessThan(const Duration(seconds: 2)),
    );
  });

  test('同期が来なくてもタイムアウトしてハングしない', () async {
    when(() => client.joinRoom(any(), via: any(named: 'via'))).thenAnswer(
      (inv) async => RoomId(inv.positionalArguments.first as String),
    );

    await expectLater(
      joinRoomAndWait(
        client,
        _roomId,
        syncTimeout: const Duration(milliseconds: 20),
      ).timeout(const Duration(seconds: 2)),
      completes,
    );
  });

  test('join 中に onSync がエラーになっても未処理例外を出さず完了する', () async {
    final joinCompleter = Completer<RoomId>();
    when(() => client.joinRoom(any(), via: any(named: 'via')))
        .thenAnswer((_) => joinCompleter.future);
    final records = <lg.LogRecord>[];
    final logSub = lg.Logger.root.onRecord.listen(records.add);
    addTearDown(logSub.cancel);

    final errors = <Object>[];
    await runZonedGuarded(() async {
      final future = joinRoomAndWait(
        client,
        _roomId,
        syncTimeout: const Duration(seconds: 2),
      );
      // join の応答前に onSync をエラーにする（クライアント破棄などを想定）。
      syncClient.onSync.addError(StateError('sync failed'));
      await Future<void>.delayed(Duration.zero);
      joinCompleter.complete(const RoomId(_roomId));
      expect(await future, const RoomId(_roomId));
    }, (e, _) => errors.add(e));

    expect(errors, isEmpty);
    expect(
      records.any(
        (r) =>
            r.loggerName == 'spaces' &&
            r.level == lg.Level.WARNING &&
            r.message.contains('ルーム $_roomId の参加を確認できませんでした'),
      ),
      isTrue,
    );
  });

  test('join 中に onSync が閉じられても未処理例外を出さず完了する', () async {
    final joinCompleter = Completer<RoomId>();
    when(() => client.joinRoom(any(), via: any(named: 'via')))
        .thenAnswer((_) => joinCompleter.future);
    final records = <lg.LogRecord>[];
    final logSub = lg.Logger.root.onRecord.listen(records.add);
    addTearDown(logSub.cancel);

    final errors = <Object>[];
    await runZonedGuarded(() async {
      final future = joinRoomAndWait(
        client,
        _roomId,
        syncTimeout: const Duration(seconds: 2),
      );
      // join の応答前に onSync を閉じる。
      final closed = syncClient.onSync.close();
      await Future<void>.delayed(Duration.zero);
      joinCompleter.complete(const RoomId(_roomId));
      expect(await future, const RoomId(_roomId));
      await closed;
    }, (e, _) => errors.add(e));

    expect(errors, isEmpty);
    expect(
      records.any(
        (r) =>
            r.loggerName == 'spaces' &&
            r.level == lg.Level.WARNING &&
            r.message.contains('ルーム $_roomId の参加を確認できませんでした'),
      ),
      isTrue,
    );
  });

  test('子ルームの参加失敗は例外として伝播する', () async {
    when(() => client.joinRoom(_roomId, via: any(named: 'via')))
        .thenThrow(Exception('forbidden'));
    const entry = RoomEntry(
      roomId: _roomId,
      name: 'room',
      kind: RoomKind.text,
      joined: false,
    );

    await expectLater(joinRoom(client, entry), throwsA(isA<Exception>()));
  });

  group('resolveJoinVia', () {
    test('via の空文字・重複を落とす', () {
      expect(
        resolveJoinVia(_roomId, const ['', 'hs.example.org', 'hs.example.org']),
        ['hs.example.org'],
      );
    });

    test('ポート付きサーバー名は : 以降をそのまま使う', () {
      expect(resolveJoinVia('!id:example.org:8448', const []), [
        'example.org:8448',
      ]);
    });

    test('ドメイン部が空・エイリアス・Room v12 形式では null', () {
      expect(resolveJoinVia('!id:', const []), isNull);
      expect(resolveJoinVia('#alias:example.org', const []), isNull);
      expect(resolveJoinVia('!opaqueRoomId', const []), isNull);
    });
  });

  group('参加時の診断情報とログ', () {
    test('resolveJoinViaDetail は via と解決元を返す', () {
      final child = resolveJoinViaDetail(_roomId, const [
        '',
        'hs.example.org',
        'hs.example.org',
      ]);
      expect(child.via, ['hs.example.org']);
      expect(child.source, JoinViaSource.spaceChild);

      final domain = resolveJoinViaDetail(_roomId, const []);
      expect(domain.via, ['example.org']);
      expect(domain.source, JoinViaSource.roomIdDomain);

      final v12 = resolveJoinViaDetail('!opaqueRoomId', const []);
      expect(v12.via, isNull);
      expect(v12.source, JoinViaSource.none);

      final alias = resolveJoinViaDetail('#alias:example.org', const []);
      expect(alias.via, isNull);
      expect(alias.source, JoinViaSource.none);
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

    test('formatJoinErrorDetail は MatrixException の詳細を整形する', () {
      final badJson = MatrixException.fromJson({
        'errcode': 'M_BAD_JSON',
        'error': 'Bad JSON',
      });
      final badJsonDetail = formatJoinErrorDetail(badJson);
      expect(badJsonDetail, contains('status=null'));
      expect(badJsonDetail, contains('errcode=M_BAD_JSON'));
      expect(badJsonDetail, contains('error=Bad JSON'));

      final limited = MatrixException.fromJson({
        'errcode': 'M_LIMIT_EXCEEDED',
        'error': 'Too Many Requests',
        'retry_after_ms': 1500,
        'session': 'sess-1',
      });
      limited.response = http.Response(
        '{}',
        429,
        request: http.Request(
          'POST',
          Uri.parse(
            'https://hs.example.org/_matrix/client/v3/join/!room:example.org'
            '?via=a.example.org&access_token=secret',
          ),
        ),
      );
      final limitedDetail = formatJoinErrorDetail(limited);
      expect(limitedDetail, contains('status=429'));
      expect(limitedDetail, contains('errcode=M_LIMIT_EXCEEDED'));
      expect(limitedDetail, contains('error=Too Many Requests'));
      expect(limitedDetail, contains('retryAfterMs=1500'));
      expect(
        limitedDetail,
        contains(
          'request=/_matrix/client/v3/join/!room:example.org'
          '?via=a.example.org',
        ),
      );
      expect(limitedDetail, contains('session=sess-1'));
      expect(limitedDetail, isNot(contains('access_token')));

      final other = formatJoinErrorDetail(Exception('boom'));
      expect(other, startsWith('type='));
    });

    test('joinRoomAndWait は開始 INFO と失敗 WARNING を出して再送出する', () async {
      final error = MatrixException.fromJson({
        'errcode': 'M_FORBIDDEN',
        'error': 'not allowed',
      });
      when(() => client.joinRoom(_roomId, via: any(named: 'via')))
          .thenThrow(error);
      final records = <lg.LogRecord>[];
      final logSub = lg.Logger.root.onRecord.listen(records.add);
      addTearDown(logSub.cancel);

      await expectLater(
        joinRoomAndWait(client, _roomId, via: ['hs.example.org']),
        throwsA(same(error)),
      );

      final info = records.where(
        (r) =>
            r.loggerName == 'spaces' &&
            r.level == lg.Level.INFO &&
            r.message.contains('ルーム参加を開始します'),
      );
      expect(info, hasLength(1));
      expect(info.single.message, contains('roomId=$_roomId'));
      expect(info.single.message, contains('rawVia=[hs.example.org]'));
      expect(info.single.message, contains('resolvedVia=[hs.example.org]'));
      expect(info.single.message, contains('viaSource=explicit'));

      final warning = records.where(
        (r) =>
            r.loggerName == 'spaces' &&
            r.level == lg.Level.WARNING &&
            r.message.contains('ルーム参加 API が失敗しました'),
      );
      expect(warning, hasLength(1));
      expect(warning.single.message, contains('roomId=$_roomId'));
      expect(warning.single.message, contains('errcode=M_FORBIDDEN'));
      expect(warning.single.error, isNull);
      expect(warning.single.stackTrace, isNotNull);
    });

    test('joinRoom は RoomEntry の診断情報を含めて INFO/WARNING を出す', () async {
      final error = MatrixException.fromJson({
        'errcode': 'M_FORBIDDEN',
        'error': 'not allowed',
      });
      when(() => client.joinRoom(_roomId, via: any(named: 'via')))
          .thenThrow(error);
      const entry = RoomEntry(
        roomId: _roomId,
        name: 'room',
        kind: RoomKind.text,
        joined: false,
        via: ['hs.example.org'],
        canonicalAlias: '#general:example.org',
        parentSpaceId: '!sub:example.org',
        parentSpaceJoined: true,
        parentSpaceVia: ['sub.example.org'],
      );
      final records = <lg.LogRecord>[];
      final logSub = lg.Logger.root.onRecord.listen(records.add);
      addTearDown(logSub.cancel);

      await expectLater(joinRoom(client, entry), throwsA(same(error)));

      final info = records.where(
        (r) =>
            r.loggerName == 'spaces' &&
            r.level == lg.Level.INFO &&
            r.message.contains('ルーム参加を開始します'),
      );
      expect(info, hasLength(1));
      final message = info.single.message;
      expect(message, contains('roomIdHasDomain=true'));
      expect(message, contains('canonicalAlias=#general:example.org'));
      expect(message, contains('rawVia=[hs.example.org]'));
      expect(message, contains('viaSource=spaceChild'));
      expect(message, contains('parentSpaceId=!sub:example.org'));
      expect(message, contains('parentSpaceJoined=true'));
      expect(message, contains('parentRawVia=[sub.example.org]'));
      expect(message, contains('parentResolvedVia=[sub.example.org]'));
      expect(message, contains('parentViaSource=spaceChild'));

      final warning = records.where(
        (r) =>
            r.loggerName == 'spaces' &&
            r.level == lg.Level.WARNING &&
            r.message.contains('ルーム参加 API が失敗しました'),
      );
      expect(warning, hasLength(1));
      expect(warning.single.message, contains('errcode=M_FORBIDDEN'));
      expect(warning.single.error, isNull);
      expect(warning.single.stackTrace, isNotNull);
    });

    test('未参加の親スペース参加前に INFO、失敗時に詳細付き WARNING を出す', () async {
      final calls = recordJoins();
      final error = MatrixException.fromJson({
        'errcode': 'M_FORBIDDEN',
        'error': 'parent denied',
      });
      when(() => client.joinRoom('!sub:example.org', via: any(named: 'via')))
          .thenThrow(error);
      const entry = RoomEntry(
        roomId: _roomId,
        name: 'room',
        kind: RoomKind.text,
        joined: false,
        via: ['child.example.org'],
        parentSpaceId: '!sub:example.org',
        parentSpaceJoined: false,
        parentSpaceVia: ['sub.example.org'],
      );
      final records = <lg.LogRecord>[];
      final logSub = lg.Logger.root.onRecord.listen(records.add);
      addTearDown(logSub.cancel);

      await joinRoom(client, entry);

      expect(calls.map((c) => c.id), [_roomId]);
      final parentInfo = records.where(
        (r) =>
            r.loggerName == 'spaces' &&
            r.level == lg.Level.INFO &&
            r.message.contains('親スペース !sub:example.org に参加します'),
      );
      expect(parentInfo, hasLength(1));
      expect(
        parentInfo.single.message,
        contains('resolvedVia=[sub.example.org]'),
      );
      final parentWarning = records.where(
        (r) =>
            r.loggerName == 'spaces' &&
            r.level == lg.Level.WARNING &&
            r.message.contains('親スペース !sub:example.org に参加できませんでした'),
      );
      expect(parentWarning, hasLength(1));
      expect(
        parentWarning.single.message,
        contains('resolvedVia=[sub.example.org]'),
      );
      expect(parentWarning.single.message, contains('errcode=M_FORBIDDEN'));
      expect(parentWarning.single.error, isNull);
      expect(parentWarning.single.stackTrace, isNotNull);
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
      final invalid = _RawUri(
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

    test('joinRoomAndWait 直接呼び出し（via なし）は viaSource=none を記録する', () async {
      when(() => client.joinRoom(_roomId, via: any(named: 'via')))
          .thenAnswer((inv) async {
            final id = inv.positionalArguments.first as String;
            syncClient.onSync.add(joinedSync(id));
            return RoomId(id);
          });
      final records = <lg.LogRecord>[];
      final logSub = lg.Logger.root.onRecord.listen(records.add);
      addTearDown(logSub.cancel);

      await joinRoomAndWait(client, _roomId);

      final info = records.singleWhere(
        (r) =>
            r.loggerName == 'spaces' &&
            r.level == lg.Level.INFO &&
            r.message.contains('ルーム参加を開始します'),
      );
      expect(info.message, contains('resolvedVia=null'));
      expect(info.message, contains('viaSource=none'));
      verify(() => client.joinRoom(_roomId, via: null)).called(1);
    });

    test('joinRoomAndWait は Room v12 ID でも via なしを正しく記録する', () async {
      const v12 = '!opaqueRoomId';
      when(() => client.joinRoom(v12, via: any(named: 'via')))
          .thenAnswer((_) async {
            syncClient.onSync.add(joinedSync(v12));
            return const RoomId(v12);
          });
      final records = <lg.LogRecord>[];
      final logSub = lg.Logger.root.onRecord.listen(records.add);
      addTearDown(logSub.cancel);

      await joinRoomAndWait(client, v12);

      final info = records.singleWhere(
        (r) =>
            r.loggerName == 'spaces' &&
            r.level == lg.Level.INFO &&
            r.message.contains('ルーム参加を開始します'),
      );
      expect(info.message, contains('roomId=$v12'));
      expect(info.message, contains('roomIdHasDomain=false'));
      expect(info.message, contains('resolvedVia=null'));
      expect(info.message, contains('viaSource=none'));
    });

    test('joinRoomAndWait は複数 via を順序通り記録して渡す', () async {
      const via = ['a.example.org', 'b.example.org'];
      when(() => client.joinRoom(_roomId, via: any(named: 'via')))
          .thenAnswer((inv) async {
            final id = inv.positionalArguments.first as String;
            syncClient.onSync.add(joinedSync(id));
            return RoomId(id);
          });
      final records = <lg.LogRecord>[];
      final logSub = lg.Logger.root.onRecord.listen(records.add);
      addTearDown(logSub.cancel);

      await joinRoomAndWait(client, _roomId, via: via);

      final info = records.singleWhere(
        (r) =>
            r.loggerName == 'spaces' &&
            r.level == lg.Level.INFO &&
            r.message.contains('ルーム参加を開始します'),
      );
      expect(info.message, contains('rawVia=[a.example.org,b.example.org]'));
      expect(
        info.message,
        contains('resolvedVia=[a.example.org,b.example.org]'),
      );
      expect(info.message, contains('viaSource=explicit'));
      verify(() => client.joinRoom(_roomId, via: via)).called(1);
    });

    test('joinRoomAndWait の失敗ログは例外本文の改行・機密を漏らさない', () async {
      final error = MatrixException.fromJson({
        'errcode': 'M_FORBIDDEN',
        'error': 'denied\naccess_token=secret-value',
        'access_token': 'raw-secret',
      });
      when(() => client.joinRoom(_roomId, via: any(named: 'via')))
          .thenThrow(error);
      final records = <lg.LogRecord>[];
      final logSub = lg.Logger.root.onRecord.listen(records.add);
      addTearDown(logSub.cancel);

      await expectLater(
        joinRoomAndWait(client, _roomId, via: ['hs.example.org']),
        throwsA(same(error)),
      );

      final warnings = records
          .where(
            (r) =>
                r.loggerName == 'spaces' &&
                r.level == lg.Level.WARNING &&
                r.message.contains('ルーム参加 API が失敗しました'),
          )
          .toList();
      expect(warnings, hasLength(1));
      final warning = warnings.single;
      expect(warning.message.contains('\n'), isFalse);
      expect(warning.message.contains('\r'), isFalse);
      expect(warning.message, isNot(contains('secret-value')));
      expect(warning.message, isNot(contains('raw-secret')));
      expect(
        warning.message.length,
        lessThanOrEqualTo(maxDiagnosticLineLength),
      );
      expect(warning.error, isNull);
      expect(warning.stackTrace, isNotNull);
    });

    test('formatJoinAttemptLogForClient はモックの例外・null でも落ちない', () {
      when(() => client.getRoomById(any())).thenThrow(StateError('room'));
      when(() => client.homeserver).thenThrow(StateError('hs'));
      when(() => client.userID).thenThrow(StateError('user'));
      final log = formatJoinAttemptLogForClient(client, _roomId);
      expect(log, contains('roomId=$_roomId'));
      expect(log, contains('localMembership=null'));
      expect(log, contains('homeserver=null'));
    });

    test(
      'formatJoinAttemptLogForClient は homeserver が null なら userID のドメインを使う',
      () {
        when(() => client.homeserver).thenReturn(null);
        when(() => client.userID)
            .thenReturn(const UserId('@me:fallback.example.org'));
        final log = formatJoinAttemptLogForClient(client, _roomId);
        expect(log, contains('homeserver=fallback.example.org'));
      },
    );

    test(
      'formatJoinAttemptLogForClient は homeserver・userID が両方失敗しても null にする',
      () {
        when(() => client.homeserver).thenReturn(null);
        when(() => client.userID).thenThrow(StateError('user'));
        final log = formatJoinAttemptLogForClient(client, _roomId);
        expect(log, contains('homeserver=null'));
      },
    );

    test('room.membership が例外でも format と待機が落ちない', () async {
      final room = _MockRoom();
      when(() => room.membership).thenThrow(StateError('membership'));
      when(() => client.getRoomById(any())).thenReturn(room);
      expect(
        formatJoinAttemptLogForClient(client, _roomId),
        contains('localMembership=null'),
      );
      await expectLater(
        waitForRoomJoinInSync(
          client,
          const RoomId(_roomId),
          syncTimeout: const Duration(milliseconds: 10),
        ),
        completes,
      );
    });

    test('room.membership が null でも format と待機が落ちない', () async {
      final room = _MockRoom();
      final dynamic dynamicRoom = room;
      when(() => dynamicRoom.membership).thenAnswer((_) => null);
      when(() => client.getRoomById(any())).thenReturn(room);
      expect(
        formatJoinAttemptLogForClient(client, _roomId),
        contains('localMembership=null'),
      );
      await expectLater(
        waitForRoomJoinInSync(
          client,
          const RoomId(_roomId),
          syncTimeout: const Duration(milliseconds: 10),
        ),
        completes,
      );
    });

    test('getRoomById が例外でも joinRoomAndWait は完了する', () async {
      when(() => client.getRoomById(any())).thenThrow(StateError('room'));
      when(() => client.joinRoom(any(), via: any(named: 'via')))
          .thenAnswer((inv) async {
            final id = inv.positionalArguments.first as String;
            syncClient.onSync.add(joinedSync(id));
            return RoomId(id);
          });
      await expectLater(joinRoomAndWait(client, _roomId), completes);
    });

    test('親スペース ID の改行・機密を含む失敗ログも 1 行に抑え子へ続行する', () async {
      final calls = recordJoins();
      final error = MatrixException.fromJson({
        'errcode': 'M_FORBIDDEN',
        'error': 'denied\naccess_token=parent-secret',
      });
      when(() => client.joinRoom('!sub\n:example.org', via: any(named: 'via')))
          .thenThrow(error);
      const entry = RoomEntry(
        roomId: _roomId,
        name: 'room',
        kind: RoomKind.text,
        joined: false,
        via: ['child.example.org'],
        parentSpaceId: '!sub\n:example.org',
        parentSpaceJoined: false,
        parentSpaceVia: ['sub.example.org'],
      );
      final records = <lg.LogRecord>[];
      final logSub = lg.Logger.root.onRecord.listen(records.add);
      addTearDown(logSub.cancel);

      await joinRoom(client, entry);

      expect(calls.map((c) => c.id), [_roomId]);
      final parentLogs = records
          .where((r) => r.loggerName == 'spaces' && r.message.contains('親スペース'))
          .toList();
      expect(parentLogs, hasLength(2));
      for (final record in parentLogs) {
        expect(record.message.contains('\n'), isFalse);
        expect(record.message.contains('\r'), isFalse);
        expect(record.message, isNot(contains('parent-secret')));
        expect(
          record.message.length,
          lessThanOrEqualTo(maxDiagnosticLineLength),
        );
        expect(record.error, isNull);
      }
      final parentWarning = parentLogs.singleWhere(
        (r) => r.level == lg.Level.WARNING,
      );
      expect(parentWarning.message, contains('errcode=M_FORBIDDEN'));
      expect(parentWarning.stackTrace, isNotNull);
    });

    test('joinInvitedRoom は INFO/WARNING 診断ログを出力して例外を再送出する', () async {
      final room = _MockRoom();
      when(() => room.client).thenReturn(client);
      when(() => room.id).thenReturn(const RoomId(_roomId));
      when(() => room.canonicalAlias)
          .thenReturn(const RoomAlias('#invited:example.org'));
      when(() => room.membership).thenReturn(Membership.invite);
      when(() => client.getRoomById(const RoomId(_roomId))).thenReturn(room);
      final error = MatrixException.fromJson({
        'errcode': 'M_BAD_JSON',
        'error': 'M_BAD_JSON: Event does not have an origin server name.',
      });
      when(() => room.join()).thenThrow(error);
      final records = <lg.LogRecord>[];
      final logSub = lg.Logger.root.onRecord.listen(records.add);
      addTearDown(logSub.cancel);

      await expectLater(joinInvitedRoom(room), throwsA(same(error)));

      final spacesLogs = records
          .where((r) => r.loggerName == 'spaces')
          .toList();
      expect(spacesLogs, hasLength(2));
      expect(spacesLogs[0].level, lg.Level.INFO);
      expect(spacesLogs[0].message, contains('roomId=$_roomId'));
      expect(
        spacesLogs[0].message,
        contains('canonicalAlias=#invited:example.org'),
      );
      expect(spacesLogs[0].message, contains('localMembership=invite'));
      expect(spacesLogs[1].level, lg.Level.WARNING);
      expect(spacesLogs[1].message, contains('errcode=M_BAD_JSON'));
      expect(spacesLogs[1].error, isNull);
      expect(spacesLogs[1].stackTrace, isNotNull);
    });
  });
}
