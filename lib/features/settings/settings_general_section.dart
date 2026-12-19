// 設定画面の一般節（画像の自動読み込み条件など）。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../app/widgets/mv_card.dart';
import 'general_settings.dart';
import 'settings_widgets.dart';

class SettingsGeneralSection extends ConsumerWidget {
  const SettingsGeneralSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final s =
        ref.watch(generalSettingsProvider).value ?? const GeneralSettings();
    final n = ref.read(generalSettingsProvider.notifier);

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(l10n.settingsGeneralImageLoadTitle, style: MvText.section),
        const SizedBox(height: 6),
        Text(l10n.settingsGeneralImageLoadDescription, style: MvText.dim),
        const SizedBox(height: 10),
        for (final mode in ImageAutoLoadMode.values)
          SettingsChoiceCard(
            selected: s.imageAutoLoadMode == mode,
            title: mode.label(l10n),
            subtitle: mode.description(l10n),
            tapKey: Key('settings.imageAutoLoad.${mode.name}'),
            onTap: () => unawaited(
              n.change((cur) => cur.copyWith(imageAutoLoadMode: mode)),
            ),
          ),
        const SizedBox(height: 24),
        Text(l10n.settingsGeneralVoiceTitle, style: MvText.section),
        const SizedBox(height: 10),
        MvCard(
          shadow: false,
          color: MvColors.cardRaised,
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          child: MergeSemantics(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.settingsGeneralAutoWatchVideoStreams,
                        style: const TextStyle(fontSize: 13),
                      ),
                      Text(
                        l10n.settingsGeneralAutoWatchVideoStreamsSub,
                        style: MvText.handle,
                      ),
                    ],
                  ),
                ),
                Switch(
                  key: const Key('settings.autoWatchVideoStreams'),
                  value: s.autoWatchVideoStreams,
                  onChanged: (v) => unawaited(
                    n.change((cur) => cur.copyWith(autoWatchVideoStreams: v)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
