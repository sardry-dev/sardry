import 'dart:async';

import 'package:connectivity_plus_platform_interface/connectivity_plus_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/platform/linux_connectivity_fallback.dart';

class _FakeConnectivityPlatform extends ConnectivityPlatform {
  _FakeConnectivityPlatform({
    this.checkResult = const [ConnectivityResult.ethernet],
    this.checkError,
    this.streamGetterError,
    this.throwUnawaitedOnListen = false,
  }) {
    _controller = StreamController<List<ConnectivityResult>>.broadcast(
      onListen: throwUnawaitedOnListen
          ? () {
              // ConnectivityPlusLinuxPlugin._startListenConnectivity() の
              // onListen 内非同期 rethrow を再現する。
              Future<void>.microtask(() => throw StateError('ServiceUnknown'));
            }
          : null,
    );
  }

  List<ConnectivityResult> checkResult;
  Object? checkError;
  Object? streamGetterError;
  final bool throwUnawaitedOnListen;
  int checkCalls = 0;
  int streamListenCalls = 0;

  late final StreamController<List<ConnectivityResult>> _controller;

  void emit(List<ConnectivityResult> result) => _controller.add(result);

  void emitError(Object error) => _controller.addError(error);

  Future<void> dispose() => _controller.close();

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async {
    checkCalls++;
    final error = checkError;
    if (error != null) throw error;
    return checkResult;
  }

  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged {
    streamListenCalls++;
    final error = streamGetterError;
    if (error != null) throw error;
    return _controller.stream;
  }
}

