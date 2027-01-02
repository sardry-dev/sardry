// flutter-webrtc のピア接続・エンコード済みリレーに対する WHIP 用ラッパ。
//
// トリクル ICE には対応しないため、ICE 候補の収集完了まで待ってから
// SDP アンサーを返す (タイムアウト 2 秒)。

import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../../../core/logging.dart';
import 'whip_models.dart';
import 'whip_sdp.dart';

/// ICE 候補集めのタイムアウト (トリクル ICE 非対応のため待ち切る)。
const Duration _kWhipIceGatheringTimeout = Duration(seconds: 2);

/// ローカルホスト専用のピア接続設定 (ICE サーバーなし、max-bundle)。
const Map<String, dynamic> _kWhipPeerConfiguration = <String, dynamic>{
  'iceServers': <dynamic>[],
  'sdpSemantics': 'unified-plan',
  'bundlePolicy': 'max-bundle',
};

/// 受信側のコーデック優先順位を作る。
///
/// 提示済みでないペイロードタイプは `setCodecPreferences` が拒否するため、
/// オファーのペイロードタイプと受信側の能力の積だけを使う。
/// 優先は `[preferred]` の順、次に `rtx` (H.264 の再送拡張)。
List<RTCRtpCodecCapability> whipCodecPreferences({
  required List<RTCRtpCodecCapability> capabilities,
  required List<WhipSdpMedia> media,
  required List<String> preferred,
}) {
  final offered = <String>{};
  for (final m in media) {
    offered.addAll(m.codecs.values);
  }
  bool matches(String mimeType, String name) =>
      mimeType.toLowerCase().endsWith('/$name');
  bool allowed(String mimeType) {
    for (final name in preferred) {
      if (matches(mimeType, name)) return true;
    }
    return matches(mimeType, 'rtx') && offered.contains('rtx');
  }

  final filtered = capabilities
      .where((codec) => allowed(codec.mimeType))
      .toList();
  int rank(String mimeType) {
    final index = preferred.indexWhere((name) => matches(mimeType, name));
    return index < 0 ? preferred.length : index;
  }

  filtered.sort((a, b) => rank(a.mimeType).compareTo(rank(b.mimeType)));
  return filtered;
}

/// ICE サーバーなし、max-bundle のピア接続インターフェース (テスト差し替え用)。
abstract interface class WhipPeer {
  /// OBS のオファーをリモート description に設定する。
  Future<void> setRemoteOffer(String sdp);

  /// トラックの到着 (映像と音声の受信側をここで受け取る)。
  set onTrack(void Function(RTCTrackEvent event)? handler);

  /// 受信側のコーデック優先順位を適用する (H.264、Opus)。
  ///
  /// 映像の対応コーデックが無い場合は [WhipUnsupportedVideoCodecException] を投げる。
  Future<void> applyReceiveCodecPreferences({
    required List<WhipSdpMedia> offerMedia,
    required WhipVideoCodec videoCodec,
    required bool audioOpus,
  });

  /// SDP アンサーを作る (ICE 候補が集まり終わるまで待つ)。
  Future<String> createAnswer();

  /// 接続状態の変化。
  Stream<WhipConnectionState> get connectionStates;

  /// リレーを作る相手が使うネイティブピア接続。
  RTCPeerConnection get relayPeerConnection;

  /// ログ用のピア接続識別子。
  String get id;

  /// 後片付け。二重に呼んでも例外は投げない。
  Future<void> dispose();
}

/// flutter_webrtc のピア接続ラッパ。
class WhipWebRtcPeer implements WhipPeer {
  WhipWebRtcPeer(this._pc) : id = 'whip-peer-${_peerCounter++}';

  static Future<WhipWebRtcPeer> create() async {
    final pc = await createPeerConnection(
      Map<String, dynamic>.from(_kWhipPeerConfiguration),
    );
    return WhipWebRtcPeer(pc);
  }

  static int _peerCounter = 0;

  final RTCPeerConnection _pc;

  @override
  final String id;

  @override
  RTCPeerConnection get relayPeerConnection => _pc;

  @override
  set onTrack(void Function(RTCTrackEvent event)? handler) {
    _pc.onTrack = handler;
  }

