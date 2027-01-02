// 参加者ビルダー（VoiceParticipantBuilder.build）の状態合成の単体テスト。

import 'dart:collection';

import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:matrix/matrix.dart';
import 'package:sardry/features/voice/controller/voice_participant_builder.dart';
import 'package:sardry/features/voice/rtc/call_membership.dart';
import 'package:sardry/features/voice/voice_models.dart';

const _me = '@me:example.org';
const _myDevice = 'DEV0';
const _alice = '@alice:example.org';
const _aliceDevice = 'DEV1';
const _deafenedAttribute = 'sardry.deafened';

class _FakeUser extends Fake implements User {
  _FakeUser(this._displayName);

  final String _displayName;

  @override
  String calcDisplayname({
    bool? formatLocalpart,
    bool? mxidLocalPartFallback,
    MatrixLocalizations i18n = const MatrixDefaultLocalizations(),
  }) => _displayName;

  @override
  Uri? get avatarUrl => null;
}

class _FakeMatrixRoom extends Fake implements Room {
  @override
  User unsafeGetUserFromMemoryOrFallback(UserId userId) =>
      _FakeUser(userId.value);
}

class _FakeLocalParticipant extends Fake implements lk.LocalParticipant {
  @override
  bool get isSpeaking => false;

  @override
  lk.ConnectionQuality get connectionQuality => lk.ConnectionQuality.good;
}

class _FakeRemoteParticipant extends Fake implements lk.RemoteParticipant {
  _FakeRemoteParticipant({
    required this.identity,
    this.isMuted = false,
    Map<String, String> attributes = const {},
    List<lk.RemoteTrackPublication<lk.RemoteAudioTrack>>
        audioTrackPublications =
        const [],
    List<lk.RemoteTrackPublication<lk.RemoteVideoTrack>>
        videoTrackPublications =
        const [],
  }) : attributes = UnmodifiableMapView(attributes),
       audioTrackPublications = List.unmodifiable(audioTrackPublications),
       videoTrackPublications = List.unmodifiable(videoTrackPublications);

  @override
  final String identity;

  @override
  bool get isSpeaking => false;

  @override
  final bool isMuted;

  @override
  final UnmodifiableMapView<String, String> attributes;

  @override
  final List<lk.RemoteTrackPublication<lk.RemoteAudioTrack>>
  audioTrackPublications;

  @override
  final List<lk.RemoteTrackPublication<lk.RemoteVideoTrack>>
  videoTrackPublications;

  @override
  lk.ConnectionQuality get connectionQuality => lk.ConnectionQuality.good;
}

class _FakeRemoteVideoPublication extends Fake
    implements lk.RemoteTrackPublication<lk.RemoteVideoTrack> {
  _FakeRemoteVideoPublication({required this.source, this.track});

  @override
  final lk.TrackSource source;

  @override
  bool get muted => false;

  @override
  final lk.RemoteVideoTrack? track;
}

class _FakeRemoteVideoTrack extends Fake implements lk.RemoteVideoTrack {
  _FakeRemoteVideoTrack(this.sid);

  @override
  final String? sid;
}

class _FakeRemoteAudioPublication extends Fake
    implements lk.RemoteTrackPublication<lk.RemoteAudioTrack> {
  _FakeRemoteAudioPublication({
    this.source = lk.TrackSource.microphone,
    this.name = 'microphone',
    this.muted = false,
  });

  @override
  final lk.TrackSource source;

  @override
  final String name;

  @override
  final bool muted;

  @override
  lk.RemoteAudioTrack? get track => null;
}

class _FakeLocalVideoTrack extends Fake implements lk.LocalVideoTrack {
  _FakeLocalVideoTrack(this.sid);

  @override
  final String? sid;
}

class _FakeLkRoom extends Fake implements lk.Room {
  _FakeLkRoom({
    Map<String, lk.RemoteParticipant> remoteParticipants = const {},
    this.localParticipant,
  }) : remoteParticipants = UnmodifiableMapView(remoteParticipants);

