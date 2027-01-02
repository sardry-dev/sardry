// 画面共有の設定（解像度・フレームレート・ビットレート・コーデック・システム音声・
// カーソル）。
//
// 画面共有はデスクトップ（Linux / Windows）専用の機能だが、表示制御は
// SettingsPage 側で行い、このウィジェット自体はプラットフォーム分岐を持たない。
// 値は [broadcastSettingsProvider] と同期し、変更のたびに保存する
// （配信中のフレームレート・ビットレートは VoiceController 側で即時反映される）。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/mv_card.dart';
import '../broadcast_settings.dart';
import '../voice_providers.dart';
import '../whip/whip_providers.dart';
import 'screen_share_quality_controls.dart';
import 'voice_settings_widgets.dart';
import 'whip_settings_section.dart';
import 'whip_stats_section.dart';

class ScreenShareSettingsPage extends ConsumerWidget {
  const ScreenShareSettingsPage({super.key, this.embedded = false});

  /// true のときはスクロール領域だけを返す（設定画面のサブページ用）。
  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;

    final l10n = context.l10n;
    final settings =
        ref.watch(broadcastSettingsProvider).value ?? const BroadcastSettings();
    void update(BroadcastSettings Function(BroadcastSettings) change) {
      // 変更は即時保存する（画面を離れる前に確定させる）。
      unawaited(ref.read(broadcastSettingsProvider.notifier).change(change));
    }

    final body = ListView(
      padding: const EdgeInsets.all(24),
      children: [
        if (!embedded) ...[
          Text(
            l10n.voiceScreenShareSettingsTitle,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 20),
        ],
        _buildCard(
          colors,
          child: ScreenShareQualityControls(
            keyPrefix: 'screenShareSettings',
            settings: settings,
            onResolutionChanged: (resolution) =>
                update((s) => s.copyWith(screenShareResolution: resolution)),
            onFpsChanged: (fps) =>
                update((s) => s.copyWith(screenShareFps: fps)),
            onBitrateChanged: (bitrate) =>
                update((s) => s.copyWith(screenShareBitrateKbps: bitrate)),
          ),
        ),
        const SizedBox(height: 10),
        _buildCard(
          colors,
          child: ScreenShareCodecControls(
            keyPrefix: 'screenShareSettings',
            value: settings.screenShareCodec,
            onChanged: (codec) =>
                update((s) => s.copyWith(screenShareCodec: codec)),
          ),
        ),
        const SizedBox(height: 14),
        KeyedSubtree(
          key: const Key('screenShareSettings.audioToggle'),
          child: VoiceSettingsToggleCard(
            title: l10n.voiceScreenShareAudioTitle,
            sub: l10n.voiceScreenShareAudioSub,
            value: settings.screenShareAudioEnabled,
            onChanged: (v) =>
                update((s) => s.copyWith(screenShareAudioEnabled: v)),
          ),
        ),
        const SizedBox(height: 10),
        KeyedSubtree(
          key: const Key('screenShareSettings.cursorToggle'),
          child: VoiceSettingsToggleCard(
            title: l10n.voiceScreenShareCursorTitle,
            sub: l10n.voiceScreenShareCursorSub,
            value: settings.screenShareShowCursor,
            onChanged: (v) =>
                update((s) => s.copyWith(screenShareShowCursor: v)),
          ),
        ),
        if (ref.watch(whipInputSupportedProvider).value == true) ...[
          const SizedBox(height: 20),
          const WhipSettingsSection(),
          const SizedBox(height: 20),
          const WhipStatsSection(),
        ],
        const SizedBox(height: 12),
        MvCard(
          shadow: false,
          color: colors.cardRaised,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Text(
            l10n.voiceScreenShareApplyNote,
            style: TextStyle(fontSize: 11, color: colors.textMuted),
          ),
        ),
      ],
    );
    return embedded
        ? body
        : Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: body,
            ),
          );
  }

  Widget _buildCard(AppPalette colors, {required Widget child}) => MvCard(
    shadow: false,
    color: colors.cardRaised,
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
    child: child,
  );
}
