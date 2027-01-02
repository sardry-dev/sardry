import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart' show Client;
import 'package:sardry_crash_logger/sardry_crash_logger.dart';
import 'package:sqflite/sqflite.dart' as sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

import 'app/app.dart';
import 'app/nav_restore.dart';
import 'app/navigation.dart';
import 'core/client_manager.dart';
import 'core/crash_log_config.dart';
import 'core/crash_log_settings.dart';
import 'core/logging.dart';
import 'features/update/build_info.dart';
import 'features/voice/whip/whip_settings.dart';
import 'platform/platform_init.dart';

Future<void> main() async {
  await runWithCrashLogging(() async {
    WidgetsFlutterBinding.ensureInitialized();
    setupLogging();
    await initializeStartupCrashLogging();

    // デスクトップでは sqflite の既定ファクトリを FFI にする
    // （画像キャッシュ flutter_cache_manager が sqflite を使うため）。
    if (!Platform.isAndroid) {
      ffi.sqfliteFfiInit();
      sqflite.databaseFactory = ffi.databaseFactoryFfi;
    }

    await initPlatformBeforeRun();
    final manager = await ClientManager.create();
    CrashLogSanitizer.instance.registerSecretProvider(
      () => [manager.client.accessToken, ...whipCrashLogSecrets()],
    );

    final container = ProviderContainer(
      overrides: [clientProvider.overrideWithValue(manager.client)],
    );

    runApp(
      UncontrolledProviderScope(
        container: container,
        child: const PlatformIntegration(child: SardryApp()),
      ),
    );

    // 前回開いていた場所の復元は、初回フレームを妨げないよう非同期で行う。
    // ルーム一覧の読み込みが遅いアカウントでも、起動後に復元できる。
    unawaited(_restoreStartupNavLocation(container, manager.client));
  });
}

/// 起動時のクラッシュログ初期化。失敗してもアプリ起動（runApp）を妨げない。
@visibleForTesting
Future<void> initializeStartupCrashLogging({
  CrashLogger? logger,
  BuildInfo? buildInfo,
  Future<CrashLogSettings> Function()? loadSettings,
}) async {
  // Matrix 固有のマスクパターンは initialize より前に登録し、
  // ネイティブ層へ同期される extraPatterns に含める。
  registerMatrixCrashLogPatterns();
  final targetLogger = logger ?? CrashLogger.instance;
  final config = crashLoggerConfigFor(buildInfo ?? currentBuild);
  targetLogger.installHandlers(config: config);
  try {
    final crashSettings = await (loadSettings ?? loadCrashLogSettings)();
    await targetLogger.initialize(
      config: config,
      enabled: crashSettings.enabled,
    );
  } catch (e, s) {
    log('crash').warning('起動時のクラッシュログ初期化に失敗しました', e, s);
  }
}

Future<void> _restoreStartupNavLocation(
  ProviderContainer container,
  Client client,
) async {
  try {
    final startup = await loadStartupNavLocation(
      client,
      container.read(navLocationStoreProvider),
    );
    if (startup == null || !client.isLogged()) return;
    container.read(navProvider.notifier).restore(startup);
  } catch (e, s) {
    log('navigation').warning('起動時の前回の場所の復元に失敗しました', e, s);
  }
}
