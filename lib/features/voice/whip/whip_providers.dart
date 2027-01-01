// WHIP サーバーとセッションを制御する Riverpod の Notifier。
//
// 対応環境では、通話中にピッカーの WHIP タブを開いている間だけサーバーを
// 動かす。タブを離れる・ダイアログを閉じるときは、共有していなければ
// セッションごと閉じる。共有中は「共有を開始」でダイアログを閉じても
// セッションと待受けを残し、OBS の配信が続く限り再共有できるようにする。
// 共有を止めてもセッションは OBS が配信をやめるまで残る (共有を開始した
// セッションを、共有の停止で閉さない)。通話から抜けるとすべて止まる。

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../core/logging.dart';
import '../voice_controller.dart' show VoiceController, WhipScreenShareSource;
import '../voice_models.dart';
import '../voice_providers.dart';
import 'whip_models.dart';
import 'whip_server.dart';
import 'whip_session.dart';
import 'whip_settings.dart';
import 'whip_webrtc_init.dart' show enableWhipNativeLogs;

part 'whip_providers.freezed.dart';

/// WHIP 入力が使えるか (Linux x64 かつエンコード済みリレー対応のビルド)。
///
/// 開発者向け設定では判定しない。ネイティブ插件が無いテスト環境では
/// false になるため、UI テストでは override する。
final whipInputSupportedProvider = FutureProvider<bool>((ref) async {
  if (kIsWeb || !Platform.isLinux) return false;
  try {
    return await WhipWebRtcRelay.isSupported();
  } on Object catch (e) {
    log('voice').fine('WHIP リレーの対応状況を確認できませんでした', e);
    return false;
  }
});

/// WHIP 設定の保存先 (テストでは override できる)。
final whipSettingsStoreProvider = Provider<WhipSettingsStore>(
  (_) => WhipSettingsStore(),
);

/// WHIP の設定 (ポートとトークン)。
class WhipConfigNotifier extends AsyncNotifier<WhipConfig> {
  WhipSettingsStore get _store => ref.read(whipSettingsStoreProvider);

  @override
  Future<WhipConfig> build() => _store.load();

  /// ポートを保存する。サーバーが稼働中の場合は再起動する。
  Future<void> setPort(int port) async {
    final next = await _store.savePort(port);
    state = AsyncData(next);
  }

  /// ベアラートークンを作り直す。
  Future<void> regenerateToken() async {
    final next = await _store.regenerateToken();
    state = AsyncData(next);
  }
}

final whipConfigProvider =
    AsyncNotifierProvider<WhipConfigNotifier, WhipConfig>(
      WhipConfigNotifier.new,
    );

/// OBS 入力のプレビューを表示するか (設定画面で切り替え、保存する)。
class WhipPreviewSettingsNotifier extends AsyncNotifier<bool> {
  WhipSettingsStore get _store => ref.read(whipSettingsStoreProvider);

  @override
  Future<bool> build() => _store.loadPreviewEnabled();

  Future<void> setEnabled(bool enabled) async {
    final next = await _store.savePreviewEnabled(enabled);
    state = AsyncData(next);
  }
}

final whipPreviewEnabledProvider =
    AsyncNotifierProvider<WhipPreviewSettingsNotifier, bool>(
      WhipPreviewSettingsNotifier.new,
    );

/// セッションの作成口。テストではネイティブ不要の偽物に override する。
final whipSessionFactoryProvider = Provider<WhipSessionFactory>(
  (_) => WhipSessionFactoryImpl(),
);

/// WHIP の URL (`http://127.0.0.1:<port>/whip`)。
String whipUrl(int port) => 'http://127.0.0.1:$port/whip';

/// WHIP サーバーとセッションの実行状態。
@freezed
class WhipRuntimeState with _$WhipRuntimeState {
  const WhipRuntimeState({
    this.server = const WhipServerStopped(),
    this.session,
    this.previewSource,
    this.shareActive = false,
    this.endedSeq = 0,
    this.endedReason,
  });

  /// 待受けの状態。
  final WhipServerState server;

  /// 現在のセッションの状態 (セッションがなければ null)。
  final WhipState? session;

  /// プレビュー描画用の受信トラック (セッション・トラックがなければ null)。
  final WhipPreviewSource? previewSource;

  /// 「共有を開始」で WHIP 共有が始まっているか。
  final bool shareActive;

  /// 直前に終わったセッションの通し番号 (UI が 1 回だけ通知できるように)。
  final int endedSeq;

