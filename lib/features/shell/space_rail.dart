// 最左ペイン（スペースレール）。
//
// 上: ホーム（DM）、スペース一覧、スペースの追加
// 下: 設定ボタンと自分のアイコン（ステータス・アカウントメニュー）

import 'dart:async';

import 'package:flutter/gestures.dart'
    show
        DelayedMultiDragGestureRecognizer,
        MultiDragGestureRecognizer,
        PointerDeviceKind,
        VerticalMultiDragGestureRecognizer,
        kPrimaryButton;
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/navigation.dart';
import '../../app/theme.dart';
import '../../app/ui_action.dart';
import '../../app/widgets/mv_avatar.dart';
import '../../app/widgets/mv_card.dart';
import '../../app/widgets/sardry_popup_menu.dart';
import '../../core/client_manager.dart';
import '../chat/unread_badges.dart';
import '../notifications/room_notification_dialog.dart';
import '../notifications/room_notification_provider.dart';
import '../notifications/room_notification_rules.dart';
import '../settings/settings_page.dart';
import '../spaces/space_actions.dart';
import '../spaces/space_order.dart';
import '../spaces/space_tree.dart';

class SpaceRail extends ConsumerWidget {
  const SpaceRail({super.key, this.onNavigate});

  /// モバイルで項目を選んだあとにドロワーを閉じないためのフック（任意）。
  final VoidCallback? onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;

    final client = ref.watch(clientProvider);
    ref.watch(syncTickProvider);
    final nav = ref.watch(navProvider);
    final l10n = context.l10n;
    final orderOverrides = ref.watch(spaceOrderProvider);
    final notificationOverrides = ref.watch(roomNotificationProvider);
    final spaces = topLevelSpaces(client, orderOverrides: orderOverrides);
    final home = unreadOfDirectChats(client, overrides: notificationOverrides);

    void select(String? id) {
      ref.read(navProvider.notifier).selectSpace(id);
      onNavigate?.call();
    }

    void moveBy(String spaceId, int delta) {
      unawaited(
        runUiAction(context, () {
          final latest = topLevelSpaces(
            ref.read(clientProvider),
            orderOverrides: ref.read(spaceOrderProvider),
          );
          return ref
              .read(spaceOrderProvider.notifier)
              .moveBy(latest, spaceId, delta);
        }, errorMessage: l10n.shellReorderSpaceFailed),
      );
    }

    return MvCard(
      shadow: false,
      child: SizedBox(
        width: MvSize.spaceRail,
        child: Column(
          children: [
            SizedBox(
              height: MvSize.headerHeight,
              child: Center(
                child: _RailItem(
                  selected: nav.spaceId == null,
                  unread: home,
                  tooltip: l10n.shellHomeTooltip,
                  onTap: () => select(null),
                  verticalPadding: 0,
                  child: const Text(
                    'DM',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                  ),
                ),
              ),
            ),
            const Divider(indent: 18, endIndent: 18),
            Expanded(
              child: ReorderableListView.builder(
                buildDefaultDragHandles: false,
                padding: EdgeInsets.zero,
                itemCount: spaces.length,
                onReorderItem: (oldIndex, newIndex) {
                  unawaited(
                    runUiAction(
                      context,
                      () => ref
                          .read(spaceOrderProvider.notifier)
                          .reorder(spaces, oldIndex, newIndex),
                      errorMessage: l10n.shellReorderSpaceFailed,
                    ),
                  );
                },
                proxyDecorator: (child, index, animation) => AnimatedBuilder(
                  animation: animation,
                  child: child,
                  builder: (context, child) => Transform.scale(
                    scale: 1 + 0.06 * animation.value,
                    child: Material(
                      type: MaterialType.transparency,
                      child: child,
                    ),
                  ),
                ),
                itemBuilder: (context, index) {
                  final s = spaces[index];
                  final canMoveUp = index > 0;
                  final canMoveDown = index < spaces.length - 1;
                  return _SpaceReorderDragListener(
                    key: ValueKey(s.id),
                    index: index,
                    enabled: spaces.length > 1,
                    child: _RailItem(
                      selected: nav.spaceId == s.id,
                      unread: unreadOfSpace(
                        s,
                        client,
                        overrides: notificationOverrides,
                      ),
                      tooltip: s.getLocalizedDisplayname(),
                      onTap: () => select(s.id),
                      avatar: s.avatar,
                      name: s.getLocalizedDisplayname(),
                      seed: s.id,
                      space: s,
                      muted: readSpaceMuted(
                        s,
                        overrides: notificationOverrides.spaceMuted,
                      ),
                      showMoveActions: spaces.length > 1,
                      canMoveUp: canMoveUp,
                      canMoveDown: canMoveDown,
                      onMoveUp: canMoveUp ? () => moveBy(s.id, -1) : null,
                      onMoveDown: canMoveDown ? () => moveBy(s.id, 1) : null,
                    ),
                  );
                },
                footer: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Center(
                    child: Tooltip(
                      message: l10n.shellAddSpace,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () =>
                            unawaited(showAddSpaceDialog(context, ref)),
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: colors.accent,
                              width: 1.4,
                            ),
                          ),
                          child: Icon(Icons.add, color: colors.accentBright),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            MvRoundButton(
              icon: Icons.settings_outlined,
              tooltip: l10n.shellSettings,
              size: 40,
              onPressed: () => unawaited(openSettings(context)),
            ),
            const SizedBox(height: 12),
            const _SelfAvatar(),
            const SizedBox(height: 14),
          ],
        ),
      ),
    );
  }
}

class _RailItem extends ConsumerStatefulWidget {
  const _RailItem({
    required this.selected,
    required this.unread,
    required this.tooltip,
    required this.onTap,
    this.verticalPadding = 4,
    this.child,
    this.avatar,
    this.name,
    this.seed,
    this.space,
    this.muted = false,
    this.showMoveActions = false,
    this.canMoveUp = false,
    this.canMoveDown = false,
    this.onMoveUp,
    this.onMoveDown,
  });

