// 配信設定のモデルと永続化。
//
// カメラ配信の有効な向き・初期向きと、画面共有の解像度・フレームレート・
// ビットレート・コーデックなどを保持する。画面共有のキャプチャ／
// 配信オプションの構築もここに置き、UI から切り離した純粋な Dart として保つ。

import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/logging.dart';
import 'voice_models.dart';

part 'broadcast_settings.freezed.dart';

/// カメラ配信の解像度。
///
/// UI 向けのラベルは l10n 側で用意するため、ここには文言を持たない。
enum CameraResolution {
  /// 854x480。
  p480,

  /// 1280x720。
  p720,

  /// 1920x1080。
  p1080;

  /// キャプチャ解像度（幅）。
  int get width => switch (this) {
    CameraResolution.p480 => 854,
    CameraResolution.p720 => 1280,
    CameraResolution.p1080 => 1920,
  };

  /// キャプチャ解像度（高さ）。
  int get height => switch (this) {
    CameraResolution.p480 => 480,
    CameraResolution.p720 => 720,
    CameraResolution.p1080 => 1080,
  };

  /// LiveKit の [lk.VideoDimensions] 表現。
  lk.VideoDimensions get dimensions => lk.VideoDimensions(width, height);
}

/// カメラ配信の回線種別（モバイルでの Wi-Fi / モバイル回線切替用）。
enum CameraNetworkType { wifi, mobile }

/// `connectivity_plus` の結果からカメラ配信用の回線種別を判定する。
///
/// Wi-Fi / 有線を含む場合は（VPN やモバイル回線併用でも）Wi-Fi 扱いとし、
/// それを含まずモバイル回線を含む場合にモバイル回線扱いとする。
/// 一時的な切断（`none` や空リスト）など判別不能な場合は null を返す。
CameraNetworkType? tryClassifyCameraNetwork(List<ConnectivityResult> results) {
  if (results.contains(ConnectivityResult.wifi) ||
      results.contains(ConnectivityResult.ethernet)) {
    return CameraNetworkType.wifi;
  }
  if (results.contains(ConnectivityResult.mobile)) {
    return CameraNetworkType.mobile;
  }
  return null;
}

/// `connectivity_plus` の結果からカメラ配信用の回線種別を判定する（不明時は Wi-Fi）。
CameraNetworkType classifyCameraNetwork(List<ConnectivityResult> results) =>
    tryClassifyCameraNetwork(results) ?? CameraNetworkType.wifi;

/// カメラ配信のフレームレートの最小値。
const int kMinCameraFps = 15;

/// カメラ配信のフレームレートの既定値。
const int kDefaultCameraFps = 30;

/// カメラ配信のフレームレートの最大値。
const int kMaxCameraFps = 60;

/// Wi-Fi 時のカメラ配信ビットレートの最小値（kbps）。
const int kMinCameraWifiBitrateKbps = 500;

/// Wi-Fi 時のカメラ配信ビットレートの既定値（kbps）。
const int kDefaultCameraWifiBitrateKbps = 3000;

/// モバイル回線時のカメラ配信ビットレートの最小値（kbps）。
const int kMinCameraMobileBitrateKbps = 300;

/// モバイル回線時のカメラ配信ビットレートの既定値（kbps）。
const int kDefaultCameraMobileBitrateKbps = 1200;

/// カメラ配信ビットレートの最大値（kbps）。
const int kMaxCameraBitrateKbps = 10000;

/// 指定回線におけるカメラ配信ビットレートの最小値（kbps）。
int minCameraBitrateKbps(CameraNetworkType network) => switch (network) {
  CameraNetworkType.wifi => kMinCameraWifiBitrateKbps,
  CameraNetworkType.mobile => kMinCameraMobileBitrateKbps,
};

/// カメラ配信のフレームレートを許容範囲（15〜60 fps）に丸める。
int clampCameraFps(int fps) => fps.clamp(kMinCameraFps, kMaxCameraFps).toInt();

/// カメラ配信のビットレートを回線ごとの許容範囲に丸める。
int clampCameraBitrateKbps(int kbps, {required CameraNetworkType network}) =>
    kbps.clamp(minCameraBitrateKbps(network), kMaxCameraBitrateKbps).toInt();

