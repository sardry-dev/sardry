// 送信待ち添付画像のフルスクリーンプレビュー。

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry_image_tools/sardry_image_tools.dart'
    show isCroppableImage;

import '../../app/l10n.dart';
import '../../app/responsive.dart';
import '../../app/theme.dart';
import 'attachments.dart' show formatBytes;
import 'image_crop_dialog_result.dart';
import 'image_preview_logic.dart';
import 'image_preview_scaffold.dart';
import 'image_preview_top_bar.dart';
import 'pending_attachment_preview_thumbnails.dart';
import 'pending_attachment_strip.dart' show isPreviewableImageName;
import 'pending_file.dart';
import 'zoomable_image_viewport.dart';

/// 送信待ち添付画像のフルスクリーンプレビューを開く。
Future<void> showPendingAttachmentPreview(
  BuildContext context, {
  required List<PendingFile> files,
  required PendingFile initialFile,
  required ValueChanged<PendingFile> onRemove,
  bool Function(PendingFile oldFile, PendingFile newFile)? onReplace,
  PreviewThumbnailZoomBehavior thumbnailZoomBehavior =
      kDefaultPreviewThumbnailZoomBehavior,
}) {
  final images = extractPreviewableImages(files);
  if (images.isEmpty) return Future<void>.value();
  if (!isPreviewableImageName(initialFile.name)) return Future<void>.value();
  final initialIndex = indexOfPendingFile(images, initialFile);
  return pushImagePreviewRoute(
    context,
    routeName: 'pending-attachment-preview',
    builder: (_) => PendingAttachmentPreview(
      initialFiles: images,
      initialIndex: initialIndex,
      onRemove: onRemove,
      onReplace: onReplace,
      thumbnailZoomBehavior: thumbnailZoomBehavior,
    ),
  );
}

class PendingAttachmentPreview extends StatefulWidget {
  const PendingAttachmentPreview({
    super.key,
    required this.initialFiles,
    required this.initialIndex,
    required this.onRemove,
    this.onReplace,
    this.thumbnailZoomBehavior = kDefaultPreviewThumbnailZoomBehavior,
  });

  final List<PendingFile> initialFiles;
  final int initialIndex;
  final ValueChanged<PendingFile> onRemove;
  final bool Function(PendingFile oldFile, PendingFile newFile)? onReplace;
  final PreviewThumbnailZoomBehavior thumbnailZoomBehavior;

  @override
  State<PendingAttachmentPreview> createState() =>
      _PendingAttachmentPreviewState();
}

class _PendingAttachmentPreviewState extends State<PendingAttachmentPreview> {
  late List<PendingFile> _files;
  late int _index;
  late final PageController _pageController;
  final _imageKeys = <PendingFile, GlobalKey<ZoomableImageViewportState>>{};
  bool _chromeVisible = true;
  bool _thumbnailsVisible = true;
  bool _closing = false;
  bool _cropping = false;
  double _currentScale = kPreviewMinScale;
  bool _isDoubleTap = false;
  int _pointersCount = 0;

