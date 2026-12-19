// ローカルカメラ配信（開始・停止・向き切替）の制御。

import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart' show PlatformException;
import 'package:livekit_client/livekit_client.dart' as lk;

import '../../../core/logging.dart';
import '../broadcast_settings.dart';
import '../voice_error_format.dart';
import '../voice_models.dart';
import 'voice_track_utils.dart';

// コンストラクタの引数名を読みやすい公開名に保つため、private フィールドへの
// 代入には initializing formal を使わない。
// ignore_for_file: prefer_initializing_formals

/// ローカルカメラトラックの生成関数（テスト差し替え用）。
typedef CameraTrackFactory = Future<lk.LocalVideoTrack> Function(
  lk.CameraCaptureOptions? options,
);

/// カメラ配信に使う回線種別の取得・監視（テスト差し替え用）。
abstract interface class CameraNetworkMonitor {
  /// 現在の回線種別を取得する。
  Future<CameraNetworkType> currentNetwork();

  /// 回線種別の変化を通知するストリーム。
  Stream<CameraNetworkType> get onNetworkChanged;
}

/// 既定の回線監視（モバイル環境では `connectivity_plus` を使い、それ以外は常に Wi-Fi）。
class _DefaultCameraNetworkMonitor implements CameraNetworkMonitor {
  Connectivity? _connectivity;

  bool get _isMobile => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Connectivity get _client => _connectivity ??= Connectivity();

  @override
  Future<CameraNetworkType> currentNetwork() async {
    if (!_isMobile) return CameraNetworkType.wifi;
    try {
      return classifyCameraNetwork(await _client.checkConnectivity());
    } on Object catch (e) {
      log('voice').fine('回線種別の取得に失敗したため Wi-Fi 扱いとします', e);
      return CameraNetworkType.wifi;
    }
  }

  @override
  Stream<CameraNetworkType> get onNetworkChanged {
    if (!_isMobile) return const Stream.empty();
    // 一時的な切断（none 等）では現在の回線種別を維持するため、判別できた変化だけ流す。
    return _client.onConnectivityChanged
        .map(tryClassifyCameraNetwork)
        .where((network) => network != null)
        .cast<CameraNetworkType>();
  }
}

/// カメラ操作中の状態変化を通知するコールバック。
///
/// [enabled]・[facing] が null のときは現在値を維持する
/// （`VoiceCallState.copyWith` と同じ扱い）。
typedef CameraStateChangedCallback = void Function({
  required bool busy,
  bool? enabled,
  VoiceCameraFacing? facing,
});

/// ローカルカメラ配信の開始・停止・向き切替を直列に処理する。
///
/// `VoiceController` の状態・設定・接続はコールバック経由で毎回参照し、
/// キャッシュしない（テストで LiveKit ルームや接続状態を差し替えるため）。
/// 状態の反映は `onStateChanged` と `onRebuildParticipants` に委ねる。
class VoiceCameraController {
  VoiceCameraController({
    required CameraTrackFactory trackFactory,
    CameraNetworkMonitor? networkMonitor,
    required lk.Room? Function() room,
    required bool Function() isConnected,
    required int Function() generation,
    required BroadcastSettings Function() broadcastSettings,
    required bool Function() isE2ee,
    required String? Function() localStreamId,
    required Future<void> Function() applyOwnKeyIndex,
    required CameraStateChangedCallback onStateChanged,
    required void Function(String streamId) onStreamStarted,
    required void Function(String streamId) onStreamStopped,
    required void Function() onRebuildParticipants,
  }) : _trackFactory = trackFactory,
       _networkMonitor = networkMonitor ?? _DefaultCameraNetworkMonitor(),
       _room = room,
       _isConnected = isConnected,
       _generation = generation,
       _broadcastSettings = broadcastSettings,
       _isE2ee = isE2ee,
       _localStreamId = localStreamId,
       _applyOwnKeyIndex = applyOwnKeyIndex,
       _onStateChanged = onStateChanged,
       _onStreamStarted = onStreamStarted,
       _onStreamStopped = onStreamStopped,
       _onRebuildParticipants = onRebuildParticipants;

  final CameraTrackFactory _trackFactory;
  final CameraNetworkMonitor _networkMonitor;
  final lk.Room? Function() _room;
  final bool Function() _isConnected;
  final int Function() _generation;
  final BroadcastSettings Function() _broadcastSettings;
  final bool Function() _isE2ee;
  final String? Function() _localStreamId;
  final Future<void> Function() _applyOwnKeyIndex;
  final CameraStateChangedCallback _onStateChanged;
  final void Function(String streamId) _onStreamStarted;
  final void Function(String streamId) _onStreamStopped;
  final void Function() _onRebuildParticipants;

