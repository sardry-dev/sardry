// headless FlutterEngine で実行するバックグラウンド同期のエントリポイント。

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:matrix/matrix.dart';

import '../core/client_manager.dart';
import '../core/logging.dart';
import 'background_fetch_channel.dart';
import 'background_sync_runner.dart';
import 'notification_common.dart';
import 'notification_settings.dart';

final _log = log('background-sync');

BackgroundSyncControl? _activeControl;
bool _abortRequested = false;

@pragma('vm:entry-point')
Future<void> backgroundSyncMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  setupLogging();

  const channel = MethodChannel(backgroundSyncWorkerChannelName);
  channel.setMethodCallHandler((call) async {
    switch (call.method) {
      case 'startSync':
        final args = call.arguments is Map
            ? (call.arguments as Map).cast<String, Object?>()
            : const <String, Object?>{};
        final timeoutMs = args['timeoutMs'] is num
            ? (args['timeoutMs'] as num).toInt()
            : 50000;
        final reauthNotified = args['reauthNotified'] == true;
        return _runHeadlessSync(
          timeoutMs: timeoutMs,
          reauthNotified: reauthNotified,
        );
      case 'abort':
        _abortRequested = true;
        _activeControl?.abort();
        return null;
      default:
        throw MissingPluginException(
          'Unknown background_sync_worker method: ${call.method}',
        );
    }
  });

  await channel.invokeMethod<void>('ready');
}

Map<String, Object?> _abortedResult(Stopwatch stopwatch, String reason) =>
    buildBackgroundSyncResult(
      status: 'aborted',
      durationMs: stopwatch.elapsedMilliseconds,
      errorMessage: reason,
    );

Future<Map<String, Object?>> _runHeadlessSync({
  required int timeoutMs,
  required bool reauthNotified,
}) async {
  final stopwatch = Stopwatch()..start();
  final control = BackgroundSyncControl();
  _activeControl = control;
  Client? client;
  try {
    if (_abortRequested || control.isAborted) {
      return _abortedResult(stopwatch, 'aborted before headless sync start');
    }
    final settings = await loadNotificationSettings(reload: true);
    final l10n = await loadAppLocalizationsFromPrefs();
    final dispatcher = NotificationDispatcher();
    await dispatcher.initializeForHeadless();
    if (_abortRequested || control.isAborted) {
      return _abortedResult(stopwatch, 'aborted before client creation');
    }
    final created = await ClientManager.createUninitForBackground();
    client = created;
    if (_abortRequested || control.isAborted) {
      return _abortedResult(stopwatch, 'aborted before client init');
    }
    // runSingleBackgroundSync は finally で必ず dispose するため、ここで
    // 外側の管理対象から外して二重 dispose を防ぐ。
    client = null;
    return await runSingleBackgroundSync(
      client: created,
      headless: true,
      settings: settings,
      l10n: l10n,
      dispatcher: dispatcher,
      notifiedStore: NotifiedEventStore(),
      reauthNotified: reauthNotified,
      control: control,
      timeout: Duration(milliseconds: timeoutMs),
    );
  } on Object catch (e, s) {
    _log.warning('headless バックグラウンド同期の開始に失敗しました', e, s);
    return buildBackgroundSyncResult(
      status: 'error',
      durationMs: stopwatch.elapsedMilliseconds,
      errorMessage: e.toString(),
    );
  } finally {
    if (client != null) {
      try {
        await client.dispose(closeDatabase: true);
      } on Object catch (_) {
        // ベストエフォートで閉じる。
      }
    }
    if (identical(_activeControl, control)) _activeControl = null;
  }
}
