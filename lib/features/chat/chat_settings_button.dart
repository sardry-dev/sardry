// チャット・ボイスルームの設定メニュー。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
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
    final settings = showDisplaySettings
        ? ref.watch(chatSettingsProvider).value ?? const ChatSettings()
        : const ChatSettings();
    return PopupMenuButton<String>(
      tooltip: l10n.roomSettings,
      offset: const Offset(0, 40),
      onSelected: (value) {
        if (value == 'toggle-thread-replies') {
          unawaited(
            ref
                .read(chatSettingsProvider.notifier)
                .change(
                  (cur) => cur.copyWith(
                    showThreadRepliesInTimeline:
                        !cur.showThreadRepliesInTimeline,
                  ),
                ),
          );
        } else if (value == 'leave') {
          if (!context.mounted) return;
          unawaited(confirmAndLeaveRoom(context, ref, room));
        }
      },
      itemBuilder: (context) => [
        if (showDisplaySettings)
          CheckedPopupMenuItem<String>(
            value: 'toggle-thread-replies',
            checked: settings.showThreadRepliesInTimeline,
            child: Text(l10n.chatThreadRepliesShowInTimeline),
          ),
        if (showDisplaySettings && canLeave) const PopupMenuDivider(),
        if (canLeave)
          PopupMenuItem<String>(
            value: 'leave',
            child: Text(l10n.roomLeave, style: TextStyle(color: colors.danger)),
          ),
      ],
      child: Material(
        color: colors.input,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: SizedBox.square(
          dimension: 34,
          child: Icon(Icons.settings_outlined, size: 18, color: colors.text),
        ),
      ),
    );
  }
}
