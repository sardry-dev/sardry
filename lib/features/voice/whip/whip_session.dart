// WHIP セッション: OBS のオファーを受けて、エンコード済みリレーへ繋ぐ。
//
// デコードも再エンコードも行わず、ピア接続とエンコード済みリレーは
// `whip_webrtc_bridge.dart` の抽象経由で扱う。

import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:meta/meta.dart';

import '../../../core/logging.dart';
import 'whip_models.dart';
import 'whip_sdp.dart';
import 'whip_server.dart';
import 'whip_webrtc_bridge.dart';

/// 音声トラックが映像より遅れて届くことがあるため、リレー作成前に待つ時間。
const Duration kWhipAudioGrace = Duration(milliseconds: 300);

/// ICE が disconnected のまま復旧しないときセッションを終了するまでの時間。
const Duration kWhipDisconnectedTimeout = Duration(seconds: 60);

/// 配信中のフレーム・音声パケットが増えないままセッションを終了するまでの時間。
const Duration kWhipInactivityTimeout = Duration(seconds: 60);

/// 配信中の非活動を確認するリレー統計のポーリング間隔。
const Duration kWhipInactivityPollInterval = Duration(seconds: 10);

/// プレビュー描画に使う受信映像トラックの情報。
///
/// OBS のオファーは `msid` を省略することがあり、その場合は `onTrack` に
/// ストリームが付かない。ネイティブの `RTCVideoRenderer` は trackId だけで
/// トラックを引けるため、[stream] は null のままでも描画できる。
///
/// [stream] は MediaStream の同一性で比較する独自等価性を持つため、
/// 値等価を生成する freezed の対象から外している。
class WhipPreviewSource {
  const WhipPreviewSource({required this.trackId, this.stream});

  /// レシーバーが持つリモート映像トラックの ID。
  final String trackId;

  /// トラックが含まれる MediaStream (OBS が `msid` を送った場合だけ)。
  final MediaStream? stream;

  @override
  bool operator ==(Object other) =>
      other is WhipPreviewSource &&
      other.trackId == trackId &&
      identical(other.stream, stream);

  @override
  int get hashCode => Object.hash(trackId, identityHashCode(stream));

  @override
  String toString() =>
      'WhipPreviewSource(track: $trackId, stream: ${stream?.id ?? 'none'})';
}

/// ランタイム (UI 側) が観察できるセッションのインターフェース。
abstract interface class WhipObservableSession implements WhipServerSession {
  /// 状態の変化。
  Stream<WhipState> get states;

  /// 現在の状態。
  WhipState get currentState;

  /// 終了理由 (終了するまで null)。
  WhipEndReason? get endReason;

  /// 音声リレーが動いているか。
  bool get audioRelayEnabled;

  /// ネゴシエートした (リレーが報告した) 映像コーデック。
  WhipVideoCodec get videoCodec;

  /// リレーのローカルトラック用ソース ID (リレーができるまで null)。
  String? get relaySourceId;

  /// プレビュー描画用の受信映像トラック (トラックが到着するまで null)。
  WhipPreviewSource? get previewSource;

  /// プレビュー描画用のトラックの変化。セッション破棄時は null を流す。
  Stream<WhipPreviewSource?> get previewSourceChanges;

  /// プレビュー用のデコードを有効/無効にする。
  ///
  /// リレー作成前でも希望値を保存し、リレーができたときに適用する。
  Future<void> setPreviewEnabled(bool enabled);

  /// リレーの統計 (リレーが出来るまで null)。
  Future<WhipRelayStats?> stats();

  /// 送信側 (OBS) にキーフレームを求める。
  Future<void> requestKeyFrame();
}

/// OBS 1 本分の WHIP セッション。
///
/// SDP のネゴシエーション (映像 H.264、音声 Opus) を済ませた状態で返す。
/// トラックが届いたらエンコード済みリレーを作り、最初のキーフレームで
/// 配信中になる。音声のリレーに失敗しても映像の共有は続ける。
class WhipSession implements WhipObservableSession {
  WhipSession._(this._peer, this._relayFactory, this._offer, this._audioGrace)
    : _videoCodec = _offer.videoCodec;