  @override
  final UnmodifiableMapView<String, lk.RemoteParticipant> remoteParticipants;

  @override
  final lk.LocalParticipant? localParticipant;
}

RtcCallMembership _membership({
  String userId = _alice,
  String deviceId = _aliceDevice,
  bool isMuted = false,
  bool isDeafened = false,
  bool isStreaming = false,
}) => RtcCallMembership(
  kind: RtcMembershipKind.session,
  userId: userId,
  deviceId: deviceId,
  application: kCallApplication,
  callId: '',
  eventTs: 1,
  content: const {},
  isMuted: isMuted,
  isDeafened: isDeafened,
  isStreaming: isStreaming,
);

VoiceParticipantBuildInput _input({
  List<RtcCallMembership> memberships = const [],
  List<lk.Room> lkRooms = const [],
  lk.Room? primaryLkRoom,
  lk.LocalVideoTrack? localCameraTrack,
  String? localCameraPublicationSid,
  String? localCameraStreamId,
  lk.LocalVideoTrack? localScreenShareTrack,
  String? localScreenSharePublicationSid,
  String? localScreenShareStreamId,
  bool selfMuted = false,
  bool deafened = false,
  VoiceCameraFacing? cameraFacing = VoiceCameraFacing.front,
  bool Function(String streamId)? isStreamAudioMuted,
  double Function(String streamId)? streamAudioVolumeOrDefault,
}) => VoiceParticipantBuildInput(
  room: _FakeMatrixRoom(),
  lkRooms: lkRooms,
  primaryLkRoom: primaryLkRoom,
  memberships: memberships,
  ownUserId: _me,
  ownDeviceId: _myDevice,
  selfMuted: selfMuted,
  deafened: deafened,
  transmitting: false,
  lastLevelDb: -100,
  vadThresholdDb: -40,
  cameraFacing: cameraFacing,
  localCameraTrack: localCameraTrack,
  localCameraPublicationSid: localCameraPublicationSid,
  localCameraStreamId: localCameraStreamId,
  localScreenShareTrack: localScreenShareTrack,
  localScreenSharePublicationSid: localScreenSharePublicationSid,
  localScreenShareStreamId: localScreenShareStreamId,
  participantVolume: (_) => null,
  effectiveNoiseSuppression: (_) => false,
  isStreamAudioMuted: isStreamAudioMuted ?? (_) => false,
  streamAudioVolumeOrDefault:
      streamAudioVolumeOrDefault ?? (_) => kDefaultParticipantVolume,
  deafenedAttributeValue: _deafenedAttribute,
);

VoiceParticipant _participant(
  VoiceParticipantBuildOutput output,
  String userId,
  String deviceId,
) => output.participants.singleWhere(
  (p) => p.userId == userId && p.deviceId == deviceId,
);

