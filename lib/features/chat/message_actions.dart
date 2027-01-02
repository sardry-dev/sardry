// メッセージのアクション（返信・編集・削除・リアクション・スレッド作成）。
// デスクトップはホバー時のツールバー、モバイルは長押しのボトムシート。

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';

import '../../app/l10n.dart';
import '../../app/navigation.dart';
import '../../app/theme.dart';
import '../../app/ui_action.dart';
import '../../app/widgets/mxc_image.dart';
import 'composer_state.dart';
import 'custom_emoji_cache.dart';
import 'custom_emoji_view.dart';
import 'emoji_deck_settings.dart';
import 'emoji_item.dart';
import 'emoji_packs.dart';
import 'emoji_packs_provider.dart';
import 'reactions.dart';

class MessageActionsHandler {
  MessageActionsHandler(
    this.ref,
    this.event,
    this.timeline, {
    this.threadRootId,
  });

  final WidgetRef ref;
  final Event event;
  final Timeline timeline;

  /// スレッドパネル内のメッセージなら root の ID。
  final String? threadRootId;

  Room get room => event.room;
  bool get isMine => event.senderId == room.client.userID;
  bool get canReply => room.canSendDefaultMessages;
  bool get canEdit =>
      isMine &&
          event.type == EventTypes.Message &&
          event.messageType == MessageTypes.Text ||
      isMine && event.messageType == MessageTypes.Emote ||
      isMine && event.messageType == MessageTypes.Notice;
  bool get canDelete => event.canRedact && !event.redacted;
  bool get isInlineThreadReply =>
      threadRootId == null &&
      event.relationshipType == RelationshipTypes.thread &&
      event.relationshipEventId != null;
  String? get _effectiveThreadRootId =>
      threadRootId ?? (isInlineThreadReply ? event.relationshipEventId : null);
  bool get canThread =>
      threadRootId == null && !isInlineThreadReply && canReply;
  bool get canReact => room.canSendEvent(EventTypes.Reaction);

  String get _key => composerKey(room.id, _effectiveThreadRootId);

  void reply() {
    if (isInlineThreadReply) {
      ref
          .read(navProvider.notifier)
          .openThread(event.relationshipEventId!, focusEventId: event.eventId);
    }
    ref.read(composerTargetProvider(_key).notifier).reply(event);
  }

  void edit() {
    if (isInlineThreadReply) {
      ref
          .read(navProvider.notifier)
          .openThread(event.relationshipEventId!, focusEventId: event.eventId);
    }
    ref.read(composerTargetProvider(_key).notifier).edit(event);
  }

  void openThread() => ref
      .read(navProvider.notifier)
      .openThread(
        isInlineThreadReply ? event.relationshipEventId! : event.eventId,
        focusEventId: isInlineThreadReply ? event.eventId : null,
      );

  Future<void> react(BuildContext context) => runUiAction(context, () async {
    final catalog = ref.read(emojiCatalogProvider(room.id));
    final emoji = await pickEmoji(
      context,
      catalog: catalog,
      mode: EmojiPickerMode.reaction,
    );
    if (emoji != null) await toggleReaction(event, timeline, emoji);
  }, errorMessage: context.l10n.chatReactionFailed);

  Future<void> quickReact(BuildContext context, String emoji) => runUiAction(
    context,
    () => toggleReaction(event, timeline, emoji),
    errorMessage: context.l10n.chatReactionFailed,
  );

  Future<void> copyText() => Clipboard.setData(
    ClipboardData(text: event.getDisplayEvent(timeline).body),
  );

  Future<void> delete(BuildContext context) => runUiAction(
    context,
    () => _confirmAndDelete(context),
    errorMessage: context.l10n.chatDeleteMessageFailed,
  );

  Future<void> _confirmAndDelete(BuildContext context) async {
    final l10n = context.l10n;
    final colors = context.appColors;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.chatDeleteConfirmTitle),
        content: Text(l10n.chatDeleteConfirmBody),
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
            child: Text(l10n.chatDelete),
          ),
        ],
      ),
    );
    if (ok == true) await event.redactEvent();
  }
}

/// ホバー時に右上に出るツールバー（デザイン案の Bob のメッセージ）。
class HoverToolbar extends StatelessWidget {
  const HoverToolbar({super.key, required this.actions});
  final MessageActionsHandler actions;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    Widget btn(IconData icon, String tip, VoidCallback onTap, {Color? color}) =>
        Tooltip(
          message: tip,
          child: InkWell(
            borderRadius: MvRadius.brSm,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Icon(icon, size: 16, color: color ?? colors.textSoft),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: colors.cardRaised,
        borderRadius: MvRadius.brPill,
        border: Border.all(color: colors.borderStrong),
        boxShadow: [
          BoxShadow(
            color: colors.shadow,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (actions.canReact)
            btn(
              Icons.add_reaction_outlined,
              context.l10n.chatReaction,
              () => unawaited(actions.react(context)),
            ),
          if (actions.canReply)
            btn(Icons.reply, context.l10n.chatReply, actions.reply),
          if (actions.canThread)
            btn(
              Icons.forum_outlined,
              context.l10n.chatCreateThread,
              actions.openThread,
            ),
          if (actions.canEdit)
            btn(Icons.edit_outlined, context.l10n.chatEdit, actions.edit),
          if (actions.canDelete)
            btn(
              Icons.delete_outline,
              context.l10n.chatDelete,
              () => unawaited(actions.delete(context)),
              color: colors.danger,
            ),
        ],
      ),
    );
  }
}

