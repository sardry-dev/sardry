// 画面共有のキャプチャ・配信オプション構築。
//
// `broadcast_settings.dart` の設定値（解像度・フレームレート・ビットレート・
// コーデック・音声・カーソル）から LiveKit 向けのオプションを組み立てる。
// `broadcast_settings.dart` からは export しない（循環を避けるため利用側で import する）。

import 'package:livekit_client/livekit_client.dart' as lk;

import 'broadcast_settings.dart';
import 'whip/whip_models.dart';

/// [lk.ScreenShareCaptureOptions] に画面共有独自の制約（解像度上限・カーソル）を足したもの。
///
/// 親クラスは `sourceId` を `deviceId` として保持し、`toMediaConstraintsMap()` で
/// desktop 向けの制約を組み立てる。ここでは flutter-webrtc のネイティブ実装が
/// 実際に解釈する `mandatory.maxWidth` / `mandatory.maxHeight` と `cursor` を追加する。
class MvScreenShareCaptureOptions extends lk.ScreenShareCaptureOptions {
  const MvScreenShareCaptureOptions({
    super.sourceId,
    super.maxFrameRate,
    super.params = lk.VideoParametersPresets.screenShareH1080FPS30,
    super.captureScreenAudio,
    super.useiOSBroadcastExtension,
    super.preferCurrentTab,
    super.selfBrowserSurface,
    this.maxWidth,
    this.maxHeight,
    this.showCursor = true,
  });

  /// 送信解像度の上限（幅）。null なら制限なし。
  final int? maxWidth;

  /// 送信解像度の上限（高さ）。null なら制限なし。
  final int? maxHeight;

  /// キャプチャにマウスカーソルを含めるか。
  final bool showCursor;

  /// キャプチャ元の ID。親クラスの [deviceId] と同じ。
  String? get sourceId => deviceId;

  @override
  Map<String, dynamic> toMediaConstraintsMap() {
    final map = super.toMediaConstraintsMap();

    // 親実装は desktop のときだけ deviceId を設定する。画面共有は desktop 専用なので
    // ここでも同じ形（exact 指定）で明示する。
    if (deviceId != null) {
      map['deviceId'] = {'exact': deviceId};
    }

    // カーソル表示は Helper.setScreenCaptureCursor だとプロセス全体に効いてしまうため、
    // キャプチャ単位の制約として渡す（ネイティブが "always" / "never" を解釈する）。
    map['cursor'] = showCursor ? 'always' : 'never';

    // 親の mandatory を残しつつ、フレームレートと解像度上限だけを整える。
    final mandatory = <String, dynamic>{};
    final parentMandatory = map['mandatory'];
    if (parentMandatory is Map) {
      mandatory.addAll(parentMandatory.cast<String, dynamic>());
    }
    // 親は maxFrameRate が null でも frameRate: null を入れるので一度落とし、
    // 非 null かつ 0 でないときだけ設定し直す。
    mandatory.remove('frameRate');
    final frameRate = maxFrameRate;
    if (frameRate != null && frameRate != 0) {
      mandatory['frameRate'] = frameRate;
    }
    if (maxWidth != null) mandatory['maxWidth'] = maxWidth;
    if (maxHeight != null) mandatory['maxHeight'] = maxHeight;
    if (mandatory.isEmpty) {
      map.remove('mandatory');
    } else {
      map['mandatory'] = mandatory;
    }
    return map;
  }

