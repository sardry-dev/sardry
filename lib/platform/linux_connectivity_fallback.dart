// Linux で NetworkManager が稼働していない環境（Gentoo の netifrc / dhcpcd /
// systemd-networkd など）向けの connectivity_plus フォールバック。
//
// livekit_client は接続時に connectivity_plus の checkConnectivity() および
// onConnectivityChanged を try/catch なしで呼ぶ。Linux 既定実装の
// ConnectivityPlusLinuxPlugin はシステム D-Bus 上の org.freedesktop.NetworkManager
// に直接接続するため、NetworkManager が存在しない環境では
// org.freedesktop.DBus.Error.ServiceUnknown で通話参加に失敗する。
//
// 起動時にシステム D-Bus で NetworkManager の稼働を確認し、不在または取得失敗時は
// オンライン扱い（ConnectivityResult.other）と空ストリームへフォールバックする。

import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus_platform_interface/connectivity_plus_platform_interface.dart';
import 'package:dbus/dbus.dart';
import 'package:meta/meta.dart';

import '../core/logging.dart';

const _networkManagerBusName = 'org.freedesktop.NetworkManager';
const _fallbackConnectivity = <ConnectivityResult>[ConnectivityResult.other];
const _probeTimeout = Duration(seconds: 2);

/// NetworkManager 不在時にフォールバックする [ConnectivityPlatform] ラッパー。
class LinuxSafeConnectivityPlatform extends ConnectivityPlatform {
  LinuxSafeConnectivityPlatform(
    this._delegate, {
    required bool networkManagerAvailable,
  }) : _isUsingFallback = !networkManagerAvailable;

  final ConnectivityPlatform _delegate;
  bool _isUsingFallback;
  bool _warnedFallback = false;
  final Set<void Function()> _activeStreamClosers = <void Function()>{};

  /// フォールバックモードに入っているかどうか。
  @visibleForTesting
  bool get isUsingFallback => _isUsingFallback;

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async {
    if (_isUsingFallback) {
      return _fallbackConnectivity;
    }
    try {
      return await _delegate.checkConnectivity();
    } on Object catch (e) {
      _switchToFallback(e);
      return _fallbackConnectivity;
    }
  }

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged {
    if (_isUsingFallback) {
      return const Stream<List<ConnectivityResult>>.empty();
    }
    return _safeConnectivityStream();
  }

  /// delegate のストリーム購読を保護し、同期例外・ストリームエラー・
  /// ConnectivityPlusLinuxPlugin._startListenConnectivity() が onListen 内で
  /// rethrow する未捕捉非同期例外をすべてフォールバックへ吸収する。
  Stream<List<ConnectivityResult>> _safeConnectivityStream() {
    late final StreamController<List<ConnectivityResult>> controller;
    StreamSubscription<List<ConnectivityResult>>? subscription;

    void cancelSubscription() {
      if (subscription != null) {
        unawaited(subscription?.cancel());
        subscription = null;
      }
    }

    late final void Function() closeStream;
    closeStream = () {
      _activeStreamClosers.remove(closeStream);
      cancelSubscription();
      if (!controller.isClosed) {
        unawaited(controller.close());
      }
    };

    void handleError(Object error, StackTrace stackTrace) {
      _switchToFallback(error);
      closeStream();
    }

    controller = StreamController<List<ConnectivityResult>>.broadcast(
      onListen: () {
        if (_isUsingFallback) {
          closeStream();
          return;
        }
        _activeStreamClosers.add(closeStream);
        runZonedGuarded(() {
          subscription = _delegate.onConnectivityChanged.listen(
            (event) {
              if (_isUsingFallback) {
                closeStream();
                return;
              }
              if (!controller.isClosed) {
                controller.add(event);
              }
            },
            onError: handleError,
            onDone: closeStream,
          );
        }, handleError);
      },
      onCancel: () {
        _activeStreamClosers.remove(closeStream);
        cancelSubscription();
      },
    );

    return controller.stream;
  }

  void _switchToFallback(Object error) {
    _isUsingFallback = true;
    final closers = _activeStreamClosers.toList(growable: false);
    _activeStreamClosers.clear();
    for (final close in closers) {
      close();
    }
    if (_warnedFallback) return;
    _warnedFallback = true;
    log('platform')
        .warning('NetworkManager 経由のネットワーク状態取得に失敗しました。フォールバックに切り替えます', error);
  }
}

/// D-Bus 上で NetworkManager が稼働中またはアクティベート可能かを判定する。
@visibleForTesting
Future<bool> isNetworkManagerAvailableOnBus({
  required Future<bool> Function(String name) nameHasOwner,
  required Future<List<String>> Function() listActivatableNames,
}) async {
  if (await nameHasOwner(_networkManagerBusName)) return true;
  final activatable = await listActivatableNames();
  return activatable.contains(_networkManagerBusName);
}

/// Linux のシステム D-Bus に NetworkManager が登録されているかを確認する。
Future<bool> _probeNetworkManagerAvailable() async {
  DBusClient? bus;
  try {
    final client = DBusClient.system();
    bus = client;
    return await isNetworkManagerAvailableOnBus(
      nameHasOwner: client.nameHasOwner,
      listActivatableNames: client.listActivatableNames,
    ).timeout(_probeTimeout);
  } on Object catch (e) {
    log('platform').fine('NetworkManager の D-Bus 確認に失敗しました', e);
    return false;
  } finally {
    try {
      await bus?.close();
    } on Object {
      // クローズ失敗は無視する。
    }
  }
}

/// Linux 起動時に [ConnectivityPlatform.instance] をフォールバック対応ラッパーへ差し替える。
Future<void> installLinuxConnectivityFallback({
  @visibleForTesting Future<bool> Function()? probeNetworkManager,
  @visibleForTesting bool forceInstall = false,
}) async {
  if (!forceInstall && !Platform.isLinux) return;
  if (ConnectivityPlatform.instance is LinuxSafeConnectivityPlatform) return;

  final available =
      await (probeNetworkManager ?? _probeNetworkManagerAvailable)();
  if (ConnectivityPlatform.instance is LinuxSafeConnectivityPlatform) return;

  if (!available) {
    log('platform').warning('NetworkManager が見つかりません。ネットワーク状態監視をフォールバックします');
  }
  ConnectivityPlatform.instance = LinuxSafeConnectivityPlatform(
    ConnectivityPlatform.instance,
    networkManagerAvailable: available,
  );
}