  /// オファーからセッションを作る。
  ///
  /// SDP が壊れている場合や H.264 がネゴシエートできない場合は
  /// [WhipSdpException] / [WhipUnsupportedVideoCodecException] を投げる。
  static Future<WhipSession> create({
    required WhipPeer peer,
    required WhipRelayFactory relayFactory,
    required String offerSdp,
    WhipValidatedOffer? validatedOffer,
    Duration audioGrace = kWhipAudioGrace,
  }) async {
    final WhipValidatedOffer offer;
    try {
      offer = validatedOffer ?? validateWhipOffer(offerSdp);
    } on Object {
      await peer.dispose();
      rethrow;
    }
    final session = WhipSession._(peer, relayFactory, offer, audioGrace);
    try {
      await session._negotiate(offerSdp);
      return session;
    } on Object {
      // 失敗を先に確定させ、途中で始まったリレー作成が採用しないようにする。
      session._endedReason = WhipEndReason.setupFailed;
      session._closed = true;
      await session._tearDown();
      rethrow;
    }
  }

  final WhipPeer _peer;
  final WhipRelayFactory _relayFactory;
  final WhipValidatedOffer _offer;
  final Duration _audioGrace;

  WhipVideoCodec _videoCodec;
  String _answerSdp = '';
  WhipState _state = const WhipStateIdle();
  WhipEndReason? _endedReason;
  bool _closed = false;
  bool _videoTrackSeen = false;
  bool _audioRelay = false;
  WhipRelayHandle? _relay;
  RTCRtpReceiver? _videoReceiver;
  RTCRtpReceiver? _audioReceiver;
  WhipPreviewSource? _previewSource;
  bool _previewEnabled = false;
  int _width = 0;
  int _height = 0;
  bool _firstKeyFrame = false;
  final StreamController<WhipState> _stateController =
      StreamController<WhipState>.broadcast();
  final StreamController<WhipPreviewSource?> _previewSourceController =
      StreamController<WhipPreviewSource?>.broadcast();
  final Completer<void> _done = Completer<void>();
  StreamSubscription<WhipConnectionState>? _connectionSubscription;
  StreamSubscription<WhipRelayEvent>? _relaySubscription;
  Future<void>? _closeTask;
  Future<void>? _tearDownTask;
  Timer? _disconnectedTimer;
  Timer? _inactivityTimer;
  bool _inactivityPollInFlight = false;
  int? _lastInactivityFrames;
  int? _lastInactivityAudioPackets;
  Duration _inactivityUnchanged = Duration.zero;

  /// オファーに Opus が含まれていたか (テスト検証用)。
  @visibleForTesting
  bool get audioOpus => _offer.audioOpus;

  @override
  WhipVideoCodec get videoCodec => _videoCodec;

  @override
  String get answerSdp => _answerSdp;

  @override
  Stream<WhipState> get states => _stateController.stream;

  @override
  WhipState get currentState => _state;

  @override
  WhipEndReason? get endReason => _endedReason;

  @override
  bool get audioRelayEnabled => _audioRelay;

  @override
  String? get relaySourceId => _relay?.sourceId;

  @override
  WhipPreviewSource? get previewSource => _previewSource;

  @override
  Stream<WhipPreviewSource?> get previewSourceChanges =>
      _previewSourceController.stream;

  @override
  Future<void> get done => _done.future;

  Future<void> _negotiate(String offerSdp) async {
    if (_offer.unsupportedAudioCodecs.isNotEmpty) {
      log('voice').warning(
        'WHIP: 音声コーデックが対応していません '
        '(${_offer.unsupportedAudioCodecs.join(', ')})。音声なしで続けます',
      );
    }

    // setRemoteDescription の完了前に onTrack が届くことがあるため先に登録する。
    _peer.onTrack = _handleTrack;
    await _peer.setRemoteOffer(offerSdp);
    _connectionSubscription = _peer.connectionStates.listen(
      _handleConnectionState,
      onError: (Object e) {
        log('voice').fine('WHIP 接続状態の受信でエラー', e);
      },
    );

    await _peer.applyReceiveCodecPreferences(
      offerMedia: _offer.media,
      videoCodec: _videoCodec,
      audioOpus: _offer.audioOpus,
    );
    _answerSdp = await _peer.createAnswer();
    _setState(const WhipStateConnecting());
    log('voice').info(
      'WHIP セッション ${_peer.id}: ${_videoCodec.name.toUpperCase()} を受理しました'
      '${_offer.audioOpus ? ' (音声 Opus 付き)' : ' (音声なし)'}',
    );
  }