  /// `LocalVideoTrack.createScreenShareTracksWithAudio` は内部で
  /// `copyWith(captureScreenAudio: true)` する。親の copyWith は親クラスを返して
  /// 解像度上限とカーソル設定を落としてしまうため、ここで上書きして保持する。
  @override
  MvScreenShareCaptureOptions copyWith({
    bool? useiOSBroadcastExtension,
    bool? captureScreenAudio,
    lk.VideoParameters? params,
    String? sourceId,
    double? maxFrameRate,
    bool? preferCurrentTab,
    String? selfBrowserSurface,
    int? maxWidth,
    int? maxHeight,
    bool? showCursor,
  }) => MvScreenShareCaptureOptions(
    sourceId: sourceId ?? deviceId,
    maxFrameRate: maxFrameRate ?? this.maxFrameRate,
    params: params ?? this.params,
    captureScreenAudio: captureScreenAudio ?? this.captureScreenAudio,
    useiOSBroadcastExtension:
        useiOSBroadcastExtension ?? this.useiOSBroadcastExtension,
    preferCurrentTab: preferCurrentTab ?? this.preferCurrentTab,
    selfBrowserSurface: selfBrowserSurface ?? this.selfBrowserSurface,
    maxWidth: maxWidth ?? this.maxWidth,
    maxHeight: maxHeight ?? this.maxHeight,
    showCursor: showCursor ?? this.showCursor,
  );
}

/// 選択した解像度に対応する LiveKit の [lk.VideoParameters] を返す。
///
/// 実際のビットレートとフレームレートは [buildScreenSharePublishOptions] の
/// `screenShareEncoding` で上書きするため、ここではキャプチャの寸法を決める
/// プリセットとしてだけ使う。
lk.VideoParameters _screenShareVideoParameters(
  ScreenShareResolution resolution,
) => switch (resolution) {
  // 元の解像度でもキャプチャ側の初期値は 1080p プリセットにしておく。
  // ネイティブのキャプチャはモニターの実解像度で動き、上限制約も付けない。
  ScreenShareResolution.source || ScreenShareResolution.p1080 =>
    lk.VideoParametersPresets.screenShareH1080FPS30,
  ScreenShareResolution.p480 => const lk.VideoParameters(
    dimensions: lk.VideoDimensions(854, 480),
    encoding: lk.VideoEncoding(maxBitrate: 1500 * 1000, maxFramerate: 30),
  ),
  ScreenShareResolution.p720 => lk.VideoParametersPresets.screenShareH720FPS15,
  ScreenShareResolution.p1440 =>
    lk.VideoParametersPresets.screenShareH1440FPS30,
  ScreenShareResolution.p2160 =>
    lk.VideoParametersPresets.screenShareH2160FPS30,
};

/// エンコード済みリレーのソース ID の接頭辞 (flutter-webrtc 側と共通)。
const String kWhipRelaySourcePrefix = 'whip-relay:';

/// [sourceId] が WHIP のエンコード済みリレーのソース ID かどうか。
bool isWhipRelaySourceId(String sourceId) =>
    sourceId.startsWith(kWhipRelaySourcePrefix);

/// WHIP パススルー配信のビットレート上限 (bps)。
///
/// ビットレートは OBS 側の設定に従うため、アプリからは制御しない。ここには
/// 現実的な OBS の出力を大きく上回る値を置くだけでよい。
///
/// `RtpEncodingParameters.maxBitrate` を未指定にすると、libwebrtc は
/// 960x540 を超える映像で既定の 2500 kbps を適用する
/// (`EncoderStreamFactory::CreateDefaultVideoStreams`)。そのため「指定しない」
/// ことは無制限を意味しない。
///
/// 一方、livekit_client 2.15.0 は画面共有だけ 1 Mbps のスタートビットレート
/// 上限を免除し、初回オファーの SDP に `x-google-start-bitrate` として
/// `round(maxBitrate * 0.9)` kbps を書き込む。30 Mbps では 27,000 kbps になり
/// 初期の帯域推定を過大にするため、スライダーの上限
/// (`kMaxScreenShareBitrateKbps` = 20 Mbps) に合わせてヒントがちょうど
/// 20,000 kbps になる 22,222,000 bps にする
/// (`round(22222 * 0.9) = 20000`)。一般的な OBS の出力は 20 Mbps 以下。
const int kWhipPassthroughMaxBitrate = 22222000;

