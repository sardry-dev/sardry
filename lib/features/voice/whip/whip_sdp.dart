// OBS WHIP オファー SDP の最小限の解析とコーデック検証。

import 'whip_models.dart';

/// SDP のメディア記述 (`m=` とそれに続く `a=`)。
///
/// パーサーが構築中に `direction` と `codecs` を書き換える中間表現のため、
/// freezed の対象から外している。
final class WhipSdpMedia {
  WhipSdpMedia({
    required this.kind,
    required this.payloadTypes,
    required this.codecs,
    this.direction = 'sendrecv',
  });

  /// `'video'` または `'audio'`。
  final String kind;

  /// `m=` 行のフォーマットリスト (ペイロードタイプ)。
  final List<String> payloadTypes;

  /// `a=rtpmap` から作るペイロードタイプごとの小文字エンコーディング名 (例 `h264`, `opus`)。
  final Map<String, String> codecs;

  /// `a=sendonly` / `a=recvonly` / `a=inactive` の方向。
  String direction;

  /// このメディアが有効か (`inactive` でないか)。
  bool get active => direction != 'inactive';

  /// ペイロードタイプの符号名。未知なら空文字。
  String codecName(String payloadType) => codecs[payloadType] ?? '';

  @override
  String toString() => 'WhipSdpMedia($kind, pt: ${payloadTypes.length})';
}

/// SDP を解析して得た WHIP ネゴシエーション用の事前検証結果。
final class WhipValidatedOffer {
  const WhipValidatedOffer({
    required this.media,
    required this.videoCodec,
    required this.audioOpus,
    required this.unsupportedAudioCodecs,
  });

  final List<WhipSdpMedia> media;
  final WhipVideoCodec videoCodec;
  final bool audioOpus;
  final List<String> unsupportedAudioCodecs;
}

/// SDP の解析失敗。HTTP では 400 にマップする。
class WhipSdpException extends FormatException {
  WhipSdpException(super.message);
}

/// 対応していない映像コーデックしかネゴシエートされない。HTTP では 406 にマップする。
class WhipUnsupportedVideoCodecException extends WhipSdpException {
  WhipUnsupportedVideoCodecException() : super('H.264 がネゴシエートされませんでした');
}

/// SDP をメディア記述へ解析する (WHIP に必要な範囲だけ)。
///
/// `v=` 行が無い場合は空を返す。`a=rtpmap:<pt> <encoding>/...` と方向属性を拾い、
/// 音声・映像以外の `m=` 行 (DTLS/SCTP 等) やペイロードタイプが空の行は除外する。
List<WhipSdpMedia> parseWhipSdpMedia(String sdp) {
  final media = <WhipSdpMedia>[];
  if (!sdp.contains('v=')) return media;
  WhipSdpMedia? current;
  for (final raw in sdp.split('\n')) {
    final line = raw.trim();
    if (line.startsWith('m=')) {
      final fields = line.substring(2).split(' ');
      if (fields.length < 4) continue;
      final kind = fields[0];
      if (kind != 'audio' && kind != 'video') continue;
      current = WhipSdpMedia(
        kind: kind,
        payloadTypes: fields.sublist(3),
        codecs: <String, String>{},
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
    }
  }
  return media;
}

/// オファーから映像コーデックを選ぶ (H.264 のみ受理)。
WhipVideoCodec? pickWhipVideoCodec(Iterable<WhipSdpMedia> videoMedia) {
  for (final media in videoMedia) {
    if (!media.active) continue;
    if (media.payloadTypes.any(
      (pt) => media.codecName(pt).startsWith('h264'),
    )) {
      return WhipVideoCodec.h264;
    }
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

/// オファー SDP を 1 回だけ解析し、映像 H.264 の有無と音声 Opus の有無を検証する。
WhipValidatedOffer validateWhipOffer(String offerSdp) {
  final media = parseWhipSdpMedia(offerSdp);
  if (media.isEmpty) {
    throw WhipSdpException('SDP にメディア記述がありません');
  }
  final video = media.where((m) => m.kind == 'video' && m.active).toList();
  if (video.isEmpty) {
    throw WhipSdpException('SDP に映像のメディアがありません');
  }
  final videoCodec = pickWhipVideoCodec(video);
  if (videoCodec == null) {
    throw WhipUnsupportedVideoCodecException();
  }
  final audio = media.where((m) => m.kind == 'audio' && m.active).toList();
  final audioOpus = whipOfferHasOpus(audio);
  final unsupportedAudio = <String>{
    if (audio.isNotEmpty && !audioOpus)
      for (final m in audio)
        for (final pt in m.payloadTypes)
          if (m.codecName(pt).isNotEmpty) m.codecName(pt),
  }.toList();
  return WhipValidatedOffer(
    media: media,
    videoCodec: videoCodec,
    audioOpus: audioOpus,
    unsupportedAudioCodecs: unsupportedAudio,
  );
}
