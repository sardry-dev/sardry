// バックグラウンド自動取得の 1 回 sync 実行コア。
//
// メインエンジン再利用・headless エンジンの両方から使う。
// matrix SDK の init()/oneShotSync() は失敗を例外で返さないため、
// onSyncStatus と onSessionCleared / isLogged() で成否を判定する。

import 'dart:async';

import 'package:matrix/matrix.dart';

import '../core/logging.dart';
import '../l10n/generated/app_localizations.dart';
import 'notification_common.dart';
import 'notification_settings.dart';
import 'notifications.dart' show shouldNotify;

final _log = log('background-sync');

/// 実行中のバックグラウンド sync を中断するための制御。
class BackgroundSyncControl {
  bool _aborted = false;
  final _listeners = <void Function()>[];

  bool get isAborted => _aborted;

  void abort() {
    if (_aborted) return;
    _aborted = true;
    for (final listener in List.of(_listeners)) {
      listener();
    }
  }

  void addListener(void Function() listener) {
    if (_aborted) {
      listener();
    } else {
      _listeners.add(listener);
    }
  }

  void removeListener(void Function() listener) {
    _listeners.remove(listener);
  }
}

/// sync 結果の Map を組み立てる。
Map<String, Object?> buildBackgroundSyncResult({
  required String status,
  required int durationMs,
  int notifiedCount = 0,
  int cancelledCount = 0,
  String? errorMessage,
}) => {
  'status': status,
  'durationMs': durationMs,
  'notifiedCount': notifiedCount,
  'cancelledCount': cancelledCount,
  'errorMessage': errorMessage,
};

class _AbortedSyncException implements Exception {
  const _AbortedSyncException();
}

Future<void> _awaitSync(
  Future<void> future,
  BackgroundSyncControl control,
  Duration timeout,
) async {
  final aborted = Completer<void>();
  void onAbort() {
    if (!aborted.isCompleted) aborted.complete();
  }

  control.addListener(onAbort);
  try {
    await Future.any<void>([
      future,
      aborted.future.then<void>((_) => throw const _AbortedSyncException()),
    ]).timeout(
      timeout,
      onTimeout: () => throw TimeoutException(
        'background sync timed out after ${timeout.inSeconds}s',
        timeout,
      ),
    );
  } finally {
    control.removeListener(onAbort);
  }
}

Future<void> _safeAbort(Client client) async {
  try {
    await client.abortSync();
  } on Object catch (e, s) {
    _log.fine('バックグラウンド sync の中断に失敗しました: $e $s');
  }
}

/// 中断・タイムアウト後に、進行中の init / sync が終わるのを短い猶予付きで待つ。
///
/// headless 経路では init() 実行中に DB を閉じるとセッション破棄などの
/// 事故につながるため、可能な範囲で Future の完了を待ってから dispose する。
Future<void> _waitForSyncFuture(Future<void>? future, Duration grace) async {
  if (future == null) return;
  try {
    await future.timeout(grace);
  } on Object catch (_) {
    // 中断・タイムアウト・同期エラーはここでは無視する。
  }
}