  void _handleTrack(RTCTrackEvent event) {
    if (_closed || _endedReason != null) return;
    final kind = event.track.kind;
    final receiver = event.receiver;
    if (receiver == null) return;
    if (kind == 'video') {
      _videoReceiver = receiver;
      final trackId = event.track.id;
      if (trackId != null && !_previewSourceController.isClosed) {
        final stream = event.streams.isNotEmpty ? event.streams.first : null;
        _previewSource = WhipPreviewSource(trackId: trackId, stream: stream);
        _previewSourceController.add(_previewSource);
      }
      if (!_videoTrackSeen) {
        _videoTrackSeen = true;
        unawaited(_startRelay());
      }
    } else if (kind == 'audio') {
      _audioReceiver = receiver;
    }
  }

  void _handleConnectionState(WhipConnectionState state) {
    switch (state) {
      case WhipConnectionState.connected:
      case WhipConnectionState.completed:
        _cancelDisconnectedTimer();
        if (_firstKeyFrame) {
          _applyStreaming(connectedNow: true);
        } else {
          _setState(const WhipStateConnected());
        }
      case WhipConnectionState.failed:
        _end(WhipEndReason.connectionFailed);
      case WhipConnectionState.closed:
        _end(WhipEndReason.clientClosed);
      case WhipConnectionState.connecting:
        break;
      case WhipConnectionState.disconnected:
        // 再接続は行わず、一定時間復旧しなければ終了する。
        _startDisconnectedTimer();
    }
  }

  void _startDisconnectedTimer() {
    if (_disconnectedTimer != null || _closed || _endedReason != null) return;
    _disconnectedTimer = Timer(kWhipDisconnectedTimeout, () {
      _disconnectedTimer = null;
      if (_closed || _endedReason != null) return;
      _end(WhipEndReason.inactive);
    });
  }

  void _cancelDisconnectedTimer() {
    _disconnectedTimer?.cancel();
    _disconnectedTimer = null;
  }

  void _cancelTimers() {
    _cancelDisconnectedTimer();
    _inactivityTimer?.cancel();
    _inactivityTimer = null;
  }

  void _startInactivityWatch() {
    if (_inactivityTimer != null) return;
    _inactivityUnchanged = Duration.zero;
    _lastInactivityFrames = null;
    _lastInactivityAudioPackets = null;
    _inactivityTimer = Timer.periodic(kWhipInactivityPollInterval, (_) {
      unawaited(_pollInactivity());
    });
  }

  Future<void> _pollInactivity() async {
    if (_inactivityPollInFlight ||
        _closed ||
        _endedReason != null ||
        _state is! WhipStateStreaming) {
      return;
    }
    _inactivityPollInFlight = true;
    try {
      final relayStats = await stats();
      if (_closed || _endedReason != null || _state is! WhipStateStreaming) {
        return;
      }
      if (relayStats == null) return;
      final frames = relayStats.frames;
      final audioPackets = relayStats.audioPackets;
      if (_lastInactivityFrames == null &&
          _lastInactivityAudioPackets == null) {
        _lastInactivityFrames = frames;
        _lastInactivityAudioPackets = audioPackets;
        _inactivityUnchanged = kWhipInactivityPollInterval;
      } else if (frames != _lastInactivityFrames ||
          audioPackets != _lastInactivityAudioPackets) {
        _lastInactivityFrames = frames;
        _lastInactivityAudioPackets = audioPackets;
        _inactivityUnchanged = Duration.zero;
        return;
      } else {
        _inactivityUnchanged += kWhipInactivityPollInterval;
      }
      if (_inactivityUnchanged >= kWhipInactivityTimeout) {
        _end(WhipEndReason.inactive);
      }
    } on Object catch (e) {
      log('voice').fine('WHIP の非活動チェックに失敗しました (${e.runtimeType})');
    } finally {
      _inactivityPollInFlight = false;
    }
  }

