// 通知の共通部品（フォアグラウンド通知とバックグラウンド同期で共有する）。
//
// - ルーム ID から決定的な通知 ID を計算する（別プロセス間でも一致させる）
// - 通知済みイベント ID を永続化して重複通知を防ぐ
// - Activity に依存しない通知の初期化・表示・キャンセル

import 'dart:convert';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:matrix/matrix.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../app/l10n.dart';
import '../core/logging.dart';
import '../l10n/generated/app_localizations.dart';
import 'notification_settings.dart';

final _log = log('notifications');

/// 再ログインを促す通知の固定 ID。
const int reauthNotificationId = 4203;

/// ルーム ID から決定的な通知 ID を計算する。
///
/// Dart の `String.hashCode` はプロセス起動をまたいで一致する保証がないため、
/// FNV-1a 32bit を使う。予約 ID（Kotlin 側 FGS の 4202 や
/// [reauthNotificationId] など）と衝突しないよう 10000 以上の範囲へ寄せる。
int stableNotificationIdForRoom(String roomId) {
  var hash = 0x811c9dc5;
  for (final unit in roomId.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return (hash & 0x3fffffff) + 10000;
}

const _notifiedEventsPrefsKey = 'notified_events.v1';
const _maxNotifiedEvents = 200;

class _NotifiedSnapshot {
  _NotifiedSnapshot(this.prefs, this.events, this.rooms);

  final SharedPreferences prefs;
  final List<Map<String, String>> events;
  final List<String> rooms;
}

/// 通知済みイベント ID と通知中のルームを SharedPreferences に保持する。
///
/// フォアグラウンドとバックグラウンド（別プロセス）の両方から読むため、
/// 読み込みのたびに `reload()` して最新の保存値を参照する。
class NotifiedEventStore {
  NotifiedEventStore({Future<SharedPreferences> Function()? preferences})
    : _preferences = preferences ?? SharedPreferences.getInstance;

  final Future<SharedPreferences> Function() _preferences;

  // read-modify-write がインスタンス間でも競合しないよう直列化する。
  static Future<void> _writeQueue = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _writeQueue.then((_) => action());
    _writeQueue = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  Future<_NotifiedSnapshot> _read() async {
    final prefs = await _preferences();
    try {
      try {
        await prefs.reload();
      } on Object catch (e) {
        _log.fine('通知済み記録の再読み込みに失敗しました: $e');
      }
      final raw = prefs.getString(_notifiedEventsPrefsKey);
      if (raw == null) return _NotifiedSnapshot(prefs, [], []);
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return _NotifiedSnapshot(prefs, [], []);
      final events = <Map<String, String>>[];
      final rawEvents = decoded['events'];
      if (rawEvents is List) {
        for (final item in rawEvents) {
          if (item is! Map) continue;
          final eventId = item['eventId'];
          final roomId = item['roomId'];
          if (eventId is String && roomId is String) {
            events.add({'eventId': eventId, 'roomId': roomId});
          }
        }
      }
      final rooms = <String>[];
      final rawRooms = decoded['rooms'];
      if (rawRooms is List) {
        for (final item in rawRooms) {
          if (item is String) rooms.add(item);
        }
      }
      return _NotifiedSnapshot(prefs, events, rooms);
    } on Object catch (e, s) {
      _log.warning('通知済み記録が壊れているため無視します', e, s);
      return _NotifiedSnapshot(prefs, [], []);
    }
  }

  Future<void> _write(
    SharedPreferences prefs,
    List<Map<String, String>> events,
    List<String> rooms,
  ) async {
    await prefs.setString(
      _notifiedEventsPrefsKey,
      jsonEncode({'events': events, 'rooms': rooms}),
    );
  }

  Future<bool> containsEvent(String eventId) async {
    final snapshot = await _read();
    return snapshot.events.any((e) => e['eventId'] == eventId);
  }

  Future<void> markNotified(String eventId, String roomId) =>
      _serialized(() async {
        final snapshot = await _read();
        final events = snapshot.events
          ..removeWhere((e) => e['eventId'] == eventId)
          ..add({'eventId': eventId, 'roomId': roomId});
        while (events.length > _maxNotifiedEvents) {
          events.removeAt(0);
        }
        final rooms = snapshot.rooms
          ..remove(roomId)
          ..add(roomId);
        while (rooms.length > _maxNotifiedEvents) {
          rooms.removeAt(0);
        }
        await _write(snapshot.prefs, events, rooms);
      });

  Future<void> markRoomCleared(String roomId) => _serialized(() async {
    final snapshot = await _read();
    if (!snapshot.rooms.remove(roomId)) return;
    await _write(snapshot.prefs, snapshot.events, snapshot.rooms);
  });

  Future<Set<String>> activeNotifiedRoomIds() async {
    final snapshot = await _read();
    return snapshot.rooms.toSet();
  }

  Future<void> clearAll() => _serialized(() async {
    final prefs = await _preferences();
    await prefs.remove(_notifiedEventsPrefsKey);
  });
}

/// Activity に依存せず通知を初期化・表示・キャンセルする。
///
/// headless エンジンでは `requestNotificationsPermission()` や
/// `getNotificationAppLaunchDetails()` を呼んではならない。
class NotificationDispatcher {
  NotificationDispatcher({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  /// Android で通知が許可されているか。未許可なら show は no-op になるため、
  /// 通知済みとして記録しないよう事前に確認する。
  Future<bool> _notificationsAllowed() async {
    if (!Platform.isAndroid) return true;
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      if (android == null) return true;
      return await android.areNotificationsEnabled() ?? true;
    } on Object catch (e) {
      _log.fine('通知の許可状態を取得できませんでした: $e');
      return true;
    }
  }

  /// headless 用の初期化。権限要求や起動通知の取得は行わない。
  Future<bool> initializeForHeadless() async {
    try {
      return await _plugin.initialize(
            settings: const InitializationSettings(
              android: AndroidInitializationSettings('@mipmap/ic_launcher'),
            ),
          ) ??
          false;
    } on Object catch (e, s) {
      _log.warning('headless の通知を初期化できませんでした', e, s);
      return false;
    }
  }

  Future<bool> showMessageNotification({
    required Event event,
    required NotificationSettings settings,
    required AppLocalizations l10n,
  }) async {
    if (!await _notificationsAllowed()) return false;
    final room = event.room;
    final sender = event.senderFromMemoryOrFallback.calcDisplayname();
    final roomName = room.getLocalizedDisplayname();
    final title = room.isDirectChat
        ? sender
        : l10n.notificationGroupTitle(sender, roomName);
    final body = event.type == EventTypes.Encrypted
        ? l10n.notificationEncryptedBody
        : event.calcLocalizedBody(
            const MatrixDefaultLocalizations(),
            hideReply: true,
            plaintextBody: true,
          );
    try {
      await _plugin.show(
        id: stableNotificationIdForRoom(room.id),
        title: title,
        body: body,
        payload: room.id,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            room.isDirectChat ? 'dm' : 'messages',
            room.isDirectChat
                ? l10n.notificationChannelDirect
                : l10n.notificationChannelMessages,
            importance: Importance.high,
            priority: Priority.high,
            playSound: settings.playSound,
            category: AndroidNotificationCategory.message,
          ),
          linux: LinuxNotificationDetails(
            category: LinuxNotificationCategory.imReceived,
            suppressSound: !settings.playSound,
          ),
          windows: WindowsNotificationDetails(
            audio: settings.playSound
                ? null
                : WindowsNotificationAudio.silent(),
          ),
        ),
      );
      return true;
    } on Object catch (e, s) {
      _log.warning('通知を表示できませんでした', e, s);
      return false;
    }
  }

  Future<void> showReauthNotification(AppLocalizations l10n) async {
    if (!await _notificationsAllowed()) return;
    try {
      await _plugin.show(
        id: reauthNotificationId,
        title: l10n.notificationReauthTitle,
        body: l10n.notificationReauthBody,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'messages',
            l10n.notificationChannelMessages,
            importance: Importance.high,
            priority: Priority.high,
            category: AndroidNotificationCategory.message,
          ),
        ),
      );
    } on Object catch (e, s) {
      _log.warning('再ログイン通知を表示できませんでした', e, s);
    }
  }

  Future<void> cancelRoom(String roomId) async {
    try {
      await _plugin.cancel(id: stableNotificationIdForRoom(roomId));
    } on Object catch (e, s) {
      _log.warning('通知をキャンセルできませんでした', e, s);
    }
  }

  Future<void> cancelAll() async {
    try {
      await _plugin.cancelAll();
    } on Object catch (e, s) {
      _log.warning('通知をすべてキャンセルできませんでした', e, s);
    }
  }
}

/// SharedPreferences の言語設定と OS ロケールから [AppLocalizations] を解決する。
Future<AppLocalizations> loadAppLocalizationsFromPrefs() async {
  final selected = (await loadLocaleSettings(reload: true)).locale;
  final locale = resolveEffectiveLocale(
    selected,
    PlatformDispatcher.instance.locales,
  );
  return lookupAppLocalizations(locale);
}
