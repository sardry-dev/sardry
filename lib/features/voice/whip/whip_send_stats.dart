// WHIP パススルー配信の配信側 (LiveKit への送信) 統計の解析。

import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;
import 'package:freezed_annotation/freezed_annotation.dart';

import 'whip_models.dart';

part 'whip_send_stats.freezed.dart';

/// WHIP パススルー配信の、配信側 (LiveKit への送信) で実際に起きていること。
///
/// 配信コーデックとエンコーダー実装はサーバーが書き換えた結果を、
/// フレーム数・カウンタはパススルー配信の稼働状況を表す。
@freezed
class WhipSendStats with _$WhipSendStats {
  const WhipSendStats({
    required this.codecMime,
    required this.encoderImplementation,
    required this.framesSent,
    required this.framesPerSecond,
    required this.pliCount,
    required this.firCount,
    required this.nackCount,
    required this.retransmittedPacketsSent,
    required this.hugeFramesSent,
    this.targetBitrate,
  });

  /// outbound-rtp が参照する codec-stats の mimeType（例 `video/H264`）。
  final String? codecMime;

  /// libwebrtc が報告するエンコーダー実装（フォークは `PassthroughH264` を報告する）。
  final String? encoderImplementation;

  /// 配信側に送信済みの映像フレーム数。
  final int framesSent;

  /// 直近の送信フレームレート。
  final double framesPerSecond;

  /// 配信側が視聴側 (SFU 経由) から受けた PLI 数。
  final int pliCount;

  /// 配信側が視聴側 (SFU 経由) から受けた FIR 数。
  final int firCount;

  /// 配信側が受信した NACK 数。
  final int nackCount;

  /// RTX で再送したパケット数。
  final int retransmittedPacketsSent;

  /// 単一フレームとして異常に大きく送信されたフレーム数。
  final int hugeFramesSent;

  /// 配信側のエンコーダーへ提示されている目標ビットレート (bps)。未報告なら null。
  final int? targetBitrate;

  /// codec-stats の mimeType から短いコーデック名（小文字）を求める。
  String? get codecName {
    final mime = codecMime;
    if (mime == null || mime.isEmpty) return null;
    return mime.split('/').last.toLowerCase();
  }
}

/// 配信側ピア接続の統計から映像 outbound-rtp（送信側）を抜き出す。
///
/// flutter_webrtc の `RTCRtpSender.parameters` は addTransceiver 時点の
/// スナップショットでコーデック一覧が空のまま更新されないため、実際に
/// ネゴシエートされたコーデックは配信側の統計から読むしかない。
/// 映像の outbound-rtp が見つからなければ null。
WhipSendStats? parseWhipSendStats(List<rtc.StatsReport> reports) {
  final mimeByCodecId = <String, String>{
    for (final r in reports)
      if (r.type == 'codec') r.id: (r.values['mimeType'] as String? ?? ''),
  };
  for (final r in reports) {
    if (r.type != 'outbound-rtp') continue;
    final v = r.values;
    if (v['kind'] != 'video' && v['mediaType'] != 'video') continue;
    final codecId = v['codecId'];
    return WhipSendStats(
      codecMime: codecId == null ? null : mimeByCodecId[codecId],
      encoderImplementation: v['encoderImplementation'] as String?,
      framesSent: (v['framesSent'] as num?)?.toInt() ?? 0,
      framesPerSecond: (v['framesPerSecond'] as num?)?.toDouble() ?? 0,
      pliCount: (v['pliCount'] as num?)?.toInt() ?? 0,
      firCount: (v['firCount'] as num?)?.toInt() ?? 0,
      nackCount: (v['nackCount'] as num?)?.toInt() ?? 0,
      retransmittedPacketsSent:
          (v['retransmittedPacketsSent'] as num?)?.toInt() ?? 0,
      hugeFramesSent: (v['hugeFramesSent'] as num?)?.toInt() ?? 0,
      targetBitrate: (v['targetBitrate'] as num?)?.toInt(),
    );
  }
  return null;
}

/// WHIP で要求したコーデックと、配信側で実際に使われているコーデックを比べる。
///
/// 実際にネゴシエートされたコーデックは配信側ピア接続の統計 (outbound-rtp が
/// 参照する codec-stats の mimeType) を優先する。どちらも読めない場合や
/// 一致時は null、書き換えられていれば実際の値を返す。
String? whipCodecMismatch({
  required String? trackCodec,
  required String? statsCodecName,
  required WhipVideoCodec requested,
}) {
  final stats = statsCodecName?.toLowerCase();
  final track = trackCodec?.toLowerCase();
  final actual = stats != null && stats.isNotEmpty
      ? stats
      : (track != null && track.isNotEmpty ? track : null);
  if (actual == null) return null;
  return actual == requested.name ? null : actual;
}
