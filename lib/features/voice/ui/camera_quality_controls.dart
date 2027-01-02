// デスクトップカメラ配信の画質（解像度・フレームレート・映像ビットレート）・
// コーデック・配信音声ビットレートの共通操作部品。
//
// 設定画面とカメラ配信ピッカーで共用する。値の保存・反映は呼び出し側に委ね、
// ここでは表示と入力の受け付けだけを行う。

import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../broadcast_settings.dart';
import 'voice_settings_widgets.dart';

/// デスクトップカメラの解像度・フレームレート・映像ビットレートの操作部品。
///
/// テスト用キーは `'$keyPrefix.resolution.<name>'` / `'$keyPrefix.fps.<fps>'` /
/// `'$keyPrefix.bitrateSlider'` / `'$keyPrefix.bitrateAutoButton'`。
class DesktopCameraQualityControls extends StatefulWidget {
  const DesktopCameraQualityControls({
    super.key,
    required this.keyPrefix,
    required this.settings,
    required this.onResolutionChanged,
    required this.onFpsChanged,
    required this.onBitrateChanged,
    this.labelStyle,
    this.sliderHeaderPadding = EdgeInsets.zero,
  });

  final String keyPrefix;
  final BroadcastSettings settings;
  final ValueChanged<CameraResolution> onResolutionChanged;
  final ValueChanged<int> onFpsChanged;
  final ValueChanged<int> onBitrateChanged;

  /// 見出しの文字スタイル。
  final TextStyle? labelStyle;

  final EdgeInsetsGeometry sliderHeaderPadding;

  @override
  State<DesktopCameraQualityControls> createState() =>
      _DesktopCameraQualityControlsState();
}

class _DesktopCameraQualityControlsState
    extends State<DesktopCameraQualityControls> {
  /// スライダーのドラッグ中だけ使う表示用の値。null なら設定値を表示する。
  double? _draggingBitrate;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.appText;

    final l10n = context.l10n;
    final settings = widget.settings;
    final prefix = widget.keyPrefix;
    final labelStyle = widget.labelStyle ?? text.section;
    final bitrate =
        (_draggingBitrate ?? settings.desktopCameraBitrateKbps.toDouble())
            .clamp(
              kMinDesktopCameraBitrateKbps.toDouble(),
              kMaxDesktopCameraBitrateKbps.toDouble(),
            );
    final recommendedBitrate = recommendedDesktopCameraBitrateKbps(
      resolution: settings.desktopCameraResolution,
      fps: settings.desktopCameraFps,
      codec: settings.desktopCameraCodec,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.voiceCameraResolutionTitle, style: labelStyle),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerLeft,
          child: CameraResolutionChips(
            keyPrefix: prefix,
            value: settings.desktopCameraResolution,
            resolutions: kDesktopCameraResolutions,
            onChanged: widget.onResolutionChanged,
          ),
        ),
        const SizedBox(height: 14),
        Text(l10n.voiceCameraFpsTitle, style: labelStyle),
        const SizedBox(height: 6),
        Align(
          alignment: Alignment.centerLeft,
          child: CameraFpsChips(
            keyPrefix: prefix,
            value: settings.desktopCameraFps,
            onChanged: widget.onFpsChanged,
          ),
        ),
        const SizedBox(height: 10),
        ScreenShareSettingSlider(
          sliderKey: Key('$prefix.bitrateSlider'),
          title: l10n.voiceCameraVideoBitrateTitle,
          titleStyle: widget.labelStyle,
          headerPadding: widget.sliderHeaderPadding,
          headerAction: Tooltip(
            message: l10n.voiceCameraBitrateAutoTooltip(recommendedBitrate),
            child: OutlinedButton.icon(
              key: Key('$prefix.bitrateAutoButton'),
              onPressed: () {
                if (_draggingBitrate != null) {
                  setState(() => _draggingBitrate = null);
                }
                widget.onBitrateChanged(recommendedBitrate);
              },
              icon: const Icon(Icons.auto_awesome, size: 14),
              label: Text(l10n.voiceCameraBitrateAutoAction),
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.accentText,
                backgroundColor: colors.accentSurface,
                side: BorderSide(color: colors.accent),
                shape: const RoundedRectangleBorder(
                  borderRadius: MvRadius.brPill,
                ),
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          formatValue: l10n.voiceCameraBitrateValue,
          min: kMinDesktopCameraBitrateKbps,
          max: kMaxDesktopCameraBitrateKbps,
          divisions:
              (kMaxDesktopCameraBitrateKbps - kMinDesktopCameraBitrateKbps) ~/
              kDesktopCameraBitrateStepKbps,
          value: bitrate,
          clampValue: clampDesktopCameraBitrateKbps,
          onChanged: (v) => setState(() => _draggingBitrate = v),
          onChangeEnd: (next) {
            setState(() => _draggingBitrate = null);
            widget.onBitrateChanged(next);
          },
        ),
      ],
    );
  }
}

