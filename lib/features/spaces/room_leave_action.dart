// ルームから退出する確認ダイアログと右クリックメニュー。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/navigation.dart';
import '../../app/theme.dart';
import '../../app/ui_action.dart';
import '../../app/widgets/sardry_popup_menu.dart';
import '../../core/client_manager.dart';
import '../notifications/room_notification_dialog.dart';
import '../notifications/room_notification_provider.dart';
import '../voice/voice_models.dart';
import '../voice/voice_providers.dart';
import 'invite_actions.dart';
import 'invite_dialog.dart';

/// 退出処理中のルーム ID（同一ルームの二重実行を防ぐ）。
final Set<String> _leavingRoomIds = {};

/// 対象ルームで通話中（接続失敗を含む）か。
bool _isInCallFor(VoiceCallState call, String roomId) =>
    call.roomId == roomId &&
    (call.isActive || call.status == VoiceConnectionStatus.failed);

/// 確認ダイアログを出し、確定したら通話を切断してルームから退出する。
Future<void> confirmAndLeaveRoom(
  BuildContext context,
  WidgetRef ref,
  Room room,
) async {
  if (!_leavingRoomIds.add(room.id)) return;
  try {
    final l10n = context.l10n;
    final colors = context.appColors;
    final nav = ref.read(navProvider.notifier);
    final roomName = room.getLocalizedDisplayname();
    final call =
        ref.read(voiceCallStateProvider).value ?? const VoiceCallState();
    final shouldLeaveVoice = _isInCallFor(call, room.id);
    final voiceController = shouldLeaveVoice
        ? ref.read(voiceControllerProvider)
        : null;

    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.roomLeaveConfirmTitle),
        content: Text(l10n.roomLeaveConfirmBody(roomName)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: colors.danger,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.roomLeaveAction),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (!context.mounted) return;
    await runUiAction(context, () async {
      if (voiceController != null) {
        await voiceController.leave();
      }
      await room.leave();
      nav.onRoomLeft(room.id);
    }, errorMessage: l10n.roomLeaveFailed);
  } finally {
    _leavingRoomIds.remove(room.id);
  }
}

/// ルームの右クリック（モバイルは長押し）メニューを表示する。
Future<void> showRoomContextMenu(
  BuildContext context,
  WidgetRef ref, {
  required Room room,
  required Offset position,
  String? contextSpaceId,
  String? contextCategoryId,
}) async {
  final l10n = context.l10n;
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final local = overlay.globalToLocal(position);
  final selected = await showMenu<String>(
    context: context,
    constraints: SardryPopupMenu.constraints,
    position: RelativeRect.fromLTRB(
      local.dx,
      local.dy,
      overlay.size.width - local.dx,
      overlay.size.height - local.dy,
    ),
    items: [
      buildRoomNotificationMenuItem<String>(
        context: context,
        room: room,
        client: ref.read(clientProvider),
        overrides: ref.read(roomNotificationProvider),
        value: 'notification-settings',
        contextSpaceId: contextSpaceId,
        contextCategoryId: contextCategoryId,
      ),
      if (!room.isDirectChat && canInviteToRoom(room))
        SardryPopupMenuActionItem<String>(
          value: 'invite-user',
          icon: Icons.person_add_outlined,
          label: l10n.inviteUserMenu,
        ),
      const PopupMenuDivider(height: SardryPopupMenu.dividerHeight),
      SardryPopupMenuActionItem<String>(
        value: 'leave',
        icon: Icons.logout,
        label: l10n.roomLeave,
        danger: true,
      ),
    ],
  );
  if (selected == 'notification-settings') {
    if (!context.mounted) return;
    await showRoomNotificationDialog(
      context,
      ref,
      room: room,
      contextSpaceId: contextSpaceId,
      contextCategoryId: contextCategoryId,
    );
    return;
  }
  if (selected == 'invite-user') {
    if (!context.mounted) return;
    await showInviteUserDialog(context, room: room);
    return;
  }
  if (selected != 'leave') return;
  if (!context.mounted) return;
  await confirmAndLeaveRoom(context, ref, room);
}
