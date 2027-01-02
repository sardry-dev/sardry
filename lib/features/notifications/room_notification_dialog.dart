// ルームの通知設定ダイアログと、ルーム・スペース向けメニュー項目ビルダー。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../app/ui_action.dart';
import '../../app/widgets/sardry_popup_menu.dart';
import '../../core/client_manager.dart';
import '../../l10n/generated/app_localizations.dart';
import '../spaces/space_tree.dart';
import 'room_notification_provider.dart';
import 'room_notification_rules.dart';

String _roomSubtitle(Room room) {
  final name = room.getLocalizedDisplayname();
  if (room.isDirectChat || isVoiceRoom(room)) return name;
  return '# $name';
}

IconData _levelIcon(RoomNotificationLevel level) => switch (level) {
  RoomNotificationLevel.all => Icons.notifications_outlined,
  RoomNotificationLevel.mentionsOnly => Icons.alternate_email,
  RoomNotificationLevel.muted => Icons.notifications_off_outlined,
};

/// ルームの通知設定ダイアログを表示し、保存時に変更を反映する。
Future<void> showRoomNotificationDialog(
  BuildContext context,
  WidgetRef ref, {
  required Room room,
  String? contextSpaceId,
  String? contextCategoryId,
}) async {
  final client = ref.read(clientProvider);
  final overrides = ref.read(roomNotificationProvider);
  final resolved = resolveRoomNotification(
    client,
    room,
    overrides: overrides,
    contextSpaceId: contextSpaceId,
    contextCategoryId: contextCategoryId,
  );
  final initialLevel = resolved.roomLevel;
  final l10n = context.l10n;
  final selected = await showDialog<RoomNotificationLevel>(
    context: context,
    builder: (_) => _RoomNotificationDialog(
      room: room,
      initialLevel: initialLevel,
      resolved: resolved,
    ),
  );
  if (selected == null || selected == initialLevel) return;
  if (!context.mounted) return;
  await runUiAction(
    context,
    () => ref
        .read(roomNotificationProvider.notifier)
        .setRoomLevel(room.id, selected),
    errorMessage: l10n.roomNotificationUpdateFailed,
  );
}

/// ルームメニュー共通の「通知設定」アクション項目を組み立てる。
SardryPopupMenuActionItem<T> buildRoomNotificationMenuItem<T>({
  required BuildContext context,
  required Room room,
  required Client client,
  required RoomNotificationOverrides overrides,
  required T value,
  String? contextSpaceId,
  String? contextCategoryId,
}) {
  final l10n = context.l10n;
  final effective = resolveRoomNotification(
    client,
    room,
    overrides: overrides,
    contextSpaceId: contextSpaceId,
    contextCategoryId: contextCategoryId,
  );
  final IconData icon;
  final bool active;
  final String? trailingText;
  if (effective.isMuted) {
    icon = Icons.notifications_off_outlined;
    active = true;
    trailingText = l10n.roomNotificationMuted;
  } else if (effective.roomLevel == RoomNotificationLevel.mentionsOnly) {
    icon = Icons.alternate_email;
    active = true;
    trailingText = l10n.roomNotificationMentionsShort;
  } else {
    icon = Icons.notifications_outlined;
    active = false;
    trailingText = null;
  }
  return SardryPopupMenuActionItem<T>(
    value: value,
    icon: icon,
    label: l10n.roomNotificationSettings,
    active: active,
    trailingText: trailingText,
  );
}

/// スペース・カテゴリメニュー共通のミュートトグル項目を組み立てる。
SardryPopupMenuToggleItem<T> buildSpaceMuteMenuEntry<T>({
  required BuildContext context,
  required WidgetRef ref,
  required Room space,
  required bool muted,
  String? label,
}) {
  final l10n = context.l10n;
  return SardryPopupMenuToggleItem<T>(
    icon: Icons.notifications_off_outlined,
    label: label ?? l10n.spaceMuteToggle,
    value: muted,
    onChanged: (next) async {
      if (!context.mounted) return false;
      return runUiAction(
        context,
        () => ref
            .read(roomNotificationProvider.notifier)
            .setSpaceMuted(space.id, next),
        errorMessage: l10n.spaceMuteUpdateFailed,
      );
    },
  );
}

/// チャット・ボイスヘッダーで共通利用するミュートインジケーター。
class RoomMutedIndicator extends StatelessWidget {
  const RoomMutedIndicator({super.key, required this.effective});

  final EffectiveRoomNotification effective;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = context.appColors;
    return Tooltip(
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
    );
  }
}

class _RoomNotificationDialog extends StatefulWidget {
  const _RoomNotificationDialog({
    required this.room,
    required this.initialLevel,
    required this.resolved,
  });

  final Room room;
  final RoomNotificationLevel initialLevel;
  final EffectiveRoomNotification resolved;

  @override
  State<_RoomNotificationDialog> createState() =>
      _RoomNotificationDialogState();
}

class _RoomNotificationDialogState extends State<_RoomNotificationDialog> {
  late RoomNotificationLevel _selected = widget.initialLevel;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.appText;
    final l10n = context.l10n;
    final resolved = widget.resolved;

    return AlertDialog(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.roomNotificationSettings, style: text.header),
          const SizedBox(height: 2),
          Text(
            _roomSubtitle(widget.room),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: text.dim.copyWith(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (resolved.mutedBySpace) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.cardRaised,
                    borderRadius: MvRadius.brMd,
                    border: Border.all(color: colors.borderStrong),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline,
                        size: 16,
                        color: colors.accentText,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          l10n.roomNotificationMutedBySpaceNote(
                            resolved.mutedSpaceName ?? '',
                          ),
                          style: TextStyle(fontSize: 12, color: colors.text),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              for (final level in RoomNotificationLevel.values) ...[
                _buildOptionCard(context, level, l10n),
                if (level != RoomNotificationLevel.values.last)
                  const SizedBox(height: 8),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _selected),
          child: Text(l10n.commonSave),
        ),
      ],
    );
  }

  Widget _buildOptionCard(
    BuildContext context,
    RoomNotificationLevel level,
    AppLocalizations l10n,
  ) {
    final colors = context.appColors;
    final selected = _selected == level;
    void selectLevel() => setState(() => _selected = level);
    return Semantics(
      container: true,
      inMutuallyExclusiveGroup: true,
      selected: selected,
      button: true,
      label: level.label(l10n),
      hint: level.description(l10n),
      onTap: selectLevel,
      excludeSemantics: true,
      child: Material(
        color: selected ? colors.accentSurface : colors.cardRaised,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: MvRadius.brLg,
          side: BorderSide(
            color: selected ? colors.accent : colors.border,
            width: selected ? 1.3 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: MvRadius.brLg,
          onTap: selectLevel,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(
                  _levelIcon(level),
                  size: 20,
                  color: selected ? colors.accentText : colors.textMuted,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        level.label(l10n),
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: selected ? colors.accentText : colors.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        level.description(l10n),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: colors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? colors.accent : colors.textMuted,
                      width: selected ? 1.8 : 1.6,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: selected
                      ? Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: colors.accent,
                            shape: BoxShape.circle,
                          ),
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