/// デスクトップカメラのフレームレート選択肢（5 / 30 / 60 fps）のチップ一覧。
///
/// テスト用キーは `'$keyPrefix.fps.<fps>'`。
class CameraFpsChips extends StatelessWidget {
  const CameraFpsChips({
    super.key,
    required this.keyPrefix,
    required this.value,
    required this.onChanged,
  });

  final String keyPrefix;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return VoiceChoiceChips<int>(
      keyPrefix: '$keyPrefix.fps',
      values: kDesktopCameraFpsOptions,
      value: clampDesktopCameraFps(value),
      labelOf: l10n.voiceCameraFpsValue,
      keyOf: (fps) => '$fps',
      onChanged: onChanged,
    );
  }
}

/// デスクトップカメラの映像コーデック（VP9 / H.264）選択部品。
///
/// テスト用キーは `'$keyPrefix.codec.<name>'`。
class CameraCodecControls extends StatelessWidget {
  const CameraCodecControls({
    super.key,
    required this.keyPrefix,
    required this.value,
    required this.onChanged,
    this.labelStyle,
  });

  final String keyPrefix;
  final ScreenShareCodec value;
  final ValueChanged<ScreenShareCodec> onChanged;
  final TextStyle? labelStyle;

  @override
  Widget build(BuildContext context) {
    final text = context.appText;

    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.voiceCameraCodecTitle, style: labelStyle ?? text.section),
        const SizedBox(height: 6),
        ScreenShareCodecChips(
          keyPrefix: keyPrefix,
          value: value,
          onChanged: onChanged,
        ),
        const SizedBox(height: 4),
        Text(l10n.voiceCameraCodecNote, style: text.handle),
      ],
    );
  }
}

/// デスクトップカメラ配信音声のビットレート選択肢（64〜320 kbps）の部品。
///
/// テスト用キーは `'$keyPrefix.audioBitrate.<kbps>'`。
class CameraAudioBitrateControls extends StatelessWidget {
  const CameraAudioBitrateControls({
    super.key,
    required this.keyPrefix,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.title,
    this.labelStyle,
  });

  final String keyPrefix;
  final int value;
  final ValueChanged<int> onChanged;
  final bool enabled;
  final String? title;
  final TextStyle? labelStyle;

  @override
  Widget build(BuildContext context) {
    final text = context.appText;

    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title ?? l10n.voiceCameraAudioBitrateTitle,
          style: labelStyle ?? text.section,
        ),
        const SizedBox(height: 6),
        Opacity(
          opacity: enabled ? 1 : 0.45,
          child: IgnorePointer(
            ignoring: !enabled,
            child: VoiceChoiceChips<int>(
              keyPrefix: '$keyPrefix.audioBitrate',
              values: kDesktopCameraAudioBitrateOptionsKbps,
              value: clampDesktopCameraAudioBitrateKbps(value),
              labelOf: l10n.voiceCameraBitrateValue,
              keyOf: (kbps) => '$kbps',
              onChanged: enabled ? onChanged : (_) {},
            ),
          ),
        ),
      ],
    );
  }
}
