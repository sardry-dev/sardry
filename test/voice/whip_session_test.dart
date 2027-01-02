// WHIP セッション・SDP 解析・コーデック優先順位の単体テスト。

import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:sardry/features/voice/whip/whip_models.dart';
import 'package:sardry/features/voice/whip/whip_sdp.dart';
import 'package:sardry/features/voice/whip/whip_session.dart';
import 'package:sardry/features/voice/whip/whip_webrtc_bridge.dart';

const _offerH264AndAv1 = '''
v=0\r
o=- 0 0 IN IP4 127.0.0.1\r
s=-\r
t=0 0\r
m=video 9 UDP/TLS/RTP/SAVPF 96 97 98 99 100\r
a=mid:0\r
a=sendonly\r
a=rtpmap:96 H264/90000\r
a=rtpmap:97 rtx/90000\r
a=rtpmap:98 red/90000\r
a=rtpmap:99 ulpfec/90000\r
a=rtpmap:100 AV1/90000\r
m=audio 9 UDP/TLS/RTP/SAVPF 111 63\r
a=mid:1\r
a=sendonly\r
a=rtpmap:111 opus/48000/2\r
a=rtpmap:63 red/48000/2\r
''';

const _offerAv1Only = '''
v=0\r
m=video 9 UDP/TLS/RTP/SAVPF 45 46\r
a=mid:0\r
a=sendonly\r
a=rtpmap:45 AV1/90000\r
a=rtpmap:46 rtx/90000\r
''';

const _offerAudioOnly = '''
v=0\r
m=audio 9 UDP/TLS/RTP/SAVPF 111\r
a=mid:0\r
a=sendonly\r
a=rtpmap:111 opus/48000/2\r
''';

const _offerNoOpus = '''
v=0\r
m=video 9 UDP/TLS/RTP/SAVPF 96\r
a=mid:0\r
a=sendonly\r
a=rtpmap:96 H264/90000\r
m=audio 9 UDP/TLS/RTP/SAVPF 103 104\r
a=mid:1\r
a=sendonly\r
a=rtpmap:103 L16/48000/2\r
a=rtpmap:104 red/48000/2\r
''';

const _offerNoSupportedVideo = '''
v=0\r
m=video 9 UDP/TLS/RTP/SAVPF 98 99 102\r
a=mid:0\r
a=sendonly\r
a=rtpmap:98 red/90000\r
a=rtpmap:99 ulpfec/90000\r
a=rtpmap:102 VP8/90000\r
''';

List<WhipSdpMedia> _media(String kind, Map<String, String> codecs) => [
  WhipSdpMedia(kind: kind, payloadTypes: codecs.keys.toList(), codecs: codecs),
];

class _FakeReceiver extends RTCRtpReceiver {
  _FakeReceiver(this.kind, {this.receiverId = 'r'});

  final String kind;

  @override
  final String receiverId;

  @override
  MediaStreamTrack? get track => _FakeTrack(kind);

  @override
  RTCRtpParameters get parameters => RTCRtpParameters();

  @override
  Future<List<StatsReport>> getStats() async => const <StatsReport>[];
}

class _FakeTrack extends MediaStreamTrack {
  _FakeTrack(this._kind);

  final String _kind;

  @override
  String? get id => 'track-$_kind';

  @override
  String? get label => _kind;

  @override
  String? get kind => _kind;

  @override
  bool get enabled => true;

  @override
  set enabled(bool value) {}

  @override
  bool? get muted => false;

  @override
  Future<void> stop() async {}

  @override
  // ignore: deprecated_member_use_from_same_package
  Future<void> dispose() async {}
}

class _FakeRelay implements WhipRelayHandle {
  @override
  final String sourceId = 'whip-relay:fake';

  bool disposed = false;
  bool previewEnabled = false;
  int keyFrameRequests = 0;
  int previewSetCalls = 0;
  int statsCalls = 0;
  int frames = 120;
  int audioPackets = 900;
  final StreamController<WhipRelayEvent> _events =
      StreamController<WhipRelayEvent>.broadcast();

  void emit(WhipRelayEvent event) => _events.add(event);

  @override
  Stream<WhipRelayEvent> get events => _events.stream;

  @override
  Future<WhipRelayStats> stats() async {
    statsCalls++;
    return WhipRelayStats(
      frames: frames,
      keyFrames: 4,
      dropped: 2,
      audioPackets: audioPackets,
    );
  }