void main() {
  const builder = VoiceParticipantBuilder();

  group('リモート参加者の状態', () {
    test('LiveKit のリモート参加者がいない場合はメンバーシップの状態を使う', () {
      final output = builder.build(
        _input(
          memberships: [
            _membership(isMuted: true, isDeafened: true, isStreaming: true),
          ],
        ),
      );

      final alice = _participant(output, _alice, _aliceDevice);
      expect(alice.isMuted, isTrue);
      expect(alice.isDeafened, isTrue);
      expect(alice.isStreaming, isTrue);
    });

    test('LiveKit のリモート参加者がいれば isMuted は LiveKit の状態を優先する', () {
      final remote = _FakeRemoteParticipant(
        identity: '$_alice:$_aliceDevice',
        isMuted: false,
        audioTrackPublications: [_FakeRemoteAudioPublication(muted: false)],
      );
      final lkRoom = _FakeLkRoom(remoteParticipants: {remote.identity: remote});
      final output = builder.build(
        _input(
          memberships: [_membership(isMuted: true)],
          lkRooms: [lkRoom],
          primaryLkRoom: lkRoom,
        ),
      );

      final alice = _participant(output, _alice, _aliceDevice);
      expect(alice.isMuted, isFalse);
    });

    test('LiveKit の isMuted が true ならメンバーシップが false でも true になる', () {
      final remote = _FakeRemoteParticipant(
        identity: '$_alice:$_aliceDevice',
        isMuted: true,
        audioTrackPublications: [_FakeRemoteAudioPublication(muted: true)],
      );
      final lkRoom = _FakeLkRoom(remoteParticipants: {remote.identity: remote});
      final output = builder.build(
        _input(
          memberships: [_membership(isMuted: false)],
          lkRooms: [lkRoom],
          primaryLkRoom: lkRoom,
        ),
      );

      final alice = _participant(output, _alice, _aliceDevice);
      expect(alice.isMuted, isTrue);
    });

    test('LiveKit に映像トラックがあれば isStreaming は true になる', () {
      final track = _FakeRemoteVideoTrack('TR_camera');
      final remote = _FakeRemoteParticipant(
        identity: '$_alice:$_aliceDevice',
        videoTrackPublications: [
          _FakeRemoteVideoPublication(
            source: lk.TrackSource.camera,
            track: track,
          ),
        ],
      );
      final lkRoom = _FakeLkRoom(remoteParticipants: {remote.identity: remote});
      final output = builder.build(
        _input(
          memberships: [_membership(isStreaming: false)],
          lkRooms: [lkRoom],
          primaryLkRoom: lkRoom,
        ),
      );

      final alice = _participant(output, _alice, _aliceDevice);
      expect(alice.isStreaming, isTrue);
    });

    test('LiveKit に映像トラックがなければメンバーシップが true でも isStreaming は false になる', () {
      final remote = _FakeRemoteParticipant(identity: '$_alice:$_aliceDevice');
      final lkRoom = _FakeLkRoom(remoteParticipants: {remote.identity: remote});
      final output = builder.build(
        _input(
          memberships: [_membership(isStreaming: true)],
          lkRooms: [lkRoom],
          primaryLkRoom: lkRoom,
        ),
      );

      final alice = _participant(output, _alice, _aliceDevice);
      expect(alice.isStreaming, isFalse);
    });

    test('isDeafened は LiveKit 属性とメンバーシップの OR になる', () {
      final cases = [
        (attribute: 'true', membership: false, expected: true),
        (attribute: 'false', membership: true, expected: true),
        (attribute: 'false', membership: false, expected: false),
      ];
      for (final c in cases) {
        final remote = _FakeRemoteParticipant(
          identity: '$_alice:$_aliceDevice',
          attributes: {_deafenedAttribute: c.attribute},
        );
        final lkRoom = _FakeLkRoom(
          remoteParticipants: {remote.identity: remote},
        );
        final output = builder.build(
          _input(
            memberships: [_membership(isDeafened: c.membership)],
            lkRooms: [lkRoom],
            primaryLkRoom: lkRoom,
          ),
        );

        final alice = _participant(output, _alice, _aliceDevice);
        expect(
          alice.isDeafened,
          c.expected,
          reason: 'attribute=${c.attribute} membership=${c.membership}',
        );
      }
    });
  });

  group('ローカル参加者の isStreaming', () {
    test('ローカル配信が無ければ false になる', () {
      final output = builder.build(
        _input(
          primaryLkRoom: _FakeLkRoom(localParticipant: _FakeLocalParticipant()),
        ),
      );

      final local = _participant(output, _me, _myDevice);
      expect(local.isLocal, isTrue);
      expect(local.isStreaming, isFalse);
    });

    test('ローカル画面共有のトラックと ID があれば true になる', () {
      final output = builder.build(
        _input(
          primaryLkRoom: _FakeLkRoom(localParticipant: _FakeLocalParticipant()),
          localScreenShareTrack: _FakeLocalVideoTrack('TR_ss'),
          localScreenSharePublicationSid: 'TR_ss',
          localScreenShareStreamId: '$_me|$_myDevice|screenShare',
        ),
      );

      final local = _participant(output, _me, _myDevice);
      expect(local.isStreaming, isTrue);
    });

    test('ローカルカメラのトラックと ID があれば true になる', () {
      final output = builder.build(
        _input(
          primaryLkRoom: _FakeLkRoom(localParticipant: _FakeLocalParticipant()),
          localCameraTrack: _FakeLocalVideoTrack('TR_cam'),
          localCameraPublicationSid: 'TR_cam',
          localCameraStreamId: '$_me|$_myDevice|camera',
        ),
      );

      final local = _participant(output, _me, _myDevice);
      expect(local.isStreaming, isTrue);
    });

    test('トラックと ID の両方が揃わなければ false になる', () {
      final output = builder.build(
        _input(
          primaryLkRoom: _FakeLkRoom(localParticipant: _FakeLocalParticipant()),
          localScreenShareTrack: _FakeLocalVideoTrack('TR_ss'),
          localScreenShareStreamId: null,
          localCameraTrack: null,
          localCameraStreamId: '$_me|$_myDevice|camera',
        ),
      );

      final local = _participant(output, _me, _myDevice);
      expect(local.isStreaming, isFalse);
    });

    test('ローカルデスクトップカメラは cameraFacing が null になる', () {
      final output = builder.build(
        _input(
          primaryLkRoom: _FakeLkRoom(localParticipant: _FakeLocalParticipant()),
          localCameraTrack: _FakeLocalVideoTrack('TR_cam'),
          localCameraPublicationSid: 'TR_cam',
          localCameraStreamId: '$_me|$_myDevice|camera',
          cameraFacing: null,
        ),
      );

      final stream = output.videoStreams.singleWhere(
        (s) => s.source == VoiceVideoSource.camera && s.isLocal,
      );
      expect(stream.cameraFacing, isNull);
    });
  });

  group('カメラ配信音声（camera_audio）とリモート isMuted', () {
    test('リモートカメラに camera_audio があれば hasAudio・ミュート・音量が連携される', () {
      final videoPub = _FakeRemoteVideoPublication(
        source: lk.TrackSource.camera,
        track: _FakeRemoteVideoTrack('TR_cam'),
      );
      final remote = _FakeRemoteParticipant(
        identity: '$_alice:$_aliceDevice',
        audioTrackPublications: [
          _FakeRemoteAudioPublication(
            source: lk.TrackSource.unknown,
            name: 'camera_audio',
            muted: false,
          ),
        ],
        videoTrackPublications: [videoPub],
      );
      final lkRoom = _FakeLkRoom(remoteParticipants: {remote.identity: remote});
      const cameraStreamId = '$_alice|$_aliceDevice|camera';
      final output = builder.build(
        _input(
          memberships: [_membership()],
          lkRooms: [lkRoom],
          primaryLkRoom: lkRoom,
          isStreamAudioMuted: (id) => id == cameraStreamId,
          streamAudioVolumeOrDefault: (id) =>
              id == cameraStreamId ? 1.5 : kDefaultParticipantVolume,
        ),
      );

      final stream = output.videoStreams.singleWhere(
        (s) => s.streamId == cameraStreamId,
      );
      expect(stream.source, VoiceVideoSource.camera);
      expect(stream.hasAudio, isTrue);
      expect(stream.isAudioMuted, isTrue);
      expect(stream.audioVolume, 1.5);
    });

    test('camera_audio がミュートなら hasAudio は false で、画面共有には紐付かない', () {
      final cameraPub = _FakeRemoteVideoPublication(
        source: lk.TrackSource.camera,
        track: _FakeRemoteVideoTrack('TR_cam'),
      );
      final screenPub = _FakeRemoteVideoPublication(
        source: lk.TrackSource.screenShareVideo,
        track: _FakeRemoteVideoTrack('TR_screen'),
      );
      final remote = _FakeRemoteParticipant(
        identity: '$_alice:$_aliceDevice',
        audioTrackPublications: [
          _FakeRemoteAudioPublication(
            source: lk.TrackSource.unknown,
            name: 'camera_audio',
            muted: true,
          ),
        ],
        videoTrackPublications: [cameraPub, screenPub],
      );
      final lkRoom = _FakeLkRoom(remoteParticipants: {remote.identity: remote});
      final output = builder.build(
        _input(
          memberships: [_membership()],
          lkRooms: [lkRoom],
          primaryLkRoom: lkRoom,
        ),
      );

      final camera = output.videoStreams.singleWhere(
        (s) => s.streamId == '$_alice|$_aliceDevice|camera',
      );
      final screen = output.videoStreams.singleWhere(
        (s) => s.streamId == '$_alice|$_aliceDevice|screenShare',
      );
      expect(camera.hasAudio, isFalse);
      expect(screen.hasAudio, isFalse);
    });

    test('リモート参加者の isMuted は camera_audio に汚染されずマイク publication で判定される', () {
      // livekit の isMuted は先頭 publication を見るため、camera_audio が先頭で
      // ミュートでなくても、マイクがミュートなら true になる。
      final cameraFirst = _FakeRemoteParticipant(
        identity: '$_alice:$_aliceDevice',
        isMuted: false,
        audioTrackPublications: [
          _FakeRemoteAudioPublication(
            source: lk.TrackSource.unknown,
            name: 'camera_audio',
            muted: false,
          ),
          _FakeRemoteAudioPublication(
            source: lk.TrackSource.microphone,
            name: 'microphone',
            muted: true,
          ),
        ],
      );
      final lkRoom = _FakeLkRoom(
        remoteParticipants: {cameraFirst.identity: cameraFirst},
      );
      final output = builder.build(
        _input(
          memberships: [_membership()],
          lkRooms: [lkRoom],
          primaryLkRoom: lkRoom,
        ),
      );
      expect(_participant(output, _alice, _aliceDevice).isMuted, isTrue);

      // camera_audio がミュートでも、マイクがミュートでなければ false。
      final micUnmuted = _FakeRemoteParticipant(
        identity: '$_alice:$_aliceDevice',
        isMuted: true,
        audioTrackPublications: [
          _FakeRemoteAudioPublication(
            source: lk.TrackSource.unknown,
            name: 'camera_audio',
            muted: true,
          ),
          _FakeRemoteAudioPublication(
            source: lk.TrackSource.microphone,
            name: 'microphone',
            muted: false,
          ),
        ],
      );
      final lkRoom2 = _FakeLkRoom(
        remoteParticipants: {micUnmuted.identity: micUnmuted},
      );
      final output2 = builder.build(
        _input(
          memberships: [_membership()],
          lkRooms: [lkRoom2],
          primaryLkRoom: lkRoom2,
        ),
      );
      expect(_participant(output2, _alice, _aliceDevice).isMuted, isFalse);

      // マイク publication が無く camera_audio だけならミュート扱い。
      final cameraOnly = _FakeRemoteParticipant(
        identity: '$_alice:$_aliceDevice',
        isMuted: false,
        audioTrackPublications: [
          _FakeRemoteAudioPublication(
            source: lk.TrackSource.unknown,
            name: 'camera_audio',
            muted: false,
          ),
        ],
      );
      final lkRoom3 = _FakeLkRoom(
        remoteParticipants: {cameraOnly.identity: cameraOnly},
      );
      final output3 = builder.build(
        _input(
          memberships: [_membership()],
          lkRooms: [lkRoom3],
          primaryLkRoom: lkRoom3,
        ),
      );
      expect(_participant(output3, _alice, _aliceDevice).isMuted, isTrue);
    });
  });
}
