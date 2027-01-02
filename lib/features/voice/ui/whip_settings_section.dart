// OBS (WHIP) 入力の設定節（URL・トークン・ポート・待受け状態・推奨設定）。

import 'dart:async';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/l10n.dart';
import '../../../app/theme.dart';
import '../../../app/widgets/mv_card.dart';
import '../whip/whip_models.dart';
import '../whip/whip_providers.dart';
import 'voice_settings_widgets.dart';
import 'whip_ui_widgets.dart';

/// コピーした WHIP トークンをクリップボードから自動で消すまでの時間。
@visibleForTesting
const Duration kWhipTokenClipboardClearDelay = Duration(seconds: 30);

/// OBS (WHIP) 入力の設定節。
///
/// WHIP 入力に対応する環境（Linux でエンコード済みリレーが使えるビルド）でだけ
/// 表示する。表示の可否は呼び出し側が [whipInputSupportedProvider] で判定する。
class WhipSettingsSection extends ConsumerStatefulWidget {
  const WhipSettingsSection({super.key});

  @override
  ConsumerState<WhipSettingsSection> createState() =>
      _WhipSettingsSectionState();
}

class _WhipSettingsSectionState extends ConsumerState<WhipSettingsSection> {
  /// WHIP 設定のポート入力欄（設定の読み込み完了後に生成する）。
  TextEditingController? _portController;

  /// 直近で入力欄へ反映した保存済みポート。
  int? _syncedPort;

  /// トークンを表示しているか (既定は伏せる)。
  bool _tokenRevealed = false;

  /// コピーしたトークンを自動で消すためのタイマー。
  Timer? _clipboardClearTimer;

  /// クリップボードへコピーしたトークン (自動消去時に照合する)。
  String? _copiedToken;

  /// 保存済み設定の到着・変更に合わせてポート欄を同期する。
  TextEditingController _portControllerFor(int port) {
    final controller = _portController ??= TextEditingController(text: '$port');
    if (_syncedPort != port) {
      _syncedPort = port;
      if (controller.text != '$port') {
        controller.value = TextEditingValue(
          text: '$port',
          selection: TextSelection.collapsed(offset: '$port'.length),
        );
      }
    }
    return controller;
  }

  @override
  void dispose() {
    _clipboardClearTimer?.cancel();
    _clipboardClearTimer = null;
    if (_copiedToken != null) unawaited(_clearCopiedToken());
    _portController?.dispose();
    super.dispose();
  }