void main() {
  late ConnectivityPlatform originalPlatform;

  setUp(() {
    originalPlatform = ConnectivityPlatform.instance;
  });

  tearDown(() {
    ConnectivityPlatform.instance = originalPlatform;
  });

  group('LinuxSafeConnectivityPlatform', () {
    test('NetworkManager 不在時は delegate を呼ばず other と空ストリームを返す', () async {
      final fake = _FakeConnectivityPlatform(
        checkError: StateError('ServiceUnknown'),
      );
      addTearDown(fake.dispose);

      final platform = LinuxSafeConnectivityPlatform(
        fake,
        networkManagerAvailable: false,
      );

      expect(platform.isUsingFallback, isTrue);
      expect(await platform.checkConnectivity(), [ConnectivityResult.other]);
      expect(await platform.onConnectivityChanged.toList(), isEmpty);
      expect(fake.checkCalls, 0);
      expect(fake.streamListenCalls, 0);
    });

    test('NetworkManager 稼働時は delegate の結果とストリームをそのまま返す', () async {
      final fake = _FakeConnectivityPlatform(
        checkResult: const [ConnectivityResult.wifi],
      );
      addTearDown(fake.dispose);

      final platform = LinuxSafeConnectivityPlatform(
        fake,
        networkManagerAvailable: true,
      );

      expect(platform.isUsingFallback, isFalse);
      expect(await platform.checkConnectivity(), [ConnectivityResult.wifi]);
      expect(fake.checkCalls, 1);

      final events = <List<ConnectivityResult>>[];
      final sub = platform.onConnectivityChanged.listen(events.add);
      fake.emit(const [ConnectivityResult.ethernet]);
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();

      expect(events, [
        [ConnectivityResult.ethernet],
      ]);
      expect(fake.streamListenCalls, 1);
    });

    test('実行中に delegate が失敗した場合はフォールバックへ切り替わり以降も維持する', () async {
      final fake = _FakeConnectivityPlatform(
        checkError: Exception(
          'org.freedesktop.DBus.Error.ServiceUnknown: '
          'The name org.freedesktop.NetworkManager was not provided by any .service files',
        ),
      );
      addTearDown(fake.dispose);

      final platform = LinuxSafeConnectivityPlatform(
        fake,
        networkManagerAvailable: true,
      );

      final concurrent = await Future.wait([
        platform.checkConnectivity(),
        platform.checkConnectivity(),
      ]);
      expect(concurrent, [
        [ConnectivityResult.other],
        [ConnectivityResult.other],
      ]);
      expect(platform.isUsingFallback, isTrue);

      // 切り替え後は delegate を呼ばない。
      final callsBefore = fake.checkCalls;
      expect(await platform.checkConnectivity(), [ConnectivityResult.other]);
      expect(fake.checkCalls, callsBefore);
      expect(await platform.onConnectivityChanged.toList(), isEmpty);
      expect(fake.streamListenCalls, 0);
    });

    test('onConnectivityChanged のストリームエラーでフォールバックへ切り替わる', () async {
      final fake = _FakeConnectivityPlatform();
      addTearDown(fake.dispose);

      final platform = LinuxSafeConnectivityPlatform(
        fake,
        networkManagerAvailable: true,
      );

      final events = <List<ConnectivityResult>>[];
      final done = Completer<void>();
      final sub = platform.onConnectivityChanged.listen(
        events.add,
        onDone: done.complete,
      );
      addTearDown(sub.cancel);

      fake.emitError(StateError('DBus disconnected'));
      await done.future;

      expect(events, isEmpty);
      expect(platform.isUsingFallback, isTrue);
      expect(await platform.checkConnectivity(), [ConnectivityResult.other]);
      expect(fake.checkCalls, 0);
    });

    test('onConnectivityChanged の同期例外でフォールバックへ切り替わる', () async {
      final fake = _FakeConnectivityPlatform(
        streamGetterError: StateError('sync failure'),
      );
      addTearDown(fake.dispose);

      final platform = LinuxSafeConnectivityPlatform(
        fake,
        networkManagerAvailable: true,
      );

      expect(await platform.onConnectivityChanged.toList(), isEmpty);
      expect(platform.isUsingFallback, isTrue);
    });

    test('onListen 内の未捕捉非同期例外でもクラッシュせずフォールバックへ切り替わる', () async {
      final fake = _FakeConnectivityPlatform(throwUnawaitedOnListen: true);
      addTearDown(fake.dispose);

      final platform = LinuxSafeConnectivityPlatform(
        fake,
        networkManagerAvailable: true,
      );

      expect(await platform.onConnectivityChanged.toList(), isEmpty);
      expect(platform.isUsingFallback, isTrue);
    });

    test('checkConnectivity 失敗でフォールバックへ切り替わると既存の購読も閉じられる', () async {
      final fake = _FakeConnectivityPlatform(
        checkError: StateError('ServiceUnknown'),
      );
      addTearDown(fake.dispose);

      final platform = LinuxSafeConnectivityPlatform(
        fake,
        networkManagerAvailable: true,
      );

      final events = <List<ConnectivityResult>>[];
      final done = Completer<void>();
      final sub = platform.onConnectivityChanged.listen(
        events.add,
        onDone: done.complete,
      );
      addTearDown(sub.cancel);

      fake.emit(const [ConnectivityResult.wifi]);
      await Future<void>.delayed(Duration.zero);
      expect(events, [
        [ConnectivityResult.wifi],
      ]);

      // checkConnectivity 失敗でフォールバックへ遷移すると既存ストリームが閉じられる。
      expect(await platform.checkConnectivity(), [ConnectivityResult.other]);
      await done.future;

      // 切り替え後の delegate イベントは流れない。
      fake.emit(const [ConnectivityResult.none]);
      await Future<void>.delayed(Duration.zero);
      expect(events, [
        [ConnectivityResult.wifi],
      ]);
    });
  });

  group('isNetworkManagerAvailableOnBus', () {
    test('nameHasOwner が true なら listActivatableNames を呼ばず true を返す', () async {
      var listCalls = 0;
      final available = await isNetworkManagerAvailableOnBus(
        nameHasOwner: (name) async => name == 'org.freedesktop.NetworkManager',
        listActivatableNames: () async {
          listCalls++;
          return const [];
        },
      );
      expect(available, isTrue);
      expect(listCalls, 0);
    });

    test('nameHasOwner が false でもアクティベート可能なら true を返す', () async {
      final available = await isNetworkManagerAvailableOnBus(
        nameHasOwner: (_) async => false,
        listActivatableNames: () async => const [
          'org.freedesktop.NetworkManager',
        ],
      );
      expect(available, isTrue);
    });

    test('所有者もアクティベート候補も無ければ false を返す', () async {
      final available = await isNetworkManagerAvailableOnBus(
        nameHasOwner: (_) async => false,
        listActivatableNames: () async => const ['org.freedesktop.resolve1'],
      );
      expect(available, isFalse);
    });
  });

  group('installLinuxConnectivityFallback', () {
    test('NetworkManager 不在時はフォールバック有効でラップし二重呼び出しでも二重ラップしない', () async {
      final fake = _FakeConnectivityPlatform();
      addTearDown(fake.dispose);
      ConnectivityPlatform.instance = fake;

      var probeCalls = 0;
      await installLinuxConnectivityFallback(
        forceInstall: true,
        probeNetworkManager: () async {
          probeCalls++;
          return false;
        },
      );

      final installed = ConnectivityPlatform.instance;
      expect(installed, isA<LinuxSafeConnectivityPlatform>());
      expect(
        (installed as LinuxSafeConnectivityPlatform).isUsingFallback,
        isTrue,
      );
      expect(probeCalls, 1);

      // 二重呼び出しはスキップされる。
      await installLinuxConnectivityFallback(
        forceInstall: true,
        probeNetworkManager: () async {
          probeCalls++;
          return true;
        },
      );
      expect(identical(ConnectivityPlatform.instance, installed), isTrue);
      expect(probeCalls, 1);
    });

    test('NetworkManager 稼働時はフォールバック無効でラップする', () async {
      final fake = _FakeConnectivityPlatform(
        checkResult: const [ConnectivityResult.wifi],
      );
      addTearDown(fake.dispose);
      ConnectivityPlatform.instance = fake;

      await installLinuxConnectivityFallback(
        forceInstall: true,
        probeNetworkManager: () async => true,
      );

      final installed = ConnectivityPlatform.instance;
      expect(installed, isA<LinuxSafeConnectivityPlatform>());
      expect(
        (installed as LinuxSafeConnectivityPlatform).isUsingFallback,
        isFalse,
      );
      expect(await installed.checkConnectivity(), [ConnectivityResult.wifi]);
    });

    test('並行呼び出ししても二重ラップされない', () async {
      final fake = _FakeConnectivityPlatform();
      addTearDown(fake.dispose);
      ConnectivityPlatform.instance = fake;

      final gate = Completer<bool>();
      final first = installLinuxConnectivityFallback(
        forceInstall: true,
        probeNetworkManager: () => gate.future,
      );
      final second = installLinuxConnectivityFallback(
        forceInstall: true,
        probeNetworkManager: () => gate.future,
      );

      gate.complete(false);
      await Future.wait([first, second]);

      expect(
        ConnectivityPlatform.instance,
        isA<LinuxSafeConnectivityPlatform>(),
      );
      expect(await ConnectivityPlatform.instance.checkConnectivity(), [
        ConnectivityResult.other,
      ]);
      expect(fake.checkCalls, 0);
    });
  });
}
