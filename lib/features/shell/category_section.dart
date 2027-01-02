// サイドバーのカテゴリ節（折りたたみとルーム一覧）。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/navigation.dart';
import '../../app/theme.dart';
import '../../app/widgets/sardry_popup_menu.dart';
import '../../core/client_manager.dart';
import '../notifications/room_notification_dialog.dart';
import '../notifications/room_notification_provider.dart';
import '../notifications/room_notification_rules.dart';
import '../spaces/space_actions.dart';
import '../spaces/space_tree.dart';
import 'room_tiles.dart';

class CategorySection extends ConsumerStatefulWidget {
  const CategorySection({
    super.key,
    required this.category,
    required this.space,
    required this.canManage,
    this.onNavigate,
  });

  final RoomCategory category;
  final Room space;
  final bool canManage;
  final VoidCallback? onNavigate;

  @override
  ConsumerState<CategorySection> createState() => _CategorySectionState();
}

class _CategorySectionState extends ConsumerState<CategorySection> {
  bool _collapsed = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.appText;

    final cat = widget.category;
    final nav = ref.watch(navProvider);
    final client = ref.watch(clientProvider);
    final overrides = ref.watch(roomNotificationProvider);
    final parent = cat.isDefault
        ? widget.space
        : client.getRoomById(RoomId(cat.id));
    final spaceMuted = readSpaceMuted(
      widget.space,
      overrides: overrides.spaceMuted,
    );
    final canToggleCategory =
        !cat.isDefault &&
        parent != null &&
        parent.isSpace &&
        parent.membership == Membership.join;
    final categoryMuted =
        canToggleCategory &&
        readSpaceMuted(parent, overrides: overrides.spaceMuted);
    final parentMuted = spaceMuted || categoryMuted;
    final contextCategoryId = cat.isDefault ? null : cat.id;

    Widget header = Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: () => setState(() => _collapsed = !_collapsed),
              child: Text(
                '${_collapsed ? '▶' : '▼'} ${cat.name}',
                style: categoryMuted
                    ? text.category.copyWith(color: colors.textDim)
                    : text.category,
              ),
            ),
          ),
          if (categoryMuted)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Icon(
                Icons.notifications_off_outlined,
                size: 13,
                color: colors.textDim,
              ),
            ),
          if (widget.canManage && parent != null)
            InkWell(
              customBorder: const CircleBorder(),
              onTap: () => unawaited(
                showCreateRoomDialog(
                  context,
                  ref,
                  parent: parent,
                  kind: cat.kind ?? RoomKind.text,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Icon(Icons.add, size: 16, color: colors.textDim),
              ),
            ),
        ],
      ),
    );
    if (canToggleCategory) {
      header = GestureDetector(
        onSecondaryTapDown: (details) => unawaited(
          _showCategoryMenu(details.globalPosition, parent, categoryMuted),
        ),
        onLongPressStart: (details) => unawaited(
          _showCategoryMenu(details.globalPosition, parent, categoryMuted),
        ),
        child: header,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        if (!_collapsed)
          for (final room in cat.rooms)
            room.kind == RoomKind.voice
                ? VoiceRoomTile(
                    entry: room,
                    selected: nav.roomId == room.roomId,
                    onNavigate: widget.onNavigate,
                    parentMuted: parentMuted,
                    contextSpaceId: widget.space.id,
                    contextCategoryId: contextCategoryId,
                  )
                : TextRoomTile(
                    entry: room,
                    selected: nav.roomId == room.roomId,
                    onNavigate: widget.onNavigate,
                    parentMuted: parentMuted,
                    contextSpaceId: widget.space.id,
                    contextCategoryId: contextCategoryId,
                  ),
      ],
    );
  }

  Future<void> _showCategoryMenu(
    Offset globalPosition,
    Room categorySpace,
    bool muted,
  ) async {
    final l10n = context.l10n;
    final overlay = Overlay.maybeOf(context)?.context.findRenderObject();
    if (overlay is! RenderBox || !overlay.hasSize) return;
    final local = overlay.globalToLocal(globalPosition);
    await showMenu<String>(
      context: context,
      constraints: SardryPopupMenu.constraints,
      position: RelativeRect.fromLTRB(
        local.dx,
        local.dy,
        overlay.size.width - local.dx,
        overlay.size.height - local.dy,
      ),
      items: [
        buildSpaceMuteMenuEntry<String>(
          context: context,
          ref: ref,
          space: categorySpace,
          muted: muted,
          label: l10n.categoryMuteToggle,
        ),
      ],
    );
  }
}