/// 1 回のバックグラウンド sync を実行して結果 Map を返す。
///
/// [headless] が true の場合は `Client.init()` を 1 回だけ実行し、
/// 終了時に必ず DB を閉じて破棄する。false の場合は生存中のメイン
/// `Client` で `oneShotSync(timeout: Duration.zero)` を実行する。
Future<Map<String, Object?>> runSingleBackgroundSync({
  required Client client,
  required bool headless,
  required NotificationSettings settings,
  required AppLocalizations l10n,
  required NotificationDispatcher dispatcher,
  required NotifiedEventStore notifiedStore,
  required bool reauthNotified,
  BackgroundSyncControl? control,
  Duration timeout = const Duration(seconds: 50),
}) async {
  final stopwatch = Stopwatch()..start();
  final activeControl = control ?? BackgroundSyncControl();
  final pendingEvents = <Event>[];
  final updatedRoomIds = <String>{};
  final subscriptions = <StreamSubscription<Object?>>[];
  var sessionCleared = false;
  SyncStatus? lastSyncStatus;
  String? syncErrorMessage;
  var timedOut = false;
  Object? syncException;
  var notifiedCount = 0;
  var cancelledCount = 0;
  Map<String, Object?> abortedResult(String reason) =>
      buildBackgroundSyncResult(
        status: 'aborted',
        durationMs: stopwatch.elapsedMilliseconds,
        notifiedCount: notifiedCount,
        cancelledCount: cancelledCount,
        errorMessage: reason,
      );
  Future<Map<String, Object?>> loggedOutResult() async {
    if (!reauthNotified) {
      if (activeControl.isAborted) {
        return abortedResult('aborted before reauth notification');
      }
      await dispatcher.showReauthNotification(l10n);
    }
    await notifiedStore.clearAll();
    return buildBackgroundSyncResult(
      status: 'logged_out',
      durationMs: stopwatch.elapsedMilliseconds,
      errorMessage: 'session cleared or not logged in',
    );
  }

  // headless では init() が DB から prevBatch を読み込むため、開始時点では
  // 未確定（null）として扱い、onSync / onSyncStatus で確定させる。
  bool? hadPrevBatch = client.prevBatch != null
      ? true
      : (headless ? null : false);

  void triggerAbort() {
    unawaited(_safeAbort(client));
  }

  void recordStatus(SyncStatusUpdate update) {
    if (hadPrevBatch == null &&
        (update.status == SyncStatus.waitingForResponse ||
            update.status == SyncStatus.processing)) {
      hadPrevBatch = client.prevBatch != null;
    }
    if (update.status == SyncStatus.finished) {
      lastSyncStatus = SyncStatus.finished;
    } else if (update.status == SyncStatus.error) {
      lastSyncStatus = SyncStatus.error;
      syncErrorMessage ??= update.error?.exception.toString();
    }
  }

  activeControl.addListener(triggerAbort);

  try {
    if (activeControl.isAborted) {
      return buildBackgroundSyncResult(
        status: 'aborted',
        durationMs: stopwatch.elapsedMilliseconds,
        errorMessage: 'aborted before sync start',
      );
    }
    if (headless) {
      // init() が初回 sync を開始する前に backgroundSync=false と購読を行う。
      client.backgroundSync = false;
    } else {
      client.backgroundSync = false;
      // 進行中の詰まった sync があれば止めてからリスナーを張る。
      await _safeAbort(client);
    }

    subscriptions
      ..add(
        client.onNotification.stream.listen((event) {
          pendingEvents.add(event);
        }),
      )
      ..add(
        client.onSync.stream.listen((update) {
          hadPrevBatch ??= client.prevBatch != null;
          final join = update.rooms?.join;
          if (join != null) updatedRoomIds.addAll(join.keys);
        }),
      )
      ..add(client.onSyncStatus.stream.listen(recordStatus))
      ..add(
        client.onSessionCleared.stream.listen((_) {
          sessionCleared = true;
        }),
      );

    Future<void>? syncFuture;
    try {
      if (headless) {
        syncFuture = client.init(
          waitForFirstSync: true,
          waitUntilLoadCompletedLoaded: true,
        );
        await _awaitSync(syncFuture, activeControl, timeout);
      } else {
        syncFuture = client.oneShotSync(timeout: Duration.zero);
        await _awaitSync(syncFuture, activeControl, timeout);
      }
    } on _AbortedSyncException {
      // 中断は下の判定で aborted を返す。abortSync は triggerAbort が呼ぶ。
      if (headless) {
        await _waitForSyncFuture(syncFuture, const Duration(seconds: 2));
      }
    } on TimeoutException catch (e) {
      timedOut = true;
      syncErrorMessage ??= e.message;
      _log.warning('バックグラウンド sync がタイムアウトしました', e);
      await _safeAbort(client);
      if (headless) {
        await _waitForSyncFuture(syncFuture, const Duration(seconds: 2));
      }
    } on Object catch (e, s) {
      syncException = e;
      syncErrorMessage ??= e.toString();
      _log.warning('バックグラウンド sync が例外で終了しました', e, s);
    }

    if (activeControl.isAborted) {
      return buildBackgroundSyncResult(
        status: 'aborted',
        durationMs: stopwatch.elapsedMilliseconds,
        errorMessage: 'aborted',
      );
    }

    // headless では init() 失敗・タイムアウト時に client.isLogged() が
    // false のままなので、セッション破棄が明示された場合だけ logged_out と
    // みなし、それ以外の失敗は error を優先する。
    if (sessionCleared) {
      return await loggedOutResult();
    }

    if (timedOut || syncException != null) {
      return buildBackgroundSyncResult(
        status: 'error',
        durationMs: stopwatch.elapsedMilliseconds,
        errorMessage: syncErrorMessage,
      );
    }

    if (!client.isLogged()) {
      return await loggedOutResult();
    }

    if (lastSyncStatus != SyncStatus.finished) {
      return buildBackgroundSyncResult(
        status: 'error',
        durationMs: stopwatch.elapsedMilliseconds,
        errorMessage: syncErrorMessage ?? 'sync did not finish',
      );
    }

    // 初回 sync（prevBatch が無かった場合）は一斉通知を避ける。
    if (hadPrevBatch == true) {
      for (final event in pendingEvents) {
        if (activeControl.isAborted) {
          return abortedResult('aborted during notification');
        }
        final room = event.room;
        final eval = client.pushruleEvaluator.match(event);
        final notify = shouldNotify(
          settings: settings,
          fromSelf: event.senderId == client.userID,
          isDirect: room.isDirectChat,
          isHighlight: eval.highlight,
          roomIsOpenAndFocused: false,
        );
        if (!notify) continue;
        if (await notifiedStore.containsEvent(event.eventId)) continue;
        if (activeControl.isAborted) {
          return abortedResult('aborted before showing notification');
        }
        final shown = await dispatcher.showMessageNotification(
          event: event,
          settings: settings,
          l10n: l10n,
        );
        if (!shown) {
          if (activeControl.isAborted) {
            return abortedResult('aborted during notification');
          }
          continue;
        }
        // 表示済みイベントは中断要求後でも記録して二重通知を防ぐ。
        await notifiedStore.markNotified(event.eventId, room.id);
        notifiedCount++;
        if (activeControl.isAborted) {
          return abortedResult('aborted during notification');
        }
      }
    }

    // 他端末で既読になったルームの通知を消す。
    if (activeControl.isAborted) {
      return abortedResult('aborted before cancelling read rooms');
    }
    final activeRooms = await notifiedStore.activeNotifiedRoomIds();
    for (final roomId in updatedRoomIds) {
      if (activeControl.isAborted) {
        return abortedResult('aborted during read room cancellation');
      }
      if (!activeRooms.contains(roomId)) continue;
      final room = client.getRoomById(RoomId(roomId));
      if (room?.notificationCount == 0) {
        await dispatcher.cancelRoom(roomId);
        await notifiedStore.markRoomCleared(roomId);
        activeRooms.remove(roomId);
        cancelledCount++;
        if (activeControl.isAborted) {
          return abortedResult('aborted during read room cancellation');
        }
      }
    }

    return buildBackgroundSyncResult(
      status: 'success',
      durationMs: stopwatch.elapsedMilliseconds,
      notifiedCount: notifiedCount,
      cancelledCount: cancelledCount,
    );
  } finally {
    activeControl.removeListener(triggerAbort);
    for (final subscription in subscriptions) {
      try {
        await subscription.cancel();
      } on Object catch (e, s) {
        _log.fine('バックグラウンド sync の購読解除に失敗しました: $e $s');
      }
    }
    if (headless) {
      try {
        await client.dispose(closeDatabase: true);
      } on Object catch (e, s) {
        _log.warning('headless クライアントの破棄に失敗しました', e, s);
      }
    }
  }
}
