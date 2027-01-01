// OBS WHIP 入力で使用される純粋な Dart モデル。
//
// WHIP サーバーとセッションは sardry に、エンコード済みリレーは
// flutter-webrtc にそれぞれ実装されているため、これらのモデルが
// リレーの型に依存することはない。

import 'package:freezed_annotation/freezed_annotation.dart';

part 'whip_models.freezed.dart';

/// デフォルトの WHIP ポート。1024 未満の特権ポートは避ける。
const int kDefaultWhipPort = 15944;

/// WHIP のポートとして許す最小値。
const int kMinWhipPort = 1024;

/// WHIP のポートとして許す最大値。
const int kMaxWhipPort = 65535;

/// OBS 入力のプレビューを有効にするかの既定値。
const bool kDefaultWhipPreviewEnabled = true;

/// WHIP の設定で保存するポートの範囲を丸める。
int clampWhipPort(int port) => port.clamp(kMinWhipPort, kMaxWhipPort);

/// WHIP 経由で受け付けるビデオコーデック。
///
/// H.264 のみをパススルーし、それ以外がネゴシエートされた場合は
/// エラーにする。AV1 など他のコーデックだけを提示する OBS は 406 で拒否する。
enum WhipVideoCodec {
  h264;

  /// エンコード済みリレーが報告するコーデック名から変換する。
  /// 未知の名前は null を返す。
  static WhipVideoCodec? fromName(String name) => switch (name.toLowerCase()) {
    'h264' => WhipVideoCodec.h264,
    _ => null,
  };
}

/// WHIP セッションが終了した理由。
enum WhipEndReason {
  /// OBS から DELETE を受けた、またはピア接続が閉じた。
  clientClosed,

  /// サーバー側で停止した (タブを閉じた、通話から抜けたなど)。
  stopped,

  /// ピア接続が failed になった。
  connectionFailed,

  /// 対応していないビデオコーデックがネゴシエートされた。
  unsupportedVideoCodec,

  /// 対応していない音声コーデックがネゴシエートされた。
  unsupportedAudioCodec,

  /// 音声リレーを作れなかった (映像は継続する場合がある)。
  audioRelayFailed,

  /// OBS からの入力が一定時間途絶えた (切断のまま復旧しない、または
  /// 映像・音声のフレームが一定時間増えない)。
  inactive,

  /// セッションの作成に失敗した。
  setupFailed,
}

/// WHIP の接続設定。有効化フラグは持たず、対応環境では常に使える。
@freezed
class WhipConfig with _$WhipConfig {
  const WhipConfig({required this.port, required this.token});

  /// サーバーが待ち受けるポート。
  final int port;

  /// OBS が Authorization ヘッダーに載せるベアラートークン。
  final String token;

  /// トークンはログへ出さないため、表示には載せない。
  @override
  String toString() => 'WhipConfig(port: $port)';
}

/// WHIP セッションの進行状態。
@freezed
sealed class WhipState with _$WhipState {
  /// アイドル状態。OBS の配信を待機中。
  const factory WhipState.idle() = WhipStateIdle;

  /// オファーが受理され、接続が確立されるのを待機中。
  const factory WhipState.connecting() = WhipStateConnecting;

  /// 接続済み。最初のキーフレームがまだ届いていないため開始できない。
  const factory WhipState.connected() = WhipStateConnected;

  /// 配信中。画面共有を開始できる。
  const factory WhipState.streaming({
    required int width,
    required int height,
    required WhipVideoCodec codec,
    required bool hasAudio,
    @Default(true) bool audioRelayEnabled,
  }) = WhipStateStreaming;

  /// セッションの終了。理由と原因を添える。
  const factory WhipState.ended(WhipEndReason reason, {Object? error}) =
      WhipStateEnded;
}

/// WHIP サーバーの実行状態。
@freezed
sealed class WhipServerState with _$WhipServerState {
  /// 待受けしていない。
  const factory WhipServerState.stopped() = WhipServerStopped;

  /// 待ち受けている。[port] は実際にバインドしたポート。
  const factory WhipServerState.listening(int port) = WhipServerListening;

