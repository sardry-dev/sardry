// 送信待ち添付ファイルの縦リスト（詳細入力画面用）。

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:sardry_image_tools/sardry_image_tools.dart'
    show isCroppableImage;

import '../../app/l10n.dart';
import '../../app/theme.dart';
import 'pending_attachment_strip.dart';
import 'pending_file.dart';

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

/// 送信待ち添付ファイルを縦リストで表示し、長押しまたはグリップで並び替えられるようにする。
class PendingAttachmentList extends StatelessWidget {
  const PendingAttachmentList({
    super.key,
    required this.files,
    required this.onRemove,
    required this.onReorder,
    this.onTapImage,
    this.onCrop,
    this.onAddAttachment,
    this.enabled = true,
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
  final VoidCallback? onAddAttachment;

  /// 追加・削除・並び替えを許可するか。送信中は無効化する。
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final text = context.appText;
    final l10n = context.l10n;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 8, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.chatPendingAttachmentsCount(files.length),
                  style: text.dim,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (onAddAttachment != null)
                TextButton.icon(
                  key: const Key('detailedComposer.addAttachment'),
                  onPressed: enabled ? onAddAttachment : null,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                  ),
                  icon: const Icon(Icons.add, size: 16),
                  label: Text(l10n.chatPendingAttachmentAdd),
                ),
            ],
          ),
        ),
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
                key: ObjectKey(file),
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
    final meta = extension.isEmpty ? size : '$extension · $size';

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
              if (showCrop)
                IconButton(
                  key: Key('detailedComposer.pendingAttachment.crop.$index'),
                  tooltip: file.isCropped
                      ? l10n.chatCropEdit
                      : l10n.chatCropAction,
                  onPressed: enabled ? () => onCrop(file) : null,
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.crop,
                    size: 18,
                    color: file.isCropped
                        ? colors.accentText
                        : colors.textMuted,
                  ),
                ),
              IconButton(
                key: Key('detailedComposer.pendingAttachment.remove.$index'),
                tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
                onPressed: enabled ? () => onRemove(file) : null,
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.close, size: 18, color: colors.textMuted),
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