  @override
  Future<void> setPreviewEnabled(bool enabled) async {
    previewSetCalls++;
    previewEnabled = enabled;
  }

  @override
  Future<void> requestKeyFrame() async => keyFrameRequests++;

  @override
  Future<void> dispose() async {
    disposed = true;
    if (!_events.isClosed) await _events.close();
  }
}

class _FakePc implements RTCPeerConnection {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakePeer implements WhipPeer {
  final RTCPeerConnection _relayPeer = _FakePc();

  @override
  RTCPeerConnection get relayPeerConnection => _relayPeer;

  String answerSdp = 'ANSWER-SDP';
  String? remoteOffer;
  bool disposed = false;
  int disposeCalls = 0;
  bool answerRequested = false;
  Completer<void>? preferenceGate;
  Object? preferenceError;
  bool? preferenceAudioOpus;
  void Function()? onSetRemoteOffer;

  final StreamController<WhipConnectionState> _connectionStates =
      StreamController<WhipConnectionState>.broadcast();
  void Function(RTCTrackEvent event)? _onTrack;

  @override
  set onTrack(void Function(RTCTrackEvent event)? handler) =>
      _onTrack = handler;

  void fireTrack(String kind, RTCRtpReceiver receiver) {
    _onTrack?.call(
      RTCTrackEvent(
        receiver: receiver,
        streams: const <MediaStream>[],
        track: _FakeTrack(kind),
      ),
    );
  }

  void fireConnection(WhipConnectionState state) =>
      _connectionStates.add(state);

  @override
  Stream<WhipConnectionState> get connectionStates => _connectionStates.stream;

  @override
  Future<void> setRemoteOffer(String sdp) async {
    remoteOffer = sdp;
    onSetRemoteOffer?.call();
  }

  @override
  Future<void> applyReceiveCodecPreferences({
    required List<WhipSdpMedia> offerMedia,
    required WhipVideoCodec videoCodec,
    required bool audioOpus,
  }) async {
    if (preferenceGate != null) await preferenceGate!.future;
    if (preferenceError != null) throw preferenceError!;
    preferenceAudioOpus = audioOpus;
  }

  @override
  Future<String> createAnswer() async {
    answerRequested = true;
    return answerSdp;
  }

  @override
  String get id => 'fake-peer';

  @override
  Future<void> dispose() async {
    disposed = true;
    disposeCalls++;
    if (!_connectionStates.isClosed) await _connectionStates.close();
  }
}

class _Harness {
  _Harness({WhipRelayFactory? factory, this.extraRelays}) {
    peer = _FakePeer();
    calls = <({RTCRtpReceiver video, RTCRtpReceiver? audio})>[];
    relays = <_FakeRelay>[];
    relayFactory =
        factory ??
        (pc, video, {audio}) async {
          calls.add((video: video, audio: audio));
          final relay = _FakeRelay();
          relays.add(relay);
          return relay;
        };
  }

  late final _FakePeer peer;
  late final WhipRelayFactory relayFactory;
  late final List<({RTCRtpReceiver video, RTCRtpReceiver? audio})> calls;
  late final List<_FakeRelay> relays;
  final List<_FakeRelay>? extraRelays;

  _FakeRelay get latestRelay => (extraRelays != null && extraRelays!.isNotEmpty)
      ? extraRelays!.last
      : relays.single;

  Future<WhipSession> create(String offerSdp) => WhipSession.create(
    peer: peer,
    relayFactory: relayFactory,
    offerSdp: offerSdp,
    audioGrace: Duration.zero,
  );

  Future<void> deliverTracks({bool audio = true}) async {
    if (audio) {
      peer.fireTrack('audio', _FakeReceiver('audio', receiverId: 'ra'));
    }
    peer.fireTrack('video', _FakeReceiver('video', receiverId: 'rv'));
    await pumpEventQueue();
  }

