// サイドバーからのルーム参加（Issue #99）のテスト。

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart' as lg;
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/features/spaces/space_actions.dart';
import 'package:sardry/features/spaces/space_tree.dart';

import 'join_room_test_helpers.dart';

void main() {
  late MockClient client;
  late Client syncClient;

  setUpAll(() {
    registerFallbackValue(<String>[]);
    registerFallbackValue(const RoomId('!fallback:example.org'));
  });

  setUp(() {
    client = MockClient();
    // onSync は本物のブロードキャストストリームを使う。
    syncClient = Client('join-room-test', database: FakeDb());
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
      roomId: testRoomId,
      name: 'room',
      kind: RoomKind.text,
      joined: false,
      via: ['hs.example.org', 'hs.example.org'],
    );

    await joinRoom(client, entry);

    final via =
        verify(() => client.joinRoom(testRoomId, via: captureAny(named: 'via')))
                .captured
                .single
            as List<String>?;
    expect(via, ['hs.example.org']);
  });

  test('via が空なら `!id:server` のドメイン部を via に使う', () async {
    recordJoins();
    const entry = RoomEntry(
      roomId: testRoomId,
      name: 'room',
      kind: RoomKind.text,
      joined: false,
    );

    await joinRoom(client, entry);

    final via =
        verify(() => client.joinRoom(testRoomId, via: captureAny(named: 'via')))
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
      roomId: testRoomId,
      name: 'room',
      kind: RoomKind.text,
      joined: false,
      via: ['child.example.org'],
      parentSpaceId: '!sub:example.org',
      parentSpaceJoined: false,
      parentSpaceVia: ['sub.example.org'],
    );

    await joinRoom(client, entry);

    expect(calls.map((c) => c.id), ['!sub:example.org', testRoomId]);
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
      roomId: testRoomId,
      name: 'room',
      kind: RoomKind.text,
      joined: false,
      via: ['child.example.org'],
      parentSpaceId: '!sub:example.org',
      parentSpaceJoined: false,
      parentSpaceVia: ['sub.example.org'],
    );

    await joinRoom(client, entry);

    verify(() => client.joinRoom(testRoomId, via: any(named: 'via'))).called(1);
  });

  test('join 後にローカルで参加済みなら同期を待たずに完了する', () async {
    final room = MockRoom();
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
      roomId: testRoomId,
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
      testRoomId,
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
        testRoomId,
        syncTimeout: const Duration(milliseconds: 20),
      ).timeout(const Duration(seconds: 2)),
      completes,
    );
  });

  test('join 中に onSync がエラー・終了しても未処理例外を出さず完了する', () async {
    for (final closeStream in [false, true]) {
      syncClient = Client('join-room-test', database: FakeDb());
      when(() => client.onSync).thenReturn(syncClient.onSync);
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
          testRoomId,
          syncTimeout: const Duration(seconds: 2),
        );
        // join の応答前に onSync をエラーまたは終了にする。
        final closed = closeStream ? syncClient.onSync.close() : null;
        if (!closeStream) syncClient.onSync.addError(StateError('sync failed'));
        await Future<void>.delayed(Duration.zero);
        joinCompleter.complete(const RoomId(testRoomId));
        expect(await future, const RoomId(testRoomId));
        if (closed != null) await closed;
      }, (e, _) => errors.add(e));
      expect(errors, isEmpty);
      final warning = records.singleWhere(
        (r) =>
            r.loggerName == 'spaces' &&
            r.level == lg.Level.WARNING &&
            r.message.contains('ルーム $testRoomId の参加を確認できませんでした'),
      );
      expect(warning.message, contains('type=StateError'));
      expect(warning.message, contains('message='));
      if (!closeStream) expect(warning.message, contains('sync failed'));
    }
  });

  test('子ルームの参加失敗は例外として伝播する', () async {
    when(() => client.joinRoom(testRoomId, via: any(named: 'via')))
        .thenThrow(Exception('forbidden'));
    const entry = RoomEntry(
      roomId: testRoomId,
      name: 'room',
      kind: RoomKind.text,
      joined: false,
    );

    await expectLater(joinRoom(client, entry), throwsA(isA<Exception>()));
  });

  group('resolveJoinVia', () {
    test('via の正規化・ドメイン補完・null 条件を扱う', () {
      expect(
        resolveJoinVia(testRoomId, const [
          '',
          'hs.example.org',
          'hs.example.org',
        ]),
        ['hs.example.org'],
      );
      expect(resolveJoinVia('!id:example.org:8448', const []), [
        'example.org:8448',
      ]);
      expect(resolveJoinVia('!id:', const []), isNull);
      expect(resolveJoinVia('#alias:example.org', const []), isNull);
      expect(resolveJoinVia('!opaqueRoomId', const []), isNull);
    });
  });

  group('参加時の診断情報とログ', () {
    test('resolveJoinViaDetail は via と解決元を返す', () {
      final child = resolveJoinViaDetail(testRoomId, const [
        '',
        'hs.example.org',
        'hs.example.org',
      ]);
      expect(child.via, ['hs.example.org']);
      expect(child.source, JoinViaSource.spaceChild);
      final domain = resolveJoinViaDetail(testRoomId, const []);
      expect(domain.via, ['example.org']);
      expect(domain.source, JoinViaSource.roomIdDomain);
      final v12 = resolveJoinViaDetail('!opaqueRoomId', const []);
      expect(v12.via, isNull);
      expect(v12.source, JoinViaSource.none);
      final alias = resolveJoinViaDetail('#alias:example.org', const []);
      expect(alias.via, isNull);
      expect(alias.source, JoinViaSource.none);
      final explicit = resolveJoinViaDetail(testRoomId, const [
        'hs.example.org',
      ], nonEmptySource: JoinViaSource.explicit);
      expect(explicit.via, ['hs.example.org']);
      expect(explicit.source, JoinViaSource.explicit);
      final emptyExplicit = resolveJoinViaDetail(testRoomId, const [
        '',
      ], nonEmptySource: JoinViaSource.explicit);
      expect(emptyExplicit.via, ['example.org']);
      expect(emptyExplicit.source, JoinViaSource.roomIdDomain);
      final emptyV12 = resolveJoinViaDetail('!opaqueRoomId', const [
        '',
      ], nonEmptySource: JoinViaSource.explicit);
      expect(emptyV12.via, isNull);
      expect(emptyV12.source, JoinViaSource.none);
    });

    test('joinRoom の viaSource は via 非空時のみ採用し空時はフォールバックする', () async {
      final calls = recordJoins();
      final records = <lg.LogRecord>[];
      final logSub = lg.Logger.root.onRecord.listen(records.add);
      addTearDown(logSub.cancel);
      final cases = <(String, List<String>)>[
        (testRoomId, ['hs.example.org']),
        (testRoomId, const []),
        ('!opaqueRoomId', const []),
        (testRoomId, const ['']),
        ('!opaqueRoomId', const ['']),
      ];
      for (final (roomId, via) in cases) {
        await joinRoom(
          client,
          RoomEntry(
            roomId: roomId,
            name: 'room',
            kind: RoomKind.text,
            joined: false,
            via: via,
          ),
          viaSource: JoinViaSource.explicit,
        );
      }
      expect(calls.map((c) => c.via).toList(), [
        ['hs.example.org'],
        ['example.org'],
        null,
        ['example.org'],
        null,
      ]);
      final infos = records
          .where(
            (r) =>
                r.loggerName == 'spaces' &&
                r.level == lg.Level.INFO &&
                r.message.contains('ルーム参加を開始します'),
          )
          .map((r) => r.message)
          .toList();
      expect(infos, hasLength(5));
      expect(infos[0], contains('viaSource=explicit'));
      expect(infos[1], contains('viaSource=roomIdDomain'));
      expect(infos[2], contains('viaSource=none'));
      expect(infos[3], contains('viaSource=roomIdDomain'));
      expect(infos[3], contains('resolvedVia=[example.org]'));
      expect(infos[4], contains('viaSource=none'));
      expect(infos[4], contains('resolvedVia=null'));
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
      when(() => client.joinRoom(testRoomId, via: any(named: 'via')))
          .thenThrow(error);
      final records = <lg.LogRecord>[];
      final logSub = lg.Logger.root.onRecord.listen(records.add);
      addTearDown(logSub.cancel);
      await expectLater(
        joinRoomAndWait(client, testRoomId, via: ['hs.example.org']),
        throwsA(same(error)),
      );
      final info = records.where(
        (r) =>
            r.loggerName == 'spaces' &&
            r.level == lg.Level.INFO &&
            r.message.contains('ルーム参加を開始します'),
      );
      expect(info, hasLength(1));
      expect(info.single.message, contains('roomId=$testRoomId'));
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
      expect(warning.single.message, contains('roomId=$testRoomId'));
      expect(warning.single.message, contains('errcode=M_FORBIDDEN'));
      expect(warning.single.error, isNull);
      expect(warning.single.stackTrace, isNotNull);
    });

    test('joinRoom は RoomEntry の診断情報を含めて INFO/WARNING を出す', () async {
      final error = MatrixException.fromJson({
        'errcode': 'M_FORBIDDEN',
        'error': 'not allowed',
      });
      when(() => client.joinRoom(testRoomId, via: any(named: 'via')))
          .thenThrow(error);
      const entry = RoomEntry(
        roomId: testRoomId,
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
        roomId: testRoomId,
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
      expect(calls.map((c) => c.id), [testRoomId]);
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

    test('joinRoomAndWait の via なし直接呼び出しは viaSource=none を記録する', () async {
      const v12 = '!opaqueRoomId';
      when(() => client.joinRoom(any(), via: any(named: 'via')))
          .thenAnswer((inv) async {
            final id = inv.positionalArguments.first as String;
            syncClient.onSync.add(joinedSync(id));
            return RoomId(id);
          });
      final records = <lg.LogRecord>[];
      final logSub = lg.Logger.root.onRecord.listen(records.add);
      addTearDown(logSub.cancel);
      await joinRoomAndWait(client, testRoomId);
      await joinRoomAndWait(client, v12);
      final infos = records
          .where(
            (r) =>
                r.loggerName == 'spaces' &&
                r.level == lg.Level.INFO &&
                r.message.contains('ルーム参加を開始します'),
          )
          .map((r) => r.message)
          .toList();
      expect(infos, hasLength(2));
      expect(infos[0], contains('roomId=$testRoomId'));
      expect(infos[0], contains('resolvedVia=null'));
      expect(infos[0], contains('viaSource=none'));
      expect(infos[1], contains('roomId=$v12'));
      expect(infos[1], contains('roomIdHasDomain=false'));
      expect(infos[1], contains('resolvedVia=null'));
      expect(infos[1], contains('viaSource=none'));
      verify(() => client.joinRoom(testRoomId, via: null)).called(1);
      verify(() => client.joinRoom(v12, via: null)).called(1);
    });

    test('joinRoomAndWait は複数 via を順序通り記録して渡す', () async {
      const via = ['a.example.org', 'b.example.org'];
      when(() => client.joinRoom(testRoomId, via: any(named: 'via')))
          .thenAnswer((inv) async {
            final id = inv.positionalArguments.first as String;
            syncClient.onSync.add(joinedSync(id));
            return RoomId(id);
          });
      final records = <lg.LogRecord>[];
      final logSub = lg.Logger.root.onRecord.listen(records.add);
      addTearDown(logSub.cancel);
      await joinRoomAndWait(client, testRoomId, via: via);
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
      verify(() => client.joinRoom(testRoomId, via: via)).called(1);
    });

    test('joinRoomAndWait の失敗ログは例外本文の改行・機密を漏らさない', () async {
      final error = MatrixException.fromJson({
        'errcode': 'M_FORBIDDEN',
        'error': 'denied\naccess_token=secret-value',
        'access_token': 'raw-secret',
      });
      when(() => client.joinRoom(testRoomId, via: any(named: 'via')))
          .thenThrow(error);
      final records = <lg.LogRecord>[];
      final logSub = lg.Logger.root.onRecord.listen(records.add);
      addTearDown(logSub.cancel);
      await expectLater(
        joinRoomAndWait(client, testRoomId, via: ['hs.example.org']),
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

    test('長い roomId・via・raw でもログは上限内に収まり例外詳細を残す', () async {
      final longRoomId = '!${'r' * 400}:${'s' * 100}.example.org';
      final longVia = [
        for (var i = 0; i < 10; i++) '${'via$i-' * 60}.example.org',
      ];
      final longRaw = [
        for (var i = 0; i < 12; i++) '${'raw$i-' * 60}.example.org',
      ];
      final error = MatrixException.fromJson({
        'errcode': 'M_FORBIDDEN',
        'error': 'not allowed',
      });
      when(() => client.joinRoom(any(), via: any(named: 'via')))
          .thenThrow(error);
      final records = <lg.LogRecord>[];
      final logSub = lg.Logger.root.onRecord.listen(records.add);
      addTearDown(logSub.cancel);
      await expectLater(
        joinRoomAndWait(
          client,
          longRoomId,
          via: longVia,
          rawVia: longRaw,
          resolvedVia: longVia,
          viaSource: JoinViaSource.spaceChild,
          canonicalAlias: '#${'a' * 200}:example.org',
          parentSpaceId: '!${'p' * 300}:example.org',
          parentSpaceJoined: false,
          parentRawVia: longRaw,
          parentResolvedVia: longVia,
          parentViaSource: JoinViaSource.spaceChild,
        ),
        throwsA(same(error)),
      );
      final info = records.where(
        (r) =>
            r.loggerName == 'spaces' &&
            r.level == lg.Level.INFO &&
            r.message.contains('ルーム参加を開始します'),
      );
      final warning = records.where(
        (r) =>
            r.loggerName == 'spaces' &&
            r.level == lg.Level.WARNING &&
            r.message.contains('ルーム参加 API が失敗しました'),
      );
      expect(info, hasLength(1));
      expect(warning, hasLength(1));
      for (final record in [info.single, warning.single]) {
        expect(
          record.message.length,
          lessThanOrEqualTo(maxDiagnosticLineLength),
        );
        expect(record.message.contains('\n'), isFalse);
      }
      expect(warning.single.message, contains('detail='));
      expect(warning.single.message, contains('errcode=M_FORBIDDEN'));
      expect(warning.single.message, contains('error=not allowed'));
    });

    test('formatJoinAttemptLogForClient はモックの例外・null でも落ちない', () {
      when(() => client.getRoomById(any())).thenThrow(StateError('room'));
      when(() => client.homeserver).thenThrow(StateError('hs'));
      when(() => client.userID).thenThrow(StateError('user'));
      final log = formatJoinAttemptLogForClient(client, testRoomId);
      expect(log, contains('roomId=$testRoomId'));
      expect(log, contains('localMembership=null'));
      expect(log, contains('homeserver=null'));
    });

    test('formatJoinAttemptLogForClient は homeserver 未取得時のフォールバックを扱う', () {
      when(() => client.homeserver).thenReturn(null);
      when(() => client.userID)
          .thenReturn(const UserId('@me:fallback.example.org'));
      expect(
        formatJoinAttemptLogForClient(client, testRoomId),
        contains('homeserver=fallback.example.org'),
      );
      when(() => client.userID).thenThrow(StateError('user'));
      expect(
        formatJoinAttemptLogForClient(client, testRoomId),
        contains('homeserver=null'),
      );
    });

    test('room.membership が例外・null でも format と待機が落ちない', () async {
      final room = MockRoom();
      final dynamic dynamicRoom = room;
      for (final throws in [true, false]) {
        if (throws) {
          when(() => room.membership).thenThrow(StateError('membership'));
        } else {
          when(() => dynamicRoom.membership).thenAnswer((_) => null);
        }
        when(() => client.getRoomById(any())).thenReturn(room);
        expect(
          formatJoinAttemptLogForClient(client, testRoomId),
          contains('localMembership=null'),
        );
        await expectLater(
          waitForRoomJoinInSync(
            client,
            const RoomId(testRoomId),
            syncTimeout: const Duration(milliseconds: 10),
          ),
          completes,
        );
      }
    });

    test('getRoomById が例外でも joinRoomAndWait は完了する', () async {
      when(() => client.getRoomById(any())).thenThrow(StateError('room'));
      when(() => client.joinRoom(any(), via: any(named: 'via')))
          .thenAnswer((inv) async {
            final id = inv.positionalArguments.first as String;
            syncClient.onSync.add(joinedSync(id));
            return RoomId(id);
          });
      await expectLater(joinRoomAndWait(client, testRoomId), completes);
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
        roomId: testRoomId,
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
      expect(calls.map((c) => c.id), [testRoomId]);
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
      final room = MockRoom();
      when(() => room.client).thenReturn(client);
      when(() => room.id).thenReturn(const RoomId(testRoomId));
      when(() => room.canonicalAlias)
          .thenReturn(const RoomAlias('#invited:example.org'));
      when(() => room.membership).thenReturn(Membership.invite);
      when(() => client.getRoomById(const RoomId(testRoomId))).thenReturn(room);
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
      expect(spacesLogs[0].message, contains('roomId=$testRoomId'));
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