  final bool selected;
  final UnreadInfo unread;
  final String tooltip;
  final VoidCallback onTap;
  final double verticalPadding;
  final Widget? child;
  final Uri? avatar;
  final String? name;
  final String? seed;
  final Room? space;
  final bool muted;
  final bool showMoveActions;
  final bool canMoveUp;
  final bool canMoveDown;
  final VoidCallback? onMoveUp;
  final VoidCallback? onMoveDown;

  @override
  ConsumerState<_RailItem> createState() => _RailItemState();
}

class _RailItemState extends ConsumerState<_RailItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final l10n = context.l10n;

    final selected = widget.selected;
    const size = 46.0;
    final isSpaceItem = widget.name != null;
    final unread = widget.muted ? UnreadInfo.none : widget.unread;
    final Widget faceContent = isSpaceItem
        ? MvAvatar(
            name: widget.name!,
            seed: widget.seed!,
            mxc: widget.avatar,
            size: size,
            square: true,
          )
        : Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: selected ? null : colors.input,
              gradient: selected ? colors.accentGradient : null,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: DefaultTextStyle.merge(
              style: TextStyle(color: selected ? colors.onAccent : colors.text),
              child: widget.child!,
            ),
          );
    final Widget face = widget.muted && !selected
        ? Opacity(opacity: 0.65, child: faceContent)
        : faceContent;

    final decorated = AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: selected && isSpaceItem
              ? colors.accentBright
              : colors.accentBright.withValues(alpha: 0),
          width: 2,
        ),
      ),
      child: face,
    );

    Widget item = Padding(
      padding: EdgeInsets.symmetric(vertical: widget.verticalPadding),
      child: Tooltip(
        message: widget.tooltip,
        preferBelow: false,
        triggerMode: isSpaceItem ? TooltipTriggerMode.manual : null,
        child: MouseRegion(
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: widget.onTap,
            onSecondaryTapDown: isSpaceItem && widget.space != null
                ? (details) => _showContextMenu(details.globalPosition)
                : null,
            child: SizedBox(
              width: MvSize.spaceRail,
              height: 54,
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  // 左端のインジケーター（選択中は長いバー、未読は点）。
                  Positioned(
                    left: 0,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      width: 4,
                      height: selected
                          ? 36
                          : (_hover ? 18 : (unread.unread ? 8 : 0)),
                      decoration: BoxDecoration(
                        color: colors.accentBright,
                        borderRadius: const BorderRadius.horizontal(
                          right: Radius.circular(4),
                        ),
                      ),
                    ),
                  ),
                  decorated,
                  if (unread.mentions > 0)
                    Positioned(
                      right: 8,
                      bottom: 2,
                      child: MvCountBadge(unread.mentions),
                    ),
                  if (widget.muted)
                    Positioned(
                      right: 6,
                      bottom: 2,
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: colors.cardRaised,
                          shape: BoxShape.circle,
                          border: Border.all(color: colors.border, width: 1.2),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.notifications_off_outlined,
                          size: 11,
                          color: colors.textMuted,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (isSpaceItem && widget.showMoveActions) {
      final actions = <CustomSemanticsAction, VoidCallback>{
        if (widget.onMoveUp != null)
          CustomSemanticsAction(label: l10n.shellMoveSpaceUp): widget.onMoveUp!,
        if (widget.onMoveDown != null)
          CustomSemanticsAction(label: l10n.shellMoveSpaceDown):
              widget.onMoveDown!,
      };
      if (actions.isNotEmpty) {
        item = Semantics(customSemanticsActions: actions, child: item);
      }
    }
    return item;
  }

  Future<void> _showContextMenu(Offset globalPosition) async {
    final space = widget.space;
    if (space == null) return;
    final l10n = context.l10n;
    final overlay = Overlay.maybeOf(context)?.context.findRenderObject();
    if (overlay is! RenderBox || !overlay.hasSize) return;
    final local = overlay.globalToLocal(globalPosition);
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
        buildSpaceMuteMenuEntry<String>(
          context: context,
          ref: ref,
          space: space,
          muted: widget.muted,
          label: l10n.spaceMuteToggle,
        ),
        if (widget.showMoveActions) ...[
          const PopupMenuDivider(height: SardryPopupMenu.dividerHeight),
          SardryPopupMenuActionItem<String>(
            value: 'up',
            icon: Icons.arrow_upward,
            label: l10n.shellMoveSpaceUp,
            enabled: widget.canMoveUp,
          ),
          SardryPopupMenuActionItem<String>(
            value: 'down',
            icon: Icons.arrow_downward,
            label: l10n.shellMoveSpaceDown,
            enabled: widget.canMoveDown,
          ),
        ],
      ],
    );
    if (!mounted) return;
    if (selected == 'up') {
      widget.onMoveUp?.call();
    } else if (selected == 'down') {
      widget.onMoveDown?.call();
    }
  }
}