  Future<void> connectAndStream({
    WhipVideoCodec codec = WhipVideoCodec.h264,
    bool audio = true,
  }) async {
    peer.fireConnection(WhipConnectionState.connected);
    await deliverTracks(audio: audio);
    latestRelay.emit(WhipRelayFirstKeyFrame(codec: codec));
    latestRelay.emit(const WhipRelayResolutionChanged(1920, 1080));
    await pumpEventQueue();
  }
}

void main() {
  group('SDP 解析とコーデック選択', () {
    test('オファーのメディア・符号・方向を読み、非映像や inactive・v= 欠落を除外する', () {
      final media = parseWhipSdpMedia(_offerH264AndAv1);
      expect(media, hasLength(2));
      expect(media.first.kind, 'video');
      expect(media.first.direction, 'sendonly');
      expect(media.first.codecName('96'), 'h264');
      expect(media.first.codecName('100'), 'av1');
      expect(media.last.codecName('111'), 'opus');

      // LF のみ・datachannel 混在でも映像だけ拾える。
      final withDataChannel = parseWhipSdpMedia(
        'v=0\nm=application 9 UDP/DTLS/SCTP webrtc-datachannel\n'
        'm=video 9 UDP/TLS/RTP/SAVPF 96\na=rtpmap:96 H264/90000\n',
      );
      expect(withDataChannel.map((m) => m.kind), ['video']);

      expect(parseWhipSdpMedia('m=video 9 UDP/TLS/RTP/SAVPF 96'), isEmpty);

      final inactive = parseWhipSdpMedia(
        'v=0\r\nm=video 9 UDP/TLS/RTP/SAVPF 96\r\n'
        'a=inactive\r\na=rtpmap:96 H264/90000\r\n',
      );
      expect(inactive.single.active, isFalse);
      expect(pickWhipVideoCodec(inactive), isNull);
    });

    test('H.264 と Opus の有無を判定する (AV1 のみは拒否)', () {
      expect(
        pickWhipVideoCodec(parseWhipSdpMedia(_offerH264AndAv1)),
        WhipVideoCodec.h264,
      );
      expect(pickWhipVideoCodec(parseWhipSdpMedia(_offerAv1Only)), isNull);
      expect(
        pickWhipVideoCodec(parseWhipSdpMedia(_offerNoSupportedVideo)),
        isNull,
      );
      expect(
        whipOfferHasOpus(
          parseWhipSdpMedia(_offerH264AndAv1).where((m) => m.kind == 'audio'),
        ),
        isTrue,
      );
      expect(
        whipOfferHasOpus(
          parseWhipSdpMedia(_offerNoOpus).where((m) => m.kind == 'audio'),
        ),
        isFalse,
      );
      expect(whipOfferHasOpus(const <WhipSdpMedia>[]), isFalse);
    });

    test('whipCodecPreferences はオファーと能力の積を優先順＋rtx に絞る', () {
      RTCRtpCodecCapability cap(String mimeType) =>
          RTCRtpCodecCapability(mimeType: mimeType, clockRate: 90000);

      final video = whipCodecPreferences(
        capabilities: [
          cap('video/VP8'),
          cap('video/H264'),
          cap('video/rtx'),
          cap('video/red'),
          cap('video/ulpfec'),
          cap('video/AV1'),
        ],
        media: _media('video', {
          '96': 'h264',
          '97': 'rtx',
          '98': 'red',
          '102': 'vp8',
        }),
        preferred: const ['h264'],
      );
      expect(video.map((c) => c.mimeType), ['video/H264', 'video/rtx']);

      // オファーに rtx が無ければ rtx も除外、積が空なら空。
      final noRtx = whipCodecPreferences(
        capabilities: [cap('video/H264'), cap('video/rtx'), cap('video/AV1')],
        media: _media('video', {'96': 'h264'}),
        preferred: const ['h264'],
      );
      expect(noRtx.map((c) => c.mimeType), ['video/H264']);
      expect(
        whipCodecPreferences(
          capabilities: [cap('video/VP8')],
          media: _media('video', {'96': 'h264'}),
          preferred: const ['h264'],
        ),
        isEmpty,
      );
    });
  });

  group('セッション作成とネゴシエーション', () {
    test('H.264 オファーを受理してアンサーを返し、接続待ちにする', () async {
      final h = _Harness();
      final session = await h.create(_offerH264AndAv1);
      expect(h.peer.remoteOffer, contains('m=video'));
      expect(h.peer.answerRequested, isTrue);
      expect(session.answerSdp, 'ANSWER-SDP');
      expect(session.currentState, isA<WhipStateConnecting>());
      expect(session.videoCodec, WhipVideoCodec.h264);
      expect(session.audioOpus, isTrue);
      expect(session.audioRelayEnabled, isFalse);
      expect(session.relaySourceId, isNull);
      expect(await session.stats(), isNull);
      await session.close();
      expect(h.peer.disposed, isTrue);
    });

    test('不正 SDP・映像なし・非 H.264 オファーは例外を投げてピアを破棄する', () async {
      for (final badSdp in ['', 'v=0\r\n', _offerAudioOnly]) {
        final h = _Harness();
        await expectLater(h.create(badSdp), throwsA(isA<WhipSdpException>()));
        expect(h.peer.disposed, isTrue);
        expect(h.calls, isEmpty);
      }

      for (final unsupported in [_offerAv1Only, _offerNoSupportedVideo]) {
        final h = _Harness();
        await expectLater(
          h.create(unsupported),
          throwsA(isA<WhipUnsupportedVideoCodecException>()),
        );
        expect(h.peer.disposed, isTrue);
        expect(h.calls, isEmpty);
      }

      // ファクトリの事前検査でもネイティブピアを作らずに拒否する。
      await expectLater(
        const WhipSessionFactoryImpl().create(_offerAv1Only),
        throwsA(isA<WhipUnsupportedVideoCodecException>()),
      );
    });

    test('音声に Opus が無い場合は映像だけで続ける', () async {
      final h = _Harness();
      final session = await h.create(_offerNoOpus);
      expect(session.audioOpus, isFalse);
      expect(h.peer.preferenceAudioOpus, isFalse);
      await h.connectAndStream(audio: false);
      expect(h.calls.single.audio, isNull);
      expect((session.currentState as WhipStateStreaming).hasAudio, isFalse);
      expect(session.audioRelayEnabled, isFalse);
      await session.close();
    });

    test('音声付きリレー作成に失敗しても映像だけで作り直す', () async {
      final extra = <_FakeRelay>[];
      final h = _Harness(
        extraRelays: extra,
        factory: (pc, video, {audio}) async {
          if (audio != null) throw Exception('audio relay unavailable');
          final relay = _FakeRelay();
          extra.add(relay);
          return relay;
        },
      );
      final session = await h.create(_offerH264AndAv1);
      await h.connectAndStream();
      expect(extra, hasLength(1));
      expect(session.audioRelayEnabled, isFalse);
      final streaming = session.currentState as WhipStateStreaming;
      expect(streaming.hasAudio, isFalse);
      expect(streaming.codec, WhipVideoCodec.h264);
      await session.close();
    });

    test('setRemoteOffer 中の onTrack を拾い、ネゴシエーション失敗時は進行中リレーも破棄する', () async {
      final ok = _Harness();
      ok.peer.onSetRemoteOffer = () {
        ok.peer.fireTrack('audio', _FakeReceiver('audio', receiverId: 'ra'));
        ok.peer.fireTrack('video', _FakeReceiver('video', receiverId: 'rv'));
      };
      final session = await ok.create(_offerH264AndAv1);
      await pumpEventQueue();
      expect(ok.calls.single.audio, isNotNull);
      expect(session.relaySourceId, 'whip-relay:fake');
      await session.close();

      // 失敗ケース: 進行中リレーの完了後に必ず dispose される。
      final gate = Completer<void>();
      final relayStarted = Completer<void>();
      final relayCompleter = Completer<WhipRelayHandle>();
      final fail = _Harness(
        factory: (pc, video, {audio}) {
          if (!relayStarted.isCompleted) relayStarted.complete();
          return relayCompleter.future;
        },
      );
      fail.peer.preferenceGate = gate;
      fail.peer.preferenceError = StateError('codec preference failed');
      fail.peer.onSetRemoteOffer = () {
        fail.peer.fireTrack('video', _FakeReceiver('video', receiverId: 'rv'));
      };

      final createFuture = fail.create(_offerH264AndAv1);
      await relayStarted.future;
      gate.complete();
      await expectLater(createFuture, throwsA(isA<StateError>()));
      expect(fail.peer.disposed, isTrue);

      final relay = _FakeRelay();
      relayCompleter.complete(relay);
      await pumpEventQueue();
      expect(relay.disposed, isTrue);
    });

    test('リレー作成に失敗すると setupFailed で終了しピアを破棄する', () async {
      final h = _Harness(
        factory: (pc, video, {audio}) async =>
            throw Exception('relay not supported'),
      );
      final session = await h.create(_offerH264AndAv1);
      await h.deliverTracks();
      expect(session.endReason, WhipEndReason.setupFailed);
      expect(session.currentState, isA<WhipStateEnded>());
      await expectLater(session.done, completes);
      expect(h.peer.disposed, isTrue);
    });
  });

  group('リレーと状態遷移', () {
    test('トラック到着でリレーとプレビュー情報を公開し、最初のキーフレームと解像度変化を反映する', () async {
      final h = _Harness();
      final session = await h.create(_offerH264AndAv1);
      final states = <WhipState>[];
      final previews = <WhipPreviewSource?>[];
      session.states.listen(states.add);
      session.previewSourceChanges.listen(previews.add);

      // 音声トラックだけではリレーを作らない。
      h.peer.fireTrack('audio', _FakeReceiver('audio', receiverId: 'ra'));
      await pumpEventQueue();
      expect(h.calls, isEmpty);

      // プレビュー希望値はリレー作成前でも保存され、作成後に適用される。
      await session.setPreviewEnabled(true);
      await h.connectAndStream();

      expect(h.calls.single.audio, isNotNull);
      expect(session.previewSource?.trackId, 'track-video');
      expect(previews, [isA<WhipPreviewSource>()]);
      expect(h.latestRelay.previewEnabled, isTrue);
      expect(h.latestRelay.previewSetCalls, 1);

      final streaming = session.currentState as WhipStateStreaming;
      expect(streaming.width, 1920);
      expect(streaming.height, 1080);
      expect(streaming.codec, WhipVideoCodec.h264);
      expect(streaming.hasAudio, isTrue);
      expect(states.map((s) => s.runtimeType).toList(), [
        WhipStateConnected,
        WhipStateStreaming,
        WhipStateStreaming,
      ]);

      await session.setPreviewEnabled(false);
      expect(h.latestRelay.previewEnabled, isFalse);
      expect(h.latestRelay.previewSetCalls, 2);
      await session.close();
    });

    test('キーフレームが接続より早いと接続完了まで配信中にしない', () async {
      final h = _Harness();
      final session = await h.create(_offerH264AndAv1);
      final states = <WhipState>[];
      session.states.listen(states.add);
      await h.deliverTracks();
      h.relays.single.emit(
        const WhipRelayFirstKeyFrame(codec: WhipVideoCodec.h264),
      );
      expect(session.currentState, isA<WhipStateConnecting>());

      h.peer.fireConnection(WhipConnectionState.connected);
      await pumpEventQueue();
      expect(session.currentState, isA<WhipStateStreaming>());
      expect(states, [isA<WhipStateStreaming>()]);
      await session.close();
    });

    test('終了イベント (failed / closed / relayEnded / 非対応コーデック) を正しく変換する', () async {
      final failed = _Harness();
      final s1 = await failed.create(_offerH264AndAv1);
      failed.peer.fireConnection(WhipConnectionState.failed);
      await pumpEventQueue();
      expect(s1.endReason, WhipEndReason.connectionFailed);
      await expectLater(s1.done, completes);

      final closed = _Harness();
      final s2 = await closed.create(_offerH264AndAv1);
      closed.peer.fireConnection(WhipConnectionState.closed);
      await pumpEventQueue();
      expect(s2.endReason, WhipEndReason.clientClosed);

      final relayEnded = _Harness();
      final s3 = await relayEnded.create(_offerH264AndAv1);
      await relayEnded.connectAndStream();
      relayEnded.relays.single.emit(const WhipRelayEnded());
      await pumpEventQueue();
      expect(s3.endReason, WhipEndReason.clientClosed);
      expect(relayEnded.peer.disposed, isTrue);

      final badCodec = _Harness();
      final s4 = await badCodec.create(_offerH264AndAv1);
      await badCodec.deliverTracks();
      badCodec.relays.single.emit(
        const WhipRelayFirstKeyFrame(reportedCodec: 'AV1'),
      );
      await pumpEventQueue();
      expect(s4.endReason, WhipEndReason.unsupportedVideoCodec);
      expect(s4.currentState, isA<WhipStateEnded>());
      await s4.close();
    });

    test('close は冪等で、_end との競合でもピアを 1 回だけ破棄し理由を上書きしない', () async {
      final h1 = _Harness();
      final s1 = await h1.create(_offerH264AndAv1);
      await h1.connectAndStream();
      await Future.wait([s1.close(), s1.close()]);
      expect(h1.relays.single.disposed, isTrue);
      expect(h1.peer.disposeCalls, 1);
      expect(s1.endReason, WhipEndReason.stopped);
      await expectLater(s1.done, completes);

      final h2 = _Harness();
      final s2 = await h2.create(_offerH264AndAv1);
      final statesDone = Completer<void>();
      s2.states.listen((_) {}, onDone: statesDone.complete);
      h2.peer.fireConnection(WhipConnectionState.failed);
      await statesDone.future;
      await Future.wait([s2.close(), s2.close()]);
      expect(s2.endReason, WhipEndReason.connectionFailed);
      expect(h2.peer.disposeCalls, 1);
    });
  });

  group('切断・無通信タイムアウト (fakeAsync)', () {
    test('disconnected がタイムアウト継続すると inactive、途中で復旧すると解除する', () {
      fakeAsync((async) {
        final h = _Harness();
        late WhipSession session;
        h.create(_offerH264AndAv1).then((s) => session = s);
        async.flushMicrotasks();

        h.peer.fireConnection(WhipConnectionState.connected);
        async.flushMicrotasks();
        h.peer.fireConnection(WhipConnectionState.disconnected);
        async.flushMicrotasks();

        // タイムアウト前に connected へ戻れば終了しない。
        async.elapse(kWhipDisconnectedTimeout - const Duration(seconds: 1));
        expect(session.endReason, isNull);
        h.peer.fireConnection(WhipConnectionState.connected);
        async.flushMicrotasks();
        async.elapse(kWhipDisconnectedTimeout);
        expect(session.endReason, isNull);

        // completed でも解除される。
        h.peer.fireConnection(WhipConnectionState.disconnected);
        async.elapse(const Duration(seconds: 30));
        h.peer.fireConnection(WhipConnectionState.completed);
        async.elapse(kWhipDisconnectedTimeout);
        expect(session.endReason, isNull);

        // 復旧しないままタイムアウトすると inactive で終了する。
        h.peer.fireConnection(WhipConnectionState.disconnected);
        async.elapse(kWhipDisconnectedTimeout);
        expect(session.endReason, WhipEndReason.inactive);
        expect(session.currentState, isA<WhipStateEnded>());
      });
    });

    test('配信中のフレーム・音声が増えないと inactive、増加中は継続し close で監視停止する', () async {
      late _Harness h2;
      late WhipSession s2;
      final fa = FakeAsync();
      fa.run((async) {
        final h1 = _Harness();
        late WhipSession s1;
        h1.create(_offerH264AndAv1).then((s) => s1 = s);
        async.flushMicrotasks();
        h1.peer.fireConnection(WhipConnectionState.connected);
        h1.peer.fireTrack('audio', _FakeReceiver('audio', receiverId: 'ra'));
        h1.peer.fireTrack('video', _FakeReceiver('video', receiverId: 'rv'));
        async.flushMicrotasks();
        h1.relays.single.emit(
          const WhipRelayFirstKeyFrame(codec: WhipVideoCodec.h264),
        );
        async.flushMicrotasks();
        expect(s1.currentState, isA<WhipStateStreaming>());

        // 音声パケットが増え続けていれば終了しない。
        for (var i = 0; i < 8; i++) {
          async.elapse(kWhipInactivityPollInterval);
          h1.relays.single.audioPackets += 1;
        }
        expect(s1.endReason, isNull);

        // close 後はポーリングタイマーが止まり stats() が増えない。
        s1.close();
        async.flushMicrotasks();
        final callsAfterClose = h1.relays.single.statsCalls;
        async.elapse(kWhipInactivityTimeout * 2);
        expect(h1.relays.single.statsCalls, callsAfterClose);

        // 何も増えない状態がタイムアウトまで続くと inactive で終了する。
        h2 = _Harness();
        h2.create(_offerH264AndAv1).then((s) => s2 = s);
        async.flushMicrotasks();
        h2.peer.fireConnection(WhipConnectionState.connected);
        h2.peer.fireTrack('video', _FakeReceiver('video', receiverId: 'rv'));
        async.flushMicrotasks();
        h2.relays.single.emit(
          const WhipRelayFirstKeyFrame(codec: WhipVideoCodec.h264),
        );
        async.flushMicrotasks();

        async.elapse(kWhipInactivityTimeout);
        async.flushMicrotasks();
        expect(s2.endReason, WhipEndReason.inactive);
      });
      // StreamSubscription.cancel() の root-zone マイクロタスクと fakeAsync 側の後続を流す。
      await pumpEventQueue();
      fa.flushMicrotasks();
      await pumpEventQueue();
      expect(h2.relays.single.disposed, isTrue);
      expect(h2.peer.disposed, isTrue);
    });
  });
}
