// プラットフォーム統合の入口（トレイ・通知・ウィンドウ・フォアグラウンドサービス）。

import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../app/l10n.dart';
import '../app/navigation.dart';
import '../core/client_manager.dart';
import '../core/logging.dart';
import '../features/spaces/space_actions.dart';
import '../features/voice/ptt_service.dart';
import '../features/voice/voice_controller.dart';
import '../features/voice/voice_models.dart';
import '../features/voice/voice_providers.dart';
import 'android_call_service.dart';
import 'background_fetch_channel.dart';
import 'background_sync_runner.dart';
import 'desktop_connectivity.dart';
import 'desktop_shell.dart';
import 'keep_screen_on.dart';
import 'notification_common.dart';
import 'notification_settings.dart';
import 'notifications.dart';

/// runApp の前に呼ぶ。
Future<void> initPlatformBeforeRun() async {
  if (Platform.isAndroid) AndroidCallService.initBeforeRun();
  installDesktopConnectivityPlatform();
}

/// アプリのライフサイクル変化でカメラ配信を自動停止すべきか。
///
/// Android / iOS で完全にバックグラウンド（[AppLifecycleState.paused]）へ移行したときだけ
/// 止める。`inactive` は通知シェードや権限ダイアログの表示でも発火するため使わない。
/// [cameraActive] は「配信中または開始処理中」を渡す（生成・権限ダイアログ・publish の
/// 途中でバックグラウンドへ移っても公開されないようにするため）。
/// 音声通話（Android は `microphone` 型フォアグラウンドサービス、iOS は音声セッション）は
/// そのまま継続する。
@visibleForTesting
bool shouldStopCameraOnLifecycle(
  AppLifecycleState state, {
  required bool isMobile,
  required bool cameraActive,
}) => isMobile && state == AppLifecycleState.paused && cameraActive;

/// デスクトップ終了時のクリーンアップ（通話退出・PTT 解除・通知停止・DB クローズ）。
///
/// 各処理は個別のタイムアウトと try/catch で保護し、通話退出が遅延・失敗しても
/// DB クローズを確実に実行する。
Future<void> performDesktopShutdown({
  required VoiceController voice,
  required Client client,
  PttService? ptt,
  NotificationService? notifications,
  Duration voiceTimeout = const Duration(seconds: 6),
  Duration pttTimeout = const Duration(seconds: 1),
  Duration notificationsTimeout = const Duration(seconds: 1),
  Duration dbTimeout = const Duration(seconds: 2),
}) async {
  try {
    await voice.dispose().timeout(voiceTimeout);
  } on Object catch (e, s) {
    log('platform').warning('終了時の音声クリーンアップに失敗しました', e, s);
  }
  if (ptt != null) {
    try {
      await ptt.dispose().timeout(pttTimeout);
    } on Object catch (e, s) {
      log('platform').warning('終了時の PTT 解除に失敗しました', e, s);
    }
  }
  if (notifications != null) {
    try {
      await notifications.dispose().timeout(notificationsTimeout);
    } on Object catch (e, s) {
      log('platform').warning('終了時の通知停止に失敗しました', e, s);
    }
  }
  try {
    await client.dispose(closeDatabase: true).timeout(dbTimeout);
  } on Object catch (e, s) {
    log('platform').warning('終了時の DB クローズに失敗しました', e, s);
  }
}

/// アプリ全体を包み、OS との連携を受け持つ。
class PlatformIntegration extends ConsumerStatefulWidget {
  const PlatformIntegration({
    super.key,
    required this.child,
    @visibleForTesting this.desktop,
    @visibleForTesting this.android,
    @visibleForTesting this.notifications,
    @visibleForTesting this.keepScreenOn,
    @visibleForTesting this.backgroundFetch,
  });
  final Widget child;

  /// テスト用に差し替えるデスクトップ連携（未指定ならプラットフォームに応じて生成）。
  @visibleForTesting
  final DesktopShell? desktop;

  /// テスト用に差し替える Android 通話サービス（未指定なら Android でのみ生成）。
  @visibleForTesting
  final AndroidCallService? android;

  /// テスト用に差し替える通知サービス（未指定なら生成）。
  @visibleForTesting
  final NotificationService? notifications;

  /// テスト用に差し替える画面常時点灯制御（未指定なら生成）。
  @visibleForTesting
  final KeepScreenOn? keepScreenOn;

  /// テスト用に差し替えるバックグラウンド自動取得チャネル（未指定なら Android でのみ生成）。
  @visibleForTesting
  final BackgroundFetchChannel? backgroundFetch;

  @override
  ConsumerState<PlatformIntegration> createState() =>
      _PlatformIntegrationState();
}

