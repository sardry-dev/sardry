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
  static WhipVideoCodec? fromName(String name) =>
      switch (name.trim().toLowerCase()) {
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
  }) = WhipStateStreaming;

  /// セッションの終了。理由を添える。
  const factory WhipState.ended(WhipEndReason reason) = WhipStateEnded;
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
    this.audioPackets = 0,
  });

  /// ローカルソースへ転送したフレーム数。
  final int frames;

  /// 転送したフレームのうちキーフレームの数。
  final int keyFrames;

  /// 対応外コーデックや最初のキーフレーム前などで捨てられたフレーム数。
  final int dropped;

  /// 音声リレーが受け付けた Opus パケット数。
  final int audioPackets;
}