  Future<void> _startRelay() async {
    if (_closed || _endedReason != null) return;
    try {
      await _createRelay();
    } on Object catch (e, s) {
      if (_closed || _endedReason != null) return;
      log('voice').warning('WHIP リレーの作成に失敗しました', e, s);
      _end(WhipEndReason.setupFailed);
    }
  }

  Future<void> _createRelay() async {
    final video = _videoReceiver;
    if (video == null) return;
    if (_audioGrace > Duration.zero) {
      await Future<void>.delayed(_audioGrace);
    }
    if (_endedReason != null || _closed || _relay != null) return;
    final audio = _offer.audioOpus ? _audioReceiver : null;
    var hasAudio = audio != null;
    WhipRelayHandle relay;
    try {
      relay = await _relayFactory(
        _peer.relayPeerConnection,
        video,
        audio: audio,
      );
    } on Object catch (e) {
      if (audio == null) rethrow;
      if (_endedReason != null || _closed) return;
      log('voice').warning('音声リレーの作成に失敗しました。映像だけで続けます', e);
      relay = await _relayFactory(_peer.relayPeerConnection, video);
      hasAudio = false;
    }
    if (_endedReason != null || _closed || _relay != null) {
      await relay.dispose();
      return;
    }
    _audioRelay = hasAudio;
    _relay = relay;
    _relaySubscription = relay.events.listen(_handleRelayEvent);
    if (_previewEnabled) {
      try {
        await relay.setPreviewEnabled(true);
      } on Object catch (e) {
        _previewEnabled = false;
        log('voice').warning('WHIP プレビューの有効化に失敗しました', e);
      }
    }
    log('voice').info(
      'WHIP リレーを開始しました: ${relay.sourceId}'
      '${_audioRelay ? ' (音声付き)' : ''}',
    );
    if (_firstKeyFrame) _applyStreaming();
  }

  void _handleRelayEvent(WhipRelayEvent event) {
    switch (event) {
      case WhipRelayFirstKeyFrame():
        if (_closed || _endedReason != null) return;
        final reported = event.reportedCodec?.trim();
        if (reported != null &&
            reported.isNotEmpty &&
            WhipVideoCodec.fromName(reported) != WhipVideoCodec.h264) {
          log('voice').warning('WHIP: 対応していない映像コーデックが報告されました ($reported)');
          _end(WhipEndReason.unsupportedVideoCodec);
          return;
        }
        _firstKeyFrame = true;
        if (event.codec != null) {
          _videoCodec = event.codec!;
        }
        _applyStreaming();
      case WhipRelayResolutionChanged():
        _width = event.width;
        _height = event.height;
        if (_state case final WhipStateStreaming current) {
          _setState(current.copyWith(width: event.width, height: event.height));
        }
      case WhipRelayEnded():
        _end(WhipEndReason.clientClosed);
    }
  }

  void _applyStreaming({bool connectedNow = false}) {
    if (_endedReason != null || !_firstKeyFrame) return;
    if (connectedNow || _rank(_state) >= _rank(const WhipStateConnected())) {
      _setState(
        WhipStateStreaming(
          width: _width,
          height: _height,
          codec: _videoCodec,
          hasAudio: _audioRelay,
        ),
      );
      return;
    }
    if (_rank(_state) == _rank(const WhipStateConnecting())) {
      log('voice').fine('WHIP: 最初のキーフレーム到着 (接続待ち)');
    }
  }

  int _rank(WhipState state) => switch (state) {
    WhipStateIdle() => 0,
    WhipStateConnecting() => 1,
    WhipStateConnected() => 2,
    WhipStateStreaming() => 3,
    WhipStateEnded() => 4,
  };

  void _emitState(WhipState state) {
    if (_stateController.isClosed) return;
    _stateController.add(state);
  }

