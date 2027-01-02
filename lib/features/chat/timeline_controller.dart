// ルームごとのタイムライン（SDK の Timeline を Riverpod で持つ）。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:matrix/matrix.dart';

import '../../core/client_manager.dart';
import '../../core/logging.dart';
import '../e2ee/key_backup.dart';
import 'call_presence.dart';
import 'message_grouping.dart';

/// メインタイムラインに表示するイベントの種類。
const _visibleTypes = {
  EventTypes.Message,
  EventTypes.Sticker,
  EventTypes.Encrypted,
  EventTypes.RoomCreate,
  EventTypes.RoomMember,
  EventTypes.RoomName,
  EventTypes.RoomTopic,
  EventTypes.Encryption,
};

/// メインタイムラインに表示するか。
/// 編集・リアクション・通話のシグナリングなどは出さない。
/// [includeThreadReplies] が true のときはスレッド内の返信も含める。
bool isVisibleInMainTimeline(Event e, {bool includeThreadReplies = false}) {
  if (!_visibleTypes.contains(e.type)) return false;
  final rel = e.relationshipType;
  if (rel == RelationshipTypes.edit) return false;
  if (!includeThreadReplies && rel == RelationshipTypes.thread) return false;
  if (e.type == EventTypes.RoomMember) {
    // プロフィール変更（名前・アバターだけの変更）は出さない。
    final prev = e.prevContent?['membership'];
    if (prev == e.content['membership']) return false;
  }
  return true;
}

CallMemberEventInfo _callMemberInfo(Event e) => CallMemberEventInfo(
  eventId: e.eventId,
  type: e.type,
  content: e.content,
  sender: e.senderId,
  originServerTs: e.originServerTs.millisecondsSinceEpoch,
  stateKey: e.stateKey,
  prevContent: e.prevContent,
);

/// タイムラインのイベント（古い順）のうち、通話の入退室として表示するもの。
/// eventId → 入退室。期限を延ばすための送り直しなどは含まない。
Map<String, CallPresenceChange> callPresenceChangesOf(
  Iterable<Event> oldestFirst,
) => computeCallPresenceChanges([
  for (final e in oldestFirst)
    // 取り消されたメンバーシップは content が空になり、退出と区別できない。
    if (isCallMemberEventType(e.type) && !e.redacted) _callMemberInfo(e),
]);

bool isMessageEvent(Event e) =>
    e.type == EventTypes.Message ||
    e.type == EventTypes.Sticker ||
    e.type == EventTypes.Encrypted;

GroupableItem<Event> toGroupable(
  Event e, {
  bool breakGroupOnThreadReply = false,
}) {
  final isInlineThreadReply =
      breakGroupOnThreadReply &&
      e.relationshipType == RelationshipTypes.thread &&
      e.relationshipEventId != null;
  return GroupableItem(
    value: e,
    senderId: e.senderId,
    time: e.originServerTs,
    isMessage: isMessageEvent(e),
    isReply:
        isInlineThreadReply ||
        e.inReplyToEventId(includingFallback: !isInlineThreadReply) != null,
    groupContext: isInlineThreadReply ? e.relationshipEventId : null,
  );
}

class TimelineData {
  TimelineData({
    required this.timeline,
    required this.version,
    this.loadingHistory = false,
    this.isHistoryUpdate = false,
  }) {
    final oldestFirst = timeline.events.reversed.toList(growable: false);
    final presence = callPresenceChangesOf(oldestFirst);
    callPresence = Map<String, CallPresenceChange>.unmodifiable(presence);

    final visible = <GroupableItem<Event>>[];
    final visibleWithThreads = <GroupableItem<Event>>[];
    final threads = <String, List<Event>>{};
    for (final e in oldestFirst) {
      final hasPresence = presence.containsKey(e.eventId);
      if (isVisibleInMainTimeline(e) || hasPresence) {
        visible.add(toGroupable(e));
      }
      if (isVisibleInMainTimeline(e, includeThreadReplies: true) ||
          hasPresence) {
        visibleWithThreads.add(toGroupable(e, breakGroupOnThreadReply: true));
      }
      if (!e.redacted &&
          e.relationshipType == RelationshipTypes.thread &&
          e.relationshipEventId != null) {
        threads.putIfAbsent(e.relationshipEventId!, () => []).add(e);
      }
    }
    rows = List<TimelineRow<Event>>.unmodifiable(groupMessages(visible));
    reversedRows = List<TimelineRow<Event>>.unmodifiable(rows.reversed);
    rowsWithThreadReplies = List<TimelineRow<Event>>.unmodifiable(
      groupMessages(visibleWithThreads),
    );
    reversedRowsWithThreadReplies = List<TimelineRow<Event>>.unmodifiable(
      rowsWithThreadReplies.reversed,
    );
    threadReplies = Map<String, List<Event>>.unmodifiable({
      for (final entry in threads.entries)
        entry.key: List<Event>.unmodifiable(entry.value),
    });
  }

  final Timeline timeline;

