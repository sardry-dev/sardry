// 音声設定（入出力デバイス・VAD 入力感度・プッシュトゥトーク・ノイズ抑制・入力ゲイン）。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/mv_card.dart';
import '../../../platform/android_call_service.dart';
import '../audio_backend.dart';
import '../audio_settings.dart';
import '../voice_controller.dart';
import '../voice_error_format.dart';
import '../voice_models.dart';
import '../voice_providers.dart';
import 'voice_battery_optimization_card.dart';
import 'voice_device_dropdown.dart';
import 'voice_input_gain_card.dart';
import 'voice_mode_switch.dart';
import 'voice_noise_suppression_switch.dart';
import 'voice_ptt_key_box.dart';
import 'voice_settings_widgets.dart';
import 'voice_vad_meter.dart';

class VoiceSettingsPage extends ConsumerStatefulWidget {
  const VoiceSettingsPage({super.key, this.embedded = false});
  final bool embedded;

  @override
  ConsumerState<VoiceSettingsPage> createState() => _VoiceSettingsPageState();
}

class _VoiceSettingsPageState extends ConsumerState<VoiceSettingsPage>
    with WidgetsBindingObserver {
  List<VoiceAudioDevice> _devices = const [];
  StreamSubscription<void>? _devSub;
  late final VoiceController _controller;

  /// バッテリー最適化の除外状態（Android のみ。読み込み中は null）。
  bool? _ignoringBatteryOptimizations;

  /// 現在の実効音声処理状態（Android の診断用）。
  String? _aecSummary;
  bool _aecSummaryLoading = false;

  @override
  void initState() {
    super.initState();
    _controller = ref.read(voiceControllerProvider);
    WidgetsBinding.instance.addObserver(this);
    _devSub = _controller.audioDevicesChanged.listen(
      (_) => unawaited(_loadDevices()),
    );
    if (ref.read(voiceSettingsAndroidProvider)) {
      unawaited(_loadBatteryOptimizations());
      unawaited(_loadAecSummary());
    }
    unawaited(_startInitialLoad());
  }

  Future<void> _loadAecSummary() async {
    if (mounted) setState(() => _aecSummaryLoading = true);
    String? summary;
    try {
      summary = await _controller.fetchAecDiagnosticsSummary();
    } on Object {
      summary = null;
    }
    if (!mounted) return;
    setState(() {
      _aecSummary = summary;
      _aecSummaryLoading = false;
    });
  }

  Future<void> _changeAecMode(EchoCancellationMode mode) async {
    await _update((s) => s.copyWith(echoCancellationMode: mode));
    if (!mounted) return;
    await _loadAecSummary();
  }

  /// 初回の権限要求・デバイス読み込み・マイクテスト開始を直列化する。
  ///
  /// Android は実行時権限ダイアログを同時に 1 つしか表示できないため、
  /// デバイス列挙（BLUETOOTH_CONNECT）の要求が終わってから
  /// マイクテスト（RECORD_AUDIO）を開始する。
  Future<void> _startInitialLoad() async {
    if (ref.read(voiceSettingsAndroidProvider)) {
      await ref.read(voiceBluetoothPermissionRequestProvider)();
      if (!mounted) return;
    }
    await _loadDevices();
    if (!mounted) return;
    // 設定画面を開いている間はマイクのレベルを測る（通話中でなくても使える）。
    await _controller.startMicTest();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_devSub?.cancel());
    unawaited(_controller.stopMicTest());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // OS の設定画面から戻ったときに除外状態を読み直す。
    if (state == AppLifecycleState.resumed &&
        ref.read(voiceSettingsAndroidProvider)) {
      unawaited(_loadBatteryOptimizations());
    }
  }

  Future<void> _loadBatteryOptimizations() async {
    final ignoring = await AndroidCallService.isIgnoringBatteryOptimizations();
    if (mounted) setState(() => _ignoringBatteryOptimizations = ignoring);
  }

  Future<void> _openBatteryOptimizationSettings() async {
    final ignoring = await AndroidCallService.openBatteryOptimizationSettings();
    if (ignoring != null && mounted) {
      setState(() => _ignoringBatteryOptimizations = ignoring);
    }
  }

  Future<void> _loadDevices() async {
    final list = await _controller.listAudioDevices();
    if (mounted) setState(() => _devices = list);
  }

  Future<void> _update(
    AudioSettings Function(AudioSettings) f, {
    bool persist = true,
  }) => ref.read(audioSettingsProvider.notifier).change(f, persist: persist);

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.appText;

    final settings =
        ref.watch(audioSettingsProvider).value ?? const AudioSettings();
    final isAndroid = ref.watch(voiceSettingsAndroidProvider);
    final inputs = _devices.where((d) => d.isInput).toList();
    final outputs = _devices.where((d) => !d.isInput).toList();
    final wide = MediaQuery.sizeOf(context).width >= 700;

    final inDev = VoiceDeviceDropdown(
      key: const Key('voiceSettings.inputDevice'),
      title: context.l10n.voiceInputDevice,
      devices: inputs,
      value: settings.inputDeviceId,
      onChanged: (v) => unawaited(
        _update(
          (s) => s.copyWith(inputDeviceId: v, clearInputDevice: v == null),
        ),
      ),
    );
    final outDev = VoiceDeviceDropdown(
      key: const Key('voiceSettings.outputDevice'),
      title: context.l10n.voiceOutputDevice,
      devices: outputs,
      value: settings.outputDeviceId,
      onChanged: (v) => unawaited(
        _update(
          (s) => s.copyWith(outputDeviceId: v, clearOutputDevice: v == null),
        ),
      ),
    );

    final body = ListView(
      padding: const EdgeInsets.all(24),
      children: [
        if (!widget.embedded) ...[
          Text(
            context.l10n.voiceSettings,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 20),
        ],
        if (!audioBackendAvailable) ...[
          MvCard(
            shadow: false,
            color: colors.cardRaised,
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  color: colors.warning,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    formatVoiceError(
                      const NoAudioBackendException(),
                      context.l10n,
                    ),
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: inDev),
              const SizedBox(width: 16),
              Expanded(child: outDev),
            ],
          )
        else ...[
          inDev,
          const SizedBox(height: 14),
          outDev,
        ],
        const SizedBox(height: 22),
        Text(context.l10n.voiceInputMode, style: text.dim),
        const SizedBox(height: 6),
        VoiceModeSwitch(
          value: settings.inputMode,
          onChanged: (m) => unawaited(_update((s) => s.copyWith(inputMode: m))),
        ),
        const SizedBox(height: 22),
        if (settings.inputMode == VoiceInputMode.vad) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  context.l10n.voiceInputSensitivity,
                  style: text.dim,
                ),
              ),
              Text('${settings.vadThresholdDb.round()} dB', style: text.code),
            ],
          ),
          const SizedBox(height: 8),
          VoiceVadMeter(
            level: _controller.inputLevelDb,
            threshold: settings.vadThresholdDb,
            onChanged: (v) =>
                unawaited(_update((s) => s.copyWith(vadThresholdDb: v))),
          ),
          const SizedBox(height: 4),
          Text(context.l10n.voiceVadBelowThreshold, style: text.dim),
        ] else
          VoicePttKeyBox(
            keyName: settings.pttKey,
            onChanged: (k) => unawaited(_update((s) => s.copyWith(pttKey: k))),
          ),
        const SizedBox(height: 24),
        Text(context.l10n.voiceNoiseSuppression, style: text.dim),
        const SizedBox(height: 6),
        VoiceNoiseSuppressionSwitch(
          value: settings.noiseSuppressionMode,
          rnnoiseEnabled: rnnoiseSupported,
          onChanged: (m) =>
              unawaited(_update((s) => s.copyWith(noiseSuppressionMode: m))),
        ),
        if (settings.noiseSuppressionMode == NoiseSuppressionMode.rnnoise &&
            rnnoiseSupported &&
            rnnoiseDisablesAec) ...[
          const SizedBox(height: 6),
          Text(
            context.l10n.voiceRnnoiseNote,
            style: TextStyle(fontSize: 11, color: colors.warning),
          ),
        ],
        const SizedBox(height: 16),
        VoiceInputGainCard(
          gainDb: settings.inputGainDb,
          enabled: rnnoiseSupported,
          liveUpdate:
              !rnnoiseDisablesAec ||
              settings.noiseSuppressionMode == NoiseSuppressionMode.rnnoise,
          onChanged: (v) => unawaited(
            _update((s) => s.copyWith(inputGainDb: v), persist: false),
          ),
          onChangeEnd: (v) =>
              unawaited(_update((s) => s.copyWith(inputGainDb: v))),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, c) {
            final customCapturerActive =
                rnnoiseDisablesAec &&
                (settings.noiseSuppressionMode ==
                        NoiseSuppressionMode.rnnoise ||
                    settings.inputGainDb.abs() > 0.05);
            final cards = [
              VoiceSettingsToggleCard(
                title: context.l10n.voiceEchoCancellation,
                sub: customCapturerActive
                    ? context.l10n.voiceRnnoiseGainDisablesAec
                    : null,
                value: customCapturerActive ? false : settings.echoCancellation,
                onChanged: customCapturerActive
                    ? null
                    : (v) => unawaited(
                        _update((s) => s.copyWith(echoCancellation: v)),
                      ),
              ),
              VoiceSettingsToggleCard(
                title: context.l10n.voiceAutoGain,
                value: settings.autoGainControl,
                onChanged: (v) =>
                    unawaited(_update((s) => s.copyWith(autoGainControl: v))),
              ),
            ];
            if (c.maxWidth < 520) {
              return Column(
                children: [
                  for (final w in cards)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: w,
                    ),
                ],
              );
            }
            return Row(
              children: [
                for (final (i, w) in cards.indexed) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(child: w),
                ],
              ],
            );
          },
        ),
        if (isAndroid) ...[
          const SizedBox(height: 16),
          MvCard(
            shadow: false,
            color: colors.cardRaised,
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'エコー除去方式（診断用）',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                VoiceChoiceChips<EchoCancellationMode>(
                  keyPrefix: 'voiceSettings.echoCancellationMode',
                  values: const [
                    EchoCancellationMode.auto,
                    EchoCancellationMode.platform,
                    EchoCancellationMode.software,
                  ],
                  value: settings.echoCancellationMode,
                  labelOf: (m) => switch (m) {
                    EchoCancellationMode.auto => '自動',
                    EchoCancellationMode.platform => '端末内蔵 (HW)',
                    EchoCancellationMode.software => 'ソフトウェア (AEC3)',
                  },
                  keyOf: (m) => m.name,
                  onChanged: (m) => unawaited(_changeAecMode(m)),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: SelectableText(
                        _aecSummary ??
                            (_aecSummaryLoading ? '取得中...' : '取得できません'),
                        maxLines: 1,
                        style: text.code.copyWith(fontSize: 11),
                      ),
                    ),
                    IconButton(
                      key: const Key('voiceSettings.aecDiagnostics.refresh'),
                      tooltip: '更新',
                      icon: const Icon(Icons.refresh, size: 16),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => unawaited(_loadAecSummary()),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        KeyedSubtree(
          key: const Key('voiceSettings.defaultRemoteNoiseSuppression'),
          child: VoiceSettingsToggleCard(
            title: context.l10n.voiceOtherUsersNoiseDefault,
            sub: context.l10n.voiceOtherUsersNoiseDefaultSub,
            value: settings.defaultRemoteNoiseSuppression,
            onChanged: (v) => unawaited(
              _update((s) => s.copyWith(defaultRemoteNoiseSuppression: v)),
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text(context.l10n.voiceJoinInitialState, style: text.dim),
        const SizedBox(height: 6),
        KeyedSubtree(
          key: const Key('voiceSettings.joinMuteMode'),
          child: DropdownButtonFormField<VoiceJoinMuteMode>(
            key: ValueKey(settings.joinMuteMode),
            initialValue: settings.joinMuteMode,
            isExpanded: true,
            dropdownColor: colors.cardRaised,
            items: [
              DropdownMenuItem(
                value: VoiceJoinMuteMode.speakerMuted,
                child: Text(
                  context.l10n.voiceJoinSpeakerMuted,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              DropdownMenuItem(
                value: VoiceJoinMuteMode.micMuted,
                child: Text(
                  context.l10n.voiceJoinMicMuted,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              DropdownMenuItem(
                value: VoiceJoinMuteMode.none,
                child: Text(
                  context.l10n.voiceJoinNone,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
            onChanged: (v) {
              if (v != null) {
                unawaited(_update((s) => s.copyWith(joinMuteMode: v)));
              }
            },
          ),
        ),
        if (isAndroid) ...[
          const SizedBox(height: 24),
          Text(context.l10n.voiceSettingsBackgroundCallTitle, style: text.dim),
          const SizedBox(height: 6),
          VoiceBatteryOptimizationCard(
            ignoring: _ignoringBatteryOptimizations,
            onOpenSettings: () => unawaited(_openBatteryOptimizationSettings()),
          ),
        ],
      ],
    );
    return widget.embedded
        ? body
        : Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: body,
            ),
          );
  }
}