  @override
  Future<void> setRemoteOffer(String sdp) =>
      _pc.setRemoteDescription(RTCSessionDescription(sdp, 'offer'));

  @override
  Future<void> applyReceiveCodecPreferences({
    required List<WhipSdpMedia> offerMedia,
    required WhipVideoCodec videoCodec,
    required bool audioOpus,
  }) async {
    final videoMedia = offerMedia.where((m) => m.kind == 'video').toList();
    final audioMedia = offerMedia.where((m) => m.kind == 'audio').toList();
    final transceivers = await _pc.getTransceivers();
    var videoApplied = false;
    RTCRtpCapabilities? videoCaps;
    RTCRtpCapabilities? audioCaps;
    for (final transceiver in transceivers) {
      final kind = transceiver.receiver.track?.kind;
      if (kind == 'video') {
        videoCaps ??= await getRtpReceiverCapabilities('video');
        final codecs = whipCodecPreferences(
          capabilities: videoCaps.codecs ?? const <RTCRtpCodecCapability>[],
          media: videoMedia,
          preferred: [videoCodec.name],
        );
        if (codecs.isEmpty) {
          throw WhipUnsupportedVideoCodecException();
        }
        await transceiver.setCodecPreferences(codecs);
        videoApplied = true;
      } else if (kind == 'audio') {
        audioCaps ??= await getRtpReceiverCapabilities('audio');
        final codecs = whipCodecPreferences(
          capabilities: audioCaps.codecs ?? const <RTCRtpCodecCapability>[],
          media: audioMedia,
          preferred: const ['opus'],
        );
        if (codecs.isEmpty) {
          log('voice').warning('WHIP: 音声の優先コーデックを設定できません');
          continue;
        }
        await transceiver.setCodecPreferences(codecs);
      }
    }
    if (!videoApplied) {
      throw WhipSdpException('映像のトランシーバーがありません');
    }
    if (audioOpus &&
        !transceivers.any((t) => t.receiver.track?.kind == 'audio')) {
      log('voice').fine('WHIP: 音声のトランシーバーがないため音声なしで続けます');
    }
  }

  @override
  Future<String> createAnswer() async {
    final answer = await _pc.createAnswer();
    await _pc.setLocalDescription(answer);
    await _waitForIceGathering();
    final local = await _pc.getLocalDescription();
    return local?.sdp ?? answer.sdp ?? '';
  }

  @override
  Stream<WhipConnectionState> get connectionStates {
    final controller = StreamController<WhipConnectionState>();
    _pc.onIceConnectionState = (state) {
      if (controller.isClosed) return;
      final mapped = _mapState(state);
      if (mapped != null) controller.add(mapped);
    };
    controller.onCancel = () {
      _pc.onIceConnectionState = null;
    };
    return controller.stream;
  }

  WhipConnectionState? _mapState(RTCIceConnectionState state) =>
      switch (state) {
        RTCIceConnectionState.RTCIceConnectionStateNew ||
        RTCIceConnectionState.RTCIceConnectionStateCount => null,
        RTCIceConnectionState.RTCIceConnectionStateChecking =>
          WhipConnectionState.connecting,
        RTCIceConnectionState.RTCIceConnectionStateConnected =>
          WhipConnectionState.connected,
        RTCIceConnectionState.RTCIceConnectionStateCompleted =>
          WhipConnectionState.completed,
        RTCIceConnectionState.RTCIceConnectionStateDisconnected =>
          WhipConnectionState.disconnected,
        RTCIceConnectionState.RTCIceConnectionStateFailed =>
          WhipConnectionState.failed,
        RTCIceConnectionState.RTCIceConnectionStateClosed =>
          WhipConnectionState.closed,
      };

