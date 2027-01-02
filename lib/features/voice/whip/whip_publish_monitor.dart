// WHIP パススルー配信の配信側 (LiveKit 送信) 検査。
//
// 共有開始後に配信側ピア接続の統計を読み、サーバーがコーデックを
// 書き換えていないか・パススルーエンコーダーが使われているかを検査する。

import 'dart:async';

import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:meta/meta.dart';

import '../../../core/logging.dart';
import 'whip_models.dart';
import 'whip_send_stats.dart';

/// WHIP 共有中の配信側検査と統計キャッシュを管理する。
class WhipPublishMonitor {
  WhipPublishMonitor({
    required this.room,
    required this.generation,
    required this.isSharing,
    required this.codec,
    required this.trackCodec,
    required this.stopShare,
  });

  final lk.Room? Function() room;
  final int Function() generation;
  final bool Function() isSharing;
  final WhipVideoCodec? Function() codec;
  final String? Function() trackCodec;
  final Future<void> Function() stopShare;

  /// 配信側検査を走らせる間隔（共有開始からの経過時間）。
  static const List<Duration> _checkDelays = [
    Duration(seconds: 2),
    Duration(seconds: 6),
  ];

  Timer? _checkTimer;
  int _checkRound = 0;
  WhipSendStats? _sendStats;
  String? _lastSendStatsNote;

  /// 共有開始ごとに進めるトークン。古い in-flight 検査の結果を無効化する。
  int _shareToken = 0;

  bool _isCurrent(int gen, int token) =>
      token == _shareToken &&
      gen == generation() &&
      isSharing() &&
      codec() != null;

  /// 共有中の WHIP 配信の、配信側統計の最新スナップショット (テスト検証用)。
  @visibleForTesting
  WhipSendStats? get stats => codec() == null ? null : _sendStats;

  /// 共有中の WHIP 配信の統計を現在値へ更新する。
  ///
  /// 設定画面の統計カードが定期的に呼ぶ。統計が取れないときは直近の
  /// スナップショットを返して、共有の制御やログには影響させない。
  Future<WhipSendStats?> refresh() async {
    if (codec() == null || !isSharing()) return null;
    final token = _shareToken;
    String note;
    try {
      // `engine` / `publisher` は LiveKit が internal 指定しているが、配信側の
      // 統計はここ以外に読めないため意図的に参照する (読み取り専用)。
      // ignore: invalid_use_of_internal_member
      final pc = room()?.engine.publisher?.pc;
      if (pc == null) {
        note = 'publisher PC が見つからない (ルーム再接続中?)';
      } else {
        final reports = await pc.getStats();
        if (token != _shareToken) return null;
        final sendStats = parseWhipSendStats(reports);
        if (sendStats == null) {
          note =
              '統計に映像 outbound-rtp が無い (types='
              '${reports.map((r) => r.type).toSet().join(',')})';
        } else {
          _sendStats = sendStats;
          _lastSendStatsNote = null;
          return _sendStats;
        }
      }
    } on Object catch (e) {
      note = '例外: $e';
    }
    if (token != _shareToken) return null;
    if (note != _lastSendStatsNote) {
      _lastSendStatsNote = note;
      log('voice').info('WHIP 配信側統計: $note');
    }
    return _sendStats;
  }

  /// 共有開始後の配信側検査を予約する。
  void begin(int gen) {
    cancel();
    if (codec() == null) return;
    final token = ++_shareToken;
    _checkTimer = Timer(_checkDelays.first, () {
      _checkTimer = null;
      unawaited(_check(gen, token));
    });
  }

  /// 検査と統計キャッシュを破棄する。
  void cancel() {
    _shareToken++;
    _checkTimer?.cancel();
    _checkTimer = null;
    _checkRound = 0;
    _sendStats = null;
    _lastSendStatsNote = null;
  }

  /// WHIP 共有の配信側（LiveKit 送信）を検査し、問題があればログ・停止を行う。
  Future<void> _check(int gen, int token) async {
    if (!_isCurrent(gen, token)) return;
    final requestedCodec = codec()!;
    final round = _checkRound;
    WhipSendStats? sendStats;
    try {
      // `engine` / `publisher` は LiveKit が internal 指定しているが、配信側の
      // 統計はここ以外に読めないため意図的に参照する (読み取り専用)。
      // ignore: invalid_use_of_internal_member
      final pc = room()?.engine.publisher?.pc;
      if (pc != null) {
        final reports = await pc.getStats();
        if (!_isCurrent(gen, token)) return;
        sendStats = parseWhipSendStats(reports);
      }
    } on Object catch (e) {
      log('voice').fine('WHIP の配信側統計の取得に失敗しました', e);
    }
    if (!_isCurrent(gen, token)) return;
    _checkRound = round + 1;
    _sendStats = sendStats;
    final currentTrackCodec = trackCodec();
    final statsCodec = sendStats?.codecName;
    final actualCodec = (statsCodec != null && statsCodec.isNotEmpty)
        ? statsCodec
        : (currentTrackCodec ?? 'unknown');
    log('voice').info(
      'WHIP 配信側 (${_checkDelays[round].inSeconds}s): '
      'codec=$actualCodec, requested=${requestedCodec.name}, '
      'trackCodec=${currentTrackCodec ?? '-'}, '
      'encoder=${sendStats?.encoderImplementation ?? 'unknown'}, '
      'framesSent=${sendStats?.framesSent ?? -1}, '
      'fps=${sendStats?.framesPerSecond ?? -1}',
    );
    final mismatch = whipCodecMismatch(
      trackCodec: currentTrackCodec,
      statsCodecName: statsCodec,
      requested: requestedCodec,
    );
    if (mismatch != null) {
      if (!_isCurrent(gen, token)) return;
      log('voice').warning(
        'WHIP の配信コーデックがサーバー側で書き換えられました '
        '(要求: ${requestedCodec.name}, 実際: $mismatch)。'
        'パススルーは映像を送れないため共有を停止します',
      );
      await stopShare();
      return;
    }
    final encoder = sendStats?.encoderImplementation;
    if (encoder != null && !encoder.startsWith('Passthrough')) {
      log('voice').warning(
        'WHIP の配信エンコーダーがパススルーではありません '
        '(encoder: $encoder)',
      );
    }
    if (_checkRound == _checkDelays.length &&
        sendStats != null &&
        sendStats.framesSent == 0) {
      log('voice').warning(
        'WHIP は LiveKit へ映像フレームを 1 も送れていません '
        '(エンコーダーがフレームを拒否している可能性)',
      );
    }
    if (_checkRound < _checkDelays.length && _isCurrent(gen, token)) {
      _checkTimer = Timer(_checkDelays[_checkRound] - _checkDelays[round], () {
        _checkTimer = null;
        unawaited(_check(gen, token));
      });
    }
  }
}
