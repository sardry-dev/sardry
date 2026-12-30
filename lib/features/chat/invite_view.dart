// 招待されているルームの参加・辞退画面。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/navigation.dart';
import '../../app/theme.dart';
import '../../app/ui_action.dart';
import '../../app/widgets/mv_card.dart';
import '../spaces/join_error_format.dart';
import '../spaces/space_actions.dart';

class InviteView extends ConsumerStatefulWidget {
  const InviteView({super.key, required this.room});
  final Room room;

  @override
  ConsumerState<InviteView> createState() => _InviteViewState();
}

class _InviteViewState extends ConsumerState<InviteView> {
  final Set<String> _busyRoomIds = {};

  Future<void> _run(
    String roomId,
    Future<void> Function() action, {
    required String errorMessage,
    String Function(Object error)? formatError,
  }) async {
    if (_busyRoomIds.contains(roomId)) return;
    setState(() => _busyRoomIds.add(roomId));
    try {
      await runUiAction(
        context,
        action,
        errorMessage: errorMessage,
        formatError: formatError,
      );
    } finally {
      _busyRoomIds.remove(roomId);
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = context.appText;
    final room = widget.room;

    final l10n = context.l10n;
    final busy = _busyRoomIds.contains(room.id);
    return Center(
      child: MvCard(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              room.getLocalizedDisplayname(),
              style: text.header.copyWith(fontSize: 18),
            ),
            const SizedBox(height: 8),
            Text(l10n.chatInviteBody, style: text.dim),
            const SizedBox(height: 16),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                OutlinedButton(
                  onPressed: busy
                      ? null
                      : () => unawaited(
                          _run(room.id, () async {
                            // 辞退するとこの画面は破棄されるので、ref は await の前に読んでおく。
                            final nav = ref.read(navProvider.notifier);
                            await room.leave();
                            nav.clearRoom();
                          }, errorMessage: l10n.chatDeclineInviteFailed),
                        ),
                  child: Text(l10n.chatDeclineInvite),
                ),
                const SizedBox(width: 12),
                FilledButton(
                  onPressed: busy
                      ? null
                      : () => unawaited(
                          _run(
                            room.id,
                            () => joinInvitedRoom(room),
                            errorMessage: l10n.chatJoinRoomFailed,
                            formatError: (e) => formatJoinRoomError(e, l10n),
                          ),
                        ),
                  child: Text(l10n.chatJoin),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