  lk.LocalVideoTrack? _track;
  lk.LocalTrackPublication<lk.LocalVideoTrack>? _publication;

  /// 最後に配信したカメラ向き（停止後も保持する）。
  ///
  /// 再開始時はこの値ではなく設定の初期向き（`effectiveDefaultCameraFacing`）を使う。
  VoiceCameraFacing _facing = VoiceCameraFacing.back;

  /// 開始処理中のカメラ向き（開始していないときは null）。
  ///
  /// 生成〜publish の間に設定でその向きが無効化された場合の自動停止判定に使う。
  VoiceCameraFacing? _startingFacing;
  bool _busy = false;

  /// カメラの開始・停止・切替を直列化するための実行中 Future。
  Future<void>? _op;

  /// 生成待ちのトラックを破棄すべきか（停止要求・退出・設定による自動停止）。
  bool _stopRequested = false;

  /// カメラ配信に適用中の回線種別。
  CameraNetworkType _networkType = CameraNetworkType.wifi;

  /// 配信中のみ有効にする回線監視の購読。
  StreamSubscription<CameraNetworkType>? _networkSub;

  /// `applyEncoding` の並列実行を直列化するためのフラグ。
  bool _applyingEncoding = false;
  bool _pendingEncodingApply = false;

  /// `onNetworkChanged` の処理世代。開始直後の再確認が新しいイベントを
  /// 古い結果で上書きしないために使う。
  int _networkEventSeq = 0;

  /// `sender` / `encodings` 未確立時に再適用するためのリトライタイマー。
  Timer? _encodingRetryTimer;
  int _encodingRetryCount = 0;

  static const int _maxEncodingRetryCount = 8;
  static const Duration _encodingRetryDelay = Duration(milliseconds: 250);

  /// ローカルカメラを配信しているか。
  bool get isActive => _track != null;

  /// カメラ配信に適用中の回線種別。
  CameraNetworkType get networkType => _networkType;

  /// カメラ操作の処理中か。
  bool get busy => _busy;

  /// 最後に配信したカメラ向き（停止後も保持する）。
  VoiceCameraFacing get facing => _facing;

  /// 配信中のローカルカメラトラック。
  lk.LocalVideoTrack? get track => _track;

  /// 配信中・開始処理中のカメラ向き（どちらでもなければ null）。
  VoiceCameraFacing? get activeOrStartingFacing =>
      _track != null ? _facing : _startingFacing;

  /// [track] に対応する現在のローカル publication の sid を返す。
  String? publicationSidFor(lk.LocalVideoTrack track) =>
      _resolvePublication(track)?.sid;

  /// カメラ配信を開始（true）／停止（false）する。
  ///
  /// 開始は接続済みのときだけ行い、未接続・再接続中なら何もしない（例外にしない）。
  /// 停止は再接続中でも実行し、端末のカメラを確実に解放する。開始に失敗しても
  /// 通話は切断せず、[VoiceCameraException] を投げて呼び出し側が通知できるようにする。
  /// 開始・停止は直列に処理し、処理中は busy を立てる。
  Future<void> setEnabled(bool enabled) async {
    if (enabled) {
      if (_room() == null || !_isConnected()) return;
    } else if (_track == null && !_busy) {
      // 配信も開始処理も無いため、無駄な busy 表示はしない。
      return;
    }
    _stopRequested = !enabled;
    _busy = true;
    _onStateChanged(busy: true);
    await _runOp(enabled ? _startLocalCamera : _stopLocalCamera);
  }

  /// 配信中カメラを前面／背面へ切り替える。
  ///
  /// カメラ未起動・未接続・切替先が設定で無効なら何もしない。
  Future<void> switchCamera() async {
    if (_track == null || _room() == null || !_isConnected()) return;
    final next = _facing == VoiceCameraFacing.back
        ? VoiceCameraFacing.front
        : VoiceCameraFacing.back;
    if (!_broadcastSettings().isCameraFacingEnabled(next)) return;
    _busy = true;
    _onStateChanged(busy: true);
    await _runOp(() => _switchLocalCamera(next));
  }

  /// カメラ操作を前回の完了後に直列で実行し、終了時に busy を下ろす。
  ///
  /// 前回の失敗は握りつぶして後続を止めない。呼び出し元には今回の例外を返す。
  Future<void> _runOp(Future<void> Function() action) async {
    final run = (_op ?? Future<void>.value())
        .catchError((Object _) {})
        .then((_) => action());
    _op = run;
    try {
      await run;
    } finally {
      if (identical(_op, run)) {
        _op = null;
        _busy = false;
        _onStateChanged(busy: false, enabled: _track != null, facing: _facing);
        _onRebuildParticipants();
      }
    }
  }

