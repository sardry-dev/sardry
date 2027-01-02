// WHIP 統計カード。カウンタはピッカータブからこちらへ移動した。
//
// 画面共有設定の「統計」カテゴリで表示する。セッション中は受信側の
// リレー統計と LiveKit 配信側の outbound-rtp 統計を定期的に読み直す。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/mv_card.dart';
import '../../../core/logging.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../controller/voice_screen_share_controller.dart' show WhipSendStats;
import '../voice_providers.dart';
import '../whip/whip_models.dart';
import '../whip/whip_providers.dart';
import 'whip_ui_widgets.dart';

/// WHIP 統計カードのポーリング間隔。
const Duration _kWhipStatsInterval = Duration(seconds: 2);

/// 画面共有設定の WHIP 統計カテゴリ。
class WhipStatsSection extends ConsumerStatefulWidget {
  const WhipStatsSection({super.key});

  @override
  ConsumerState<WhipStatsSection> createState() => _WhipStatsSectionState();
}

class _WhipStatsSectionState extends ConsumerState<WhipStatsSection>
    with WidgetsBindingObserver {
  WhipRelayStats? _relayStats;
  WhipSendStats? _sendStats;
  Timer? _statsTimer;
  bool _statsBusy = false;
  bool _appResumed = true;
  bool _tickerEnabled = true;
  bool _streaming = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _appResumed = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _streaming = ref.read(whipRuntimeProvider).session is WhipStateStreaming;
    ref.listenManual(whipRuntimeProvider, (_, next) {
      final streaming = next.session is WhipStateStreaming;
      if (_streaming == streaming) return;
      _streaming = streaming;
      _syncStatsTimer(_streaming, visible: _tickerEnabled && _appResumed);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _syncStatsTimer(_streaming, visible: _tickerEnabled && _appResumed);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    if (_appResumed == resumed) return;
    _appResumed = resumed;
    // バックグラウンド中はフレームが来ないことがあるため、build を待たずに
    // タイマーを止める / 再開する。
    _syncStatsTimer(_streaming, visible: _tickerEnabled && _appResumed);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _statsTimer?.cancel();
    super.dispose();
  }

  void _syncStatsTimer(bool streaming, {required bool visible}) {
    if (streaming) {
      if (!visible) {
        // 画面外・バックグラウンドではポーリングだけ止め、表示中の値は残す。
        _statsTimer?.cancel();
        _statsTimer = null;
        return;
      }
      if (_statsTimer != null) return;
      _statsTimer = Timer.periodic(_kWhipStatsInterval, (_) => _refreshStats());
      unawaited(_refreshStats());
    } else {
      _statsTimer?.cancel();
      _statsTimer = null;
      _relayStats = null;
      _sendStats = null;
    }
  }

  Future<void> _refreshStats() async {
    if (_statsBusy || !mounted) return;
    _statsBusy = true;
    try {
      final relayStats = await ref
          .read(whipRuntimeProvider.notifier)
          .currentStats();
      if (!mounted) return;
      final sendStats = await ref
          .read(voiceControllerProvider)
          .refreshWhipSendStats();
      if (!mounted) return;
      setState(() {
        _relayStats = relayStats;
        _sendStats = sendStats;
      });
    } on Object catch (e) {
      log('voice').fine('WHIP 統計の取得に失敗しました', e);
    } finally {
      _statsBusy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final session = ref.watch(whipRuntimeProvider).session;

    return Column(
      key: const Key('screenShareSettings.whipStatsSection'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.voiceWhipStatsTitle, style: context.appText.section),
        const SizedBox(height: 2),
        Text(l10n.voiceWhipStatsDescription, style: context.appText.dim),
        const SizedBox(height: 10),
        MvCard(
          shadow: false,
          color: context.appColors.cardRaised,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              WhipSessionStatusRow(session: session, l10n: l10n),
              if (session is WhipStateStreaming) ...[
                const SizedBox(height: 10),
                _buildStats(context, l10n, session),
                if (_sendStats == null) ...[
                  const SizedBox(height: 6),
                  Text(
                    l10n.voiceWhipSendStatsMissing,
                    key: const Key('screenShareSettings.whipSendStatsMissing'),
                    style: context.appText.dim,
                  ),
                ],
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    key: const Key(
                      'screenShareSettings.whipRequestKeyFrameButton',
                    ),
                    onPressed: () => unawaited(
                      ref.read(whipRuntimeProvider.notifier).requestKeyFrame(),
                    ),
                    icon: const Icon(Icons.refresh, size: 16),
                    label: Text(l10n.voiceWhipRequestKeyFrame),
                  ),
                ),
                if (_relayStats != null && _relayStats!.dropped > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    l10n.voiceWhipDroppedWarning(_relayStats!.dropped),
                    key: const Key('screenShareSettings.whipDroppedWarning'),
                    style: TextStyle(
                      fontSize: 11.5,
                      color: context.appColors.warning,
                    ),
                  ),
                ],
              ] else if (session != null && session is! WhipStateIdle) ...[
                const SizedBox(height: 10),
                Text(l10n.voiceWhipNoStats, style: context.appText.dim),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStats(
    BuildContext context,
    AppLocalizations l10n,
    WhipStateStreaming state,
  ) {
    final relayStats = _relayStats;
    final sendStats = _sendStats;
    return Wrap(
      spacing: 16,
      runSpacing: 6,
      children: [
        ...buildWhipBasicStatChips(l10n, state),
        if (relayStats != null) ...[
          WhipStatChip(
            label: l10n.voiceWhipStatFrames,
            value: '${relayStats.frames}',
          ),
          WhipStatChip(
            label: l10n.voiceWhipStatKeyFrames,
            value: '${relayStats.keyFrames}',
          ),
        ],
        if (sendStats != null) ...[
          WhipStatChip(
            label: l10n.voiceWhipStatSendCodec,
            value: (sendStats.codecName ?? '?').toUpperCase(),
          ),
          WhipStatChip(
            label: l10n.voiceWhipStatSendEncoder,
            value: sendStats.encoderImplementation ?? '?',
          ),
          WhipStatChip(
            label: l10n.voiceWhipStatSendFrames,
            value: '${sendStats.framesSent}',
          ),
          WhipStatChip(
            label: l10n.voiceWhipStatSendFps,
            value: sendStats.framesPerSecond.toStringAsFixed(1),
          ),
          if (relayStats != null &&
              relayStats.frames - sendStats.framesSent > 0)
            WhipStatChip(
              label: l10n.voiceWhipStatSendGap,
              value: '${relayStats.frames - sendStats.framesSent}',
              color: context.appColors.warning,
            ),
          WhipStatChip(
            label: l10n.voiceWhipStatSendPli,
            value: '${sendStats.pliCount}',
          ),
          WhipStatChip(
            label: l10n.voiceWhipStatSendFir,
            value: '${sendStats.firCount}',
          ),
          WhipStatChip(
            label: l10n.voiceWhipStatSendNack,
            value: '${sendStats.nackCount}',
          ),
          WhipStatChip(
            label: l10n.voiceWhipStatSendRetx,
            value: '${sendStats.retransmittedPacketsSent}',
          ),
          if (sendStats.hugeFramesSent > 0)
            WhipStatChip(
              label: l10n.voiceWhipStatSendHugeFrames,
              value: '${sendStats.hugeFramesSent}',
            ),
          if (sendStats.targetBitrate != null)
            WhipStatChip(
              label: l10n.voiceWhipStatSendTargetBitrate,
              value:
                  '${(sendStats.targetBitrate! / 1000000).toStringAsFixed(1)} Mbps',
            ),
        ],
      ],
    );
  }
}