String _quickReactionLabel(EmojiItem item) => switch (item) {
  UnicodeEmojiItem(:final emoji) => emoji,
  CustomEmojiItem(:final shortcode) => ':$shortcode:',
};

class _QuickReactionEmoji extends StatelessWidget {
  const _QuickReactionEmoji({
    required this.item,
    required this.catalog,
    this.imageBuilder,
  });

  final EmojiItem item;
  final EmojiCatalog catalog;
  final MxcImageBuilder? imageBuilder;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    switch (item) {
      case UnicodeEmojiItem(:final emoji):
        return Text(emoji, style: const TextStyle(fontSize: 22, height: 1.0));
      case CustomEmojiItem(:final mxc, :final shortcode):
        final uri = parseMxcUri(mxc);
        if (uri == null) {
          return Text(
            ':$shortcode:',
            style: TextStyle(fontSize: 10, color: colors.textMuted),
          );
        }
        final known = catalog.resolveByMxc(uri);
        if (known != null) {
          return CustomEmoteImage.of(
            known,
            size: 24,
            tooltip: false,
            imageBuilder: imageBuilder,
          );
        }
        return SizedBox(
          width: 24,
          height: 24,
          child: MxcImage(
            uri: uri,
            size: 24,
            fit: BoxFit.contain,
            thumbnailMethod: ThumbnailMethod.scale,
            useOriginal: true,
            cacheManager: CustomEmojiCache.instance.manager,
            placeholder: Text(
              ':$shortcode:',
              style: TextStyle(fontSize: 8, color: colors.textMuted),
            ),
            // テストで画像リクエストを差し替えるためのフック。
            // ignore: invalid_use_of_visible_for_testing_member
            imageBuilder: imageBuilder,
          ),
        );
    }
  }
}

/// モバイルの長押しメニュー。
Future<void> showMessageActionSheet(
  BuildContext context,
  MessageActionsHandler a, {
  @visibleForTesting MxcImageBuilder? imageBuilder,
}) {
  final colors = context.appColors;
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: colors.card,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: MvRadius.card),
    ),
    builder: (sheetContext) {
      final l10n = sheetContext.l10n;
      void run(FutureOr<void> Function() f) {
        Navigator.pop(sheetContext);
        unawaited(Future.sync(f));
      }

      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (a.canReact)
              Consumer(
                builder: (_, ref, _) {
                  final deck =
                      ref.watch(emojiDeckProvider).value?.deck ??
                      const <EmojiItem>[];
                  final catalog = ref.watch(emojiCatalogProvider(a.room.id));
                  final items = resolveQuickReactions(deck);
                  return Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        for (final item in items)
                          Tooltip(
                            message: _quickReactionLabel(item),
                            child: Semantics(
                              button: true,
                              label: _quickReactionLabel(item),
                              child: InkWell(
                                key: Key(
                                  'messageActions.quickReaction.${item.storageKey}',
                                ),
                                customBorder: const CircleBorder(),
                                onTap: () {
                                  final notifier = ref.read(
                                    emojiDeckProvider.notifier,
                                  );
                                  Navigator.pop(sheetContext);
                                  unawaited(notifier.recordRecent(item));
                                  unawaited(
                                    a.quickReact(context, item.reactionKey),
                                  );
                                },
                                child: CircleAvatar(
                                  radius: 22,
                                  backgroundColor: colors.input,
                                  child: _QuickReactionEmoji(
                                    item: item,
                                    catalog: catalog,
                                    imageBuilder: imageBuilder,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
            if (a.canReact)
              ListTile(
                leading: const Icon(Icons.add_reaction_outlined),
                title: Text(l10n.chatChooseReaction),
                onTap: () {
                  Navigator.pop(sheetContext);
                  unawaited(a.react(context));
                },
              ),
            if (a.canReply)
              ListTile(
                leading: const Icon(Icons.reply),
                title: Text(l10n.chatReply),
                onTap: () => run(a.reply),
              ),
            if (a.canThread)
              ListTile(
                leading: const Icon(Icons.forum_outlined),
                title: Text(l10n.chatCreateThread),
                onTap: () => run(a.openThread),
              ),
            if (a.canEdit)
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: Text(l10n.chatEdit),
                onTap: () => run(a.edit),
              ),
            ListTile(
              leading: const Icon(Icons.copy),
              title: Text(l10n.chatCopyText),
              onTap: () => run(a.copyText),
            ),
            if (a.canDelete)
              ListTile(
                leading: Icon(Icons.delete_outline, color: colors.danger),
                title: Text(
                  l10n.chatDelete,
                  style: TextStyle(color: colors.danger),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  unawaited(a.delete(context));
                },
              ),
          ],
        ),
      );
    },
  );
}