  /// 進行中・予約済みのカメラ操作が終わるまで待つ。
  Future<void> waitForOperations() async {
    while (_op != null) {
      await _op;
    }
  }

  /// 退出・破棄時に、最初の await より前にカメラ状態を同期的に落とす。
  ///
  /// 進行中の生成・publish は `generation` と [_stopRequested] で中断させる。
  /// [_facing] は保持し、[_stopRequested] はここで false に戻さない（元の挙動）。
  lk.LocalVideoTrack? beginTeardown() {
    _stopRequested = true;
    _busy = false;
    _startingFacing = null;
    _cancelNetworkMonitor();
    _cancelEncodingRetry();
    final track = _track;
    _track = null;
    // 退出時は removePublishedTrack が room の切断と競合するため呼ばず、端末だけ解放する。
    _publication = null;
    return track;
  }

  Future<void> _startLocalCamera() async {
    if (_track != null) return;
    final facing = _broadcastSettings().effectiveDefaultCameraFacing;
    if (facing == null) {
      throw const VoiceCameraException(VoiceCameraErrorCode.disabled);
    }
    _startingFacing = facing;
    try {
      await _startLocalCameraWithFacing(facing);
    } finally {
      _startingFacing = null;
    }
  }

  Future<void> _startLocalCameraWithFacing(VoiceCameraFacing facing) async {
    final room = _room();
    if (room == null || !_isConnected()) {
      return;
    }
    final gen = _generation();
    // 生成待ちの間に停止要求・退出・設定変更（使用中カメラの無効化）があったら中断する。
    bool shouldAbort() =>
        gen != _generation() ||
        _stopRequested ||
        !_broadcastSettings().isCameraFacingEnabled(facing);

    CameraNetworkType network;
    try {
      network = await _networkMonitor.currentNetwork();
    } on Object catch (e) {
      log('voice').fine('カメラ開始時の回線種別取得に失敗しました', e);
      network = CameraNetworkType.wifi;
    }
    if (shouldAbort()) return;

    lk.LocalVideoTrack track;
    try {
      track = await _trackFactory(
        buildCameraCaptureOptions(
          _broadcastSettings(),
          facing: facing,
          network: network,
        ),
      );
    } on Object catch (e) {
      throw VoiceCameraException(
        isCameraPermissionDenied(e)
            ? VoiceCameraErrorCode.permissionDenied
            : VoiceCameraErrorCode.unavailable,
        e,
      );
    }
    if (shouldAbort()) {
      await disposeLocalTrack(track);
      return;
    }
    final local = room.localParticipant;
    if (local == null) {
      await disposeLocalTrack(track);
      throw const VoiceCameraException(VoiceCameraErrorCode.unavailable);
    }
    // 権限ダイアログ等で `_trackFactory` が待たされた間に回線が変わっている場合、
    // publish 直前の最新回線でエンコーディングを組む。
    try {
      network = await _networkMonitor.currentNetwork();
    } on Object catch (e) {
      log('voice').fine('カメラ publish 前の回線種別再取得に失敗しました', e);
    }
    if (shouldAbort()) {
      await disposeLocalTrack(track);
      return;
    }
    lk.LocalTrackPublication<lk.LocalVideoTrack> publication;
    try {
      publication = await local.publishVideoTrack(
        track,
        publishOptions: buildCameraPublishOptions(
          _broadcastSettings(),
          network: network,
        ),
      );
    } on Object catch (e) {
      await disposeLocalTrack(track);
      throw VoiceCameraException(VoiceCameraErrorCode.publishFailed, e);
    }
    // publish 待ちの間にも停止要求・無効化が来る可能性がある。
    if (shouldAbort()) {
      try {
        await local.removePublishedTrack(publication.sid);
      } on Object {
        // 既に外れている。
      }
      await disposeLocalTrack(track);
      return;
    }
    _track = track;
    _publication = publication;
    _facing = facing;
    _networkType = network;
    _startNetworkMonitor(gen, track);
    // 開始待ち（権限ダイアログ〜publish）の間に回線が切り替わっていた場合に追従する。
    unawaited(_reconcileNetworkAfterStart(gen, track));
    final localId = _localStreamId();
    if (localId != null) _onStreamStarted(localId);
    // E2EE ルームでは自分の鍵インデックスを映像の送信側にも適用する。
    if (_isE2ee()) await _applyOwnKeyIndex();
    _onRebuildParticipants();
  }