/// WHIP パススルー配信に使うフレームレートの上限。
///
/// `VideoEncoding.maxFramerate` は必須で、パススルーではフレームレートを
/// 制御しない。OBS 側が出す値を常に上回る大きな値を置き、フレームを
/// 落とさないようにするだけでよい。
const int kWhipPassthroughMaxFramerate = 240;

/// [BroadcastSettings] から画面共有のキャプチャオプションを組み立てる。
///
/// [captureScreenAudio] が非 null のときは設定値より優先して音声キャプチャの
/// 有無を指定する（Wayland ネイティブポータルでは、選択後の音声トグルで
/// 事前取得をやり直さずに済むよう常に音声付きで取得する）。
///
/// [whipAudio] は WHIP のリレーソースを使うときに音声を付けるかどうか。
/// リレー由来のソースはキャプチャではなく転送なので、解像度上限・カーソル・
/// フレームレートは付けられない (ネイティブ側でも無視される)。
MvScreenShareCaptureOptions buildScreenShareCaptureOptions(
  BroadcastSettings settings, {
  required String sourceId,
  bool? captureScreenAudio,
  bool whipAudio = false,
}) {
  if (isWhipRelaySourceId(sourceId)) {
    return MvScreenShareCaptureOptions(
      sourceId: sourceId,
      params: lk.VideoParametersPresets.screenShareH1080FPS30,
      captureScreenAudio: whipAudio,
      // 解像度上限はつけない (リレーはスケールできない)。
      showCursor: false,
    );
  }
  final resolution = settings.screenShareResolution;
  return MvScreenShareCaptureOptions(
    sourceId: sourceId,
    maxFrameRate: clampScreenShareFps(settings.screenShareFps).toDouble(),
    params: _screenShareVideoParameters(resolution),
    captureScreenAudio: captureScreenAudio ?? settings.screenShareAudioEnabled,
    maxWidth: resolution.maxWidth,
    maxHeight: resolution.maxHeight,
    showCursor: settings.screenShareShowCursor,
  );
}

/// [BroadcastSettings] から画面共有の配信オプションを組み立てる。
///
/// 画面共有は解像度を優先し、帯域が詰まっても解像度を落としすぎないよう
/// `maintainResolution` を指定する。シムキャストは使わない（1 本の高画質配信）。
///
/// LiveKit の backup codec は無効にする。LiveKit の既定の backup codec は VP8 で、
/// VP9 や H.264 を選ぶと再生できない視聴者向けに VP8 も並行してエンコードされる
/// （エンコーダーが 2 つ動く）ため無効にする。
/// サーバーが受け付けないコーデックは livekit_client が自動で受け付けるものに切り替える。
///
/// [codec] を渡すと WHIP のパススルー配信として組み立てる。ネゴシエートされた
/// コーデックをそのまま指定し、バックアップコーデックを off、ビットレートと
/// フレームレートは OBS の出力に任せるため実質無制限の値を置く。
/// サイマルキャストと `maintainResolution` は通常の共有と同じ。
lk.VideoPublishOptions buildScreenSharePublishOptions(
  BroadcastSettings settings, {
  WhipVideoCodec? codec,
}) {
  final isWhip = codec != null;
  return lk.VideoPublishOptions(
    simulcast: false,
    videoCodec: isWhip ? codec.name : settings.screenShareCodec.name,
    backupVideoCodec: const lk.BackupVideoCodec(enabled: false),
    screenShareEncoding: isWhip
        ? const lk.VideoEncoding(
            maxBitrate: kWhipPassthroughMaxBitrate,
            maxFramerate: kWhipPassthroughMaxFramerate,
          )
        : lk.VideoEncoding(
            maxBitrate:
                clampScreenShareBitrateKbps(settings.screenShareBitrateKbps) *
                1000,
            maxFramerate: clampScreenShareFps(settings.screenShareFps),
          ),
    degradationPreference: lk.DegradationPreference.maintainResolution,
  );
}