  /// Timeline の中身が変わるたびに増える（再描画のきっかけ）。
  final int version;
  final bool loadingHistory;

  /// 過去履歴の読み込み完了による更新かどうか。
  final bool isHistoryUpdate;

  /// 通話の入退室として表示するイベント（eventId → 入退室）。
  late final Map<String, CallPresenceChange> callPresence;

  /// 表示する行（古い順、スレッド内返信を除く）。
  late final List<TimelineRow<Event>> rows;

  /// 表示する行（新しい順、`ListView(reverse: true)` 用、スレッド内返信を除く）。
  late final List<TimelineRow<Event>> reversedRows;

  /// 表示する行（古い順、スレッド内返信を含む）。
  late final List<TimelineRow<Event>> rowsWithThreadReplies;

  /// 表示する行（新しい順、スレッド内返信を含む）。
  late final List<TimelineRow<Event>> reversedRowsWithThreadReplies;

  /// 設定に応じた表示行（新しい順）を返す。
  List<TimelineRow<Event>> reversedRowsOf({
    bool includeThreadReplies = false,
  }) => includeThreadReplies ? reversedRowsWithThreadReplies : reversedRows;

  /// スレッドの返信（root の eventId → 返信の一覧、古い順）。
  late final Map<String, List<Event>> threadReplies;

  Room get room => timeline.room;
}

class TimelineNotifier extends AsyncNotifier<TimelineData> {
  TimelineNotifier(this.roomId);
  final String roomId;

  Timeline? _timeline;
  int _version = 0;
  bool _loadingHistory = false;
  Timer? _debounce;

  @override
  Future<TimelineData> build() async {
    final client = ref.watch(clientProvider);
    final room = client.getRoomById(RoomId(roomId));
    if (room == null) throw StateError('ルームが見つかりません: $roomId');

    // await の間に破棄・再構築されたかを確かめるため、この build の Ref を持っておく。
    final buildRef = ref;
    final timeline = await room.getTimeline(onUpdate: _scheduleUpdate);
    if (!buildRef.mounted) {
      timeline.cancelSubscriptions();
      throw StateError('タイムラインは破棄されました: $roomId');
    }
    _timeline = timeline;
    ref.onDispose(() {
      _debounce?.cancel();
      _debounce = null;
      if (identical(_timeline, timeline)) _timeline = null;
      timeline.cancelSubscriptions();
    });
    // 暗号化されていて復号できないイベントの鍵を要求しておく。
    timeline.requestKeys(onlineKeyBackupOnly: false);
    // 検証や復元が完了したら、未復号イベントの鍵を改めて要求する。
    ref.listen(cryptoSetupInfoProvider, (prev, next) {
      if (prev?.value?.status != CryptoSetupStatus.ready &&
          next.value?.status == CryptoSetupStatus.ready) {
        timeline.requestKeys(onlineKeyBackupOnly: false);
      }
    });
    // 最初の表示に十分な件数がなければ過去を読み込む。
    if (timeline.events.where(isVisibleInMainTimeline).length < 30 &&
        timeline.canRequestHistory) {
      unawaited(loadMore());
    }
    return TimelineData(
      timeline: timeline,
      version: _version,
      loadingHistory: _loadingHistory,
    );
  }

  void _scheduleUpdate() {
    // 連続した更新は 1 フレームにまとめる。
    _debounce ??= Timer(const Duration(milliseconds: 16), () {
      _debounce = null;
      _emit();
    });
  }

  void _emit({bool isHistoryUpdate = false}) {
    final t = _timeline;
    // 破棄後（読み込み完了や更新通知が遅れて届いた場合）は state を触らない。
    if (t == null || !ref.mounted) return;
    state = AsyncData(
      TimelineData(
        timeline: t,
        version: ++_version,
        loadingHistory: _loadingHistory,
        isHistoryUpdate: isHistoryUpdate,
      ),
    );
  }

  /// 上にスクロールしたときに過去のメッセージを読み込む。
  Future<void> loadMore() async {
    final t = _timeline;
    if (t == null || _loadingHistory || !t.canRequestHistory) return;
    _loadingHistory = true;
    _emit();
    try {
      await t.requestHistory(historyCount: 50);
      t.requestKeys(onlineKeyBackupOnly: false);
    } catch (e, s) {
      log('chat').warning('過去のメッセージを読み込めません', e, s);
    } finally {
      _loadingHistory = false;
      _emit(isHistoryUpdate: true);
    }
  }

  /// 既読位置を最新にする。
  Future<void> markRead() async {
    final t = _timeline;
    if (t == null) return;
    final room = t.room;
    if (!room.isUnread && room.notificationCount == 0 && !room.hasNewMessages) {
      return;
    }
    try {
      await t.setReadMarker();
    } catch (e) {
      log('chat').fine('既読の送信に失敗: $e');
    }
  }
}

final timelineProvider = AsyncNotifierProvider.autoDispose
    .family<TimelineNotifier, TimelineData, String>(TimelineNotifier.new);
