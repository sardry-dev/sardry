// タイムライン（TimelineNotifier）とスレッド履歴（threadHistoryProvider）の単体テスト。
// Issue #6（タイムライン更新のたびにスレッド履歴を再取得）/ #10（破棄後の state 更新）。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/chat/call_presence.dart';
import 'package:sardry/features/chat/emoji_packs.dart';
import 'package:sardry/features/chat/emoji_packs_provider.dart';
import 'package:sardry/features/chat/message_grouping.dart';
import 'package:sardry/features/chat/message_tile.dart';
import 'package:sardry/features/chat/thread_panel.dart';
import 'package:sardry/features/chat/timeline_controller.dart';
import 'package:sardry/features/chat/timeline_entrance_tracker.dart';
import 'package:sardry/features/chat/timeline_list.dart';
import 'package:sardry/features/chat/timeline_row_entrance.dart';
import 'package:sardry/features/chat/timeline_view.dart';
import 'package:sardry/features/e2ee/key_backup.dart';
import 'package:sardry/features/voice/rtc/call_membership.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockClient extends Mock implements Client {}

class _MockRoom extends Mock implements Room {}

class _MockTimeline extends Mock implements Timeline {}

const _roomId = '!room:example.org';

void main() {
  setUpAll(() {
    registerFallbackValue(Direction.b);
    registerFallbackValue(const UserId('@fallback:example.org'));
  });

  late _MockClient client;
  late _MockRoom room;
  late _MockTimeline timeline;
  void Function()? onUpdate;

  ProviderContainer makeContainer() => ProviderContainer.test(
    overrides: [
      clientProvider.overrideWithValue(client),
      // 鍵の状態は今回のテストに関係ないので、決して完了しない Future にしておく。
      cryptoSetupInfoProvider.overrideWith(
        (ref) => Completer<CryptoSetupInfo>().future,
      ),
    ],
  );

  setUp(() {
    client = _MockClient();
    room = _MockRoom();
    timeline = _MockTimeline();
    onUpdate = null;
    when(() => client.getRoomById(const RoomId(_roomId))).thenReturn(room);
    when(() => client.encryption).thenReturn(null);
    when(() => room.id).thenReturn(const RoomId(_roomId));
    when(() => room.client).thenReturn(client);
    when(() => room.getTimeline(onUpdate: any(named: 'onUpdate')))
        .thenAnswer((inv) async {
          onUpdate = inv.namedArguments[#onUpdate] as void Function()?;
          return timeline;
        });
    when(() => timeline.room).thenReturn(room);
    when(() => timeline.events).thenReturn(<Event>[]);
    when(() => timeline.canRequestHistory).thenReturn(false);
  });

  Future<void> waitDebounce() =>
      Future<void>.delayed(const Duration(milliseconds: 40));

  group('threadHistoryProvider', () {
    test('タイムラインが更新されてもスレッド履歴を取り直さない', () async {
      var fetches = 0;
      when(
        () => client.getRelatingEventsWithRelType(
          any(),
          any(),
          any(),
          from: any(named: 'from'),
          limit: any(named: 'limit'),
          dir: any(named: 'dir'),
        ),
      ).thenAnswer((_) async {
        fetches++;
        return GetRelatingEventsWithRelTypeResponse(chunk: []);
      });

      final container = makeContainer();
      const key = (roomId: _roomId, rootId: r'$root');
      // スレッドパネルと同じく、タイムラインと履歴の両方を購読する。
      container.listen(timelineProvider(_roomId), (_, _) {});
      container.listen(threadHistoryProvider(key), (_, _) {});

      await container.read(timelineProvider(_roomId).future);
      await container.read(threadHistoryProvider(key).future);
      expect(fetches, 1);

      // 新しいメッセージなどでタイムラインが何度も更新される。
      for (var i = 0; i < 3; i++) {
        onUpdate!();
        await waitDebounce();
      }
      expect(container.read(timelineProvider(_roomId)).value!.version, 3);
      await container.read(threadHistoryProvider(key).future);
      expect(fetches, 1);
    });
  });

  group('TimelineNotifier', () {
    test('過去の読み込み中に破棄されても例外にならない', () async {
      final history = Completer<void>();
      when(() => timeline.canRequestHistory).thenReturn(true);
      when(
        () => timeline.requestHistory(historyCount: any(named: 'historyCount')),
      ).thenAnswer((_) => history.future);

      final container = makeContainer();
      final sub = container.listen(timelineProvider(_roomId), (_, _) {});
      await container.read(timelineProvider(_roomId).future);
      // build() の中で過去の読み込みが始まっている。
      verify(() => timeline.requestHistory(historyCount: 50)).called(1);

      // 画面を離れて autoDispose で破棄される。
      sub.close();
      await container.pump();
      verify(() => timeline.cancelSubscriptions()).called(1);

      // 破棄後に読み込みが終わっても state を更新しない（未捕捉の例外にならない）。
      final errors = <Object>[];
      await runZonedGuarded(() async {
        history.complete();
        await waitDebounce();
      }, (e, _) => errors.add(e));
      expect(errors, isEmpty);

      // 破棄後に届いた更新通知も無視される。
      await runZonedGuarded(() async {
        onUpdate!();
        await waitDebounce();
      }, (e, _) => errors.add(e));
      expect(errors, isEmpty);
    });

    test('タイムラインの取得中に破棄されたら購読を解除する', () async {
      final pending = Completer<Timeline>();
      when(() => room.getTimeline(onUpdate: any(named: 'onUpdate')))
          .thenAnswer((_) => pending.future);

      final container = makeContainer();
      final sub = container.listen(timelineProvider(_roomId), (_, _) {});
      sub.close();
      await container.pump();

      final errors = <Object>[];
      await runZonedGuarded(() async {
        pending.complete(timeline);
        await waitDebounce();
      }, (e, _) => errors.add(e));
      expect(errors, isEmpty);
      verify(() => timeline.cancelSubscriptions()).called(1);
      verifyNever(
        () => timeline.requestKeys(
          onlineKeyBackupOnly: any(named: 'onlineKeyBackupOnly'),
        ),
      );
    });

    test('hasNewMessages のみ true のルームでも markRead で既読マーカーを送る', () async {
      when(() => room.isUnread).thenReturn(false);
      when(() => room.notificationCount).thenReturn(0);
      when(() => room.hasNewMessages).thenReturn(true);
      when(() => timeline.setReadMarker()).thenAnswer((_) async {});

      final container = makeContainer();
      final sub = container.listen(timelineProvider(_roomId), (_, _) {});
      await container.read(timelineProvider(_roomId).future);

      await container.read(timelineProvider(_roomId).notifier).markRead();

      verify(() => timeline.setReadMarker()).called(1);
      sub.close();
    });
  });

  group('TimelineData（通話の入退室・Issue #64）', () {
    Event ev(
      String id,
      String type,
      Map<String, Object?> content, {
      String? stateKey,
      Map<String, Object?>? prev,
      Map<String, Object?>? redactedBecause,
      int ts = 1000,
    }) => Event.fromJson({
      'event_id': id,
      'type': type,
      'content': content,
      'sender': '@alice:example.org',
      'origin_server_ts': ts,
      'state_key': ?stateKey,
      'unsigned': {'prev_content': ?prev, 'redacted_because': ?redactedBecause},
    }, room);

    final join = buildSessionMembershipContent(
      userId: '@alice:example.org',
      deviceId: 'DEV',
      transports: [
        RtcTransport.livekit(livekitServiceUrl: 'https://lk.example.org'),
      ],
      expires: 600000,
    );
    final refresh = {...join, 'created_ts': 1000, 'expires': 1200000};
    const key = '_@alice:example.org_DEV_m.call';

    test('参加・退出は行に出し、送り直しと取り消し済みは出さない', () {
      // timeline.events は新しい順。
      final events = [
        ev(
          r'$redacted',
          kCallMemberEventType,
          {},
          stateKey: key,
          prev: join,
          redactedBecause: {
            'event_id': r'$r',
            'type': 'm.room.redaction',
            'sender': '@alice:example.org',
            'origin_server_ts': 6000,
            'content': {},
          },
          ts: 5000,
        ),
        ev(
          r'$leave',
          kCallMemberEventType,
          {},
          stateKey: key,
          prev: refresh,
          ts: 4000,
        ),
        ev(r'$msg', EventTypes.Message, {
          'msgtype': 'm.text',
          'body': 'hi',
        }, ts: 3000),
        ev(
          r'$refresh',
          kCallMemberEventType,
          refresh,
          stateKey: key,
          prev: join,
          ts: 2000,
        ),
        ev(r'$join', kCallMemberEventType, join, stateKey: key, ts: 1000),
      ];
      when(() => timeline.events).thenReturn(events);
      final data = TimelineData(timeline: timeline, version: 0);

      expect(data.callPresence, {
        r'$join': CallPresenceChange.joined,
        r'$leave': CallPresenceChange.left,
      });
      final ids = [
        for (final r in data.rows)
          if (r is MessageRow<Event>) r.item.value.eventId,
      ];
      expect(ids, [r'$join', r'$msg', r'$leave']);
      final join0 = data.rows.whereType<MessageRow<Event>>().first;
      expect(join0.item.isMessage, isFalse);
    });
  });

  group('TimelineData スナップショット固定', () {
    Event textEvent(String id, String body, {int ts = 1000}) => Event.fromJson({
      'event_id': id,
      'type': EventTypes.Message,
      'content': {'msgtype': 'm.text', 'body': body},
      'sender': '@alice:example.org',
      'origin_server_ts': ts,
    }, room);

    test('生成後に timeline.events が変化してもスナップショットが変わらない', () {
      final mutableEvents = <Event>[
        textEvent(r'$2', 'second', ts: 2000),
        textEvent(r'$1', 'first', ts: 1000),
      ];
      when(() => timeline.events).thenReturn(mutableEvents);

      final data = TimelineData(timeline: timeline, version: 1);
      final initialRows = data.rows;
      final initialReversed = data.reversedRows;

      // 後からミュータブルなリストを変更する。
      mutableEvents.insert(0, textEvent(r'$3', 'third', ts: 3000));

      expect(data.rows, same(initialRows));
      expect(data.reversedRows, same(initialReversed));
      expect(
        data.rows.whereType<MessageRow<Event>>().map(
          (r) => r.item.value.eventId,
        ),
        [r'$1', r'$2'],
      );
      expect(
        data.reversedRows.whereType<MessageRow<Event>>().map(
          (r) => r.item.value.eventId,
        ),
        [r'$2', r'$1'],
      );
    });

    test('スレッド返信を含むイベントでも List<Event> として正しくスナップショット固定される', () {
      Event threadReply(String id, String rootId, String body, int ts) =>
          Event.fromJson({
            'event_id': id,
            'type': EventTypes.Message,
            'content': {
              'msgtype': 'm.text',
              'body': body,
              'm.relates_to': {
                'rel_type': RelationshipTypes.thread,
                'event_id': rootId,
              },
            },
            'sender': '@alice:example.org',
            'origin_server_ts': ts,
          }, room);

      final mutableEvents = <Event>[
        threadReply(r'$reply2', r'$root', 'reply 2', 3000),
        threadReply(r'$reply1', r'$root', 'reply 1', 2000),
        textEvent(r'$root', 'root', ts: 1000),
      ];
      when(() => timeline.events).thenReturn(mutableEvents);

      final data = TimelineData(timeline: timeline, version: 1);
      final replies = data.threadReplies[r'$root'];
      expect(replies, isA<List<Event>>());
      expect(replies!.map((e) => e.eventId), [r'$reply1', r'$reply2']);

      mutableEvents.insert(
        0,
        threadReply(r'$reply3', r'$root', 'reply 3', 4000),
      );
      expect(data.threadReplies[r'$root']!.map((e) => e.eventId), [
        r'$reply1',
        r'$reply2',
      ]);
    });
  });

  group('TimelineEntranceTracker', () {
    Event msgEvent(
      String id, {
      String body = 'hello',
      int ts = 1700000000000,
      String? transactionId,
      EventStatus status = EventStatus.synced,
    }) => Event(
      eventId: EventId(id),
      type: EventTypes.Message,
      content: {'msgtype': 'm.text', 'body': body},
      senderId: const UserId('@alice:example.org'),
      originServerTs: DateTime.fromMillisecondsSinceEpoch(ts, isUtc: true),
      room: room,
      status: status,
      unsigned: transactionId != null
          ? {'transaction_id': transactionId}
          : null,
    );

    List<TimelineRow<Event>> toReversedRows(List<Event> newestFirst) {
      final oldestFirst = newestFirst.reversed.toList(growable: false);
      final rows = groupMessages([for (final e in oldestFirst) toGroupable(e)]);
      return rows.reversed.toList(growable: false);
    }

    test('初回ロード（キャッシュあり）では全行アニメーションしない', () {
      final tracker = TimelineEntranceTracker();
      final reversed = toReversedRows([
        msgEvent(r'$2', ts: 2000),
        msgEvent(r'$1', ts: 1000),
      ]);

      final snap = tracker.reconcile(
        reversed,
        nearBottom: true,
        loadingHistory: false,
        isHistoryUpdate: false,
      );

      for (final key in snap.rowKeys) {
        expect(tracker.shouldAnimate(key), isFalse);
      }
      expect(snap.keyToIndex.length, snap.rowKeys.length);
    });

    test('キャッシュ0件で開き初期 loadMore で履歴が届いた場合はアニメーションしない', () {
      final tracker = TimelineEntranceTracker();

      // 初回ビルド時は 0 件かつ履歴読み込み中。
      tracker.reconcile(
        const [],
        nearBottom: true,
        loadingHistory: true,
        isHistoryUpdate: false,
      );

      // 初期 loadMore 完了。
      final snap = tracker.reconcile(
        toReversedRows([msgEvent(r'$2', ts: 2000), msgEvent(r'$1', ts: 1000)]),
        nearBottom: true,
        loadingHistory: false,
        isHistoryUpdate: true,
      );

      for (final key in snap.rowKeys) {
        expect(tracker.shouldAnimate(key), isFalse);
      }
    });

    test('空ルーム（履歴読み込みなし）で最初の1件がライブ着信したらアニメーションする', () {
      final tracker = TimelineEntranceTracker();

      tracker.reconcile(
        const [],
        nearBottom: true,
        loadingHistory: false,
        isHistoryUpdate: false,
      );

      final snap = tracker.reconcile(
        toReversedRows([msgEvent(r'$first', ts: 1000)]),
        nearBottom: true,
        loadingHistory: false,
        isHistoryUpdate: false,
      );

      // メッセージ行と日付区切り行の両方がアニメーション対象。
      expect(snap.rowKeys.length, 2);
      for (final key in snap.rowKeys) {
        expect(tracker.shouldAnimate(key), isTrue);
      }
    });

    test('最下部付近の1件・複数件（5件まで）着信はアニメーションし、6件以上はスキップする', () {
      final tracker = TimelineEntranceTracker();
      final base = [msgEvent(r'$0', ts: 1000)];
      tracker.reconcile(
        toReversedRows(base),
        nearBottom: true,
        loadingHistory: false,
        isHistoryUpdate: false,
      );

      // 1件着信。
      final with1 = [msgEvent(r'$1', ts: 2000), ...base];
      final snap1 = tracker.reconcile(
        toReversedRows(with1),
        nearBottom: true,
        loadingHistory: false,
        isHistoryUpdate: false,
      );
      expect(tracker.shouldAnimate(snap1.rowKeys[0]), isTrue);
      expect(tracker.shouldAnimate(snap1.rowKeys[1]), isFalse);
      tracker.markCompleted(snap1.rowKeys[0]);
      expect(tracker.shouldAnimate(snap1.rowKeys[0]), isFalse);

      // 5件まとめて着信（上限以内）。
      final batch5 = [
        for (var i = 6; i >= 2; i--) msgEvent('\$$i', ts: 1000 + i * 1000),
        ...with1,
      ];
      final snap5 = tracker.reconcile(
        toReversedRows(batch5),
        nearBottom: true,
        loadingHistory: false,
        isHistoryUpdate: false,
      );
      for (var i = 0; i < 5; i++) {
        expect(tracker.shouldAnimate(snap5.rowKeys[i]), isTrue);
        tracker.markCompleted(snap5.rowKeys[i]);
      }
      expect(tracker.shouldAnimate(snap5.rowKeys[5]), isFalse);

      // 6件まとめて着信（上限超過 → スキップ）。
      final batch6 = [
        for (var i = 12; i >= 7; i--) msgEvent('\$$i', ts: 1000 + i * 1000),
        ...batch5,
      ];
      final snap6 = tracker.reconcile(
        toReversedRows(batch6),
        nearBottom: true,
        loadingHistory: false,
        isHistoryUpdate: false,
      );
      for (final key in snap6.rowKeys) {
        expect(tracker.shouldAnimate(key), isFalse);
      }
    });

    test('日付をまたぐ新着で DateSeparatorRow と MessageRow の両方がアニメーションする', () {
      final tracker = TimelineEntranceTracker();
      final day1 = DateTime(2026, 12, 24, 23, 59).millisecondsSinceEpoch;
      final day2 = DateTime(2026, 12, 25, 0, 1).millisecondsSinceEpoch;

      final initial = [msgEvent(r'$d1', ts: day1)];
      tracker.reconcile(
        toReversedRows(initial),
        nearBottom: true,
        loadingHistory: false,
        isHistoryUpdate: false,
      );

      final updated = [msgEvent(r'$d2', ts: day2), ...initial];
      final reversed = toReversedRows(updated);
      final snap = tracker.reconcile(
        reversed,
        nearBottom: true,
        loadingHistory: false,
        isHistoryUpdate: false,
      );

      // 先頭が MessageRow($d2)、次が DateSeparatorRow(12/25)、次が既存行。
      expect(reversed[0], isA<MessageRow<Event>>());
      expect(reversed[1], isA<DateSeparatorRow<Event>>());
      expect(tracker.shouldAnimate(snap.rowKeys[0]), isTrue);
      expect(tracker.shouldAnimate(snap.rowKeys[1]), isTrue);
      expect(tracker.shouldAnimate(snap.rowKeys[2]), isFalse);
    });

    test('過去ログ閲覧中（nearBottom: false）の着信はアニメーションせず後から下に戻っても発火しない', () {
      final tracker = TimelineEntranceTracker();
      final base = [msgEvent(r'$1', ts: 1000)];
      tracker.reconcile(
        toReversedRows(base),
        nearBottom: true,
        loadingHistory: false,
        isHistoryUpdate: false,
      );

      final updated = [msgEvent(r'$2', ts: 2000), ...base];
      final snapAway = tracker.reconcile(
        toReversedRows(updated),
        nearBottom: false,
        loadingHistory: false,
        isHistoryUpdate: false,
      );
      expect(tracker.shouldAnimate(snapAway.rowKeys[0]), isFalse);

      // 下端に戻って再 reconcile しても遅延アニメーションしない。
      final snapBack = tracker.reconcile(
        toReversedRows(updated),
        nearBottom: true,
        loadingHistory: false,
        isHistoryUpdate: false,
      );
      expect(tracker.shouldAnimate(snapBack.rowKeys[0]), isFalse);
    });

    test('過去ログ読み込み（末尾追加）ではアニメーションしない', () {
      final tracker = TimelineEntranceTracker();
      final base = [msgEvent(r'$2', ts: 2000)];
      tracker.reconcile(
        toReversedRows(base),
        nearBottom: true,
        loadingHistory: false,
        isHistoryUpdate: false,
      );

      final withOlder = [...base, msgEvent(r'$1', ts: 1000)];
      final snap = tracker.reconcile(
        toReversedRows(withOlder),
        nearBottom: true,
        loadingHistory: false,
        isHistoryUpdate: true,
      );
      for (final key in snap.rowKeys) {
        expect(tracker.shouldAnimate(key), isFalse);
      }

      // 履歴読み込み完了と同時に先頭へ新規メッセージが届いた場合は、
      // 先頭の新着のみアニメーション対象になり、末尾の履歴行は対象外となる。
      final withLiveAndOlder = [
        msgEvent(r'$3', ts: 3000),
        ...withOlder,
        msgEvent(r'$0', ts: 500),
      ];
      final snapConcurrent = tracker.reconcile(
        toReversedRows(withLiveAndOlder),
        nearBottom: true,
        loadingHistory: false,
        isHistoryUpdate: true,
      );
      expect(tracker.shouldAnimate(snapConcurrent.rowKeys.first), isTrue);
      for (var i = 1; i < snapConcurrent.rowKeys.length; i++) {
        expect(tracker.shouldAnimate(snapConcurrent.rowKeys[i]), isFalse);
      }
    });

    test('ローカルエコー → サーバー確定 → txid欠落同期の全遷移で同一キーを維持し再アニメーションしない', () {
      final tracker = TimelineEntranceTracker();
      final base = [msgEvent(r'$old', ts: 1000)];
      tracker.reconcile(
        toReversedRows(base),
        nearBottom: true,
        loadingHistory: false,
        isHistoryUpdate: false,
      );

      // 1. ローカルエコー着信（eventId == txid, transactionId == txid）。
      final localEcho = msgEvent(
        'tx-1',
        ts: 2000,
        transactionId: 'tx-1',
        status: EventStatus.sending,
      );
      final snap1 = tracker.reconcile(
        toReversedRows([localEcho, ...base]),
        nearBottom: true,
        loadingHistory: false,
        isHistoryUpdate: false,
      );
      final stableKey = snap1.rowKeys[0];
      expect(tracker.shouldAnimate(stableKey), isTrue);
      tracker.markCompleted(stableKey);

      // 2. サーバー確定（eventId == $srv1, transactionId == tx-1）。
      final confirmed = msgEvent(
        r'$srv1',
        ts: 2000,
        transactionId: 'tx-1',
        status: EventStatus.synced,
      );
      final snap2 = tracker.reconcile(
        toReversedRows([confirmed, ...base]),
        nearBottom: true,
        loadingHistory: false,
        isHistoryUpdate: false,
      );
      expect(snap2.rowKeys[0], stableKey);
      expect(tracker.shouldAnimate(stableKey), isFalse);

      // 3. 後続同期（transactionId == null）。
      final resynced = msgEvent(r'$srv1', ts: 2000, status: EventStatus.synced);
      final snap3 = tracker.reconcile(
        toReversedRows([resynced, ...base]),
        nearBottom: true,
        loadingHistory: false,
        isHistoryUpdate: false,
      );
      expect(snap3.rowKeys[0], stableKey);
      expect(tracker.shouldAnimate(stableKey), isFalse);
    });

    test('先頭に送信エラー行があっても直後の新規到着行を検出してアニメーションする', () {
      final tracker = TimelineEntranceTracker();
      final errEvent = msgEvent(
        'tx-err',
        ts: 3000,
        transactionId: 'tx-err',
        status: EventStatus.error,
      );
      final oldEvent = msgEvent(r'$old', ts: 1000);

      // ベースライン: 先頭にエラー行、その下に既存行。
      tracker.reconcile(
        toReversedRows([errEvent, oldEvent]),
        nearBottom: true,
        loadingHistory: false,
        isHistoryUpdate: false,
      );

      // エラー行の下に新着メッセージが挿入される。
      final incoming = msgEvent(r'$new', ts: 2000);
      final snap = tracker.reconcile(
        toReversedRows([errEvent, incoming, oldEvent]),
        nearBottom: true,
        loadingHistory: false,
        isHistoryUpdate: false,
      );
      expect(tracker.shouldAnimate(snap.rowKeys[0]), isFalse);
      expect(tracker.shouldAnimate(snap.rowKeys[1]), isTrue);
      expect(tracker.shouldAnimate(snap.rowKeys[2]), isFalse);
    });

    test('markCompleted 後は再発火せず reset で初期状態に戻る', () {
      final tracker = TimelineEntranceTracker();
      final base = [msgEvent(r'$1', ts: 1000)];
      tracker.reconcile(
        toReversedRows(base),
        nearBottom: true,
        loadingHistory: false,
        isHistoryUpdate: false,
      );

      final updated = [msgEvent(r'$2', ts: 2000), ...base];
      final snap = tracker.reconcile(
        toReversedRows(updated),
        nearBottom: true,
        loadingHistory: false,
        isHistoryUpdate: false,
      );
      expect(tracker.shouldAnimate(snap.rowKeys[0]), isTrue);
      tracker.markCompleted(snap.rowKeys[0]);
      expect(tracker.shouldAnimate(snap.rowKeys[0]), isFalse);

      // 同じスナップショットで再 reconcile しても再発火しない。
      tracker.reconcile(
        toReversedRows(updated),
        nearBottom: true,
        loadingHistory: false,
        isHistoryUpdate: false,
      );
      expect(tracker.shouldAnimate(snap.rowKeys[0]), isFalse);

      // reset 後の初回 reconcile はベースライン扱いになる。
      tracker.reset();
      final snapAfterReset = tracker.reconcile(
        toReversedRows([msgEvent(r'$3', ts: 3000), ...updated]),
        nearBottom: true,
        loadingHistory: false,
        isHistoryUpdate: false,
      );
      for (final key in snapAfterReset.rowKeys) {
        expect(tracker.shouldAnimate(key), isFalse);
      }
    });
  });

  group('TimelineList / ChatView Widget テスト', () {
    late List<Event> currentEvents;
    late StreamController<int> syncTicks;

    Event makeTextEvent(String id, String body, {int ts = 1700000000000}) =>
        Event(
          eventId: EventId(id),
          type: EventTypes.Message,
          content: {'msgtype': 'm.text', 'body': body},
          senderId: const UserId('@alice:example.org'),
          originServerTs: DateTime.fromMillisecondsSinceEpoch(ts, isUtc: true),
          room: room,
        );

    void configureWidgetMocks() {
      SharedPreferences.setMockInitialValues({});
      currentEvents = [makeTextEvent(r'$m1', '最初のメッセージ', ts: 1700000001000)];
      syncTicks = StreamController<int>.broadcast();

      when(() => client.userID).thenReturn(const UserId('@me:example.org'));
      when(() => client.encryptionEnabled).thenReturn(false);
      when(() => client.formatLocalpart).thenReturn(false);
      when(() => client.mxidLocalPartFallback).thenReturn(false);
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.rooms).thenReturn([room]);
      when(() => client.accountData).thenReturn({});

      when(() => room.membership).thenReturn(Membership.join);
      when(() => room.isSpace).thenReturn(false);
      when(() => room.roomAccountData).thenReturn(const {});
      when(() => room.isDirectChat).thenReturn(false);
      when(() => room.encrypted).thenReturn(false);
      when(() => room.topic).thenReturn('');
      when(() => room.getLocalizedDisplayname()).thenReturn('general');
      when(() => room.isUnread).thenReturn(false);
      when(() => room.hasNewMessages).thenReturn(false);
      when(() => room.notificationCount).thenReturn(0);
      when(() => room.canSendDefaultMessages).thenReturn(true);
      when(() => room.getState(any())).thenReturn(null);
      when(() => room.getParticipants(any())).thenReturn([]);
      when(() => room.requestParticipants(any(), any()))
          .thenAnswer((_) async => []);
      when(
        () => room.canSendNotification(
          any(),
          notificationType: any(named: 'notificationType'),
        ),
      ).thenReturn(false);
      when(() => room.getPowerLevelByUserId(any())).thenReturn(PowerLevel(0));
      when(() => room.unsafeGetUserFromMemoryOrFallback(any()))
          .thenAnswer((inv) {
            final uid = inv.positionalArguments.first as UserId;
            return User(uid, room: room, displayName: 'Alice');
          });

      when(() => timeline.events).thenAnswer((_) => currentEvents);
      when(() => timeline.aggregatedEvents).thenReturn({});
      when(() => timeline.canRequestHistory).thenReturn(false);
    }

    Widget buildHost(Widget child, {bool disableAnimations = false}) {
      return ProviderScope(
        overrides: [
          clientProvider.overrideWithValue(client),
          cryptoSetupInfoProvider.overrideWith(
            (ref) => Completer<CryptoSetupInfo>().future,
          ),
          syncTickProvider.overrideWith((ref) => syncTicks.stream),
          emojiCatalogProvider.overrideWith((ref, id) => EmojiCatalog.empty),
        ],
        child: MaterialApp(
          theme: buildAppTheme(AppBuiltinThemes.green.dark),
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(1024, 768),
              disableAnimations: disableAnimations,
            ),
            child: Scaffold(body: child),
          ),
        ),
      );
    }

    setUp(() {
      configureWidgetMocks();
    });

    tearDown(() async {
      await syncTicks.close();
    });

    testWidgets(
      '新規着信時に下から出現アニメーションが発火し、完了後は Clip.none かつ新規・既存とも State を破棄しない',
      (tester) async {
        await tester.pumpWidget(buildHost(const TimelineList(roomId: _roomId)));
        await tester.pumpAndSettle();

        final rowSlideTransitions = find.descendant(
          of: find.byType(TimelineRowEntrance),
          matching: find.byType(SlideTransition),
        );

        // 初回表示ではアニメーションラッパー（SlideTransition）は使われない。
        expect(find.text('最初のメッセージ'), findsOneWidget);
        expect(rowSlideTransitions, findsNothing);

        // 既存メッセージの MessageTile State を記録しておく。
        final existingTileState = tester.state(find.byType(MessageTile));

        // 新規メッセージが先頭（index 0）に到着。
        currentEvents = [
          makeTextEvent(r'$m2', '新着メッセージ', ts: 1700000002000),
          ...currentEvents,
        ];
        onUpdate!();
        // 16ms デバウンスを進め、アニメーション途中（50ms 時点）を描画。
        await tester.pump(const Duration(milliseconds: 20));
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.text('新着メッセージ'), findsOneWidget);
        expect(rowSlideTransitions, findsOneWidget);

        // アニメーション中は ClipRect が Clip.hardEdge かつ heightFactor が 0..1 未満。
        final entranceFinder = find.byWidgetPredicate(
          (w) =>
              w is TimelineRowEntrance && w.key == const ValueKey(r'msg:$m2'),
        );
        final animatingClip = tester.widget<ClipRect>(
          find
              .descendant(of: entranceFinder, matching: find.byType(ClipRect))
              .first,
        );
        final animatingAlign = tester.widget<Align>(
          find
              .descendant(of: entranceFinder, matching: find.byType(Align))
              .first,
        );
        expect(animatingClip.clipBehavior, Clip.hardEdge);
        expect(animatingAlign.heightFactor, isNotNull);
        expect(animatingAlign.heightFactor!, lessThan(1.0));

        // 既存メッセージの MessageTile State が破棄されず再利用されている。
        final oldTileFinder = find.byWidgetPredicate(
          (w) => w is MessageTile && w.event.eventId == const EventId(r'$m1'),
        );
        final newTileFinder = find.byWidgetPredicate(
          (w) => w is MessageTile && w.event.eventId == const EventId(r'$m2'),
        );
        expect(find.byType(MessageTile), findsNWidgets(2));
        expect(tester.state(oldTileFinder), same(existingTileState));
        final newTileStateDuringAnimation = tester.state(newTileFinder);

        // アニメーション完了後は Clip.none・heightFactor: null に切り替わり、
        // 新規 MessageTile 自体の State も破棄されず維持される。
        await tester.pump(kTimelineEntranceDuration);
        await tester.pump();
        final completedClip = tester.widget<ClipRect>(
          find
              .descendant(of: entranceFinder, matching: find.byType(ClipRect))
              .first,
        );
        final completedAlign = tester.widget<Align>(
          find
              .descendant(of: entranceFinder, matching: find.byType(Align))
              .first,
        );
        expect(completedClip.clipBehavior, Clip.none);
        expect(completedAlign.heightFactor, isNull);
        expect(tester.state(newTileFinder), same(newTileStateDuringAnimation));
        expect(find.text('新着メッセージ'), findsOneWidget);
      },
    );

    testWidgets('disableAnimations: true の場合は新規着信でもアニメーションをスキップする', (
      tester,
    ) async {
      await tester.pumpWidget(
        buildHost(const TimelineList(roomId: _roomId), disableAnimations: true),
      );
      await tester.pumpAndSettle();

      currentEvents = [
        makeTextEvent(r'$m2', 'アクセシビリティ新着', ts: 1700000002000),
        ...currentEvents,
      ];
      onUpdate!();
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump();

      expect(find.text('アクセシビリティ新着'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(TimelineRowEntrance),
          matching: find.byType(SlideTransition),
        ),
        findsNothing,
      );
    });

    testWidgets(
      'syncTickProvider 更新時に TimelineList は再ビルドされず ChatHeader のルーム名変更は追従する',
      (tester) async {
        await tester.pumpWidget(buildHost(const ChatView(roomId: _roomId)));
        syncTicks.add(0);
        await tester.pumpAndSettle();

        expect(find.text('general'), findsOneWidget);
        expect(find.text('最初のメッセージ'), findsOneWidget);

        // 初期ビルド完了後にモックの呼び出し履歴をリセット。
        clearInteractions(timeline);

        // ルーム名が変更された sync イベントを流す。
        when(() => room.getLocalizedDisplayname()).thenReturn('renamed-room');
        syncTicks.add(1);
        await tester.pump();
        await tester.pump();

        // ChatHeader は新しいルーム名へ更新される。
        expect(find.text('renamed-room'), findsOneWidget);
        // TimelineList._buildList は再実行されない。
        verifyNever(() => timeline.canRequestHistory);
      },
    );
  });

  group('スレッド返信のインライン表示とグルーピング', () {
    Event makeMsg(
      String id, {
      String sender = '@alice:example.org',
      required int ts,
      String body = 'msg',
      Map<String, Object?>? relatesTo,
    }) => Event.fromJson({
      'event_id': id,
      'type': EventTypes.Message,
      'content': {
        'msgtype': MessageTypes.Text,
        'body': body,
        'm.relates_to': ?relatesTo,
      },
      'sender': sender,
      'origin_server_ts': ts,
    }, room);

    Event makeThreadReply(
      String id,
      String rootId, {
      String sender = '@alice:example.org',
      required int ts,
      String body = 'reply',
    }) => makeMsg(
      id,
      sender: sender,
      ts: ts,
      body: body,
      relatesTo: {
        'rel_type': RelationshipTypes.thread,
        'event_id': rootId,
        'is_falling_back': true,
        'm.in_reply_to': {'event_id': rootId},
      },
    );

    test('isVisibleInMainTimeline は includeThreadReplies でスレッド返信の表示を切り替え、編集は常に除外する', () {
      final normal = makeMsg(r'$n1', ts: 1000);
      final threadReply = makeThreadReply(r'$t1', r'$n1', ts: 2000);
      final edit = makeMsg(
        r'$e1',
        ts: 3000,
        relatesTo: {'rel_type': RelationshipTypes.edit, 'event_id': r'$n1'},
      );

      expect(isVisibleInMainTimeline(normal), isTrue);
      expect(
        isVisibleInMainTimeline(normal, includeThreadReplies: true),
        isTrue,
      );
      expect(isVisibleInMainTimeline(threadReply), isFalse);
      expect(
        isVisibleInMainTimeline(threadReply, includeThreadReplies: true),
        isTrue,
      );
      expect(isVisibleInMainTimeline(edit), isFalse);
      expect(
        isVisibleInMainTimeline(edit, includeThreadReplies: true),
        isFalse,
      );
    });

    test('同一送信者のスレッド返信直後の通常メッセージ・異スレッド返信は別グループとして分離される', () {
      const baseTs = 1700000000000;
      final rootA = makeMsg(r'$rootA', ts: baseTs, body: 'root A');
      final rootB = makeMsg(r'$rootB', ts: baseTs + 1000, body: 'root B');
      final replyA1 = makeThreadReply(
        r'$replyA1',
        r'$rootA',
        ts: baseTs + 2000,
        body: 'reply A1',
      );
      final replyA2 = makeThreadReply(
        r'$replyA2',
        r'$rootA',
        ts: baseTs + 3000,
        body: 'reply A2',
      );
      final replyB1 = makeThreadReply(
        r'$replyB1',
        r'$rootB',
        ts: baseTs + 4000,
        body: 'reply B1',
      );
      final normalAfterThread = makeMsg(
        r'$normal1',
        ts: baseTs + 5000,
        body: 'normal 1',
      );
      final normalContinued = makeMsg(
        r'$normal2',
        ts: baseTs + 6000,
        body: 'normal 2',
      );

      // timeline.events は新しい順。
      when(() => timeline.events).thenReturn([
        normalContinued,
        normalAfterThread,
        replyB1,
        replyA2,
        replyA1,
        rootB,
        rootA,
      ]);

      final data = TimelineData(timeline: timeline, version: 1);
      final msgRows = data.rowsWithThreadReplies
          .whereType<MessageRow<Event>>()
          .toList();

      expect(msgRows.map((r) => r.item.value.eventId).toList(), [
        const EventId(r'$rootA'),
        const EventId(r'$rootB'),
        const EventId(r'$replyA1'),
        const EventId(r'$replyA2'),
        const EventId(r'$replyB1'),
        const EventId(r'$normal1'),
        const EventId(r'$normal2'),
      ]);
      expect(msgRows.map((r) => r.isGroupStart).toList(), [
        true, // $rootA
        false, // $rootB (同一送信者・通常メッセージ継続)
        true, // $replyA1 (スレッドA返信)
        true, // $replyA2 (スレッドA返信)
        true, // $replyB1 (スレッドB返信)
        true, // $normal1 (スレッド返信直後の通常メッセージなので必ず新グループ)
        false, // $normal2 (通常メッセージ同士は継続)
      ]);
    });
  });
}
