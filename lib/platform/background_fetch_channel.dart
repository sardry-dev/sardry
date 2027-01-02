// Android のバックグラウンド自動取得設定・状態とやり取りする MethodChannel。

import 'dart:io';

import 'package:flutter/foundation.dart'
    show debugPrint, kIsWeb, visibleForTesting;
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'android_call_service.dart';
import 'background_fetch_models.dart';

const String backgroundFetchChannelName =
    'com.tomadoi.app.sardry/background_fetch';
const String backgroundSyncWorkerChannelName =
    'com.tomadoi.app.sardry/background_sync_worker';

/// メインエンジンへの 1 回 sync 依頼と中断のハンドラ。
typedef BackgroundSyncRunnerCallback = Future<Map<String, Object?>> Function({
  required int timeoutMs,
  required bool reauthNotified,
});
typedef BackgroundSyncAbortCallback = void Function();

/// Kotlin 側の `sardry_background_fetch` 設定・状態を操作する。
class BackgroundFetchChannel {
  BackgroundFetchChannel({
    @visibleForTesting MethodChannel? channel,
    @visibleForTesting bool? isAndroid,
  }) : _channel = channel ?? const MethodChannel(backgroundFetchChannelName),
       _isAndroid = isAndroid ?? (!kIsWeb && Platform.isAndroid);

  static final BackgroundFetchChannel instance = BackgroundFetchChannel();

  final MethodChannel _channel;
  final bool _isAndroid;

  /// Kotlin からメインエンジンへ呼ばれるハンドラを登録する。
  void setMainSyncHandlers({
    required BackgroundSyncRunnerCallback onRunBackgroundSync,
    required BackgroundSyncAbortCallback onAbortBackgroundSync,
  }) {
    if (!_isAndroid) return;
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'runBackgroundSync':
          final args = _mapArgs(call.arguments);
          final timeoutMs = _intArg(args['timeoutMs'], 50000);
          return onRunBackgroundSync(
            timeoutMs: timeoutMs,
            reauthNotified: args['reauthNotified'] == true,
          );
        case 'abortBackgroundSync':
          onAbortBackgroundSync();
          return null;
        default:
          throw MissingPluginException(
            'Unknown background_fetch method: ${call.method}',
          );
      }
    });
  }

  /// メイン Dart 側の sync ハンドラ登録完了を Kotlin へ通知する。
  Future<void> notifyMainSyncHandlersReady() async {
    if (!_isAndroid) return;
    await _channel.invokeMethod<void>('mainSyncHandlersReady');
  }

  Future<bool> waitForBackgroundSyncIdle({int timeoutMs = 8000}) async {
    if (!_isAndroid) return true;
    final result = await _channel.invokeMethod<bool>(
      'waitForBackgroundSyncIdle',
      {'timeoutMs': timeoutMs},
    );
    return result ?? true;
  }

  Future<BackgroundFetchStatus> getStatus() async {
    if (!_isAndroid) return const BackgroundFetchStatus();
    final result = await _channel.invokeMethod<Object?>('getStatus');
    return BackgroundFetchStatus.fromJson(_mapArgs(result));
  }

  Future<BackgroundFetchStatus> setEnabled(bool enabled) async {
    if (!_isAndroid) return const BackgroundFetchStatus(enabled: false);
    final result = await _channel.invokeMethod<Object?>('setEnabled', {
      'enabled': enabled,
    });
    return BackgroundFetchStatus.fromJson(_mapArgs(result));
  }

  Future<BackgroundFetchStatus> setIntervalMinutes(int minutes) async {
    if (!_isAndroid) return const BackgroundFetchStatus();
    final result = await _channel.invokeMethod<Object?>('setIntervalMinutes', {
      'minutes': minutes,
    });
    return BackgroundFetchStatus.fromJson(_mapArgs(result));
  }

  Future<void> syncAppState({
    bool? loggedIn,
    bool? notificationsEnabled,
    bool? inCall,
    bool? isForeground,
  }) async {
    if (!_isAndroid) return;
    await _channel.invokeMethod<void>('syncAppState', {
      'loggedIn': ?loggedIn,
      'notificationsEnabled': ?notificationsEnabled,
      'inCall': ?inCall,
      'isForeground': ?isForeground,
    });
  }

  Future<void> onAppResumed() async {
    if (!_isAndroid) return;
    await _channel.invokeMethod<void>('onAppResumed');
  }

  Future<void> onAppPaused({required bool inCall}) async {
    if (!_isAndroid) return;
    await _channel.invokeMethod<void>('onAppPaused', {'inCall': inCall});
  }

  Future<void> clearForLogout() async {
    if (!_isAndroid) return;
    await _channel.invokeMethod<void>('clearForLogout');
  }

  Future<bool> openAutoStartSettings() async {
    if (!_isAndroid) return false;
    final result = await _channel.invokeMethod<bool>('openAutoStartSettings');
    return result ?? false;
  }

  Future<bool> openNotificationSettings() async {
    if (!_isAndroid) return false;
    final result = await _channel.invokeMethod<bool>(
      'openNotificationSettings',
    );
    return result ?? false;
  }
}