class _SpaceReorderDragListener extends StatelessWidget {
  const _SpaceReorderDragListener({
    super.key,
    required this.index,
    required this.enabled,
    required this.child,
  });

  final int index;
  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: enabled ? (event) => _startDragging(context, event) : null,
      child: child,
    );
  }

  void _startDragging(BuildContext context, PointerDownEvent event) {
    final MultiDragGestureRecognizer recognizer;
    if (event.kind == PointerDeviceKind.mouse ||
        event.kind == PointerDeviceKind.trackpad) {
      if (event.buttons != kPrimaryButton) return;
      recognizer = VerticalMultiDragGestureRecognizer(debugOwner: this);
    } else {
      recognizer = DelayedMultiDragGestureRecognizer(debugOwner: this);
    }
    final list = SliverReorderableList.maybeOf(context);
    if (list == null) {
      recognizer.dispose();
      return;
    }
    recognizer.gestureSettings = MediaQuery.maybeGestureSettingsOf(context);
    list.startItemDragReorder(
      index: index,
      event: event,
      recognizer: recognizer,
    );
  }
}

class _SelfAvatar extends ConsumerWidget {
  const _SelfAvatar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.appColors;
    final text = context.appText;

    final client = ref.watch(clientProvider);
    return FutureBuilder<Profile>(
      future: client.fetchOwnProfile(),
      builder: (context, snap) {
        final name = snap.data?.displayName ?? client.userID?.localpart ?? '?';
        return PopupMenuButton<String>(
          tooltip: client.userID ?? '',
          offset: const Offset(60, -100),
          onSelected: (v) async {
            switch (v) {
              case 'settings':
                await openSettings(context);
              case 'logout':
                await confirmLogout(context, client);
            }
          },
          itemBuilder: (context) => [
            PopupMenuItem(
              enabled: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: text.user),
                  Text(client.userID ?? '', style: text.handle),
                ],
              ),
            ),
            const PopupMenuDivider(),
            PopupMenuItem(
              value: 'settings',
              child: Text(context.l10n.shellSettings),
            ),
            PopupMenuItem(
              value: 'logout',
              child: Text(
                context.l10n.shellLogout,
                style: TextStyle(color: colors.danger),
              ),
            ),
          ],
          child: MvAvatar(
            name: name,
            seed: client.userID ?? '',
            mxc: snap.data?.avatarUrl,
            size: 40,
            presence: PresenceDot.online,
          ),
        );
      },
    );
  }
}