  /// 直前に終わったセッションの終了理由。
  final WhipEndReason? endedReason;

  /// セッションがあり、最初のキーフレームまで届いていて共有を開始できるか。
  bool get canStartShare => session is WhipStateStreaming;
}

/// WHIP サーバーとセッションのライフサイクルを管理する。
class WhipRuntime extends Notifier<WhipRuntimeState> {
  WhipServer? _server;
  WhipConfig? _serverConfig;
  WhipObservableSession? _session;
  StreamSubscription<WhipState>? _sessionStateSub;
  StreamSubscription<WhipPreviewSource?>? _previewSourceSub;

  /// WHIP タブが開かれているか。
  bool _tabOpen = false;

  /// プロバイダ破棄済み (マイクロタスクからの遅延同期のガード)。
  bool _disposed = false;

  /// 「共有を開始」でハンドオフ中 (タブは閉じたが、共有開始まで残す)。
  bool _handoff = false;

  /// WHIP での共有が有効か。
  bool _shareActive = false;

  /// 一度でも共有を開始したセッションか。
  ///
  /// 共有を開始したセッションは、共有を止めても OBS が配信をやめるまで残す
  /// (そのまま再共有できる)。タブを閉じた直後に共有の停止だけで消えると、
  /// 配信中のピア接続を無駄に破壊することになる。
  bool _shareStarted = false;

  /// プレビュー設定 (保存値)。既定は ON。
  bool _previewWanted = kDefaultWhipPreviewEnabled;

  /// プレビューを描画中のオーナー (参照カウント)。
  final Set<Object> _previewOwners = <Object>{};

  /// 現在のセッションへ適用済みのプレビュー状態。
  bool? _appliedPreview;

  int _endedSeq = 0;

  /// ライフサイクル操作を直列化するキュー。
  Future<void> _lifecycle = Future<void>.value();

  /// セッション破棄の単一実行タスク。
  Future<void>? _tearDownTask;

  bool get _alive => !_disposed && ref.mounted;