Map<String, Object?> _mapArgs(Object? raw) {
  if (raw is Map) {
    return raw.map((key, value) => MapEntry(key.toString(), value));
  }
  return const {};
}

int _intArg(Object? value, int fallback) =>
    value is num ? value.toInt() : fallback;

/// バックグラウンド自動取得が利用可能なプラットフォームか（テストで差し替え可能）。
final backgroundFetchSupportedProvider = Provider<bool>(
  (ref) => !kIsWeb && Platform.isAndroid,
);

/// チャネルの実装（テストで差し替え可能）。
final backgroundFetchChannelProvider = Provider<BackgroundFetchChannel>(
  (ref) => BackgroundFetchChannel.instance,
);

/// Android 13+ の通知権限を要求する処理（テストで差し替え可能）。
final backgroundFetchPermissionRequesterProvider =
    Provider<Future<void> Function()>(
      (ref) => requestAndroidNotificationPermission,
    );

/// バッテリー最適化の除外状態を確認する処理（既存の [AndroidCallService] と共用）。
final batteryOptimizationCheckerProvider = Provider<Future<bool> Function()>(
  (ref) => AndroidCallService.isIgnoringBatteryOptimizations,
);

/// OS のバッテリー最適化設定画面を開く処理（既存の [AndroidCallService] と共用）。
final batteryOptimizationOpenerProvider = Provider<Future<bool?> Function()>(
  (ref) => AndroidCallService.openBatteryOptimizationSettings,
);

Future<void> requestAndroidNotificationPermission() async {
  final plugin = FlutterLocalNotificationsPlugin();
  await plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >()
      ?.requestNotificationsPermission();
}

class BackgroundFetchController extends AsyncNotifier<BackgroundFetchStatus> {
  BackgroundFetchChannel get _channel =>
      ref.read(backgroundFetchChannelProvider);

  Future<BackgroundFetchStatus> _loadStatus() async {
    final status = await _channel.getStatus();
    final ignoring = await ref.read(batteryOptimizationCheckerProvider)();
    return status.copyWith(ignoringBatteryOptimizations: ignoring);
  }

  @override
  Future<BackgroundFetchStatus> build() => _loadStatus();

  Future<void> _refreshFromChannel() async {
    try {
      state = AsyncData(await _loadStatus());
    } on Object catch (e, s) {
      state = AsyncError(e, s);
    }
  }

  Future<void> refresh() => _refreshFromChannel();

  Future<void> setEnabled(bool enabled) async {
    try {
      final current = state.value ?? const BackgroundFetchStatus();
      if (enabled && !current.notificationsPermissionGranted) {
        try {
          await ref.read(backgroundFetchPermissionRequesterProvider)();
        } on Object catch (e, s) {
          // 権限要求の失敗で ON 自体は失敗させない（警告を UI に出す）。
          // ignore: avoid_print
          debugPrint('通知権限の要求に失敗しました: $e $s');
        }
      }
      final next = await _channel.setEnabled(enabled);
      state = AsyncData(
        next.copyWith(
          ignoringBatteryOptimizations: current.ignoringBatteryOptimizations,
        ),
      );
    } on Object catch (e, s) {
      state = AsyncError(e, s);
    }
  }

  Future<void> setIntervalMinutes(int minutes) async {
    try {
      final current = state.value ?? const BackgroundFetchStatus();
      final next = await _channel.setIntervalMinutes(minutes);
      state = AsyncData(
        next.copyWith(
          ignoringBatteryOptimizations: current.ignoringBatteryOptimizations,
        ),
      );
    } on Object catch (e, s) {
      state = AsyncError(e, s);
    }
  }

  Future<bool> openBatteryOptimizationSettings() async {
    try {
      final ignoring = await ref.read(batteryOptimizationOpenerProvider)();
      if (ignoring != null) {
        final current = state.value;
        if (current != null) {
          state = AsyncData(
            current.copyWith(ignoringBatteryOptimizations: ignoring),
          );
        }
        return true;
      }
      await _refreshFromChannel();
      return false;
    } on Object catch (e, s) {
      state = AsyncError(e, s);
      return false;
    }
  }

  Future<bool> openAutoStartSettings() async {
    try {
      return await _channel.openAutoStartSettings();
    } on Object catch (e, s) {
      state = AsyncError(e, s);
      return false;
    }
  }

  Future<bool> openNotificationSettings() async {
    try {
      return await _channel.openNotificationSettings();
    } on Object catch (e, s) {
      state = AsyncError(e, s);
      return false;
    }
  }
}

final backgroundFetchProvider =
    AsyncNotifierProvider<BackgroundFetchController, BackgroundFetchStatus>(
      BackgroundFetchController.new,
    );