  void _setState(WhipState next) {
    if (_endedReason != null) return;
    if (_rank(next) < _rank(_state)) return;
    if (next is WhipStateStreaming && _state is WhipStateStreaming) {
      _state = next;
      _emitState(next);
      return;
    }
    if (next == _state) return;
    _state = next;
    if (next is WhipStateStreaming) {
      _startInactivityWatch();
    }
    _emitState(next);
  }

  void _end(WhipEndReason reason) {
    if (_endedReason != null) return;
    _cancelTimers();
    _endedReason = reason;
    _state = WhipStateEnded(reason);
    _emitState(_state);
    unawaited(_closeStateController());
    log('voice').info('WHIP セッションを終了しました: ${reason.name}');
    unawaited(_tearDown());
    if (!_done.isCompleted) _done.complete();
  }

  Future<void> _closeStateController() async {
    if (_stateController.isClosed) return;
    try {
      await _stateController.close();
    } on Object catch (_) {
      // すでに閉じている。
    }
  }

  @override
  Future<void> close() => _closeTask ??= _close();

  Future<void> _close() async {
    _cancelTimers();
    if (_endedReason == null) {
      _endedReason = WhipEndReason.stopped;
      _state = const WhipStateEnded(WhipEndReason.stopped);
      _emitState(_state);
    }
    _closed = true;
    try {
      await _tearDown();
    } finally {
      if (!_done.isCompleted) _done.complete();
    }
  }

  /// 破棄処理は `_end()` と `close()` から呼ばれるため単一実行にまとめる。
  Future<void> _tearDown() => _tearDownTask ??= _tearDownNow();

  Future<void> _tearDownNow() async {
    _cancelTimers();
    try {
      await _relaySubscription?.cancel();
      _relaySubscription = null;
      await _connectionSubscription?.cancel();
      _connectionSubscription = null;
      final relay = _relay;
      _relay = null;
      if (_previewSource != null && !_previewSourceController.isClosed) {
        _previewSource = null;
        _previewSourceController.add(null);
      }
      if (relay != null) {
        try {
          await relay.dispose();
        } on Object catch (e) {
          log('voice').fine('WHIP リレーの破棄に失敗しました', e);
        }
      }
      _peer.onTrack = null;
      try {
        await _peer.dispose();
      } on Object catch (e) {
        log('voice').fine('WHIP ピア接続の破棄に失敗しました', e);
      }
    } finally {
      if (!_previewSourceController.isClosed) {
        try {
          await _previewSourceController.close();
        } on Object catch (_) {
          // すでに閉じている。
        }
      }
      await _closeStateController();
    }
  }

  @override
  Future<void> setPreviewEnabled(bool enabled) async {
    if (_endedReason != null || _closed) return;
    final relay = _relay;
    if (relay == null) {
      _previewEnabled = enabled;
      return;
    }
    if (_previewEnabled == enabled) return;
    try {
      await relay.setPreviewEnabled(enabled);
      _previewEnabled = enabled;
    } on Object catch (e) {
      log('voice').warning('WHIP プレビューの ${enabled ? '有効化' : '無効化'}に失敗しました', e);
      rethrow;
    }
  }

  @override
  Future<WhipRelayStats?> stats() async {
    final relay = _relay;
    if (relay == null) return null;
    return relay.stats();
  }

  @override
  Future<void> requestKeyFrame() async {
    final relay = _relay;
    if (relay == null) return;
    await relay.requestKeyFrame();
  }
}

/// セッションの作成口。
///
/// オファーの事前検査 (H.264 の有無) をネイティブピア生成前に 1 回だけ行い、
/// 対応外オファーはピアを作らずに 406 で拒否する。
class WhipSessionFactoryImpl implements WhipSessionFactory {
  const WhipSessionFactoryImpl();

  @override
  Future<WhipSession> create(String offerSdp) async {
    final validated = validateWhipOffer(offerSdp);
    final peer = await WhipWebRtcPeer.create();
    return WhipSession.create(
      peer: peer,
      relayFactory: WhipWebRtcRelay.create,
      offerSdp: offerSdp,
      validatedOffer: validated,
    );
  }
}
