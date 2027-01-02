// チャット・ボイスルームの設定メニュー。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../app/widgets/sardry_popup_menu.dart';
import '../../core/client_manager.dart';
import '../notifications/room_notification_dialog.dart';
import '../notifications/room_notification_provider.dart';
import '../spaces/room_leave_action.dart';
import 'chat_settings.dart';

class ChatSettingsButton extends ConsumerWidget {
  const ChatSettingsButton({
    super.key,
    required this.room,
    this.showDisplaySettings = true,
  });

  final Room room;

  /// 表示設定（スレッド返信のインライン表示）をメニューに含めるか。
  final bool showDisplaySettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canLeave = room.membership == Membership.join;
    if (!showDisplaySettings && !canLeave) return const SizedBox.shrink();
    final colors = context.appColors;
    final l10n = context.l10n;
    final overrides = ref.watch(roomNotificationProvider);
    final client = canLeave ? ref.read(clientProvider) : null;
    final settings = showDisplaySettings
        ? ref.watch(chatSettingsProvider).value ?? const ChatSettings()
        : const ChatSettings();
    return PopupMenuButton<String>(
      tooltip: l10n.roomSettings,
      offset: const Offset(0, 40),
      constraints: SardryPopupMenu.constraints,
      onSelected: (value) {
        if (value == 'notification-settings') {
          if (!context.mounted) return;
          unawaited(showRoomNotificationDialog(context, ref, room: room));
          return;
        }
        if (value == 'leave') {
          if (!context.mounted) return;
          unawaited(confirmAndLeaveRoom(context, ref, room));
        }
      },
      itemBuilder: (context) => [
        if (canLeave)
          buildRoomNotificationMenuItem<String>(
            context: context,
            room: room,
            client: client!,
            overrides: overrides,
            value: 'notification-settings',
          ),
        if (showDisplaySettings)
          SardryPopupMenuToggleItem<String>(
            icon: Icons.forum_outlined,
            label: l10n.chatThreadRepliesShowInTimeline,
            value: settings.showThreadRepliesInTimeline,
            onChanged: (next) {
              if (!context.mounted) return false;
              unawaited(
                ref
                    .read(chatSettingsProvider.notifier)
                    .change(
                      (cur) => cur.copyWith(showThreadRepliesInTimeline: next),
                    ),
              );
              return true;
            },
          ),
        if (showDisplaySettings && canLeave)
          const PopupMenuDivider(height: SardryPopupMenu.dividerHeight),
        if (canLeave)
          SardryPopupMenuActionItem<String>(
            value: 'leave',
            icon: Icons.logout,
            label: l10n.roomLeave,
            danger: true,
          ),
      ],
      child: Material(
        color: colors.input,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: SizedBox.square(
          dimension: 34,
          child: Icon(Icons.more_horiz, size: 18, color: colors.text),
        ),
      ),
    );
  }
}
