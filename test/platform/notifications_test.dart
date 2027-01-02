// 通知からの起動（終了状態から通知をタップした場合）とルーム解決のテスト。

import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matrix/matrix.dart';
// ignore: implementation_imports
import 'package:matrix/src/utils/cached_stream_controller.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/platform/notification_common.dart';
import 'package:sardry/platform/notification_settings.dart';
import 'package:sardry/platform/notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _MockEvent extends Mock implements Event {}

class _FakeDb extends Fake implements DatabaseApi {}

class _FakeInitializationSettings extends Fake
    implements InitializationSettings {}

class _MockPlugin extends Mock implements FlutterLocalNotificationsPlugin {
  final calls = <String>[];
  bool? initializeResult = true;
  Object? initializeError;
  Object? launchDetailsError;
  NotificationAppLaunchDetails? launchDetails;
  Completer<NotificationAppLaunchDetails?>? launchCompleter;
  NotificationResponse? responseDuringInitialize;
  DidReceiveNotificationResponseCallback? onResponse;
}

_MockPlugin _fakePlugin() {
  final plugin = _MockPlugin();
  when(
    () => plugin.initialize(
      settings: any(named: 'settings'),
      onDidReceiveNotificationResponse: any(
        named: 'onDidReceiveNotificationResponse',
      ),
    ),
  ).thenAnswer((invocation) async {
    plugin.calls.add('initialize');
    final callback =
        invocation.namedArguments[#onDidReceiveNotificationResponse]
            as DidReceiveNotificationResponseCallback?;
    plugin.onResponse = callback;
    final duringInitialize = plugin.responseDuringInitialize;
    if (duringInitialize != null) callback?.call(duringInitialize);
    final error = plugin.initializeError;
    if (error != null) throw error;
    return plugin.initializeResult;
  });
  when(() => plugin.getNotificationAppLaunchDetails()).thenAnswer((_) async {
    plugin.calls.add('getNotificationAppLaunchDetails');
    final error = plugin.launchDetailsError;
    if (error != null) throw error;
    final completer = plugin.launchCompleter;
    if (completer != null) return completer.future;
    return plugin.launchDetails;
  });
  return plugin;
}

NotificationResponse _response(String? payload) => NotificationResponse(
  notificationResponseType: NotificationResponseType.selectedNotification,
  payload: payload,
);

NotificationAppLaunchDetails _launch(String? payload) =>
    NotificationAppLaunchDetails(
      true,
      notificationResponse: _response(payload),
    );

_MockRoom _joinedRoom() {
  final room = _MockRoom();
  when(() => room.membership).thenReturn(Membership.join);
  when(() => room.isSpace).thenReturn(false);
  return room;
}

NotificationService _createService({
  required Client client,
  required FlutterLocalNotificationsPlugin plugin,
  required List<String> opened,
  bool? supportsLaunchDetails,
  bool? dedupeLaunchResponse,
  Duration? launchEchoTimeout,
  NotifiedEventStore? notifiedStore,
}) {
  final service = NotificationService(
    client: client,
    settings: () => const NotificationSettings(),
    isRoomVisible: (_) => false,
    onOpenRoom: opened.add,
    plugin: plugin,
    supportsLaunchDetails: supportsLaunchDetails ?? true,
    dedupeLaunchResponse: dedupeLaunchResponse ?? false,
    launchEchoTimeout: launchEchoTimeout,
    notifiedStore: notifiedStore,
  );
  addTearDown(service.dispose);
  return service;
}

Client _testClient() => Client('test_notifications', database: _FakeDb());

void main() {
  setUpAll(() {
    registerFallbackValue(const RoomId('!fallback:example.org'));
    registerFallbackValue(_FakeInitializationSettings());
    registerFallbackValue((NotificationResponse _) {});
    registerFallbackValue(_MockEvent());
    registerFallbackValue(const NotificationDetails());
  });

  group('通知設定', () {
    bool check(
      NotificationSettings s, {
      bool self = false,
      bool dm = false,
      bool highlight = false,
      bool visible = false,
    }) => shouldNotify(
      settings: s,
      fromSelf: self,
      isDirect: dm,
      isHighlight: highlight,
      roomIsOpenAndFocused: visible,
    );

    test('既定: DM とメンションだけ通知する', () {
      const s = NotificationSettings();
      expect(check(s, dm: true), isTrue);
      expect(check(s, highlight: true), isTrue);
      expect(check(s), isFalse);
    });

    test('自分の発言・表示中のルーム・無効時は通知しない', () {
      const s = NotificationSettings();
      expect(check(s, dm: true, self: true), isFalse);
      expect(check(s, dm: true, visible: true), isFalse);
      expect(
        check(const NotificationSettings(enabled: false), dm: true),
        isFalse,
      );
    });

    test('すべて通知する設定ではグループの発言も通知する', () {
      expect(
        check(const NotificationSettings(mentionsAndDmsOnly: false)),
        isTrue,
      );
    });

    test('設定は JSON で往復できる', () {
      const s = NotificationSettings(
        enabled: false,
        mentionsAndDmsOnly: false,
        playSound: false,
        closeToTray: false,
      );
      final r = NotificationSettings.fromJson(s.toJson());
      expect(
        [r.enabled, r.mentionsAndDmsOnly, r.playSound, r.closeToTray],
        [false, false, false, false],
      );
      expect(NotificationSettings.fromJson(const {}).enabled, isTrue);
    });
  });

  group('notificationLaunchRoomId', () {
    test('起動通知でなければ null', () {
      expect(notificationLaunchRoomId(null), isNull);
      expect(
        notificationLaunchRoomId(
          NotificationAppLaunchDetails(
            false,
            notificationResponse: _response('!room:example.org'),
          ),
        ),
        isNull,
      );
    });

    test('payload が空・なしなら null', () {
      expect(
        notificationLaunchRoomId(const NotificationAppLaunchDetails(true)),
        isNull,
      );
      expect(notificationLaunchRoomId(_launch(null)), isNull);
      expect(notificationLaunchRoomId(_launch('')), isNull);
    });

    test('起動通知の payload（ルーム ID）を返す', () {
      expect(
        notificationLaunchRoomId(_launch('!room:example.org')),
        '!room:example.org',
      );
    });
  });

  group('NotificationService の起動通知', () {
    test('initialize の後に起動通知の payload を onOpenRoom へ渡す', () async {
      final plugin = _fakePlugin()
        ..launchDetails = _launch('!room:example.org');
      final opened = <String>[];
      final service = _createService(
        client: _testClient(),
        plugin: plugin,
        opened: opened,
      );

      await service.start();

      expect(opened, ['!room:example.org']);
      expect(plugin.calls, ['initialize', 'getNotificationAppLaunchDetails']);
    });

    test('initialize に失敗したら起動通知を読まない', () async {
      final plugin = _fakePlugin()
        ..initializeResult = false
        ..launchDetails = _launch('!room:example.org');
      final opened = <String>[];
      final service = _createService(
        client: _testClient(),
        plugin: plugin,
        opened: opened,
      );

      await service.start();

      expect(opened, isEmpty);
      expect(plugin.calls, ['initialize']);
    });

    test('未対応プラットフォームでは getNotificationAppLaunchDetails を呼ばない', () async {
      final plugin = _fakePlugin()
        ..launchDetails = _launch('!room:example.org');
      final opened = <String>[];
      final service = _createService(
        client: _testClient(),
        plugin: plugin,
        opened: opened,
        supportsLaunchDetails: false,
      );

      await service.start();

      expect(opened, isEmpty);
      expect(plugin.calls, ['initialize']);
    });

    test('起動通知の取得に失敗しても start は完了し、通知タップは動く', () async {
      final plugin = _fakePlugin()
        ..launchDetailsError = StateError('launch details unavailable');
      final opened = <String>[];
      final service = _createService(
        client: _testClient(),
        plugin: plugin,
        opened: opened,
      );

      await service.start();
      expect(opened, isEmpty);

      plugin.onResponse?.call(_response('!tap:example.org'));
      expect(opened, ['!tap:example.org']);
    });

    test('通知タップの payload が空・なしなら開かない', () async {
      final plugin = _fakePlugin();
      final opened = <String>[];
      final service = _createService(
        client: _testClient(),
        plugin: plugin,
        opened: opened,
      );

      await service.start();
      plugin.onResponse?.call(_response(null));
      plugin.onResponse?.call(_response(''));
      plugin.onResponse?.call(_response('!room:example.org'));

      expect(opened, ['!room:example.org']);
    });

    test('起動通知と応答コールバックの重複は 1 回だけ開く（Windows）', () async {
      final plugin = _fakePlugin()
        ..launchDetails = _launch('!room:example.org');
      final opened = <String>[];
      final service = _createService(
        client: _testClient(),
        plugin: plugin,
        opened: opened,
        dedupeLaunchResponse: true,
      );

      await service.start();
      expect(opened, ['!room:example.org']);

      // Windows は起動通知を launch details と応答コールバックの両方で返す。
      plugin.onResponse?.call(_response('!room:example.org'));
      expect(opened, ['!room:example.org']);

      // 重複を 1 回捨てた後は、通常の通知タップを処理する。
      plugin.onResponse?.call(_response('!other:example.org'));
      expect(opened, ['!room:example.org', '!other:example.org']);
    });

    test('Windows で起動通知のエコーが来なくても猶予時間後に同じルームを開ける', () async {
      final plugin = _fakePlugin()
        ..launchDetails = _launch('!room:example.org');
      final opened = <String>[];
      final service = _createService(
        client: _testClient(),
        plugin: plugin,
        opened: opened,
        dedupeLaunchResponse: true,
        launchEchoTimeout: const Duration(milliseconds: 20),
      );

      await service.start();
      expect(opened, ['!room:example.org']);

      // エコーが来ないまま猶予時間を過ぎたら、以降のタップは通常どおり開く。
      await Future<void>.delayed(const Duration(milliseconds: 40));
      plugin.onResponse?.call(_response('!room:example.org'));
      expect(opened, ['!room:example.org', '!room:example.org']);
    });

    test('Windows で別ルームの応答が先に来ても遅れて届いた起動通知のエコーを開き直さない', () async {
      final plugin = _fakePlugin()
        ..launchDetails = _launch('!room:example.org');
      final opened = <String>[];
      final service = _createService(
        client: _testClient(),
        plugin: plugin,
        opened: opened,
        dedupeLaunchResponse: true,
      );

      await service.start();
      expect(opened, ['!room:example.org']);

      plugin.onResponse?.call(_response('!other:example.org'));
      expect(opened, ['!room:example.org', '!other:example.org']);

      // 遅れて届いた起動ルームのエコーは重複として捨てる。
      plugin.onResponse?.call(_response('!room:example.org'));
      expect(opened, ['!room:example.org', '!other:example.org']);
    });

    test('起動処理中に応答コールバックが先に来たら起動通知の重複を無視する', () async {
      final plugin = _fakePlugin()
        ..responseDuringInitialize = _response('!room:example.org')
        ..launchDetails = _launch('!room:example.org');
      final opened = <String>[];
      final service = _createService(
        client: _testClient(),
        plugin: plugin,
        opened: opened,
      );

      await service.start();

      expect(opened, ['!room:example.org']);
      expect(plugin.calls, ['initialize', 'getNotificationAppLaunchDetails']);
    });
  });

  group('resolveNotificationRoom', () {
    test('未ログインなら null を返しルームを探さない', () async {
      final client = _MockClient();
      when(() => client.isLogged()).thenReturn(false);

      expect(
        await resolveNotificationRoom(client, '!room:example.org'),
        isNull,
      );
      verifyNever(() => client.getRoomById(any()));
    });

    test('roomId が空なら null', () async {
      final client = _MockClient();

      expect(await resolveNotificationRoom(client, ''), isNull);
      verifyNever(() => client.getRoomById(any()));
    });

    test('起動直後はルーム一覧の読み込み完了を待ってからルームを返す', () async {
      final client = _MockClient();
      final room = _joinedRoom();
      final loading = Completer<void>();
      when(() => client.isLogged()).thenReturn(true);
      when(() => client.roomsLoading).thenAnswer((_) => loading.future);
      when(() => client.getRoomById(any())).thenReturn(room);

      final future = resolveNotificationRoom(client, '!room:example.org');
      var completed = false;
      unawaited(future.then((_) => completed = true));
      await Future<void>.delayed(Duration.zero);
      expect(completed, isFalse);
      verifyNever(() => client.getRoomById(any()));

      loading.complete();
      expect(await future, same(room));
    });

    test('ルーム一覧の読み込みに失敗したら null', () async {
      final client = _MockClient();
      when(() => client.isLogged()).thenReturn(true);
      when(() => client.roomsLoading)
          .thenAnswer((_) => Future<void>.error(Exception('load failed')));

      expect(
        await resolveNotificationRoom(client, '!room:example.org'),
        isNull,
      );
      verifyNever(() => client.getRoomById(any()));
    });

    test('存在しない・退出済み・招待中・スペースのルームは null', () async {
      final client = _MockClient();
      when(() => client.isLogged()).thenReturn(true);
      when(() => client.roomsLoading).thenAnswer((_) => null);

      when(() => client.getRoomById(any())).thenReturn(null);
      expect(
        await resolveNotificationRoom(client, '!gone:example.org'),
        isNull,
      );

      final invited = _MockRoom();
      when(() => invited.membership).thenReturn(Membership.invite);
      when(() => invited.isSpace).thenReturn(false);
      when(() => client.getRoomById(any())).thenReturn(invited);
      expect(
        await resolveNotificationRoom(client, '!invite:example.org'),
        isNull,
      );

      final left = _MockRoom();
      when(() => left.membership).thenReturn(Membership.leave);
      when(() => left.isSpace).thenReturn(false);
      when(() => client.getRoomById(any())).thenReturn(left);
      expect(
        await resolveNotificationRoom(client, '!left:example.org'),
        isNull,
      );

      final space = _MockRoom();
      when(() => space.membership).thenReturn(Membership.join);
      when(() => space.isSpace).thenReturn(true);
      when(() => client.getRoomById(any())).thenReturn(space);
      expect(
        await resolveNotificationRoom(client, '!space:example.org'),
        isNull,
      );
    });
  });

  group('通知 ID と通知済み記録', () {
    test('stableNotificationIdForRoom は決定的な正の 31bit ID を返し予約 ID と衝突しない', () {
      final a = stableNotificationIdForRoom('!a:example.org');
      expect(a, stableNotificationIdForRoom('!a:example.org'));
      expect(a, greaterThanOrEqualTo(10000));
      expect(a & 0x80000000, 0);
      expect(a, isNot(reauthNotificationId));

      final ids = {
        for (var i = 0; i < 50; i++)
          stableNotificationIdForRoom('!room$i:example.org'),
      };
      expect(ids.length, 50);
    });

    test('NotifiedEventStore は重複検知・FIFO 上限・ルーム解除・全消去を扱う', () async {
      SharedPreferences.setMockInitialValues({});
      final store = NotifiedEventStore();

      expect(await store.containsEvent('e0'), isFalse);
      await store.markNotified('e0', '!r0:example.org');
      expect(await store.containsEvent('e0'), isTrue);
      expect(await store.activeNotifiedRoomIds(), {'!r0:example.org'});

      for (var i = 1; i <= 200; i++) {
        await store.markNotified('e$i', '!r$i:example.org');
      }
      expect(await store.containsEvent('e0'), isFalse);
      expect(await store.containsEvent('e1'), isTrue);
      expect(await store.containsEvent('e200'), isTrue);

      await store.markRoomCleared('!r200:example.org');
      expect(
        await store.activeNotifiedRoomIds(),
        isNot(contains('!r200:example.org')),
      );

      await store.clearAll();
      expect(await store.containsEvent('e200'), isFalse);
      expect(await store.activeNotifiedRoomIds(), isEmpty);
    });

    test('NotifiedEventStore は壊れた保存値を空として扱う', () async {
      SharedPreferences.setMockInitialValues({'notified_events.v1': '{broken'});
      final store = NotifiedEventStore();
      expect(await store.containsEvent('e0'), isFalse);
      expect(await store.activeNotifiedRoomIds(), isEmpty);
      await store.markNotified('e1', '!r1:example.org');
      expect(await store.containsEvent('e1'), isTrue);

      SharedPreferences.setMockInitialValues({'notified_events.v1': 123});
      final wrongType = NotifiedEventStore();
      expect(await wrongType.containsEvent('e0'), isFalse);
      expect(await wrongType.activeNotifiedRoomIds(), isEmpty);
    });

    test('NotifiedEventStore は並行書き込みを直列化して失わない', () async {
      SharedPreferences.setMockInitialValues({});
      final a = NotifiedEventStore();
      final b = NotifiedEventStore();
      await Future.wait([
        a.markNotified('e1', '!r1:example.org'),
        b.markNotified('e2', '!r2:example.org'),
        a.markNotified('e3', '!r3:example.org'),
      ]);
      expect(await a.containsEvent('e1'), isTrue);
      expect(await a.containsEvent('e2'), isTrue);
      expect(await a.containsEvent('e3'), isTrue);
      expect(await a.activeNotifiedRoomIds(), {
        '!r1:example.org',
        '!r2:example.org',
        '!r3:example.org',
      });
    });
  });

  group('NotificationDispatcher', () {
    test('initializeForHeadless は initialize のみ呼び、権限要求や起動詳細取得を呼ばない', () async {
      final plugin = _MockPlugin();
      when(() => plugin.initialize(settings: any(named: 'settings')))
          .thenAnswer((_) async {
            plugin.calls.add('initialize');
            return true;
          });
      final dispatcher = NotificationDispatcher(plugin: plugin);

      expect(await dispatcher.initializeForHeadless(), isTrue);

      expect(plugin.calls, ['initialize']);
      verify(() => plugin.initialize(settings: any(named: 'settings')))
          .called(1);
      verifyNever(
        () => plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >(),
      );
      verifyNever(() => plugin.getNotificationAppLaunchDetails());
    });
  });

  group('NotificationService の重複防止と既読キャンセル', () {
    ({
      _MockPlugin plugin,
      _MockClient client,
      CachedStreamController<Event> notifications,
      CachedStreamController<SyncUpdate> sync,
      NotifiedEventStore store,
      NotificationService service,
    })
    createEnv({Object? initializeError}) {
      SharedPreferences.setMockInitialValues({});
      final store = NotifiedEventStore();
      final plugin = _fakePlugin()..initializeError = initializeError;
      when(() => plugin.cancel(id: any(named: 'id'))).thenAnswer((_) async {});
      when(() => plugin.cancelAll()).thenAnswer((_) async {});
      final client = _MockClient();
      final notifications = CachedStreamController<Event>();
      final sync = CachedStreamController<SyncUpdate>();
      when(() => client.onNotification).thenReturn(notifications);
      when(() => client.onSync).thenReturn(sync);
      addTearDown(() async {
        await notifications.close();
        await sync.close();
      });
      final service = _createService(
        client: client,
        plugin: plugin,
        opened: [],
        notifiedStore: store,
      );
      return (
        plugin: plugin,
        client: client,
        notifications: notifications,
        sync: sync,
        store: store,
        service: service,
      );
    }

    test('beginBackgroundSync 中は onNotification を処理しない', () async {
      final env = createEnv();
      await env.service.start();

      env.service.beginBackgroundSync();
      final event = _MockEvent();
      when(() => event.eventId).thenReturn(const EventId(r'$suppressed'));
      env.notifications.add(event);
      await pumpEventQueue();

      verifyNever(
        () => env.plugin.show(
          id: any(named: 'id'),
          title: any(named: 'title'),
          body: any(named: 'body'),
          notificationDetails: any(named: 'notificationDetails'),
          payload: any(named: 'payload'),
        ),
      );
      env.service.endBackgroundSync();
    });

    test('通知済みイベントは再通知しない', () async {
      final env = createEnv();
      await env.store.markNotified(r'$evt', '!room:example.org');
      await env.service.start();

      final event = _MockEvent();
      when(() => event.eventId).thenReturn(const EventId(r'$evt'));
      env.notifications.add(event);
      await pumpEventQueue();

      verifyNever(
        () => env.plugin.show(
          id: any(named: 'id'),
          title: any(named: 'title'),
          body: any(named: 'body'),
          notificationDetails: any(named: 'notificationDetails'),
          payload: any(named: 'payload'),
        ),
      );
    });

    test('start 前の cancelRoom / cancelAll は保留され、start 成功後に反映される', () async {
      final roomEnv = createEnv();
      await roomEnv.store.markNotified(r'$old', '!room:example.org');
      await roomEnv.service.cancelRoom('!room:example.org');

      expect(
        await roomEnv.store.activeNotifiedRoomIds(),
        contains('!room:example.org'),
      );
      verifyNever(() => roomEnv.plugin.cancel(id: any(named: 'id')));

      await roomEnv.service.start();
      verify(
        () => roomEnv.plugin.cancel(
          id: stableNotificationIdForRoom('!room:example.org'),
        ),
      ).called(1);
      expect(await roomEnv.store.activeNotifiedRoomIds(), isEmpty);

      final allEnv = createEnv();
      await allEnv.store.markNotified(r'$old', '!room:example.org');
      await allEnv.service.cancelRoom('!room:example.org');
      await allEnv.service.cancelAll();

      expect(await allEnv.store.containsEvent(r'$old'), isTrue);
      verifyNever(() => allEnv.plugin.cancelAll());

      await allEnv.service.start();
      verify(() => allEnv.plugin.cancelAll()).called(1);
      verifyNever(() => allEnv.plugin.cancel(id: any(named: 'id')));
      expect(await allEnv.store.containsEvent(r'$old'), isFalse);
    });

    test('start の初期化に失敗した場合、保留中の cancelRoom / cancelAll はストアを消さない', () async {
      final roomEnv = createEnv(initializeError: StateError('no daemon'));
      await roomEnv.store.markNotified(r'$old', '!room:example.org');
      await roomEnv.service.cancelRoom('!room:example.org');
      await roomEnv.service.start();

      verifyNever(() => roomEnv.plugin.cancel(id: any(named: 'id')));
      expect(
        await roomEnv.store.activeNotifiedRoomIds(),
        contains('!room:example.org'),
      );

      final allEnv = createEnv(initializeError: StateError('no daemon'));
      await allEnv.store.markNotified(r'$old', '!room:example.org');
      await allEnv.service.cancelAll();
      await allEnv.service.start();

      verifyNever(() => allEnv.plugin.cancelAll());
      expect(await allEnv.store.containsEvent(r'$old'), isTrue);
    });

    test('他端末既読の sync で該当ルームの通知をキャンセルする', () async {
      final env = createEnv();
      await env.store.markNotified(r'$old', '!room:example.org');
      final room = _MockRoom();
      when(() => room.notificationCount).thenReturn(0);
      when(() => env.client.getRoomById(any())).thenReturn(room);
      await env.service.start();

      env.sync.add(
        SyncUpdate(
          nextBatch: 'next',
          rooms: RoomsUpdate(join: {'!room:example.org': JoinedRoomUpdate()}),
        ),
      );
      await pumpEventQueue();

      verify(
        () => env.plugin.cancel(
          id: stableNotificationIdForRoom('!room:example.org'),
        ),
      ).called(1);
      expect(await env.store.activeNotifiedRoomIds(), isEmpty);
    });
  });
}