/// 回線種別ごとのカメラ配信画質設定（解像度・フレームレート・ビットレート）。
@immutable
class CameraQualityProfile {
  const CameraQualityProfile({
    this.resolution = CameraResolution.p720,
    this.fps = kDefaultCameraFps,
    this.bitrateKbps = kDefaultCameraWifiBitrateKbps,
  });

  final CameraResolution resolution;
  final int fps;
  final int bitrateKbps;

  CameraQualityProfile copyWith({
    CameraResolution? resolution,
    int? fps,
    int? bitrateKbps,
    required CameraNetworkType network,
  }) => CameraQualityProfile(
    resolution: resolution ?? this.resolution,
    fps: clampCameraFps(fps ?? this.fps),
    bitrateKbps: clampCameraBitrateKbps(
      bitrateKbps ?? this.bitrateKbps,
      network: network,
    ),
  );

  CameraQualityProfile clamped(CameraNetworkType network) =>
      CameraQualityProfile(
        resolution: resolution,
        fps: clampCameraFps(fps),
        bitrateKbps: clampCameraBitrateKbps(bitrateKbps, network: network),
      );

  Map<String, Object?> toJson() => {
    'resolution': resolution.name,
    'fps': fps,
    'bitrateKbps': bitrateKbps,
  };

  factory CameraQualityProfile.fromJson(
    Map<String, Object?> json, {
    required CameraNetworkType network,
    required CameraQualityProfile defaults,
  }) {
    T? field<T>(String key) {
      final v = json[key];
      if (v == null || v is T) return v as T?;
      log('voice').fine('カメラ画質設定の $key の型が不正なため既定値を使います: ${v.runtimeType}');
      return null;
    }

    return CameraQualityProfile(
      resolution: CameraResolution.values.firstWhere(
        (r) => r.name == json['resolution'],
        orElse: () => defaults.resolution,
      ),
      fps: clampCameraFps(field<int>('fps') ?? defaults.fps),
      bitrateKbps: clampCameraBitrateKbps(
        field<int>('bitrateKbps') ?? defaults.bitrateKbps,
        network: network,
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CameraQualityProfile &&
      other.resolution == resolution &&
      other.fps == fps &&
      other.bitrateKbps == bitrateKbps;

  @override
  int get hashCode => Object.hash(resolution, fps, bitrateKbps);

  @override
  String toString() =>
      'CameraQualityProfile(resolution: $resolution, fps: $fps, '
      'bitrateKbps: $bitrateKbps)';
}

/// Wi-Fi 時の既定カメラ画質。
const CameraQualityProfile kDefaultCameraWifiQuality = CameraQualityProfile(
  resolution: CameraResolution.p720,
  fps: kDefaultCameraFps,
  bitrateKbps: kDefaultCameraWifiBitrateKbps,
);

/// モバイル回線時の既定カメラ画質。
const CameraQualityProfile kDefaultCameraMobileQuality = CameraQualityProfile(
  resolution: CameraResolution.p720,
  fps: kDefaultCameraFps,
  bitrateKbps: kDefaultCameraMobileBitrateKbps,
);

/// 画面共有の解像度。
///
/// [source] はキャプチャ元の解像度をそのまま使い、制限をかけない。
/// UI 向けのラベルは l10n 側で用意するため、ここには文言を持たない。
enum ScreenShareResolution {
  /// 元の解像度（制限なし）。
  source,

  /// 854x480。
  p480,

  /// 1280x720。
  p720,

  /// 1920x1080。
  p1080,

  /// 2560x1440。
  p1440,

  /// 3840x2160。
  p2160;

  /// 送信解像度の上限（幅）。[source] は制限なしで null。
  int? get maxWidth => switch (this) {
    ScreenShareResolution.source => null,
    ScreenShareResolution.p480 => 854,
    ScreenShareResolution.p720 => 1280,
    ScreenShareResolution.p1080 => 1920,
    ScreenShareResolution.p1440 => 2560,
    ScreenShareResolution.p2160 => 3840,
  };

  /// 送信解像度の上限（高さ）。[source] は制限なしで null。
  int? get maxHeight => switch (this) {
    ScreenShareResolution.source => null,
    ScreenShareResolution.p480 => 480,
    ScreenShareResolution.p720 => 720,
    ScreenShareResolution.p1080 => 1080,
    ScreenShareResolution.p1440 => 1440,
    ScreenShareResolution.p2160 => 2160,
  };
}

/// 画面共有の映像コーデック。
///
/// [name] は LiveKit の `VideoPublishOptions.videoCodec` にそのまま渡せる。
/// 同梱の libwebrtc ではどれもソフトウェア（CPU）でエンコードする（VP8・VP9 は libvpx、
/// H.264 は OpenH264）。視聴側の全プラットフォームで再生できるものに限り、
/// ハードウェアデコーダーの普及していない AV1 と、エンコーダーが Windows にしか無い
/// H.265 は扱わない。
enum ScreenShareCodec {
  vp8,
  vp9,
  h264;

  /// 表示用のコーデック名（固有名詞なので翻訳しない）。
  String get label => switch (this) {
    ScreenShareCodec.vp8 => 'VP8',
    ScreenShareCodec.vp9 => 'VP9',
    ScreenShareCodec.h264 => 'H.264',
  };
}

/// 画面共有のフレームレートの最小値。
const int kMinScreenShareFps = 5;

/// 画面共有のフレームレートの既定値。
const int kDefaultScreenShareFps = 30;

/// 画面共有のフレームレートの最大値。
const int kMaxScreenShareFps = 60;

/// 画面共有で選べるフレームレート。5 / 30 / 60 fps のみ。
const List<int> kScreenShareFpsOptions = [
  kMinScreenShareFps,
  kDefaultScreenShareFps,
  kMaxScreenShareFps,
];

/// 画面共有のビットレートの最小値（kbps）。
const int kMinScreenShareBitrateKbps = 500;

/// 画面共有のビットレートの既定値（kbps）。
const int kDefaultScreenShareBitrateKbps = 3000;

/// 画面共有のビットレートの最大値（kbps）。
const int kMaxScreenShareBitrateKbps = 20000;

/// 画面共有のフレームレートを 5 / 30 / 60 fps のいずれかに正規化する。
///
/// 最も近い値へ丸め、距離が同じときは小さい方を選ぶ。
int clampScreenShareFps(int fps) {
  var best = kScreenShareFpsOptions.first;
  var bestDistance = (fps - best).abs();
  for (final option in kScreenShareFpsOptions.skip(1)) {
    final distance = (fps - option).abs();
    if (distance < bestDistance) {
      best = option;
      bestDistance = distance;
    }
  }
  return best;
}

/// 画面共有のビットレートを許容範囲（500〜20000 kbps）に丸める。
int clampScreenShareBitrateKbps(int kbps) =>
    kbps.clamp(kMinScreenShareBitrateKbps, kMaxScreenShareBitrateKbps).toInt();

@Freezed(copyWith: false)
class BroadcastSettings with _$BroadcastSettings {
  const BroadcastSettings({
    this.backCameraEnabled = true,
    this.frontCameraEnabled = true,
    this.defaultCameraFacing = VoiceCameraFacing.back,
    this.cameraWifiQuality = kDefaultCameraWifiQuality,
    this.cameraMobileQuality = kDefaultCameraMobileQuality,
    this.screenShareResolution = ScreenShareResolution.p1080,
    this.screenShareFps = kDefaultScreenShareFps,
    this.screenShareBitrateKbps = kDefaultScreenShareBitrateKbps,
    this.screenShareAudioEnabled = false,
    this.screenShareShowCursor = true,
    this.screenShareCodec = ScreenShareCodec.vp8,
  });

  /// リアカメラ（背面カメラ）での配信を許可するか。
  final bool backCameraEnabled;

  /// フロントカメラ（前面カメラ）での配信を許可するか。
  final bool frontCameraEnabled;

  /// カメラ配信開始時の初期カメラ向き。
  final VoiceCameraFacing defaultCameraFacing;

  /// Wi-Fi 接続時のカメラ配信画質。
  final CameraQualityProfile cameraWifiQuality;

  /// モバイル回線接続時のカメラ配信画質。
  final CameraQualityProfile cameraMobileQuality;

  /// 画面共有の送信解像度。
  final ScreenShareResolution screenShareResolution;

  /// 画面共有のフレームレート（5 / 30 / 60 fps）。
  final int screenShareFps;

  /// 画面共有のビットレート（500〜20000 kbps）。
  final int screenShareBitrateKbps;

  /// 画面共有でシステム音声（ループバック）も送信するか。
  final bool screenShareAudioEnabled;

  /// 画面共有にマウスカーソルを含めるか。
  final bool screenShareShowCursor;

  /// 画面共有の映像コーデック。
  final ScreenShareCodec screenShareCodec;

  /// [facing] のカメラが設定で有効になっているか。
  bool isCameraFacingEnabled(VoiceCameraFacing facing) => switch (facing) {
    VoiceCameraFacing.back => backCameraEnabled,
    VoiceCameraFacing.front => frontCameraEnabled,
  };

  /// 有効なカメラが 1 つでもあるか。
  bool get anyCameraEnabled => backCameraEnabled || frontCameraEnabled;

  /// 通話中にカメラを切り替えられるか（両方のカメラが有効か）。
  bool get canSwitchCamera => backCameraEnabled && frontCameraEnabled;

  /// 有効なカメラを考慮した実効の初期カメラ向き。両方無効なら null。
  VoiceCameraFacing? get effectiveDefaultCameraFacing {
    if (isCameraFacingEnabled(defaultCameraFacing)) return defaultCameraFacing;
    if (backCameraEnabled) return VoiceCameraFacing.back;
    if (frontCameraEnabled) return VoiceCameraFacing.front;
    return null;
  }

  /// 回線種別に対応するカメラ画質設定を返す。
  CameraQualityProfile cameraQualityFor(CameraNetworkType network) =>
      switch (network) {
        CameraNetworkType.wifi => cameraWifiQuality,
        CameraNetworkType.mobile => cameraMobileQuality,
      };

  /// 指定回線のカメラ画質設定を更新したコピーを返す。
  BroadcastSettings withCameraQuality(
    CameraNetworkType network,
    CameraQualityProfile profile,
  ) => switch (network) {
    CameraNetworkType.wifi => copyWith(cameraWifiQuality: profile),
    CameraNetworkType.mobile => copyWith(cameraMobileQuality: profile),
  };

  BroadcastSettings copyWith({
    bool? backCameraEnabled,
    bool? frontCameraEnabled,
    VoiceCameraFacing? defaultCameraFacing,
    CameraQualityProfile? cameraWifiQuality,
    CameraQualityProfile? cameraMobileQuality,
    ScreenShareResolution? screenShareResolution,
    int? screenShareFps,
    int? screenShareBitrateKbps,
    bool? screenShareAudioEnabled,
    bool? screenShareShowCursor,
    ScreenShareCodec? screenShareCodec,
  }) {
    final back = backCameraEnabled ?? this.backCameraEnabled;
    final front = frontCameraEnabled ?? this.frontCameraEnabled;
    final facing = _normalizeCameraFacing(
      defaultCameraFacing ?? this.defaultCameraFacing,
      backEnabled: back,
      frontEnabled: front,
    );
    return BroadcastSettings(
      backCameraEnabled: back,
      frontCameraEnabled: front,
      defaultCameraFacing: facing,
      cameraWifiQuality: (cameraWifiQuality ?? this.cameraWifiQuality).clamped(
        CameraNetworkType.wifi,
      ),
      cameraMobileQuality: (cameraMobileQuality ?? this.cameraMobileQuality)
          .clamped(CameraNetworkType.mobile),
      screenShareResolution:
          screenShareResolution ?? this.screenShareResolution,
      screenShareFps: clampScreenShareFps(
        screenShareFps ?? this.screenShareFps,
      ),
      screenShareBitrateKbps: clampScreenShareBitrateKbps(
        screenShareBitrateKbps ?? this.screenShareBitrateKbps,
      ),
      screenShareAudioEnabled:
          screenShareAudioEnabled ?? this.screenShareAudioEnabled,
      screenShareShowCursor:
          screenShareShowCursor ?? this.screenShareShowCursor,
      screenShareCodec: screenShareCodec ?? this.screenShareCodec,
    );
  }

  /// 無効な向きが初期カメラ向きに残らないよう、有効な側へ寄せる。
  ///
  /// 両方無効のときは選択状態を保持する（UI 側で「選択なし」として表示する）。
  static VoiceCameraFacing _normalizeCameraFacing(
    VoiceCameraFacing facing, {
    required bool backEnabled,
    required bool frontEnabled,
  }) {
    if (facing == VoiceCameraFacing.back && !backEnabled) {
      return frontEnabled ? VoiceCameraFacing.front : facing;
    }
    if (facing == VoiceCameraFacing.front && !frontEnabled) {
      return backEnabled ? VoiceCameraFacing.back : facing;
    }
    return facing;
  }

  Map<String, Object?> toJson() => {
    'backCameraEnabled': backCameraEnabled,
    'frontCameraEnabled': frontCameraEnabled,
    'defaultCameraFacing': defaultCameraFacing.name,
    'cameraWifiQuality': cameraWifiQuality.toJson(),
    'cameraMobileQuality': cameraMobileQuality.toJson(),
    'screenShareResolution': screenShareResolution.name,
    'screenShareFps': screenShareFps,
    'screenShareBitrateKbps': screenShareBitrateKbps,
    'screenShareAudioEnabled': screenShareAudioEnabled,
    'screenShareShowCursor': screenShareShowCursor,
    'screenShareCodec': screenShareCodec.name,
  };

  /// 保存済み JSON から復元する。型が合わないフィールドは例外にせず既定値を使う。
  factory BroadcastSettings.fromJson(Map<String, Object?> json) {
    const d = BroadcastSettings();
    T? field<T>(String key) {
      final v = json[key];
      if (v == null || v is T) return v as T?;
      log('voice').fine('配信設定の $key の型が不正なため既定値を使います: ${v.runtimeType}');
      return null;
    }

    CameraQualityProfile qualityField(
      String key,
      CameraNetworkType network,
      CameraQualityProfile defaults,
    ) {
      final v = json[key];
      if (v == null) return defaults;
      if (v is! Map) {
        log('voice').fine('配信設定の $key の型が不正なため既定値を使います: ${v.runtimeType}');
        return defaults;
      }
      return CameraQualityProfile.fromJson(
        v.cast<String, Object?>(),
        network: network,
        defaults: defaults,
      );
    }

    final backCameraEnabled =
        field<bool>('backCameraEnabled') ?? d.backCameraEnabled;
    final frontCameraEnabled =
        field<bool>('frontCameraEnabled') ?? d.frontCameraEnabled;
    final defaultCameraFacing = _normalizeCameraFacing(
      VoiceCameraFacing.values.firstWhere(
        (f) => f.name == json['defaultCameraFacing'],
        orElse: () => d.defaultCameraFacing,
      ),
      backEnabled: backCameraEnabled,
      frontEnabled: frontCameraEnabled,
    );
    return BroadcastSettings(
      backCameraEnabled: backCameraEnabled,
      frontCameraEnabled: frontCameraEnabled,
      defaultCameraFacing: defaultCameraFacing,
      cameraWifiQuality: qualityField(
        'cameraWifiQuality',
        CameraNetworkType.wifi,
        d.cameraWifiQuality,
      ),
      cameraMobileQuality: qualityField(
        'cameraMobileQuality',
        CameraNetworkType.mobile,
        d.cameraMobileQuality,
      ),
      screenShareResolution: ScreenShareResolution.values.firstWhere(
        (r) => r.name == json['screenShareResolution'],
        orElse: () => d.screenShareResolution,
      ),
      // 旧 JSON（画面共有キーなし）や型不正は既定値を使い、範囲外はクランプする。
      screenShareFps: clampScreenShareFps(
        field<int>('screenShareFps') ?? d.screenShareFps,
      ),
      screenShareBitrateKbps: clampScreenShareBitrateKbps(
        field<int>('screenShareBitrateKbps') ?? d.screenShareBitrateKbps,
      ),
      screenShareAudioEnabled:
          field<bool>('screenShareAudioEnabled') ?? d.screenShareAudioEnabled,
      screenShareShowCursor:
          field<bool>('screenShareShowCursor') ?? d.screenShareShowCursor,
      screenShareCodec: ScreenShareCodec.values.firstWhere(
        (c) => c.name == json['screenShareCodec'],
        orElse: () => d.screenShareCodec,
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is BroadcastSettings &&
      jsonEncode(other.toJson()) == jsonEncode(toJson());

  @override
  int get hashCode => jsonEncode(toJson()).hashCode;
}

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

/// [BroadcastSettings] から画面共有のキャプチャオプションを組み立てる。
MvScreenShareCaptureOptions buildScreenShareCaptureOptions(
  BroadcastSettings settings, {
  required String sourceId,
}) {
  final resolution = settings.screenShareResolution;
  return MvScreenShareCaptureOptions(
    sourceId: sourceId,
    maxFrameRate: clampScreenShareFps(settings.screenShareFps).toDouble(),
    params: _screenShareVideoParameters(resolution),
    captureScreenAudio: settings.screenShareAudioEnabled,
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
/// LiveKit の backup codec は無効にする。VP8 以外では既定で有効になり、再生できない
/// 視聴者がいると VP8 も並行してエンコードする（エンコーダーが 2 つ動く）ため。
/// サーバーが受け付けないコーデックは livekit_client が自動で受け付けるものに切り替える。
lk.VideoPublishOptions buildScreenSharePublishOptions(
  BroadcastSettings settings,
) => lk.VideoPublishOptions(
  simulcast: false,
  videoCodec: settings.screenShareCodec.name,
  backupVideoCodec: const lk.BackupVideoCodec(enabled: false),
  screenShareEncoding: lk.VideoEncoding(
    maxBitrate:
        clampScreenShareBitrateKbps(settings.screenShareBitrateKbps) * 1000,
    maxFramerate: clampScreenShareFps(settings.screenShareFps),
  ),
  degradationPreference: lk.DegradationPreference.maintainResolution,
);

/// [BroadcastSettings] からカメラのキャプチャオプションを組み立てる。
///
/// Android の flutter-webrtc は `frameRate: {'max': ...}`（Map 形式）の解析に
/// 不具合があるため、[lk.CameraCaptureOptions.maxFrameRate] は指定せず、
/// [lk.VideoParameters.encoding] の `maxFramerate`（数値）経由で渡す。
lk.CameraCaptureOptions buildCameraCaptureOptions(
  BroadcastSettings settings, {
  required VoiceCameraFacing facing,
  CameraNetworkType network = CameraNetworkType.wifi,
}) {
  final quality = settings.cameraQualityFor(network);
  final fps = clampCameraFps(quality.fps);
  final bitrate =
      clampCameraBitrateKbps(quality.bitrateKbps, network: network) * 1000;
  return lk.CameraCaptureOptions(
    cameraPosition: facing == VoiceCameraFacing.front
        ? lk.CameraPosition.front
        : lk.CameraPosition.back,
    params: lk.VideoParameters(
      dimensions: quality.resolution.dimensions,
      encoding: lk.VideoEncoding(maxBitrate: bitrate, maxFramerate: fps),
    ),
  );
}

/// [BroadcastSettings] からカメラの配信オプションを組み立てる。
///
/// シムキャストを無効にして 1 本のストリームへ指定ビットレートを割り当て、
/// 帯域低下時は解像度とフレームレートのバランスを取る `balanced` を指定する。
lk.VideoPublishOptions buildCameraPublishOptions(
  BroadcastSettings settings, {
  CameraNetworkType network = CameraNetworkType.wifi,
}) {
  final quality = settings.cameraQualityFor(network);
  return lk.VideoPublishOptions(
    simulcast: false,
    videoEncoding: lk.VideoEncoding(
      maxBitrate:
          clampCameraBitrateKbps(quality.bitrateKbps, network: network) * 1000,
      maxFramerate: clampCameraFps(quality.fps),
    ),
    degradationPreference: lk.DegradationPreference.balanced,
  );
}

/// [BroadcastSettings] を shared_preferences に保存する。
class BroadcastSettingsStore {
  static const _key = 'broadcast_settings.v1';

  Future<BroadcastSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return const BroadcastSettings();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) {
        log('voice').warning('保存された配信設定が JSON オブジェクトではないため既定値を使います');
        return const BroadcastSettings();
      }
      return BroadcastSettings.fromJson(decoded.cast<String, Object?>());
    } on FormatException catch (e) {
      log('voice').warning('保存された配信設定の JSON が壊れているため既定値を使います', e);
      return const BroadcastSettings();
    }
  }

  Future<void> save(BroadcastSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(settings.toJson()));
  }
}