class _PlatformIntegrationState extends ConsumerState<PlatformIntegration>
    with WidgetsBindingObserver {
  DesktopShell? _desktop;
  AndroidCallService? _android;
  NotificationService? _notifications;
  KeepScreenOn? _keepScreenOn;
  BackgroundFetchChannel? _backgroundFetch;
  BackgroundSyncControl? _activeBackgroundSyncControl;
  bool _appResumed = true;

  /// 直近 `_onCallState` に渡した通話中ルーム名。sync tick での不要な再通知を防ぐ。
  String? _lastCallRoomName;

  Client get _client => ref.read(clientProvider);

  VoiceController get _voice => ref.read(voiceControllerProvider);

  NotificationSettings get _settings =>
      ref.read(notificationSettingsProvider).value ??
      const NotificationSettings();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    void toggleMute() {
      if (!mounted) return;
      final voice = _voice;
      final effectiveMuted = voice.state.selfMuted || voice.state.selfDeafened;
      unawaited(voice.setMuted(!effectiveMuted));
    }

    void disconnect() {
      if (!mounted) return;
      unawaited(_voice.leave());
    }

    final injectedDesktop = widget.desktop;
    if (injectedDesktop != null || isDesktop) {
      final desktop = _desktop =
          injectedDesktop ??
          DesktopShell(
            closeToTray: () => _settings.closeToTray,
            onToggleMute: toggleMute,
            onDisconnect: disconnect,
            l10n: () => ref.read(appLocalizationsProvider),
            beforeQuit: () async {
              if (!mounted) return;
              await performDesktopShutdown(
                voice: _voice,
                client: _client,
                ptt: ref.read(pttServiceProvider),
                notifications: _notifications,
              );
            },
          );
      unawaited(desktop.start());
    }
    final injectedAndroid = widget.android;
    if (injectedAndroid != null || Platform.isAndroid) {
      _android =
          injectedAndroid ??
          AndroidCallService(
            onToggleMute: toggleMute,
            onDisconnect: disconnect,
            l10n: () => ref.read(appLocalizationsProvider),
          );
      _android!.start();
    }

    final notifications = _notifications =
        widget.notifications ??
        NotificationService(
          client: _client,
          settings: () => _settings,
          isRoomVisible: (roomId) =>
              _windowFocused && ref.read(navProvider).roomId == roomId,
          onOpenRoom: _openRoomFromNotification,
          l10n: () => ref.read(appLocalizationsProvider),
        );
    unawaited(notifications.start());

    _keepScreenOn = widget.keepScreenOn ?? KeepScreenOn();
    // マウント時点ですでに視聴中の場合は初回同期する（ref.listen は初期値を通知しない）。
    _syncKeepScreenOn(ref.read(voiceCallStateProvider).value);

    final backgroundFetch =
        widget.backgroundFetch ??
        (Platform.isAndroid ? BackgroundFetchChannel.instance : null);
    _backgroundFetch = backgroundFetch;
    if (backgroundFetch != null) {
      backgroundFetch.setMainSyncHandlers(
        onRunBackgroundSync: _runMainEngineBackgroundSync,
        onAbortBackgroundSync: () => _activeBackgroundSyncControl?.abort(),
      );
      _unawaitedLogged(
        backgroundFetch.notifyMainSyncHandlersReady(),
        'メイン同期ハンドラの準備通知に失敗しました',
      );
      _unawaitedLogged(
        _syncBackgroundFetchAppState(),
        'バックグラウンド取得状態の同期に失敗しました',
      );
      _unawaitedLogged(
        backgroundFetch.onAppResumed(),
        'バックグラウンド取得の前面復帰通知に失敗しました',
      );
    }
  }

  void _unawaitedLogged(Future<void>? future, String message) {
    if (future == null) return;
    unawaited(
      future.catchError((Object e, StackTrace s) {
        log('platform').warning(message, e, s);
      }),
    );
  }

  Future<void> _syncBackgroundFetchAppState() async {
    final backgroundFetch = _backgroundFetch;
    if (backgroundFetch == null) return;
    try {
      await backgroundFetch.syncAppState(
        loggedIn: _client.isLogged(),
        notificationsEnabled: _settings.enabled,
        inCall: shouldRunAndroidCallService(_voice.state),
        isForeground: _appResumed,
      );
    } on Object catch (e, s) {
      log('platform').warning('バックグラウンド取得状態の同期に失敗しました', e, s);
    }
  }

  Future<Map<String, Object?>> _runMainEngineBackgroundSync({
    required int timeoutMs,
    required bool reauthNotified,
  }) async {
    final control = BackgroundSyncControl();
    _activeBackgroundSyncControl = control;
    // メインエンジン再利用中は NotificationService の即時通知・既読処理を止め、
    // sync 完了後に runSingleBackgroundSync がまとめて処理する。
    _notifications?.beginBackgroundSync();
    try {
      final l10n = ref.read(appLocalizationsProvider);
      final settings =
          ref.read(notificationSettingsProvider).value ??
          const NotificationSettings();
      final dispatcher = _notifications?.dispatcher ?? NotificationDispatcher();
      return await runSingleBackgroundSync(
        client: _client,
        headless: false,
        settings: settings,
        l10n: l10n,
        dispatcher: dispatcher,
        notifiedStore: NotifiedEventStore(),
        reauthNotified: reauthNotified,
        control: control,
        timeout: Duration(milliseconds: timeoutMs),
      );
    } finally {
      _notifications?.endBackgroundSync();
      // abortSync() は backgroundSync を false にするため、実行中に前面復帰
      // していた場合はフォアグラウンドの同期ループを再開する。
      if (_appResumed) _client.backgroundSync = true;
      if (identical(_activeBackgroundSyncControl, control)) {
        _activeBackgroundSyncControl = null;
      }
    }
  }

  bool get _windowFocused => _appResumed && (_desktop?.isFocused ?? true);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appResumed = state == AppLifecycleState.resumed;
    final backgroundFetch = _backgroundFetch;
    if (backgroundFetch != null) {
      if (state == AppLifecycleState.resumed) {
        _unawaitedLogged(
          backgroundFetch.onAppResumed(),
          'バックグラウンド取得の前面復帰通知に失敗しました',
        );
        // 未ログイン中でも true に戻す。後からログインしたときの初回 sync 後に
        // long-poll ループが開始されるようにするため。
        _client.backgroundSync = true;
        _unawaitedLogged(
          ref.read(backgroundFetchProvider.notifier).refresh(),
          'バックグラウンド取得状態の再読み込みに失敗しました',
        );
      } else if (state == AppLifecycleState.paused) {
        final inCall = shouldRunAndroidCallService(_voice.state);
        _unawaitedLogged(
          backgroundFetch.onAppPaused(inCall: inCall),
          'バックグラウンド取得のバックグラウンド移行通知に失敗しました',
        );
        if (!inCall) {
          // 非通話時は Doze までの無駄な long-poll を止める。
          _client.backgroundSync = false;
          _unawaitedLogged(
            _client.abortSync(),
            'バックグラウンドでの long-poll 停止に失敗しました',
          );
        }
      }
    }
    // Android / iOS でバックグラウンドへ移行したらカメラ配信だけを止める（音声通話は継続）。
    // 生成〜publish の途中でも中断できるよう、開始処理中（cameraBusy）も対象にする。
    if (mounted &&
        shouldStopCameraOnLifecycle(
          state,
          isMobile: Platform.isAndroid || Platform.isIOS,
          cameraActive: _voice.state.cameraEnabled || _voice.state.cameraBusy,
        )) {
      unawaited(_voice.setCameraEnabled(false));
    }
    // 復帰時に未参加ルーム名などのスペース階層キャッシュを最新化する。
    if (state == AppLifecycleState.resumed && mounted) {
      final spaceId = ref.read(navProvider).spaceId;
      if (spaceId != null) {
        ref.invalidate(spaceHierarchyProvider(spaceId));
      }
    }
    // 復帰時にサービスが止まっていれば通話中でも開始し直す（OS による停止対策）。
    final android = _android;
    if (state == AppLifecycleState.resumed && android != null && mounted) {
      final call = _voice.state;
      if (shouldRunAndroidCallService(call)) {
        unawaited(
          android.syncIfInCall(
            inCall: true,
            muted: call.selfMuted || call.selfDeafened,
            roomName: _roomNameOf(call),
          ),
        );
      }
    }
  }

  /// 通話ルームの表示名（未参加・不明なら null）。
  String? _roomNameOf(VoiceCallState call) {
    final roomId = call.roomId;
    return roomId == null
        ? null
        : _client.getRoomById(RoomId(roomId))?.getLocalizedDisplayname();
  }

  @override
  void didChangeLocales(List<Locale>? locales) {
    ref
        .read(systemLocalesProvider.notifier)
        .setLocales(
          locales ?? WidgetsBinding.instance.platformDispatcher.locales,
        );
  }

  void _openRoomFromNotification(String roomId) {
    unawaited(_openRoomFromNotificationAsync(roomId));
  }

  Future<void> _openRoomFromNotificationAsync(String roomId) async {
    unawaited(_desktop?.showWindow());
    final client = _client;
    // 起動直後はルーム一覧の読み込みが終わっていないことがあるため待つ。
    final room = await resolveNotificationRoom(client, roomId);
    if (room == null || !mounted) return;
    // ルームを含むスペース（参加済みのもの）を探す。DM はホーム。
    String? spaceId;
    if (!room.isDirectChat) {
      for (final parent in room.spaceParents) {
        final id = parent.roomId;
        if (id != null &&
            client.getRoomById(RoomId(id))?.membership == Membership.join) {
          spaceId = id;
          break;
        }
      }
      spaceId ??= client.rooms
          .where(
            (r) => r.isSpace && r.spaceChildren.any((c) => c.roomId == roomId),
          )
          .map((r) => r.id)
          .firstOrNull;
    }
    ref.read(navProvider.notifier).openRoom(roomId, spaceId: spaceId);
  }

  void _onCallState(VoiceCallState call) {
    final inCall = call.isActive;
    final roomName = _roomNameOf(call);
    _lastCallRoomName = inCall ? roomName : null;
    final effectiveMuted = call.selfMuted || call.selfDeafened;
    unawaited(
      _desktop?.updateCall(
        TrayCallState(
          inCall: inCall,
          muted: effectiveMuted,
          roomName: roomName,
        ),
      ),
    );
    // Android はマイク権限が確定してから（connected / reconnecting）サービスを動かす。
    unawaited(
      _android?.update(
        inCall: shouldRunAndroidCallService(call),
        muted: effectiveMuted,
        roomName: roomName,
      ),
    );
    _syncKeepScreenOn(call);
  }

  void _syncKeepScreenOn(VoiceCallState? call) {
    final keepScreenOn = _keepScreenOn;
    if (keepScreenOn == null) return;
    final nav = ref.read(navProvider);
    final enabled = call != null && shouldKeepScreenOn(call: call, nav: nav);
    unawaited(keepScreenOn.setEnabled(enabled));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_desktop?.dispose());
    unawaited(_android?.dispose());
    unawaited(_notifications?.dispose());
    unawaited(_keepScreenOn?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref
      ..listen(voiceCallStateProvider, (_, next) {
        final call = next.value;
        if (call != null) _onCallState(call);
        final inCall = shouldRunAndroidCallService(
          call ?? const VoiceCallState(),
        );
        final backgroundFetch = _backgroundFetch;
        if (backgroundFetch != null) {
          _unawaitedLogged(
            backgroundFetch.syncAppState(inCall: inCall),
            'バックグラウンド取得の通話状態同期に失敗しました',
          );
          if (!inCall && !_appResumed) {
            // バックグラウンド中に通話が終了したら long-poll を止める。
            _client.backgroundSync = false;
            _unawaitedLogged(
              _client.abortSync(),
              'バックグラウンドでの long-poll 停止に失敗しました',
            );
          }
        }
      })
      // 設定を読み込んでおく（通知の判定で同期的に読むため）
      ..watch(notificationSettingsProvider);
    ref.listen(loginStateProvider, (_, next) {
      if (next.value == LoginState.loggedOut) {
        _unawaitedLogged(_notifications?.cancelAll(), 'ログアウト時の通知キャンセルに失敗しました');
      } else if (next.value == LoginState.loggedIn) {
        _unawaitedLogged(
          _backgroundFetch?.syncAppState(loggedIn: true),
          'バックグラウンド取得のログイン状態同期に失敗しました',
        );
      }
    });
    ref.listen(notificationSettingsProvider, (_, next) {
      final enabled = next.value?.enabled ?? true;
      _unawaitedLogged(
        _backgroundFetch?.syncAppState(notificationsEnabled: enabled),
        'バックグラウンド取得の通知設定同期に失敗しました',
      );
    });
    // 開いたルームの通知は消す
    ref.listen(navProvider.select((s) => s.roomId), (_, roomId) {
      if (roomId != null) {
        _unawaitedLogged(
          _notifications?.cancelRoom(roomId),
          'ルームを開いたときの通知キャンセルに失敗しました',
        );
      }
    });
    // 配信視聴中だけ画面を常時点灯にする。
    ref.listen(navProvider.select((s) => (s.roomId, s.mainView)), (_, _) {
      _syncKeepScreenOn(ref.read(voiceCallStateProvider).value);
    });
    // ロケール変更をトレイと通話中通知へ即時反映する
    ref.listen(appLocalizationsProvider, (_, _) {
      _desktop?.refreshLocalizations();
      final call = ref.read(voiceCallStateProvider).value;
      if (call != null && call.isActive) _onCallState(call);
    });
    // 同期による通話中ルーム名変更をトレイと Android 通話通知へ即時反映する。
    // 名前が変わっていない sync では再通知しない（失敗時の再試行連発を防ぐ）。
    ref.listen(syncTickProvider, (_, _) {
      final call = ref.read(voiceCallStateProvider).value;
      if (call == null || !call.isActive) return;
      if (_roomNameOf(call) != _lastCallRoomName) _onCallState(call);
    });
    return widget.child;
  }
}
