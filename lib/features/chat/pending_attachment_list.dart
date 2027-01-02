// 送信待ち添付ファイルの縦リスト（詳細入力画面用）。

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:sardry_image_tools/sardry_image_tools.dart'
    show isCroppableImage;

import '../../app/l10n.dart';
import '../../app/theme.dart';
import '../../app/widgets/sardry_popup_menu.dart';
import '../settings/general_settings.dart';
import 'pending_attachment_strip.dart';
import 'pending_file.dart';
import 'random_file_name.dart';

/// ファイルサイズを読みやすい単位で整形する。
String formatPendingFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  const units = ['KB', 'MB', 'GB', 'TB'];
  var value = bytes / 1024;
  var unitIndex = 0;
  while (value >= 1024 && unitIndex < units.length - 1) {
    value /= 1024;
    unitIndex++;
  }
  final text = value >= 10
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(1);
  return '$text ${units[unitIndex]}';
}

/// ファイル名から拡張子ラベル（ドットなし・大文字）を返す。拡張子がなければ空文字。
String pendingFileExtensionLabel(String name) {
  final extension = p.extension(name);
  return extension.isEmpty ? '' : extension.substring(1).toUpperCase();
}

enum _PendingAttachmentMenuAction { crop, remove }

/// 送信待ち添付ファイルを縦リストで表示し、長押しまたはグリップで並び替えられるようにする。
class PendingAttachmentList extends StatelessWidget {
  const PendingAttachmentList({
    super.key,
    required this.files,
    required this.onRemove,
    required this.onReorder,
    this.onTapImage,
    this.onCrop,
    this.enabled = true,
    this.randomFileNameMode = RandomFileNameMode.none,
    this.onToggleRandomFileName,
  });

  final List<PendingFile> files;
  final ValueChanged<PendingFile> onRemove;

  /// 画像サムネイルがタップされたときに呼ばれる。null ならタップ不可。
  final ValueChanged<PendingFile>? onTapImage;

  /// 切り抜きボタンが押されたときに呼ばれる。null ならボタンを表示しない。
  final ValueChanged<PendingFile>? onCrop;

  /// [ReorderableListView.onReorderItem] と同じ仕様。
  /// [oldIndex] の要素を削除した後の最終挿入インデックスが [newIndex] として渡される。
  final ReorderCallback onReorder;

  /// 削除・並び替え・メニュー操作を許可するか。送信中は無効化する。
  final bool enabled;

  /// ファイル名をランダム化するグローバル設定。
  final RandomFileNameMode randomFileNameMode;