  Future<void> _copyToClipboard(
    String value,
    String copiedMessage, {
    bool autoClearToken = false,
  }) async {
    try {
      await Clipboard.setData(ClipboardData(text: value));
    } on Object {
      // クリップボードが使えない環境では何もしない。
      return;
    }
    if (autoClearToken) {
      _clipboardClearTimer?.cancel();
      _copiedToken = value;
      _clipboardClearTimer = Timer(kWhipTokenClipboardClearDelay, () {
        _clipboardClearTimer = null;
        unawaited(_clearCopiedToken());
      });
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(copiedMessage)));
  }

  Future<void> _clearCopiedToken() async {
    final token = _copiedToken;
    if (token == null) return;
    _copiedToken = null;
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (data?.text != token) return;
      await Clipboard.setData(const ClipboardData(text: ''));
    } on Object {
      // クリップボードが使えない環境では何もしない。
    }
  }

  Future<void> _savePort() async {
    final raw = int.tryParse(_portController?.text ?? '');
    if (raw == null) return;
    await ref.read(whipConfigProvider.notifier).setPort(clampWhipPort(raw));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.appColors;
    final text = context.appText;
    final config = ref.watch(whipConfigProvider).value;
    final server = ref.watch(whipRuntimeProvider).server;
    final port = config?.port ?? kDefaultWhipPort;
    final url = resolvedWhipUrl(server, config);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.voiceWhipSettingsTitle, style: text.section),
        const SizedBox(height: 2),
        Text(l10n.voiceWhipSettingsDescription, style: text.dim),
        const SizedBox(height: 10),
        KeyedSubtree(
          key: const Key('screenShareSettings.whipPreviewToggle'),
          child: VoiceSettingsToggleCard(
            title: l10n.voiceWhipPreviewTitle,
            sub: l10n.voiceWhipPreviewSub,
            value:
                ref.watch(whipPreviewEnabledProvider).value ??
                kDefaultWhipPreviewEnabled,
            onChanged: (v) => unawaited(
              ref.read(whipPreviewEnabledProvider.notifier).setEnabled(v),
            ),
          ),
        ),
        const SizedBox(height: 10),
        MvCard(
          key: const Key('screenShareSettings.whipSection'),
          shadow: false,
          color: colors.cardRaised,
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.voiceWhipUrlTitle, style: text.dim),
              const SizedBox(height: 2),
              Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      url,
                      key: const Key('screenShareSettings.whipUrl'),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: colors.textStrong,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy, size: 16),
                    tooltip: l10n.voiceWhipUrlCopyTooltip,
                    onPressed: () => unawaited(
                      _copyToClipboard(url, l10n.voiceWhipUrlCopied),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(l10n.voiceWhipTokenTitle, style: text.dim),
              const SizedBox(height: 2),
              Row(
                children: [
                  Expanded(
                    child: SelectableText(
                      config == null
                          ? ''
                          : (_tokenRevealed ? config.token : '••••••••••••'),
                      key: const Key('screenShareSettings.whipToken'),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: colors.textStrong,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key(
                      'screenShareSettings.whipToggleTokenVisibility',
                    ),
                    icon: Icon(
                      _tokenRevealed
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 16,
                    ),
                    tooltip: _tokenRevealed
                        ? l10n.voiceWhipTokenHide
                        : l10n.voiceWhipTokenShow,
                    onPressed: config == null
                        ? null
                        : () =>
                              setState(() => _tokenRevealed = !_tokenRevealed),
                  ),
                  IconButton(
                    key: const Key('screenShareSettings.whipCopyToken'),
                    icon: const Icon(Icons.copy, size: 16),
                    tooltip: l10n.voiceWhipTokenCopyTooltip,
                    onPressed: config == null
                        ? null
                        : () => unawaited(
                            _copyToClipboard(
                              config.token,
                              l10n.voiceWhipTokenCopied,
                              autoClearToken: true,
                            ),
                          ),
                  ),
                  IconButton(
                    key: const Key('screenShareSettings.whipRegenerateToken'),
                    icon: const Icon(Icons.refresh, size: 16),
                    tooltip: l10n.voiceWhipTokenRegenerate,
                    onPressed: () {
                      setState(() => _tokenRevealed = false);
                      unawaited(
                        ref.read(whipConfigProvider.notifier).regenerateToken(),
                      );
                    },
                  ),
                ],
              ),
              Text(l10n.voiceWhipTokenRegenerateNote, style: text.dim),
              const SizedBox(height: 10),
              Text(l10n.voiceWhipPortTitle, style: text.dim),
              const SizedBox(height: 4),
              Row(
                children: [
                  SizedBox(
                    width: 120,
                    child: TextField(
                      key: const Key('screenShareSettings.whipPortField'),
                      controller: _portControllerFor(port),
                      keyboardType: TextInputType.number,
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                  const SizedBox(width: 10),
                  TextButton(
                    key: const Key('screenShareSettings.whipPortSave'),
                    onPressed: () => unawaited(_savePort()),
                    child: Text(l10n.voiceWhipPortSave),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                formatWhipServerState(server, l10n),
                key: const Key('screenShareSettings.whipServerState'),
                style: TextStyle(
                  fontSize: 11.5,
                  color: server is WhipServerStartFailed
                      ? colors.danger
                      : colors.textMuted,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        MvCard(
          shadow: false,
          color: colors.cardRaised,
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.voiceWhipRecommendedTitle, style: text.dim),
              const SizedBox(height: 4),
              Text(l10n.voiceWhipRecommendedBody, style: text.dim),
            ],
          ),
        ),
      ],
    );
  }
}
