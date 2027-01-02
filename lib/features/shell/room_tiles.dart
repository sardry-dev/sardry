// サイドバーのテキストルーム・ボイスルームの行。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/navigation.dart';
import '../../app/theme.dart';
import '../../app/ui_action.dart';
import '../../app/widgets/mv_card.dart';
import '../../core/client_manager.dart';
import '../chat/unread_badges.dart';
import '../notifications/room_notification_provider.dart';
import '../notifications/room_notification_rules.dart';
import '../spaces/join_error_format.dart';
import '../spaces/room_leave_action.dart';
import '../spaces/space_actions.dart';
import '../spaces/space_tree.dart';
import '../voice/voice_models.dart';
import '../voice/voice_providers.dart';
import 'sidebar_tile.dart';
import 'voice_participant_row.dart';

/// 参加処理中のルーム ID（同一ルームの二重タップで重複リクエストしない）。
final Set<String> _joiningRoomIds = {};

/// 未参加なら参加してから開く。参加できなければスナックバーで知らせて false を返す。
Future<bool> _openOrJoin(
  BuildContext context,
  WidgetRef ref,
  RoomEntry entry, {
  MainView view = MainView.chat,
}) async {
  if (!_joiningRoomIds.add(entry.roomId)) return false;
  var ok = false;
  try {
    final client = ref.read(clientProvider);
    final nav = ref.read(navProvider.notifier);
    final spaceId = ref.read(navProvider).spaceId;
    final l10n = context.l10n;
    await runUiAction(
      context,
      () async {
        if (!entry.joined) {
          await joinRoom(client, entry);
          if (!context.mounted) return;
          // 未参加の子スペースに参加した場合だけ階層を取り直す。
          if (spaceId != null && !entry.parentSpaceJoined) {
            ref.invalidate(spaceHierarchyProvider(spaceId));
          }
        }
        if (!context.mounted) return;
        nav.openRoom(entry.roomId, view: view);
        ok = true;
      },
      errorMessage: l10n.shellJoinRoomFailed,
      formatError: (e) => formatJoinRoomError(e, l10n),
    );
  } finally {
    _joiningRoomIds.remove(entry.roomId);
  }
  return ok;
}

/// ルームの未読情報。参加済みルームは SDK の Room から集計し、
/// 未参加・招待中など参加済みでない場合（Room を取得できない場合を含む）は
/// RoomEntry の値で補う。
UnreadInfo _unreadOfEntry(
  RoomEntry entry,
  Room? room,
  RoomNotificationLevel level,
) => room != null && room.membership == Membership.join
    ? unreadOf(room, level: level)
    : UnreadInfo(
        unread: entry.unread > 0 || entry.highlight > 0,
        notifications: entry.unread,
        mentions: entry.highlight,
      );

class TextRoomTile extends ConsumerWidget {
  const TextRoomTile({
    super.key,
    required this.entry,
    required this.selected,
    this.onNavigate,
    this.parentMuted = false,
    this.contextSpaceId,
    this.contextCategoryId,
  });
  final RoomEntry entry;
  final bool selected;
  final VoidCallback? onNavigate;
  final bool parentMuted;
  final String? contextSpaceId;
  final String? contextCategoryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final text = context.appText;

    final client = ref.watch(clientProvider);
    final overrides = ref.watch(roomNotificationProvider);
    final room = entry.joined ? client.getRoomById(RoomId(entry.roomId)) : null;
    final effective = room != null && room.membership == Membership.join
        ? resolveRoomNotification(
            client,
            room,
            overrides: overrides,
            contextSpaceId: contextSpaceId,
            contextCategoryId: contextCategoryId,
          )
        : const EffectiveRoomNotification();
    final muted = parentMuted || effective.isMuted;
    final unreadInfo = muted
        ? UnreadInfo.none
        : _unreadOfEntry(entry, room, effective.effectiveLevel);
    final unread = unreadInfo.unread;
    final style = selected
        ? text.room.copyWith(
            color: colors.accentText,
            fontWeight: FontWeight.w700,
          )
        : muted
        ? text.room.copyWith(color: colors.textDim)
        : unread
        ? text.room.copyWith(
            color: colors.textStrong,
            fontWeight: FontWeight.w700,
          )
        : entry.joined
        ? text.room
        : text.room.copyWith(color: colors.textDim);
    return SidebarTile(
      selected: selected,
      onTap: () async {
        if (!await _openOrJoin(context, ref, entry)) return;
        if (!context.mounted) return;
        onNavigate?.call();
      },
      onContextMenu: room == null || room.membership != Membership.join
          ? null
          : (position) => unawaited(
              showRoomContextMenu(
                context,
                ref,
                room: room,
                position: position,
                contextSpaceId: contextSpaceId,
                contextCategoryId: contextCategoryId,
              ),
            ),
      leading: Text(
        '#',
        style: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: selected ? colors.accentBright : colors.textDim,
        ),
      ),
      unreadDot: unread && !selected,
      title: Text(entry.name, overflow: TextOverflow.ellipsis, style: style),
      trailing: [
        if (unreadInfo.mentions > 0) MvCountBadge(unreadInfo.mentions),
        if (selected && entry.encrypted)
          Icon(Icons.lock_outline, size: 14, color: colors.accentBright),
        if (!entry.joined)
          Text(
            context.l10n.shellJoin,
            style: TextStyle(fontSize: 10.5, color: colors.textDim),
          ),
        if (muted)
          Icon(
            Icons.notifications_off_outlined,
            size: 14,
            color: colors.textDim,
          ),
      ],
    );
  }
}