  /// 添付ごとのランダム名トグルが押されたときに呼ばれる。null なら表示しない。
  ///
  /// 変更を受理した場合は `true`、拒否した場合は `false` を返す。
  final bool Function(PendingFile file, bool randomize)? onToggleRandomFileName;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: ReorderableListView.builder(
            buildDefaultDragHandles: false,
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            itemCount: files.length,
            onReorderItem: enabled ? onReorder : (_, _) {},
            proxyDecorator: (child, index, animation) {
              return AnimatedBuilder(
                animation: animation,
                child: child,
                builder: (context, child) {
                  final t = Curves.easeOut.transform(animation.value);
                  return Transform.scale(
                    scale: 1 + 0.02 * t,
                    child: Material(
                      elevation: 4 + 8 * t,
                      color: colors.cardRaised,
                      borderRadius: MvRadius.brMd,
                      clipBehavior: Clip.antiAlias,
                      child: child,
                    ),
                  );
                },
              );
            },
            itemBuilder: (context, index) {
              final file = files[index];
              return ReorderableDelayedDragStartListener(
                key: ObjectKey(file.id),
                index: index,
                enabled: enabled,
                child: _buildRow(context, index, file),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildRow(BuildContext context, int index, PendingFile file) {
    final colors = context.appColors;
    final text = context.appText;
    final l10n = context.l10n;
    final onCrop = this.onCrop;
    final showCrop =
        onCrop != null && isCroppableImage(file.originalBytes ?? file.bytes);
    final extension = pendingFileExtensionLabel(file.name);
    final size = formatPendingFileSize(file.bytes.length);
    final onToggleRandomFileName = this.onToggleRandomFileName;
    final randomizeActive = shouldRandomizeFileName(
      mode: randomFileNameMode,
      name: file.name,
      bytes: file.bytes,
      override: file.randomizeFileNameOverride,
    );
    final meta = [
      if (extension.isNotEmpty) extension,
      size,
      if (randomizeActive) l10n.chatPendingAttachmentRandomNameIndicator,
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.input,
          borderRadius: MvRadius.brMd,
          border: Border.all(color: colors.border),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Row(
            children: [
              ReorderableDragStartListener(
                index: index,
                enabled: enabled,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(
                    Icons.drag_indicator,
                    size: 20,
                    color: colors.textMuted,
                  ),
                ),
              ),
              _buildThumbnail(context, index, file),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      file.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: colors.textStrong,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.handle,
                    ),
                  ],
                ),
              ),
              PopupMenuButton<_PendingAttachmentMenuAction>(
                key: Key('detailedComposer.pendingAttachment.menu.$index'),
                enabled: enabled,
                tooltip: l10n.chatPendingAttachmentMoreActions,
                padding: EdgeInsets.zero,
                constraints: SardryPopupMenu.constraints,
                icon: Icon(
                  Icons.more_horiz,
                  size: 18,
                  color: enabled
                      ? colors.textMuted
                      : colors.textMuted.withValues(alpha: 0.38),
                ),
                onSelected: (action) {
                  if (!enabled) return;
                  switch (action) {
                    case _PendingAttachmentMenuAction.crop:
                      onCrop?.call(file);
                    case _PendingAttachmentMenuAction.remove:
                      onRemove(file);
                  }
                },
                itemBuilder: (context) => [
                  if (onToggleRandomFileName != null)
                    SardryPopupMenuToggleItem<_PendingAttachmentMenuAction>(
                      key: Key(
                        'detailedComposer.pendingAttachment.menu.randomName.$index',
                      ),
                      icon: Icons.shuffle,
                      label: l10n.chatPendingAttachmentRandomFileName,
                      value: randomizeActive,
                      enabled: enabled,
                      onChanged: (randomize) =>
                          onToggleRandomFileName(file, randomize),
                    ),
                  if (showCrop)
                    SardryPopupMenuActionItem<_PendingAttachmentMenuAction>(
                      key: Key(
                        'detailedComposer.pendingAttachment.menu.crop.$index',
                      ),
                      value: _PendingAttachmentMenuAction.crop,
                      icon: Icons.crop,
                      label: file.isCropped
                          ? l10n.chatCropEdit
                          : l10n.chatCropAction,
                      active: file.isCropped,
                      enabled: enabled,
                    ),
                  if (onToggleRandomFileName != null || showCrop)
                    const PopupMenuDivider(
                      height: SardryPopupMenu.dividerHeight,
                    ),
                  SardryPopupMenuActionItem<_PendingAttachmentMenuAction>(
                    key: Key(
                      'detailedComposer.pendingAttachment.menu.remove.$index',
                    ),
                    value: _PendingAttachmentMenuAction.remove,
                    icon: Icons.delete_outline,
                    label: l10n.chatPendingAttachmentRemove,
                    danger: true,
                    enabled: enabled,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildThumbnail(BuildContext context, int index, PendingFile file) {
    final colors = context.appColors;
    final fallback = Center(
      child: Icon(
        pendingFileIcon(file.name),
        size: 24,
        color: colors.textMuted,
      ),
    );

    final thumbnail = SizedBox.square(
      dimension: 48,
      child: ClipRRect(
        borderRadius: MvRadius.brSm,
        child: ColoredBox(
          color: colors.cardRaised,
          child: isPreviewableImageName(file.name)
              ? Image.memory(
                  file.bytes,
                  fit: BoxFit.cover,
                  width: 48,
                  height: 48,
                  cacheWidth: 96,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => fallback,
                )
              : fallback,
        ),
      ),
    );
    final onTapImage = this.onTapImage;
    if (!isPreviewableImageName(file.name) || !enabled || onTapImage == null) {
      return thumbnail;
    }
    void onTap() => onTapImage(file);
    return Semantics(
      key: Key('detailedComposer.pendingAttachment.thumbnail.$index'),
      button: true,
      label: file.name,
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: thumbnail,
      ),
    );
  }
}
