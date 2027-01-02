// 設定画面の「ルーム・スペース別の通知設定」一覧。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../app/ui_action.dart';
import '../../app/widgets/mv_avatar.dart';
import '../../app/widgets/mv_card.dart';
import '../../core/client_manager.dart';
import '../../l10n/generated/app_localizations.dart';
import '../notifications/room_notification_dialog.dart';
import '../notifications/room_notification_provider.dart';
import '../notifications/room_notification_rules.dart';
import '../spaces/space_tree.dart';

class _NotificationEntry {
  const _NotificationEntry({
    required this.group,
    required this.id,
    required this.name,
    required this.subtitle,
    required this.level,
    this.space,
    this.room,
    this.avatarMxc,
    this.seed = '',
    this.isDm = false,
    this.isVoice = false,
  });

  /// 0: スペース / 1: カテゴリ / 2: ルーム・DM。
  final int group;
  final String id;
  final String name;
  final String subtitle;
  final RoomNotificationLevel level;
  final Room? space;
  final Room? room;
  final Uri? avatarMxc;
  final String seed;
  final bool isDm;
  final bool isVoice;
}

/// 既定以外の通知設定を持つスペース・カテゴリ・ルームの一覧セクション。
class PerRoomNotificationList extends ConsumerWidget {
  const PerRoomNotificationList({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final text = context.appText;
    final l10n = context.l10n;
    final client = ref.watch(clientProvider);
    ref.watch(syncTickProvider);
    final overrides = ref.watch(roomNotificationProvider);
    final entries = _collectEntries(client, overrides, l10n);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(l10n.settingsNotificationsPerRoomTitle, style: text.category),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
              decoration: BoxDecoration(
                color: colors.accentSurface,
                borderRadius: MvRadius.brPill,
                border: Border.all(
                  color: colors.accent.withValues(alpha: 0.55),
                ),
              ),
              child: Text(
                '${entries.length}',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: colors.accentText,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (entries.isEmpty)
          MvCard(
            shadow: false,
            color: colors.cardRaised,
            padding: const EdgeInsets.all(14),
            child: Text(
              l10n.settingsNotificationsPerRoomEmpty,
              style: text.dim,
            ),
          )
        else
          MvCard(
            shadow: false,
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                for (var i = 0; i < entries.length; i++) ...[
                  _buildEntry(context, ref, entries[i], l10n),
                  if (i != entries.length - 1)
                    Divider(height: 1, color: colors.border),
                ],
              ],
            ),
          ),
      ],
    );
  }

  List<_NotificationEntry> _collectEntries(
    Client client,
    RoomNotificationOverrides overrides,
    AppLocalizations l10n,
  ) {
    final entries = <_NotificationEntry>[];
    final spaces = client.rooms
        .where((r) => r.isSpace && r.membership == Membership.join)
        .toList();
    final rootIds = topLevelSpaces(client).map((r) => r.id).toSet();
    // 複数スペース・親子スペースに属する場合はトップレベルスペースを優先し、ID 順で決定的に選ぶ。
    final orderedSpaces = List<Room>.of(spaces)
      ..sort((a, b) {
        final aIsRoot = rootIds.contains(a.id) ? 0 : 1;
        final bIsRoot = rootIds.contains(b.id) ? 0 : 1;
        final r = aIsRoot.compareTo(bIsRoot);
        return r != 0 ? r : a.id.compareTo(b.id);
      });
    final parentSpaceName = <String, String>{};
    for (final space in orderedSpaces) {
      final name = space.getLocalizedDisplayname();
      for (final child in space.spaceChildren) {
        final id = child.roomId;
        if (id == null || id.isEmpty) continue;
        parentSpaceName.putIfAbsent(id, () => name);
      }
    }
    for (final space in spaces) {
      if (!readSpaceMuted(space, overrides: overrides.spaceMuted)) continue;
      final isCategory = !rootIds.contains(space.id);
      entries.add(
        _NotificationEntry(
          group: isCategory ? 1 : 0,
          id: space.id,
          name: space.getLocalizedDisplayname(),
          subtitle: isCategory
              ? l10n.settingsNotificationsTypeCategory
              : l10n.settingsNotificationsSpaceMutedSub,
          level: RoomNotificationLevel.muted,
          space: space,
          avatarMxc: space.avatar,
          seed: space.id,
        ),
      );
    }
    for (final room in client.rooms) {
      if (room.membership != Membership.join || room.isSpace) continue;
      final level = readRoomLevel(
        client,
        room.id,
        overrides: overrides.roomLevels,
      );
      if (level == RoomNotificationLevel.all) continue;
      final isDm = room.isDirectChat;
      final subtitle = isDm
          ? l10n.settingsNotificationsTypeDm
          : parentSpaceName[room.id] ?? '';
      entries.add(
        _NotificationEntry(
          group: 2,
          id: room.id,
          name: room.getLocalizedDisplayname(),
          subtitle: subtitle,
          level: level,
          room: room,
          avatarMxc: room.avatar,
          seed: room.directChatMatrixID ?? room.id,
          isDm: isDm,
          isVoice: isVoiceRoom(room),
        ),
      );
    }
    entries.sort((a, b) {
      final g = a.group.compareTo(b.group);
      if (g != 0) return g;
      final n = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return n != 0 ? n : a.id.compareTo(b.id);
    });
    return entries;
  }

  Widget _buildEntry(
    BuildContext context,
    WidgetRef ref,
    _NotificationEntry entry,
    AppLocalizations l10n,
  ) {
    final colors = context.appColors;
    final text = context.appText;
    final muted = entry.level == RoomNotificationLevel.muted;

    final Widget leading;
    if (entry.space != null) {
      leading = MvAvatar(
        name: entry.name,
        seed: entry.seed,
        mxc: entry.avatarMxc,
        size: 32,
        square: true,
      );
    } else if (entry.isDm) {
      leading = MvAvatar(
        name: entry.name,
        seed: entry.seed,
        mxc: entry.avatarMxc,
        size: 32,
      );
    } else if (entry.isVoice) {
      leading = Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: colors.input,
          borderRadius: MvRadius.brMd,
        ),
        alignment: Alignment.center,
        child: Icon(
          Icons.volume_up_outlined,
          size: 17,
          color: colors.textMuted,
        ),
      );
    } else {
      leading = Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: colors.input,
          borderRadius: MvRadius.brMd,
        ),
        alignment: Alignment.center,
        child: Text(
          '#',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: colors.textMuted,
          ),
        ),
      );
    }

    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: muted ? colors.cardRaised : colors.accentSurface,
        borderRadius: MvRadius.brPill,
        border: Border.all(
          color: muted ? colors.border : colors.accent.withValues(alpha: 0.55),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            muted ? Icons.notifications_off_outlined : Icons.alternate_email,
            size: 12,
            color: muted ? colors.textMuted : colors.accentText,
          ),
          const SizedBox(width: 4),
          Text(
            muted
                ? l10n.roomNotificationMuted
                : l10n.roomNotificationMentionsShort,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: muted ? colors.textMuted : colors.accentText,
            ),
          ),
        ],
      ),
    );

    final resetButton = TextButton(
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        visualDensity: VisualDensity.compact,
        foregroundColor: colors.text,
        side: BorderSide(color: colors.border),
        shape: const RoundedRectangleBorder(borderRadius: MvRadius.brSm),
      ),
      onPressed: () {
        if (entry.space != null) {
          unawaited(
            runUiAction(
              context,
              () => ref
                  .read(roomNotificationProvider.notifier)
                  .setSpaceMuted(entry.id, false),
              errorMessage: l10n.spaceMuteUpdateFailed,
            ),
          );
        } else {
          unawaited(
            runUiAction(
              context,
              () => ref
                  .read(roomNotificationProvider.notifier)
                  .setRoomLevel(entry.id, RoomNotificationLevel.all),
              errorMessage: l10n.roomNotificationUpdateFailed,
            ),
          );
        }
      },
      child: Text(
        l10n.settingsNotificationsResetToDefault,
        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
      ),
    );

    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: colors.textStrong,
                  ),
                ),
                if (entry.subtitle.isNotEmpty)
                  Text(
                    entry.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.dim,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          chip,
          const SizedBox(width: 8),
          resetButton,
        ],
      ),
    );

    final room = entry.room;
    if (room == null) return content;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: MvRadius.brSm,
        onTap: () {
          if (!context.mounted) return;
          unawaited(showRoomNotificationDialog(context, ref, room: room));
        },
        child: content,
      ),
    );
  }
}