  /// ライフサイクル操作を前回の完了後に直列実行する。
  Future<T> _enqueue<T>(Future<T> Function() action) {
    final result = _lifecycle.then((_) => action());
    _lifecycle = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  @override
  WhipRuntimeState build() {
    // 通話の状態を見て、切断したらサーバーとセッションを止める。
    // 共有が止まったとき (_shareActive のまま screenShareEnabled が落ちた) は
    // 共有だけを止めた状態なので、セッションは OBS の配信終了まで残す。
    // ライフサイクルコールバック内で Ref を使えないため、同期は翌マイクロタスクへ回す。
    ref.listen(voiceCallStateProvider, (prev, next) {
      final wasCall = _inCallFrom(prev);
      final nowCall = _inCallFrom(next);
      var changed = wasCall != nowCall;
      if (_shareActive) {
        final wasSharing = prev?.value?.screenShareEnabled ?? false;
        final nowSharing = next.value?.screenShareEnabled ?? false;
        if (wasSharing && !nowSharing) {
          _shareActive = false;
          changed = true;
        }
      }
      if (changed) scheduleMicrotask(_runSync);
    });
    _previewWanted =
        ref.read(whipPreviewEnabledProvider).value ??
        kDefaultWhipPreviewEnabled;
    ref.listen(whipPreviewEnabledProvider, (prev, next) {
      final enabled = next.value ?? kDefaultWhipPreviewEnabled;
      if (_previewWanted == enabled) return;
      _previewWanted = enabled;
      _applyPreview();
    });
    // 設定の読み込み完了・変更をサーバーへ反映する。
    // タブを先に開いて設定が後から届いた場合もここで起動する。
    // 起動失敗後やポート変更時も、サーバーが期待されるなら再試行する。
    ref.listen(whipConfigProvider, (prev, next) {
      final nextConfig = next.value;
      if (nextConfig == null) return;
      scheduleMicrotask(() {
        if (!_alive) return;
        unawaited(
          _enqueue(() async {
            if (!_alive) return;
            if (_server == null) {
              await _syncNow();
              return;
            }
            if (_serverConfig != nextConfig) {
              await _stopServer();
              if (!_alive) return;
              await _syncNow();
            }
          }),
        );
      });
    });
    ref.onDispose(() {
      _disposed = true;
      _tabOpen = false;
      _handoff = false;
      _shareActive = false;
      _shareStarted = false;
      _previewOwners.clear();
      _appliedPreview = null;
      // 破棄中なので state の更新と Ref 使用はしない (publish: false)。
      unawaited(_tearDownSession());
      unawaited(_stopServer(publish: false));
    });
    return const WhipRuntimeState();
  }

  bool _inCallFrom(AsyncValue<VoiceCallState>? value) {
    final call = value?.value;
    return call != null && call.isActive;
  }

  bool _inCall() => _inCallFrom(ref.read(voiceCallStateProvider));

  /// マイクロタスクから呼ぶ同期 (ライフサイクルコールバックの Ref 制限を避ける)。
  void _runSync() {
    if (_disposed) return;
    unawaited(_sync());
  }

  // ---------------------------------------------------------------- 公開操作

  /// WHIP タブを開いた。
  Future<void> openTab() async {
    _tabOpen = true;
    if (!_alive) return;
    await _sync();
  }

  /// WHIP タブを離れた (ピッカーを閉じたときも含む)。
  Future<void> closeTab() async {
    _tabOpen = false;
    if (!_alive) return;
    await _sync();
  }

  /// 「共有を開始」のハンドオフ。タブを閉じてもセッションを残す。
  void beginHandoff() {
    if (_disposed) return;
    _handoff = true;
  }

  /// ハンドオフを解除する。共有が始まらなかった場合にサーバーを残さない。
  void releaseHandoff() {
    if (_disposed || !_handoff) return;
    _handoff = false;
    unawaited(_sync());
  }

  /// 現在共有できるソース (リレーができていて配信中のセッション)。
  WhipScreenShareSource? get shareSource {
    final session = _session;
    if (session == null || session.relaySourceId == null) return null;
    return _WhipShareHandle(session);
  }

  /// 現在のセッションのリレー統計 (セッションがなければ null)。
  Future<WhipRelayStats?> currentStats() async {
    final session = _session;
    if (session == null) return null;
    return session.stats();
  }

  /// 送信側 (OBS) にキーフレームを要求する。
  Future<void> requestKeyFrame() async {
    try {
      await _session?.requestKeyFrame();
    } on Object catch (e) {
      log('voice').fine('WHIP のキーフレーム要求に失敗しました', e);
    }
  }

  /// プレビューを描画中のオーナーを登録する (同じオーナーの重複は数えない)。
  void acquirePreview(Object owner) {
    if (_disposed || !_previewOwners.add(owner)) return;
    _applyPreview();
  }

  /// プレビューのオーナーを解除する。最後のオーナーが消えたらデコードを止める。
  void releasePreview(Object owner) {
    if (!_previewOwners.remove(owner)) return;
    _applyPreview();
  }

  /// WHIP で画面共有を開始する。
  ///
  /// 開始できないときは何もしない (共有中・セッションなしなど)。失敗時は
  /// 例外を呼び出し側へ渡す。
  Future<void> startShare(VoiceController controller, {String? sourceName}) =>
      _enqueue(() async {
        if (!_alive) return;
        _handoff = false;
        final handle = shareSource;
        if (handle == null || _shareActive) {
          await _syncNow();
          return;
        }
        _shareActive = true;
        state = state.copyWith(shareActive: true);
        try {
          await controller.startWhipScreenShare(handle, sourceName: sourceName);
          if (!_alive) return;
          // 共有を一度でも開始したセッションは、共有を止めても残す。
          _shareStarted = true;
        } on Object {
          _shareActive = false;
          if (_alive) {
            state = state.copyWith(shareActive: false);
          }
          rethrow;
        } finally {
          if (_alive) await _syncNow();
        }
      });

  bool get _previewRequested =>
      _previewWanted && _previewOwners.isNotEmpty && _session != null;

  /// 現在のセッションへプレビューの希望状態を反映する。
  void _applyPreview() {
    if (_disposed) return;
    final session = _session;
    if (session == null) {
      _appliedPreview = null;
      return;
    }
    final desired = _previewRequested;
    if (_appliedPreview == desired) return;
    _appliedPreview = desired;
    unawaited(
      session.setPreviewEnabled(desired).catchError((Object e) {
        // セッションが直前に終わっていた場合は無視する。
        log('voice').fine('WHIP プレビューの設定を適用できませんでした', e);
      }),
    );
  }

  // ---------------------------------------------------------------- 内部制御

  /// 状態規則に従い、サーバーとセッションの起動・停止をまとめて反映する。
  Future<void> _sync() => _enqueue(_syncNow);

  Future<void> _syncNow() async {
    if (!_alive) return;
    if (state.shareActive != _shareActive) {
      state = state.copyWith(shareActive: _shareActive);
    }
    final inCall = _inCall();
    // タブも開いておらず共有もしていないのに OBS だけ繋がっている状態は
    // 残さない (設定画面だけを開いているときなど)。一度共有を開始した
    // セッションは、共有を止めても OBS の配信が続く限り残す。
    // 通話から抜けたときは共有の有無にかかわらず閉じる。
    if (_session != null &&
        (!inCall ||
            (!_tabOpen && !_shareActive && !_handoff && !_shareStarted))) {
      await _tearDownSession();
      if (!_alive) return;
    }
    final wantServer =
        inCall && (_tabOpen || _session != null || _shareActive || _handoff);
    if (wantServer) {
      await _ensureServer();
    } else {
      await _stopServer();
    }
  }

  Future<void> _ensureServer() async {
    if (!_alive || _server != null) return;
    final config = ref.read(whipConfigProvider).value;
    if (config == null) return;
    final server = WhipServer(
      config: config,
      sessionFactory: _RuntimeSessionFactory(
        ref.read(whipSessionFactoryProvider),
      ),
      onSessionAccepted: (session) async {
        if (session is WhipObservableSession) {
          return _adoptSession(session);
        }
        return true;
      },
    );
    try {
      await server.start();
    } on Object catch (e) {
      if (!_alive) return;
      log('voice').warning('WHIP サーバーの起動に失敗しました', e);
      state = state.copyWith(server: WhipServerStartFailed(e));
      return;
    }
    if (!_alive) {
      try {
        await server.stop();
      } on Object catch (e) {
        log('voice').fine('WHIP サーバーの停止に失敗しました', e);
      }
      return;
    }
    _server = server;
    _serverConfig = config;
    state = state.copyWith(
      server: WhipServerListening(server.boundPort ?? config.port),
    );
  }

  Future<void> _stopServer({bool publish = true}) async {
    final server = _server;
    _server = null;
    _serverConfig = null;
    if (server != null) {
      try {
        await server.stop();
      } on Object catch (e) {
        log('voice').fine('WHIP サーバーの停止に失敗しました', e);
      }
    }
    if (!publish || !_alive) return;
    state = state.copyWith(server: const WhipServerStopped());
  }

  /// セッションが受理されたときの受け口 (サーバーの受理通知から呼ぶ)。
  ///
  /// ライフサイクルキューで直列化し、破棄・破棄処理と競合しても
  /// 新しいセッションの購読や状態を古い処理が壊さないようにする。
  Future<bool> _adoptSession(WhipObservableSession session) =>
      _enqueue(() => _adoptSessionNow(session));

  Future<bool> _adoptSessionNow(WhipObservableSession session) async {
    if (!_alive) {
      await _closeSessionQuietly(session);
      return false;
    }
    final previous = _session;
    final oldStateSub = _sessionStateSub;
    final oldPreviewSub = _previewSourceSub;
    _sessionStateSub = null;
    _previewSourceSub = null;
    await oldStateSub?.cancel();
    if (!_alive) {
      await _closeSessionQuietly(session);
      return false;
    }
    await oldPreviewSub?.cancel();
    if (!_alive) {
      await _closeSessionQuietly(session);
      return false;
    }
    if (previous != null && !identical(previous, session)) {
      _session = null;
      await _closeSessionQuietly(previous);
      if (!_alive) {
        await _closeSessionQuietly(session);
        return false;
      }
    }
    if (!_alive) {
      await _closeSessionQuietly(session);
      return false;
    }
    // 明示設定時のみネイティブログを有効にする。LiveKit が WebRTC を
    // 初期化した後のセッション採用時に呼ぶので、初期化オプションを壊さない。
    enableWhipNativeLogs();
    _session = session;
    // セッションのリレーはプレビュー無効で始まるため、既定の false は
    // 適用済みとして扱い、要求が変わるまでネイティブへ触らない。
    _appliedPreview = false;
    _sessionStateSub = session.states.listen(
      (s) {
        if (!_alive || !identical(_session, session)) return;
        state = state.copyWith(session: s);
      },
      onError: (Object e) {
        log('voice').fine('WHIP セッション状態の受信でエラー', e);
      },
    );
    _previewSourceSub = session.previewSourceChanges.listen(
      (source) {
        if (!_alive || !identical(_session, session)) return;
        state = state.copyWith(previewSource: source);
      },
      onError: (Object e) {
        log('voice').fine('WHIP プレビュートラックの変化の受信でエラー', e);
      },
    );
    unawaited(session.done.then((_) => _handleSessionDone(session)));
    state = state.copyWith(
      session: session.currentState,
      previewSource: session.previewSource,
    );
    _applyPreview();
    unawaited(_sync());
    return true;
  }

  /// テスト用: セッション採用をライフサイクルキュー経由で実行する。
  @visibleForTesting
  Future<bool> debugAdoptSessionForTest(WhipObservableSession session) =>
      _adoptSession(session);

  Future<void> _closeSessionQuietly(WhipObservableSession session) async {
    try {
      await session.close();
    } on Object catch (e) {
      log('voice').fine('WHIP セッションの停止に失敗しました', e);
    }
  }

  Future<void> _handleSessionDone(WhipObservableSession session) async {
    // 破棄と状態更新はライフサイクルキュー内で行う。共有停止の await は
    // キューを塞がないように外へ出し、その間の新しいセッション採用を
    // 妨げないようにする。
    final shouldStopShare = await _enqueue(
      () => _handleSessionDoneNow(session),
    );
    if (shouldStopShare && _alive) {
      // OBS の配信終了で共有も止める (理由は通話画面がスナックバーで出す)。
      try {
        await ref.read(voiceControllerProvider).stopScreenShare();
      } on Object catch (e) {
        log('voice').warning('OBS 終了時の画面共有停止に失敗しました', e);
      }
    }
    if (!_alive) return;
    await _enqueue(() async {
      if (!_alive) return;
      // 共有停止待ちの間に新しいセッションが採用された場合は、
      // 新しいセッション側の同期に任せる。
      if (_session != null && !identical(_session, session)) return;
      await _syncNow();
    });
  }

  Future<bool> _handleSessionDoneNow(WhipObservableSession session) async {
    if (!_alive || !identical(_session, session)) return false;
    final reason = session.endReason ?? WhipEndReason.clientClosed;
    await _tearDownSession();
    // 破棄処理が別セッションへ切り替わっていても、終了した旧セッションは
    // 確実に閉じる (WhipSession.close は単一実行で冪等)。
    await _closeSessionQuietly(session);
    if (!_alive) return false;
    // 旧セッションの破棄中に新しいセッションが採用された場合は、
    // 新しいセッションの状態を消さない。
    if (_session != null && !identical(_session, session)) return false;
    _endedSeq++;
    state = state.copyWith(
      session: null,
      previewSource: null,
      endedSeq: _endedSeq,
      endedReason: reason,
    );
    if (!_shareActive) return false;
    _shareActive = false;
    return true;
  }

  Future<void> _tearDownSession() {
    final existing = _tearDownTask;
    if (existing != null) return existing;
    late final Future<void> task;
    task = _tearDownSessionNow().whenComplete(() {
      if (identical(_tearDownTask, task)) _tearDownTask = null;
    });
    _tearDownTask = task;
    return task;
  }

  Future<void> _tearDownSessionNow() async {
    // 購読とセッションは同期的に外してから await する。await 中に新しい
    // セッションが採用されても、古い破棄処理が新しい購読を消さないようにする。
    final session = _session;
    final stateSub = _sessionStateSub;
    final previewSub = _previewSourceSub;
    _session = null;
    _sessionStateSub = null;
    _previewSourceSub = null;
    _shareStarted = false;
    _appliedPreview = null;
    await stateSub?.cancel();
    await previewSub?.cancel();
    if (session != null) {
      await _closeSessionQuietly(session);
    }
  }
}

/// 作られたセッションをランタイムへ引き渡すセッションファクトリ。
class _RuntimeSessionFactory implements WhipSessionFactory {
  _RuntimeSessionFactory(this._impl);

  final WhipSessionFactory _impl;

  @override
  Future<WhipServerSession> create(String offerSdp) => _impl.create(offerSdp);
}

/// セッションを共有ソースとして公開する薄いアダプタ。
class _WhipShareHandle implements WhipScreenShareSource {
  _WhipShareHandle(this._session);

  final WhipObservableSession _session;

  @override
  String get sourceId => _session.relaySourceId ?? '';

  @override
  WhipVideoCodec get codec => _session.videoCodec;

  @override
  bool get hasAudio => _session.audioRelayEnabled;
}

final whipRuntimeProvider = NotifierProvider<WhipRuntime, WhipRuntimeState>(
  WhipRuntime.new,
);
