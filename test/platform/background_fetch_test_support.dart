// バックグラウンド自動取得テスト用の Fake チャネル。

import 'package:sardry/platform/background_fetch_channel.dart';
import 'package:sardry/platform/background_fetch_models.dart';

class FakeBackgroundFetchChannel extends BackgroundFetchChannel {
  FakeBackgroundFetchChannel({
    BackgroundFetchStatus initial = const BackgroundFetchStatus(),
  }) : _status = initial,
       super(isAndroid: true);

  BackgroundFetchStatus _status;

  int getStatusCalls = 0;
  final List<bool> setEnabledCalls = [];
  final List<int> setIntervalCalls = [];
  final List<Map<String, Object?>> syncAppStateCalls = [];
  int onAppResumedCalls = 0;
  final List<bool> onAppPausedCalls = [];
  int clearForLogoutCalls = 0;
  final List<String> openedSettings = [];
  Object? getStatusError;
  Object? setEnabledError;
  Object? clearForLogoutError;

  void setStatus(BackgroundFetchStatus status) => _status = status;

  BackgroundSyncRunnerCallback? onRunBackgroundSync;
  BackgroundSyncAbortCallback? onAbortBackgroundSync;

  @override
  void setMainSyncHandlers({
    required BackgroundSyncRunnerCallback onRunBackgroundSync,
    required BackgroundSyncAbortCallback onAbortBackgroundSync,
  }) {
    this.onRunBackgroundSync = onRunBackgroundSync;
    this.onAbortBackgroundSync = onAbortBackgroundSync;
  }

  @override
  Future<void> notifyMainSyncHandlersReady() async {}

  @override
  Future<bool> waitForBackgroundSyncIdle({int timeoutMs = 8000}) async => true;

  @override
  Future<BackgroundFetchStatus> getStatus() async {
    getStatusCalls++;
    final error = getStatusError;
    if (error != null) throw error;
    return _status;
  }

  @override
  Future<BackgroundFetchStatus> setEnabled(bool enabled) async {
    setEnabledCalls.add(enabled);
    final error = setEnabledError;
    if (error != null) throw error;
    _status = _status.copyWith(enabled: enabled);
    return _status;
  }

  @override
  Future<BackgroundFetchStatus> setIntervalMinutes(int minutes) async {
    setIntervalCalls.add(minutes);
    _status = _status.copyWith(intervalMinutes: minutes);
    return _status;
  }

  @override
  Future<void> syncAppState({
    bool? loggedIn,
    bool? notificationsEnabled,
    bool? inCall,
    bool? isForeground,
  }) async {
    syncAppStateCalls.add({
      'loggedIn': ?loggedIn,
      'notificationsEnabled': ?notificationsEnabled,
      'inCall': ?inCall,
      'isForeground': ?isForeground,
    });
  }

  @override
  Future<void> onAppResumed() async {
    onAppResumedCalls++;
  }

  @override
  Future<void> onAppPaused({required bool inCall}) async {
    onAppPausedCalls.add(inCall);
  }

  @override
  Future<void> clearForLogout() async {
    clearForLogoutCalls++;
    final error = clearForLogoutError;
    if (error != null) throw error;
  }

  @override
  Future<bool> openAutoStartSettings() async {
    openedSettings.add('autoStart');
    return true;
  }

  @override
  Future<bool> openNotificationSettings() async {
    openedSettings.add('notification');
    return true;
  }
}