  @override
  void initState() {
    super.initState();
    _files = List<PendingFile>.of(widget.initialFiles);
    _index = _files.isEmpty
        ? 0
        : widget.initialIndex.clamp(0, _files.length - 1);
    _pageController = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  GlobalKey<ZoomableImageViewportState> _keyFor(PendingFile file) => _imageKeys
      .putIfAbsent(file, () => GlobalKey<ZoomableImageViewportState>());

  void _close() {
    if (_closing || !mounted) return;
    _closing = true;
    Navigator.of(context).pop();
  }

  PreviewInteractionStateChanged _interactionHandler(
    int pageIndex,
    PendingFile file,
  ) {
    return ({
      required double scale,
      required bool isDoubleTap,
      required int pointersCount,
    }) {
      _onInteractionStateChanged(
        pageIndex: pageIndex,
        file: file,
        scale: scale,
        isDoubleTap: isDoubleTap,
        pointersCount: pointersCount,
      );
    };
  }

  void _onInteractionStateChanged({
    required int pageIndex,
    required PendingFile file,
    required double scale,
    required bool isDoubleTap,
    required int pointersCount,
  }) {
    if (!mounted) return;
    // 非アクティブな旧ページからの通知で現在ページの状態を上書きしない。
    if (pageIndex != _index ||
        pageIndex < 0 ||
        pageIndex >= _files.length ||
        !identical(_files[pageIndex], file)) {
      return;
    }
    final nextVisible = nextThumbnailStripVisibility(
      currentlyVisible: _thumbnailsVisible,
      isZoomed: isPreviewZoomed(scale),
      behavior: widget.thumbnailZoomBehavior,
    );
    if (_currentScale == scale &&
        _isDoubleTap == isDoubleTap &&
        _pointersCount == pointersCount &&
        _thumbnailsVisible == nextVisible) {
      return;
    }
    setState(() {
      _currentScale = scale;
      _isDoubleTap = isDoubleTap;
      _pointersCount = pointersCount;
      _thumbnailsVisible = nextVisible;
    });
  }

  void _handleImageTap(int pageIndex, PendingFile file) {
    if (!mounted) return;
    if (pageIndex != _index ||
        pageIndex < 0 ||
        pageIndex >= _files.length ||
        !identical(_files[pageIndex], file)) {
      return;
    }
    if (isPreviewZoomed(_currentScale)) return;
    setState(() {
      _chromeVisible = !_chromeVisible;
      _thumbnailsVisible = false;
    });
  }

  void _onPageChanged(int index) {
    if (_files.isEmpty) return;
    final nextIndex = index.clamp(0, _files.length - 1);
    if (nextIndex == _index) return;
    final oldState = _imageKeys[_files[_index]]?.currentState;
    setState(() {
      _index = nextIndex;
      _currentScale = kPreviewMinScale;
      _isDoubleTap = false;
      _pointersCount = 0;
      _chromeVisible = true;
      _thumbnailsVisible = true;
    });
    oldState?.resetZoom();
  }

  void _goToPage(int target) {
    if (_files.length <= 1) return;
    final clamped = target.clamp(0, _files.length - 1);
    if (clamped == _index) return;
    _pageController.animateToPage(
      clamped,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  void _removeCurrent() {
    if (_files.isEmpty) return;
    final removed = _files[_index];
    widget.onRemove(removed);
    final remaining = List<PendingFile>.of(_files)..removeAt(_index);
    final nextIndex = nextPreviewIndexAfterRemoval(
      currentIndex: _index,
      remainingCount: remaining.length,
    );
    _imageKeys.remove(removed);
    if (nextIndex == null) {
      _close();
      return;
    }
    final nextFile = remaining[nextIndex];
    setState(() {
      _files = remaining;
      _index = nextIndex;
      _currentScale = kPreviewMinScale;
      _isDoubleTap = false;
      _pointersCount = 0;
      _chromeVisible = true;
      _thumbnailsVisible = true;
    });
    // フレーム前に PageController の位置を新しいインデックスへ同期し、
    // 末尾削除時に範囲外ページが一瞬残るのを防ぐ。
    if (_pageController.hasClients) {
      _pageController.jumpToPage(nextIndex);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _imageKeys[nextFile]?.currentState?.resetZoom();
    });
  }

  Future<void> _cropCurrent() async {
    if (_cropping || _closing || !mounted || _files.isEmpty) return;
    final current = _files[_index];
    _cropping = true;
    try {
      final updated = await cropPendingFile(context, current);
      if (!mounted || _closing || updated == null) return;
      final idx = _files.indexWhere((file) => identical(file, current));
      if (idx < 0) return;
      final onReplace = widget.onReplace;
      if (onReplace != null && !onReplace(current, updated)) return;
      _imageKeys.remove(current);
      setState(() {
        _files[idx] = updated;
        _currentScale = kPreviewMinScale;
        _isDoubleTap = false;
        _pointersCount = 0;
        _chromeVisible = true;
        _thumbnailsVisible = true;
      });
    } finally {
      _cropping = false;
    }
  }

  Widget _buildCropButton(BuildContext context, PendingFile current) {
    final colors = context.appColors;
    final l10n = context.l10n;
    return IconButton(
      key: const Key('pendingAttachmentPreview.crop'),
      tooltip: current.isCropped ? l10n.chatCropEdit : l10n.chatCropAction,
      onPressed: () => unawaited(_cropCurrent()),
      visualDensity: VisualDensity.compact,
      icon: Icon(
        Icons.crop,
        size: 20,
        color: current.isCropped ? colors.accentText : colors.textStrong,
      ),
    );
  }

  Widget _buildMenuButton(BuildContext context) {
    final colors = context.appColors;
    final l10n = context.l10n;
    return PopupMenuButton<_PreviewMenuAction>(
      key: const Key('imagePreview.menu'),
      tooltip: l10n.chatImagePreviewMenu,
      color: colors.cardRaised,
      icon: Icon(Icons.more_vert, size: 20, color: colors.textStrong),
      onSelected: (action) {
        if (action == _PreviewMenuAction.remove) _removeCurrent();
      },
      itemBuilder: (context) => [
        PopupMenuItem<_PreviewMenuAction>(
          value: _PreviewMenuAction.remove,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.delete_outline, size: 18, color: colors.danger),
              const SizedBox(width: 8),
              Text(
                l10n.chatPendingPreviewRemove,
                style: TextStyle(fontSize: 13, color: colors.danger),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final compact = isCompactLayout(context);
    final l10n = context.l10n;
    if (_files.isEmpty) {
      return const SizedBox.shrink();
    }
    final current = _files[_index];
    final canSwipe = canSwipePreviewPage(
      isDoubleTap: _isDoubleTap,
      scale: _currentScale,
      pointersCount: _pointersCount,
    );
    final extraShortcuts = <ShortcutActivator, VoidCallback>{
      if (_files.length > 1) ...{
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            _goToPage(_index - 1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            _goToPage(_index + 1),
      },
    };

    return ImagePreviewScaffold(
      onClose: _close,
      showTopBar: nextTopBarVisibility(
        isZoomed: isPreviewZoomed(_currentScale),
        chromeVisible: _chromeVisible,
      ),
      canVerticalDismiss: canSwipe,
      extraShortcuts: extraShortcuts,
      topBarBuilder: (context, close) => ImagePreviewTopBar(
        title: current.name,
        sizeText: formatBytes(current.bytes.length),
        pageLabel: _files.length > 1
            ? '${_index + 1} / ${_files.length}'
            : null,
        onClose: close,
        actions: [
          if (widget.onReplace != null &&
              isCroppableImage(current.originalBytes ?? current.bytes))
            _buildCropButton(context, current),
        ],
        menuButton: _buildMenuButton(context),
      ),
      body: PageView.builder(
        controller: _pageController,
        itemCount: _files.length,
        physics: canSwipe
            ? const PageScrollPhysics()
            : const NeverScrollableScrollPhysics(),
        onPageChanged: _onPageChanged,
        itemBuilder: (context, i) {
          final file = _files[i];
          return ZoomableImageViewport(
            key: _keyFor(file),
            onTap: () => _handleImageTap(i, file),
            onInteractionStateChanged: _interactionHandler(i, file),
            child: _PendingAttachmentImageContent(file: file),
          );
        },
      ),
      overlays: [
        if (!compact && _files.length > 1) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 12),
              child: _buildNavButton(
                key: const Key('pendingAttachmentPreview.previous'),
                icon: Icons.chevron_left,
                tooltip: l10n.chatPendingPreviewPrevious,
                onPressed: _index > 0 ? () => _goToPage(_index - 1) : null,
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.only(right: 12),
              child: _buildNavButton(
                key: const Key('pendingAttachmentPreview.next'),
                icon: Icons.chevron_right,
                tooltip: l10n.chatPendingPreviewNext,
                onPressed: _index < _files.length - 1
                    ? () => _goToPage(_index + 1)
                    : null,
              ),
            ),
          ),
        ],
        if (_files.length > 1)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: PendingAttachmentPreviewThumbnailStrip(
              files: _files,
              selectedIndex: _index,
              visible: _thumbnailsVisible,
              onSelect: _goToPage,
            ),
          ),
      ],
    );
  }

  Widget _buildNavButton({
    required Key key,
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) {
    final colors = context.appColors;
    return IconButton(
      key: key,
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, size: 22),
      style: IconButton.styleFrom(
        backgroundColor: colors.background.withValues(alpha: 0.72),
        foregroundColor: colors.textStrong,
        disabledForegroundColor: colors.textDim,
        side: BorderSide(color: colors.border),
      ),
    );
  }
}

enum _PreviewMenuAction { remove }

class _PendingAttachmentImageContent extends StatelessWidget {
  const _PendingAttachmentImageContent({required this.file});

  final PendingFile file;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Image.memory(
      file.bytes,
      fit: BoxFit.contain,
      gaplessPlayback: true,
      errorBuilder: (context, error, stackTrace) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.broken_image_outlined,
              color: colors.textMuted,
              size: 40,
            ),
            const SizedBox(height: 12),
            Text(
              context.l10n.chatAttachmentLoadFailed,
              style: TextStyle(fontSize: 13, color: colors.text),
            ),
          ],
        ),
      ),
    );
  }
}
