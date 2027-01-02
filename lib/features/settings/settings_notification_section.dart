// 設定画面の通知節。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../app/widgets/mv_card.dart';
import '../../platform/background_fetch_channel.dart';
import '../../platform/notification_settings.dart';
import 'settings_background_fetch_card.dart';

class SettingsNotificationSection extends ConsumerWidget {
  const SettingsNotificationSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final text = context.appText;

    final l10n = context.l10n;
    final s =
        ref.watch(notificationSettingsProvider).value ??
        const NotificationSettings();
    final n = ref.read(notificationSettingsProvider.notifier);
    Widget toggle(
      String title,
      bool value,
      NotificationSettings Function(bool) f, {
      String? sub,
      bool enabled = true,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: MvCard(
        shadow: false,
        color: colors.cardRaised,
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      color: enabled ? null : colors.textMuted,
                    ),
                  ),
                  if (sub != null) Text(sub, style: text.handle),
                ],
              ),
            ),
            Switch(
              value: value,
              onChanged: enabled
                  ? (v) => unawaited(n.change((_) => f(v)))
                  : null,
            ),
          ],
        ),
      ),
    );
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        toggle(
          l10n.settingsNotificationsShow,
          s.enabled,
          (v) => s.copyWith(enabled: v),
        ),
        toggle(
          l10n.settingsNotificationsMentionsOnly,
          s.mentionsAndDmsOnly,
          (v) => s.copyWith(mentionsAndDmsOnly: v),
          sub: l10n.settingsNotificationsMentionsOnlySub,
          enabled: s.enabled,
        ),
        toggle(
          l10n.settingsNotificationsSound,
          s.playSound,
          (v) => s.copyWith(playSound: v),
          enabled: s.enabled,
        ),
        const SizedBox(height: 8),
        Text(l10n.settingsNotificationsFocusedNote, style: text.dim),
        if (ref.watch(backgroundFetchSupportedProvider)) ...[
          const SizedBox(height: 16),
          const SettingsBackgroundFetchCard(),
        ],
      ],
    );
  }
}