/// ボイスルームと、その下の参加者（自分が参加していなくても表示する）。
class VoiceRoomTile extends ConsumerWidget {
  const VoiceRoomTile({
    super.key,
    required this.entry,
    required this.selected,
    this.onNavigate,
    this.parentMuted = false,
    this.contextSpaceId,
    this.contextCategoryId,
  });
  final RoomEntry entry;
  final bool selected;
  final VoidCallback? onNavigate;
  final bool parentMuted;
  final String? contextSpaceId;
  final String? contextCategoryId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final text = context.appText;

    final participants =
        ref.watch(roomVoiceParticipantsProvider(entry.roomId)).value ??
        const [];
    final call =
        ref.watch(voiceCallStateProvider).value ?? const VoiceCallState();
    final inThis = call.roomId == entry.roomId && call.isActive;
    final streamingKeys = inThis
        ? {for (final s in call.videoStreams) s.participantKey}
        : const <String>{};
    final active = participants.isNotEmpty;
    final client = ref.watch(clientProvider);
    final overrides = ref.watch(roomNotificationProvider);
    final room = entry.joined ? client.getRoomById(RoomId(entry.roomId)) : null;
    final effective = room != null && room.membership == Membership.join
        ? resolveRoomNotification(
            client,
            room,
            overrides: overrides,
            contextSpaceId: contextSpaceId,
            contextCategoryId: contextCategoryId,
          )
        : const EffectiveRoomNotification();
    final muted = parentMuted || effective.isMuted;
    final unreadInfo = muted
        ? UnreadInfo.none
        : _unreadOfEntry(entry, room, effective.effectiveLevel);
    final unread = unreadInfo.unread;

    final header = SidebarTile(
      selected: selected && !active,
      onTap: () async {
        if (!await _openOrJoin(context, ref, entry, view: MainView.voice)) {
          return;
        }
        if (!context.mounted) return;
        onNavigate?.call();
      },
      onContextMenu: room == null || room.membership != Membership.join
          ? null
          : (position) => unawaited(
              showRoomContextMenu(
                context,
                ref,
                room: room,
                position: position,
                contextSpaceId: contextSpaceId,
                contextCategoryId: contextCategoryId,
              ),
            ),
      // ボイスルームを選択していてもチャットが表示されているとは限らないため、
      // 選択中でも未読ドットを表示する。チャットを開いて既読になると
      // syncTickProvider の更新で消える。
      unreadDot: unread,
      leading: Icon(
        Icons.volume_up_outlined,
        size: 17,
        color: inThis || selected ? colors.accentBright : colors.textDim,
      ),
      title: Text(
        entry.name,
        overflow: TextOverflow.ellipsis,
        style: inThis || selected
            ? text.room.copyWith(
                color: colors.accentText,
                fontWeight: FontWeight.w700,
              )
            : muted
            ? text.room.copyWith(color: colors.textDim)
            : unread
            ? text.room.copyWith(
                color: colors.textStrong,
                fontWeight: FontWeight.w700,
              )
            : entry.joined
            ? text.room
            : text.room.copyWith(color: colors.textDim),
      ),
      trailing: [
        if (unreadInfo.mentions > 0) MvCountBadge(unreadInfo.mentions),
        if (!entry.joined && !inThis)
          Text(
            context.l10n.shellJoin,
            style: TextStyle(fontSize: 10.5, color: colors.textDim),
          ),
        if (active)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
            decoration: BoxDecoration(
              color: inThis ? colors.accentSurface : colors.input,
              borderRadius: MvRadius.brPill,
            ),
            child: Text(
              context.l10n.shellParticipantCount(participants.length),
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: inThis ? colors.accentText : colors.textMuted,
              ),
            ),
          ),
        if (muted)
          Icon(
            Icons.notifications_off_outlined,
            size: 14,
            color: colors.textDim,
          ),
      ],
    );

    final list = [
      for (final p in participants)
        VoiceParticipantRow(
          key: ValueKey(p.key),
          participant: p,
          roomId: entry.roomId,
          isStreaming: inThis ? streamingKeys.contains(p.key) : p.isStreaming,
          enableAudioMenu: inThis,
        ),
    ];

    if (!active) return header;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [header, ...list],
    );
  }
}