  /// 待受けに失敗した。原因はエラーメッセージとして出す。
  const factory WhipServerState.startFailed(Object error) =
      WhipServerStartFailed;
}

/// ピア接続の接続状態 (WHIP 層で使う形に丸める)。
enum WhipConnectionState {
  connecting,
  connected,
  completed,
  disconnected,
  failed,
  closed,
}

/// リレーのライフサイクルイベント。
///
/// flutter-webrtc のイベント型を UI に漏らさないため、WHIP 側で変換する。
@freezed
sealed class WhipRelayEvent with _$WhipRelayEvent {
  /// 最初のキーフレームが届いた。このフレームから転送が始まる。
  const factory WhipRelayEvent.firstKeyFrame({
    /// リレーが転送している映像コーデック (まだ不明なら null)。
    WhipVideoCodec? codec,

    /// リレーが報告した生のコーデック名。対応外コーデックの検出に使う。
    String? reportedCodec,
  }) = WhipRelayFirstKeyFrame;

  /// 転送している映像の解像度が変化した。
  const factory WhipRelayEvent.resolutionChanged(int width, int height) =
      WhipRelayResolutionChanged;

  /// リレーが終わった (dispose かピア接続のクローズ)。
  const factory WhipRelayEvent.ended() = WhipRelayEnded;
}

/// エンコード済みリレーの統計。
@freezed
class WhipRelayStats with _$WhipRelayStats {
  const WhipRelayStats({
    this.frames = 0,
    this.keyFrames = 0,
    this.dropped = 0,
    this.width = 0,
    this.height = 0,
    this.codec,
    this.audioPackets = 0,
    this.audioDropped = 0,
  });

  /// ローカルソースへ転送したフレーム数。
  final int frames;

  /// 転送したフレームのうちキーフレームの数。
  final int keyFrames;

  /// 対応外コーデックや最初のキーフレーム前などで捨てられたフレーム数。
  final int dropped;

  /// 直近の転送フレームが報告する幅 (まだなら 0)。
  final int width;

  /// 直近の転送フレームが報告する高さ (まだなら 0)。
  final int height;

  /// 転送している映像コーデック (まだなら null)。
  final WhipVideoCodec? codec;

  /// 音声リレーが受け付けた Opus パケット数。
  final int audioPackets;

  /// Opus でないなどの理由で捨てられた音声パケット数。
  final int audioDropped;
}

/// SDP のメディア記述 (m= とそれに続く a=)。
///
/// パーサーが `direction` とコレクションを構築中に書き換える中間表現のため、
/// 不変スナップショットを前提とする freezed の対象から外している。
final class WhipSdpMedia {
  WhipSdpMedia({
    required this.kind,
    required this.payloadTypes,
    required this.codecs,
    this.fmtp = const {},
    this.direction = 'sendrecv',
  });

  /// 'video' または 'audio'。
  final String kind;

  /// m= 行のフォーマットリスト (ペイロードタイプ)。
  final List<String> payloadTypes;

  /// a=rtpmap から作るペイロードタイプごとの符号。
  /// 値は小文字にしたエンコーディング名 (例 `h264`, `opus`)。
  final Map<String, String> codecs;

  /// a=fmtp から作るペイロードタイプごとのパラメータ。
  final Map<String, String> fmtp;

  /// a=sendonly / a=recvonly / a=inactive が付いていた方向。
  String direction;

  /// このメディアが送受信しているか (inactive でないか)。
  bool get active => direction != 'inactive';

  /// ペイロードタイプの符号名。未知なら空文字。
  String codecName(String payloadType) => codecs[payloadType] ?? '';

  @override
  String toString() => 'WhipSdpMedia($kind, pt: ${payloadTypes.length})';
}

