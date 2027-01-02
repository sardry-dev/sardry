// 詳細入力画面のツールバー。

import 'package:material_ui/material_ui.dart';

import '../../app/l10n.dart';
import '../../app/widgets/sardry_popup_menu.dart';

/// 添付・絵文字・メンション挿入と表示切り替えのツールバー。
class DetailedComposerToolbar extends StatelessWidget {
  const DetailedComposerToolbar({
    super.key,
    required this.canEdit,
    required this.onPickFiles,
    required this.onPickEmoji,
    required this.onInsertMention,
    required this.previewVisible,
    required this.onTogglePreview,
    this.onMenuClosed,
  });

  final bool canEdit;
  final VoidCallback onPickFiles;
  final VoidCallback onPickEmoji;
  final VoidCallback onInsertMention;
  final bool previewVisible;
  final bool Function(bool visible) onTogglePreview;

  /// メニューを閉じたときに呼ばれる。
  final VoidCallback? onMenuClosed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 6, 0, 8),
      child: Row(
        children: [
          IconButton(
            tooltip: l10n.chatAttachFile,
            onPressed: canEdit ? onPickFiles : null,
            icon: const Icon(Icons.add_photo_alternate_outlined, size: 20),
          ),
          IconButton(
            tooltip: l10n.chatEmoji,
            onPressed: canEdit ? onPickEmoji : null,
            icon: const Icon(Icons.emoji_emotions_outlined, size: 20),
          ),
          IconButton(
            tooltip: l10n.chatInsertMention,
            onPressed: canEdit ? onInsertMention : null,
            icon: const Icon(Icons.alternate_email, size: 20),
          ),
          const Spacer(),
          PopupMenuButton<Object?>(
            key: const Key('detailedComposer.moreActions'),
            tooltip: l10n.chatDetailedComposerMoreActions,
            icon: const Icon(Icons.more_horiz, size: 20),
            constraints: SardryPopupMenu.constraints,
            onCanceled: onMenuClosed,
            itemBuilder: (context) => [
              SardryPopupMenuToggleItem<Object?>(
                key: const Key('detailedComposer.previewToggle'),
                icon: Icons.visibility_outlined,
                label: l10n.chatDetailedComposerPreviewToggle,
                value: previewVisible,
                onChanged: onTogglePreview,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
