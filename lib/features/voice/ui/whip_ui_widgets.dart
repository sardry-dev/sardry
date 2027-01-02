// WHIP タブ・設定画面・統計カードで共用する表示パーツとフォーマット補助。

import 'package:material_ui/material_ui.dart';

import '../../../app/theme.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../voice_error_format.dart';
import '../whip/whip_models.dart';
import '../whip/whip_providers.dart';

/// サーバー待受け状態と設定から表示用の WHIP URL を解決する。
String resolvedWhipUrl(WhipServerState server, WhipConfig? config) => whipUrl(
  server is WhipServerListening
      ? server.port
      : (config?.port ?? kDefaultWhipPort),
);

/// WHIP サーバーの待受け状態をローカライズ済み文言にする。
String formatWhipServerState(WhipServerState server, AppLocalizations l10n) =>
    switch (server) {
      WhipServerListening(:final port) => l10n.voiceWhipListening(port),
      WhipServerStartFailed(:final error) => formatVoiceError(error, l10n),
      WhipServerStopped() => l10n.voiceWhipNotListening,
    };

/// アイコン＋1 行ラベルのステータス行。
class WhipStatusRow extends StatelessWidget {
  const WhipStatusRow({
    super.key,
    required this.icon,
    required this.text,
    this.color,
  });

  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Row(
      children: [
        Icon(icon, size: 16, color: color ?? colors.accentBright),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 12, color: color ?? colors.textSoft),
          ),
        ),
      ],
    );
  }
}

/// WHIP セッション状態 (`WhipState?`) をアイコン付きステータス行で描画する。
class WhipSessionStatusRow extends StatelessWidget {
  const WhipSessionStatusRow({
    super.key,
    required this.session,
    required this.l10n,
  });

  final WhipState? session;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) => switch (session) {
    null || WhipStateIdle() => WhipStatusRow(
      icon: Icons.wifi_tethering_off,
      text: l10n.voiceWhipIdle,
    ),
    WhipStateConnecting() => WhipStatusRow(
      icon: Icons.sync,
      text: l10n.voiceWhipConnecting,
    ),
    WhipStateConnected() => WhipStatusRow(
      icon: Icons.link,
      text: l10n.voiceWhipConnected,
    ),
    WhipStateStreaming() => WhipStatusRow(
      icon: Icons.play_circle_outline,
      text: l10n.voiceWhipStreaming,
    ),
    WhipStateEnded(:final reason) => WhipStatusRow(
      icon: Icons.error_outline,
      text: formatVoiceError(reason, l10n),
      color: context.appColors.danger,
    ),
  };
}

/// ラベル＋値のコンパクトな統計チップ。
class WhipStatChip extends StatelessWidget {
  const WhipStatChip({
    super.key,
    required this.label,
    required this.value,
    this.color,
  });

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(label, style: context.appText.dim),
      const SizedBox(width: 6),
      Text(
        value,
        style: TextStyle(
          fontSize: 12,
          color: color ?? context.appColors.textStrong,
        ),
      ),
    ],
  );
}

/// 配信中の基本情報 (解像度・コーデック・音声有無) のチップ一覧を作る。
List<Widget> buildWhipBasicStatChips(
  AppLocalizations l10n,
  WhipStateStreaming state,
) => [
  if (state.width > 0 && state.height > 0)
    WhipStatChip(
      label: l10n.voiceWhipStatResolution,
      value: '${state.width}x${state.height}',
    ),
  WhipStatChip(
    label: l10n.voiceWhipStatCodec,
    value: state.codec.name.toUpperCase(),
  ),
  WhipStatChip(
    label: l10n.voiceWhipStatAudio,
    value: state.hasAudio ? l10n.voiceWhipAudioYes : l10n.voiceWhipAudioNo,
  ),
];
