// バックグラウンド自動取得の状態モデル。

import 'package:freezed_annotation/freezed_annotation.dart';

part 'background_fetch_models.freezed.dart';

@freezed
abstract class BackgroundFetchStatus with _$BackgroundFetchStatus {
  const factory BackgroundFetchStatus({
    @Default(false) bool enabled,
    @Default(30) int intervalMinutes,
    @Default(0) int nextScheduledAtMs,
    @Default(0) int lastSyncAtMs,
    @Default(0) int consecutiveFailures,
    @Default(false) bool loggedIn,
    @Default(true) bool notificationsEnabled,
    @Default(false) bool ignoringBatteryOptimizations,
    @Default(true) bool notificationsPermissionGranted,
  }) = _BackgroundFetchStatus;

  /// Kotlin 側の `getStatus` が返す Map から復元する。
  factory BackgroundFetchStatus.fromJson(Map<String, Object?> json) {
    bool flag(String key, bool fallback) {
      final value = json[key];
      return value is bool ? value : fallback;
    }

    int integer(String key, int fallback) {
      final value = json[key];
      return value is num ? value.toInt() : fallback;
    }

    return BackgroundFetchStatus(
      enabled: flag('enabled', false),
      intervalMinutes: integer('intervalMinutes', 30),
      nextScheduledAtMs: integer('nextScheduledAtMs', 0),
      lastSyncAtMs: integer('lastSyncAtMs', 0),
      consecutiveFailures: integer('consecutiveFailures', 0),
      loggedIn: flag('loggedIn', false),
      notificationsEnabled: flag('notificationsEnabled', true),
      ignoringBatteryOptimizations: flag('ignoringBatteryOptimizations', false),
      notificationsPermissionGranted: flag(
        'notificationsPermissionGranted',
        true,
      ),
    );
  }
}

const List<int> backgroundFetchIntervalPresets = [10, 15, 30, 60];