  Future<void> _stopLocalCamera() async {
    _cancelNetworkMonitor();
    _cancelEncodingRetry();
    // 先にフィールドを空にし、停止待ちの間に再開始・参照されないようにする。
    final track = _track;
    final publication = track == null
        ? _publication
        : _resolvePublication(track);
    _track = null;
    _publication = null;
    final local = _room()?.localParticipant;
    if (publication != null && local != null) {
      try {
        await local.removePublishedTrack(publication.sid);
      } on Object {
        // 退出処理と競合した場合など。
      }
    }
    await disposeLocalTrack(track);
    final localId = _localStreamId();
    if (localId != null) _onStreamStopped(localId);
    _stopRequested = false;
    _onRebuildParticipants();
  }

  /// [track] に対応する現在のローカル publication を解決する。
  ///
  /// full reconnect では LiveKit の `rePublishAllTracks()` が publication を
  /// 作り直して sid が変わる。フィールドに保持した古い sid ではなく、
  /// LiveKit 側が現在持っている publication を優先して unpublish する。
  lk.LocalTrackPublication<lk.LocalVideoTrack>? _resolvePublication(
    lk.LocalVideoTrack track,
  ) {
    final local = _room()?.localParticipant;
    if (local != null) {
      for (final pub in local.videoTrackPublications) {
        if (identical(pub.track, track)) return pub;
      }
    }
    return _publication;
  }

  Future<void> _switchLocalCamera(VoiceCameraFacing next) async {
    final track = _track;
    if (track == null) return;
    // 設定が変わっていた場合の二重ガード（無効なカメラへは切り替えない）。
    if (!_broadcastSettings().isCameraFacingEnabled(next)) return;
    // 退出・切断（teardown）はカメラ操作の直列キューを待たずにトラックを解放する。
    // await の後に世代とトラックの一致を確認し、古い操作は新しいストリームごと破棄する。
    final gen = _generation();
    bool isStale() => gen != _generation() || !identical(_track, track);
    try {
      await track.setCameraPosition(toLivekitCameraPosition(next));
    } on Object catch (e) {
      if (isStale()) {
        await disposeLocalTrack(track);
        return;
      }
      // restartTrack は旧カメラを停止済みなので、旧向きへ戻せない場合は配信を止める。
      try {
        await track.setCameraPosition(toLivekitCameraPosition(_facing));
      } on Object {
        await _stopLocalCamera();
        throw VoiceCameraException(VoiceCameraErrorCode.switchFailed, e);
      }
      if (isStale()) {
        await disposeLocalTrack(track);
        return;
      }
      throw VoiceCameraException(VoiceCameraErrorCode.switchFailed, e);
    }
    if (isStale()) {
      await disposeLocalTrack(track);
      return;
    }
    // 切替待ちの間に切替先が設定で無効化された場合、そのカメラで配信を続けない。
    // （切替中は _facing が旧向きのため、_applyBroadcastSettings の自動停止では拾えない）
    if (!_broadcastSettings().isCameraFacingEnabled(next)) {
      await _stopLocalCamera();
      return;
    }
    _facing = next;
    _onRebuildParticipants();
  }

  /// 配信中のカメラへ現在の回線種別に応じたビットレート・フレームレートを即時反映する。
  ///
  /// 設定変更と回線切替が重なっても `sender.setParameters` とロールバックが
  /// 競合しないよう、実行を直列化して常に最新の設定・回線種別を適用する。
  /// simulcast を使わない設定なのでエンコーディングは 1 つ。ネゴシエーション前などで
  /// `sender` や `encodings` が未確立の場合は短時間リトライして確立後に反映する。
  Future<void> applyEncoding(BroadcastSettings settings) async {
    _pendingEncodingApply = true;
    if (_applyingEncoding) return;
    _applyingEncoding = true;
    try {
      while (_pendingEncodingApply) {
        _pendingEncodingApply = false;
        final track = _track;
        if (track == null) {
          _cancelEncodingRetry();
          return;
        }
        final ready = await _applyEncodingOnce(_broadcastSettings(), track);
        if (ready) {
          _cancelEncodingRetry();
        } else if (identical(_track, track)) {
          _scheduleEncodingRetry(_generation(), track);
        }
      }
    } finally {
      _applyingEncoding = false;
    }
  }

