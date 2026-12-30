// ルームから退出する確認ダイアログと右クリックメニュー。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/navigation.dart';
import '../../app/theme.dart';
import '../../app/ui_action.dart';
import '../voice/voice_models.dart';
import '../voice/voice_providers.dart';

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
}) async {
  final l10n = context.l10n;
  final colors = context.appColors;
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final local = overlay.globalToLocal(position);
  final selected = await showMenu<String>(
    context: context,
    position: RelativeRect.fromLTRB(
      local.dx,
      local.dy,
      overlay.size.width - local.dx,
      overlay.size.height - local.dy,
    ),
    items: [
      PopupMenuItem(
        value: 'leave',
        child: Text(l10n.roomLeave, style: TextStyle(color: colors.danger)),
      ),
    ],
  );
  if (selected != 'leave') return;
  if (!context.mounted) return;
  await confirmAndLeaveRoom(context, ref, room);
}