  Future<void> _waitForIceGathering() async {
    if (_pc.iceGatheringState ==
        RTCIceGatheringState.RTCIceGatheringStateComplete) {
      return;
    }
    final completer = Completer<void>();
    void listener(RTCIceGatheringState state) {
      if (state == RTCIceGatheringState.RTCIceGatheringStateComplete &&
          !completer.isCompleted) {
        completer.complete();
      }
    }

    _pc.onIceGatheringState = listener;
    final timer = Timer(_kWhipIceGatheringTimeout, () {
      if (!completer.isCompleted) {
        log('voice').warning('WHIP の ICE 候補集めがタイムアウトしました');
        completer.complete();
      }
    });
    try {
      await completer.future;
    } finally {
      timer.cancel();
      _pc.onIceGatheringState = null;
    }
  }

  @override
  Future<void> dispose() async {
    try {
      await _pc.close();
    } on Object catch (e) {
      log('voice').fine('WHIP ピア接続の close に失敗しました', e);
    }
    try {
      await _pc.dispose();
    } on Object catch (e) {
      log('voice').fine('WHIP ピア接続の dispose に失敗しました', e);
    }
  }
}

/// エンコード済みリレーのインターフェース (テスト差し替え用)。
abstract interface class WhipRelayHandle {
  /// リレーをローカルトラックへ作るためのソース ID。
  String get sourceId;

  /// リレーのイベント。
  Stream<WhipRelayEvent> get events;

  /// 統計。
  Future<WhipRelayStats> stats();

  /// レシーバーのデコードによるプレビューを有効/無効にする。
  Future<void> setPreviewEnabled(bool enabled);

  /// 送信側にキーフレームを求める (OBS は PLI を無視するため参考程度)。
  Future<void> requestKeyFrame();

  /// リレーを破棄する。二重に呼んでも例外は投げない。
  Future<void> dispose();
}

/// リレー生成関数。[video] は必須、[audio] はオファーに Opus があり
/// 音声トラックが届いたときだけ入る。
typedef WhipRelayFactory = Future<WhipRelayHandle> Function(
  RTCPeerConnection pc,
  RTCRtpReceiver video, {
  RTCRtpReceiver? audio,
});

/// flutter-webrtc の `EncodedRelay` ラッパ。
class WhipWebRtcRelay implements WhipRelayHandle {
  WhipWebRtcRelay(this._relay) {
    _subscription = _relay.events.listen((event) {
      if (_controller.isClosed) return;
      _controller.add(_mapEvent(event));
    });
  }

  static Future<WhipWebRtcRelay> create(
    RTCPeerConnection pc,
    RTCRtpReceiver video, {
    RTCRtpReceiver? audio,
  }) async {
    final relay = await EncodedRelay.create(pc, video, audioReceiver: audio);
    return WhipWebRtcRelay(relay);
  }

  /// リレーがこのビルドで使えるか (対応環境の判定に使う)。
  static Future<bool> isSupported() => EncodedRelay.isSupported();

  final EncodedRelay _relay;
  final StreamController<WhipRelayEvent> _controller =
      StreamController<WhipRelayEvent>.broadcast();
  StreamSubscription<EncodedRelayEvent>? _subscription;
  bool _disposed = false;

  WhipRelayEvent _mapEvent(EncodedRelayEvent event) => switch (event) {
    EncodedRelayFirstKeyFrame() => WhipRelayFirstKeyFrame(
      codec: WhipVideoCodec.fromName(event.codec),
      reportedCodec: event.codec,
    ),
    EncodedRelayResolutionChanged() => WhipRelayResolutionChanged(
      event.width,
      event.height,
    ),
    EncodedRelayEnded() => const WhipRelayEnded(),
  };

  @override
  String get sourceId => _relay.displaySourceId;

  @override
  Stream<WhipRelayEvent> get events => _controller.stream;

  @override
  Future<WhipRelayStats> stats() async {
    final stats = await _relay.getStats();
    return WhipRelayStats(
      frames: stats.frames,
      keyFrames: stats.keyFrames,
      dropped: stats.dropped,
      audioPackets: stats.audioPackets,
    );
  }

  @override
  Future<void> setPreviewEnabled(bool enabled) =>
      _relay.setPreviewEnabled(enabled);

  @override
  Future<void> requestKeyFrame() => _relay.requestKeyFrame();

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    try {
      await _subscription?.cancel();
      _subscription = null;
      await _relay.dispose();
    } finally {
      if (!_controller.isClosed) await _controller.close();
    }
  }
}
