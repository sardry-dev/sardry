// チャット画面のヘッダー。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/navigation.dart';
import '../../app/responsive.dart';
import '../../app/theme.dart';
import '../../app/widgets/mv_card.dart';
import '../../core/client_manager.dart';
import '../notifications/room_notification_provider.dart';
import '../notifications/room_notification_rules.dart';
import '../spaces/space_tree.dart';
import 'chat_settings_button.dart';
import 'members_toggle.dart';
import 'threads_toggle.dart';

class ChatHeader extends ConsumerWidget {
  const ChatHeader({
    super.key,
    required this.room,
    this.onOpenDrawer,
    this.onOpenMembers,
  });
  final Room room;
  final VoidCallback? onOpenDrawer;
  final VoidCallback? onOpenMembers;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final text = context.appText;
    final l10n = context.l10n;

    final compact = isCompactLayout(context);
    final isDesktop = ref.watch(isDesktopPlatformProvider);
    final voice = isVoiceRoom(room);
    final title = room.getLocalizedDisplayname();
    final client = ref.watch(clientProvider);
    final overrides = ref.watch(roomNotificationProvider);
    final effective = resolveRoomNotification(
      client,
      room,
      overrides: overrides,
    );
    return SizedBox(
      height: MvSize.headerHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            if (onOpenDrawer != null)
              IconButton(onPressed: onOpenDrawer, icon: const Icon(Icons.menu)),
            if (room.isDirectChat)
              Icon(Icons.alternate_email, size: 20, color: colors.textDim)
            else if (voice)
              Icon(Icons.volume_up, size: 20, color: colors.accentBright)
            else
              Text(
                '#',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: colors.accentBright,
                ),
              ),
            const SizedBox(width: 8),
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      title,
                      overflow: TextOverflow.ellipsis,
                      style: text.header.copyWith(fontSize: 16),
                    ),
                  ),
                  if (room.encrypted) ...[
                    const SizedBox(width: 8),
                    const MvTag('E2EE', icon: Icons.lock_outline),
                  ],
                  if (effective.isMuted) ...[
                    const SizedBox(width: 8),
                    Tooltip(
                      message: effective.mutedBySpace
                          ? l10n.roomNotificationMutedBySpaceTooltip(
                              effective.mutedSpaceName ?? '',
                            )
                          : l10n.roomNotificationMutedTooltip,
                      child: Icon(
                        Icons.notifications_off_outlined,
                        size: 15,
                        color: colors.textMuted,
                      ),
                    ),
                  ],
                  if (!compact && room.topic.isNotEmpty) ...[
                    const SizedBox(width: 12),
                    Flexible(
                      flex: 2,
                      child: Text(
                        room.topic,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.dim.copyWith(fontSize: 12),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (voice) ...[
              MvRoundButton(
                icon: Icons.graphic_eq,
                tooltip: l10n.chatCallView,
                onPressed: () =>
                    ref.read(navProvider.notifier).setMainView(MainView.voice),
              ),
              const SizedBox(width: 6),
            ],
            const ThreadsToggle(),
            const SizedBox(width: 6),
            if (isDesktop) ...[
              MembersToggle(onOpenMembers: compact ? onOpenMembers : null),
              const SizedBox(width: 6),
            ],
            ChatSettingsButton(room: room),
          ],
        ),
      ),
    );
  }
}
