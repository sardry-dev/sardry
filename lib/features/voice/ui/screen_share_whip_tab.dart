// 画面共有ピッカーの「OBS (WHIP)」タブ。
//
// 受信・配信のカウンタは設定画面の統計カテゴリへ移動した。ここには
// サーバー状態、プレビュー、セッション状態だけを表示する。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/mv_card.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../whip/whip_models.dart';
import '../whip/whip_providers.dart';
import 'whip_preview_view.dart';
import 'whip_ui_widgets.dart';

/// WHIP タブ本文。ピッカーから呼ばれる。
class ScreenShareWhipTab extends ConsumerWidget {
  const ScreenShareWhipTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final colors = context.appColors;
    final runtime = ref.watch(whipRuntimeProvider);
    final server = runtime.server;
    final session = runtime.session;
    final config = ref.watch(whipConfigProvider).value;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MvCard(
          key: const Key('screenShareWhip.serverState'),
          shadow: false,
          color: colors.cardRaised,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WhipStatusRow(
                icon: server is WhipServerStartFailed
                    ? Icons.error_outline
                    : Icons.lan_outlined,
                text: formatWhipServerState(server, l10n),
                color: server is WhipServerStartFailed ? colors.danger : null,
              ),
              const SizedBox(height: 10),
              Text(l10n.voiceWhipUrlTitle, style: context.appText.dim),
              const SizedBox(height: 2),
              SelectableText(
                resolvedWhipUrl(server, config),
                key: const Key('screenShareWhip.url'),
                style: TextStyle(fontSize: 12, color: colors.textStrong),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (session != null) ...[
          MvCard(
            key: const Key('screenShareWhip.preview'),
            shadow: false,
            color: colors.cardRaised,
            padding: const EdgeInsets.all(8),
            child: const ClipRRect(
              borderRadius: MvRadius.brLg,
              child: AspectRatio(aspectRatio: 16 / 9, child: WhipPreviewView()),
            ),
          ),
          const SizedBox(height: 12),
        ],
        _buildSessionCard(context, l10n, session),
      ],
    );
  }

  Widget _buildSessionCard(
    BuildContext context,
    AppLocalizations l10n,
    WhipState? session,
  ) {
    return MvCard(
      key: const Key('screenShareWhip.sessionState'),
      shadow: false,
      color: context.appColors.cardRaised,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WhipSessionStatusRow(session: session, l10n: l10n),
          if (session is WhipStateStreaming) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: buildWhipBasicStatChips(l10n, session),
            ),
            if (!session.hasAudio) ...[
              const SizedBox(height: 8),
              Text(
                l10n.voiceWhipNoAudioNote,
                style: TextStyle(
                  fontSize: 11.5,
                  color: context.appColors.textMuted,
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}