/// SDP をメディア記述へ解析する (WHIP に必要な範囲だけ)。
///
/// `v=` 行より前 (セッション記述) は無視する。`a=rtpmap:<pt> <encoding>/...`
/// と `a=fmtp:<pt> ...` をペイロードタイプに紐付け、`a=sendonly` などを
/// 方向として拾う。ペイロードタイプを含まない m= 行 (DTLS/SCTP など) は
/// 結果に入れない。
List<WhipSdpMedia> parseWhipSdpMedia(String sdp) {
  final media = <WhipSdpMedia>[];
  if (!sdp.contains('v=')) return media;
  final lines = sdp.split('\n');
  WhipSdpMedia? current;
  for (final raw in lines) {
    final line = raw.trim();
    if (line.startsWith('m=')) {
      final fields = line.substring(2).split(' ');
      if (fields.length < 3) continue;
      final kind = fields[0];
      // WHIP が扱うのは音声と映像だけ (datachannel などは数えない)。
      if (kind != 'audio' && kind != 'video') continue;
      final payloadTypes = fields.sublist(3);
      if (payloadTypes.isEmpty) continue;
      current = WhipSdpMedia(
        kind: kind,
        payloadTypes: payloadTypes,
        codecs: <String, String>{},
        fmtp: <String, String>{},
      );
      media.add(current);
      continue;
    }
    if (current == null) continue;
    if (line == 'a=sendonly' || line == 'a=recvonly' || line == 'a=inactive') {
      current.direction = line.substring(2);
      continue;
    }
    if (line.startsWith('a=rtpmap:')) {
      final rest = line.substring('a=rtpmap:'.length);
      final space = rest.indexOf(' ');
      if (space <= 0) continue;
      final pt = rest.substring(0, space);
      final encoding = rest
          .substring(space + 1)
          .split('/')
          .first
          .trim()
          .toLowerCase();
      if (encoding.isEmpty) continue;
      current.codecs[pt] = encoding;
      continue;
    }
    if (line.startsWith('a=fmtp:')) {
      final rest = line.substring('a=fmtp:'.length);
      final space = rest.indexOf(' ');
      if (space <= 0) continue;
      final pt = rest.substring(0, space);
      final params = rest.substring(space + 1).trim();
      if (params.isNotEmpty) {
        current.fmtp[pt] = params;
      }
    }
  }
  return media;
}

/// SDP の解析失敗。HTTP では 400 にマップする。
class WhipSdpException extends FormatException {
  WhipSdpException(super.message);
}

/// 対応していない映像コーデックしかネゴシエートされない。
class WhipUnsupportedVideoCodecException extends WhipSdpException {
  WhipUnsupportedVideoCodecException(this.offeredCodecs)
    : super('H.264 がネゴシエートされませんでした');

  /// オファー側が提示した映像コーデック (ログと UI 向け)。
  final List<String> offeredCodecs;
}

/// 対応していない音声コーデックがネゴシエートされた (警告扱い)。
class WhipUnsupportedAudioCodecException extends WhipSdpException {
  WhipUnsupportedAudioCodecException(this.offeredCodecs)
    : super('Opus がネゴシエートされませんでした');

  /// オファー側が提示した音声コーデック。
  final List<String> offeredCodecs;
}

/// リレーが報告するコーデック名を WHIP のコーデックへ変換する。
WhipVideoCodec? whipCodecFromRelayName(String name) =>
    WhipVideoCodec.fromName(name.trim());

/// オファーから映像コーデックを選ぶ。
///
/// H.264 を提示しているときだけ受理する。対応コーデックが無い場合は null。
WhipVideoCodec? pickWhipVideoCodec(Iterable<WhipSdpMedia> videoMedia) {
  for (final media in videoMedia) {
    if (!media.active) continue;
    final negotiated = media.payloadTypes.any(
      (pt) => media.codecName(pt).startsWith('h264'),
    );
    if (negotiated) return WhipVideoCodec.h264;
  }
  return null;
}

/// オファーの音声メディアに Opus があるか。
bool whipOfferHasOpus(Iterable<WhipSdpMedia> audioMedia) {
  for (final media in audioMedia) {
    if (!media.active) continue;
    if (media.payloadTypes.any(
      (pt) => media.codecName(pt).startsWith('opus'),
    )) {
      return true;
    }
  }
  return false;
}