  /// `sender` / `encodings` が利用可能なら適用して true、未確立なら false を返す。
  Future<bool> _applyEncodingOnce(
    BroadcastSettings settings,
    lk.LocalVideoTrack track,
  ) async {
    final sender = track.sender;
    if (sender == null) {
      log('voice').fine('カメラの sender が未確立のため、エンコーディング反映を保留します');
      return false;
    }
    try {
      final params = sender.parameters;
      final encodings = params.encodings;
      if (encodings == null || encodings.isEmpty) {
        log('voice').fine('カメラのエンコーディングが未確立のため、設定の即時反映を保留します');
        return false;
      }
      final quality = settings.cameraQualityFor(_networkType);
      final maxBitrate =
          clampCameraBitrateKbps(quality.bitrateKbps, network: _networkType) *
          1000;
      final maxFramerate = clampCameraFps(quality.fps);
      final previous = [
        for (final e in encodings) (e.maxBitrate, e.maxFramerate),
      ];
      void rollback() {
        for (var i = 0; i < encodings.length; i++) {
          encodings[i].maxBitrate = previous[i].$1;
          encodings[i].maxFramerate = previous[i].$2;
        }
      }

      var changed = false;
      for (final encoding in encodings) {
        if (encoding.maxBitrate != maxBitrate) {
          encoding.maxBitrate = maxBitrate;
          changed = true;
        }
        if (encoding.maxFramerate != maxFramerate) {
          encoding.maxFramerate = maxFramerate;
          changed = true;
        }
      }
      if (!changed) return true;
      try {
        final result = await sender.setParameters(params);
        if (!result) {
          rollback();
          log('voice').warning('カメラのビットレート・フレームレートの反映が拒否されました');
        }
      } on Object catch (e) {
        rollback();
        log('voice').warning('カメラのビットレート・フレームレートの反映に失敗しました', e);
      }
    } on Object catch (e) {
      log('voice').warning('カメラのビットレート・フレームレートの反映に失敗しました', e);
    }
    return true;
  }

  void _scheduleEncodingRetry(int gen, lk.LocalVideoTrack track) {
    if (_encodingRetryTimer != null) return;
    if (_encodingRetryCount >= _maxEncodingRetryCount) {
      log('voice').fine('カメラのエンコーディング未確立リトライ上限に達したため次回開始時に反映します');
      return;
    }
    _encodingRetryCount++;
    _encodingRetryTimer = Timer(_encodingRetryDelay, () {
      _encodingRetryTimer = null;
      if (gen != _generation() || !identical(_track, track)) return;
      unawaited(applyEncoding(_broadcastSettings()));
    });
  }

  void _cancelEncodingRetry() {
    _encodingRetryTimer?.cancel();
    _encodingRetryTimer = null;
    _encodingRetryCount = 0;
  }

  Future<void> _reconcileNetworkAfterStart(
    int gen,
    lk.LocalVideoTrack track,
  ) async {
    final seq = _networkEventSeq;
    CameraNetworkType current;
    try {
      current = await _networkMonitor.currentNetwork();
    } on Object catch (e) {
      log('voice').fine('カメラ開始後の回線種別再確認に失敗しました', e);
      return;
    }
    if (gen != _generation() || !identical(_track, track)) return;
    // 待機中に新しい回線イベントが処理済みなら古い再確認結果を破棄する。
    if (seq != _networkEventSeq) return;
    if (current == _networkType) return;
    _networkType = current;
    await applyEncoding(_broadcastSettings());
  }

  void _startNetworkMonitor(int gen, lk.LocalVideoTrack track) {
    _cancelNetworkMonitor();
    _networkSub = _networkMonitor.onNetworkChanged.listen(
      (next) {
        if (gen != _generation() || !identical(_track, track)) return;
        _networkEventSeq++;
        if (next == _networkType) return;
        _networkType = next;
        unawaited(applyEncoding(_broadcastSettings()));
      },
      onError: (Object e, StackTrace s) {
        log('voice').fine('カメラの回線監視でエラーが発生しました', e, s);
      },
    );
  }

  void _cancelNetworkMonitor() {
    unawaited(_networkSub?.cancel());
    _networkSub = null;
  }

  /// カメラ向きを LiveKit の [lk.CameraPosition] へ変換する。
  static lk.CameraPosition toLivekitCameraPosition(VoiceCameraFacing facing) =>
      facing == VoiceCameraFacing.front
      ? lk.CameraPosition.front
      : lk.CameraPosition.back;

  /// カメラ権限拒否とみなせる例外か。
  ///
  /// flutter_webrtc の `getUserMedia` は `PlatformException` を握りつぶして
  /// `"Unable to getUserMedia: DOMException, NotAllowedError"` のような **String** を
  /// throw することがあるため、文字列表現も併せて判定する。
  static bool isCameraPermissionDenied(Object error) =>
      error is PlatformException
      ? (error.message ?? '').contains('NotAllowedError')
      : '$error'.contains('NotAllowedError');
}
