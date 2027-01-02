// WHIP テスト群で共有する Fake / Mock ヘルパー。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/core/secure_store.dart';
import 'package:sardry/features/voice/voice_controller.dart';
import 'package:sardry/features/voice/whip/whip_models.dart';
import 'package:sardry/features/voice/whip/whip_providers.dart';
import 'package:sardry/features/voice/whip/whip_server.dart';
import 'package:sardry/features/voice/whip/whip_session.dart';

class MockWhipVoiceController extends Mock implements VoiceController {}

class FallbackWhipScreenShareSource extends Fake
    implements WhipScreenShareSource {}

/// 固定 / 可変 / 遅延のいずれにも対応できる `WhipConfigNotifier` の Fake。
class FakeWhipConfigNotifier extends WhipConfigNotifier {
  FakeWhipConfigNotifier({WhipConfig? initial, this.deferred})
    : _config = initial;

  WhipConfig? _config;
  final Completer<WhipConfig>? deferred;

  @override
  Future<WhipConfig> build() async {
    if (deferred != null) return deferred!.future;
    return _config!;
  }

  @override
  Future<void> setPort(int port) async {
    _config = (_config ?? const WhipConfig(port: kDefaultWhipPort, token: ''))
        .copyWith(port: port);
    state = AsyncData(_config!);
  }
}

/// プレビュー設定の可変 Fake (`SharedPreferences` を使わない)。
class MutableWhipPreviewNotifier extends WhipPreviewSettingsNotifier {
  MutableWhipPreviewNotifier(this._enabled);

  bool _enabled;

  @override
  Future<bool> build() async => _enabled;

  @override
  Future<void> setEnabled(bool enabled) async {
    _enabled = enabled;
    state = AsyncData(enabled);
  }
}

/// `WhipServerSession` / `WhipObservableSession` 共通の Fake。
class FakeWhipSession implements WhipObservableSession {
  FakeWhipSession({
    this.answerSdp = 'v=0\r\nanswer\r\n',
    this.closeGate,
    this.onClose,
  });

  final StreamController<WhipState> _states =
      StreamController<WhipState>.broadcast();
  final StreamController<WhipPreviewSource?> _previewSources =
      StreamController<WhipPreviewSource?>.broadcast();
  final Completer<void> _done = Completer<void>();

  WhipState _state = const WhipStateIdle();
  WhipEndReason? _endReason;
  bool closed = false;
  int closeCalls = 0;
  bool previewEnabled = false;
  int previewSetCalls = 0;
  int keyFrameRequests = 0;
  Completer<void>? closeGate;
  void Function()? onClose;

  @override
  final String answerSdp;

  @override
  Stream<WhipState> get states => _states.stream;

  @override
  WhipState get currentState => _state;

  @override
  Future<void> get done => _done.future;

  @override
  WhipEndReason? get endReason => _endReason;

  @override
  bool audioRelayEnabled = true;

  @override
  WhipVideoCodec videoCodec = WhipVideoCodec.h264;

  @override
  String? relaySourceId = 'whip-relay:fake-1';

  @override
  WhipPreviewSource? previewSource;

  @override
  Stream<WhipPreviewSource?> get previewSourceChanges => _previewSources.stream;

  @override
  Future<void> setPreviewEnabled(bool enabled) async {
    previewSetCalls++;
    previewEnabled = enabled;
  }

  void setPreviewSource(WhipPreviewSource? source) {
    previewSource = source;
    if (!_previewSources.isClosed) _previewSources.add(source);
  }

  @override
  Future<WhipRelayStats?> stats() async => const WhipRelayStats(frames: 10);

  @override
  Future<void> requestKeyFrame() async => keyFrameRequests++;

  void emit(WhipState state) {
    _state = state;
    if (!_states.isClosed) _states.add(state);
  }

  void end(WhipEndReason reason) {
    if (_done.isCompleted) return;
    _endReason = reason;
    emit(WhipStateEnded(reason));
    _done.complete();
  }

  @override
  Future<void> close() async {
    closed = true;
    closeCalls++;
    onClose?.call();
    end(WhipEndReason.stopped);
    final gate = closeGate;
    if (gate != null) await gate.future;
    if (!_previewSources.isClosed) await _previewSources.close();
  }
}

/// 通常の生成・遅延解決・例外送出・固定セッション返却を 1 つで賄う Fake ファクトリ。
class FakeWhipSessionFactory implements WhipSessionFactory {
  FakeWhipSessionFactory({
    this.deferred = false,
    this.error,
    this.fixedSession,
    this.onCreateStarted,
  });

  final bool deferred;
  final Object? error;
  final WhipServerSession? fixedSession;
  void Function(int count)? onCreateStarted;

  final List<String> offers = [];
  final List<FakeWhipSession> created = [];
  final List<Completer<WhipServerSession>> pendingCreates = [];

  @override
  Future<WhipServerSession> create(String offerSdp) async {
    offers.add(offerSdp);
    if (error != null) throw error!;
    if (deferred) {
      final completer = Completer<WhipServerSession>();
      pendingCreates.add(completer);
      onCreateStarted?.call(pendingCreates.length);
      return completer.future;
    }
    if (fixedSession != null) return fixedSession!;
    final session = FakeWhipSession();
    created.add(session);
    return session;
  }
}

/// UI テスト用の偽 `WhipRuntime` (サーバーを起動せず状態を注入できる)。
class FakeWhipRuntime extends WhipRuntime {
  FakeWhipRuntime({this.initial = const WhipRuntimeState()});

  final WhipRuntimeState initial;

  int opened = 0;
  int closed = 0;
  int handoffs = 0;
  int keyFrameRequests = 0;
  int previewAcquires = 0;
  int previewReleases = 0;
  WhipRelayStats? stats;

  @override
  WhipRuntimeState build() => initial;

  void pushState(WhipRuntimeState next) => state = next;

  @override
  Future<void> openTab() async => opened++;

  @override
  Future<void> closeTab() async => closed++;

  @override
  void beginHandoff() => handoffs++;

  @override
  Future<WhipRelayStats?> currentStats() async => stats;

  @override
  Future<void> requestKeyFrame() async => keyFrameRequests++;

  @override
  void acquirePreview(Object owner) => previewAcquires++;

  @override
  void releasePreview(Object owner) => previewReleases++;
}

/// キーストアの異常系・遅延を 1 クラスで再現する `SecureStore` の Fake。
class FakeSecureStore extends SecureStore {
  FakeSecureStore({
    this.available = true,
    this.failRead = false,
    this.failWrite = false,
    Map<String, String>? initialValues,
  }) : values = Map<String, String>.from(initialValues ?? const {}),
       super(const FlutterSecureStorage());

  final bool available;
  final bool failRead;
  final bool failWrite;
  final Map<String, String> values;
  Completer<void>? writeGate;
  int readCalls = 0;
  int writeCalls = 0;

  @override
  bool get isAvailable => available;

  @override
  Future<String?> read(String key) async => (await readChecked(key)).value;

  @override
  Future<({bool ok, String? value})> readChecked(String key) async {
    readCalls++;
    if (!available || failRead) return (ok: false, value: null);
    return (ok: true, value: values[key]);
  }

  @override
  Future<void> write(String key, String value) async {
    await writeChecked(key, value);
  }

  @override
  Future<bool> writeChecked(String key, String value) async {
    writeCalls++;
    if (!available || failWrite) return false;
    final gate = writeGate;
    if (gate != null) await gate.future;
    values[key] = value;
    return true;
  }
}
