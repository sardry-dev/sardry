// 画像を切り抜いて添付するためのダイアログ。
//
// 文言・テーマ・ボタンはアプリ側で持ち、切り抜きエンジンとビューは
// sardry_image_tools の切り抜きコアに委譲する。

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry_image_tools/sardry_image_tools.dart';

import '../../app/l10n.dart';
import '../../app/theme.dart';
import 'image_crop_controls.dart';
import 'image_crop_dialog_result.dart';
import 'image_crop_view.dart';

export 'image_crop_dialog_result.dart';

typedef ImageCropPrepare = Future<ImageCropPreview> Function(Uint8List bytes);
typedef ImageCropApply = Future<CroppedImage> Function(
  Uint8List bytes, {
  required CropRect rect,
  int quality,
});
const _formatLabels = {
  'image/jpeg': 'JPEG',
  'image/png': 'PNG',
  'image/webp': 'WebP',
};
const _gapH8 = SizedBox(height: 8);
const _gapH12 = SizedBox(height: 12);
const _loadingSpinner = SizedBox(
  width: 28,
  height: 28,
  child: CircularProgressIndicator(strokeWidth: 2.5),
);
Future<ImageCropDialogResult?> showImageCropDialog(
  BuildContext context, {
  required Uint8List bytes,
  required String name,
  CropRect? initialRect,
  bool canRevertOriginal = false,
  ImageCropPrepare? prepare,
  ImageCropApply? crop,
}) {
  // showDialog は内部の Navigator シム経由で pop を転送するため、
  // 連続 pop で下のルートまで閉じてしまうことがある。
  // showGeneralDialog でルートを直接 push し、二重 pop を防ぐ。
  return showGeneralDialog<ImageCropDialogResult>(
    context: context,
    useRootNavigator: true,
    barrierDismissible: false,
    barrierColor: context.appColors.background.withValues(alpha: 0.72),
    transitionDuration: const Duration(milliseconds: 150),
    pageBuilder: (context, animation, secondaryAnimation) => ImageCropDialog(
      bytes: bytes,
      name: name,
      initialRect: initialRect,
      canRevertOriginal: canRevertOriginal,
      prepare: prepare,
      crop: crop,
    ),
  );
}

class ImageCropDialog extends StatefulWidget {
  const ImageCropDialog({
    super.key,
    required this.bytes,
    required this.name,
    this.initialRect,
    this.canRevertOriginal = false,
    this.prepare,
    this.crop,
  });
  final Uint8List bytes;
  final String name;
  final CropRect? initialRect;
  final bool canRevertOriginal;
  final ImageCropPrepare? prepare;
  final ImageCropApply? crop;
  @override
  State<ImageCropDialog> createState() => _ImageCropDialogState();
}

class _ImageCropDialogState extends State<ImageCropDialog> {
  final FocusNode _dialogFocusNode = FocusNode(debugLabel: 'ImageCropDialog');
  ImageCropPreview? _preview;
  ImageCropController? _controller;
  bool _applying = false;
  bool _closing = false;
  Object? _error;
  bool get _canInteract {
    final route = ModalRoute.of(context);
    return mounted && !_closing && (route == null || route.isCurrent);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_closing) unawaited(_prepare());
    });
  }

  @override
  void dispose() {
    _dialogFocusNode.dispose();
    _controller?.dispose();
    super.dispose();
  }

  void _popResult(ImageCropDialogResult? result) {
    if (!_canInteract) return;
    _closing = true;
    Navigator.of(context).pop(result);
  }

  Future<void> _prepare() async {
    final ImageCropPrepare prepare = widget.prepare ?? prepareImageForCrop;
    try {
      final preview = await prepare(widget.bytes);
      if (!_canInteract) return;
      setState(() {
        _preview = preview;
        _controller?.dispose();
        _controller = ImageCropController(
          imageWidth: preview.imageWidth,
          imageHeight: preview.imageHeight,
          initialRect: widget.initialRect,
        );
      });
    } catch (e) {
      _popResult(ImageCropDialogFailed(e));
    }
  }

  void _cancel() {
    if (_applying) return;
    _popResult(null);
  }

  void _revertOriginal() {
    if (_applying) return;
    _popResult(const ImageCropDialogRevertOriginal());
  }

  Future<void> _apply() async {
    final controller = _controller;
    if (controller == null || _applying || _closing) return;
    setState(() {
      _applying = true;
      _error = null;
    });
    final rect = controller.rect;
    final ImageCropApply crop = widget.crop ?? cropImageBytes;
    try {
      final result = await crop(
        widget.bytes,
        rect: rect,
        quality: kDefaultJpegQuality,
      );
      if (!_canInteract) return;
      _popResult(ImageCropDialogApplied(image: result, rect: rect));
    } catch (e) {
      if (!_canInteract) return;
      setState(() {
        _error = e;
        _applying = false;
      });
    }
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    // 長押しやリピートで連打扱いにならないよう KeyDownEvent だけを見る。
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      _cancel();
      return KeyEventResult.handled;
    }
    // Enter はダイアログ自体にフォーカスがあるときだけ適用する。
    final primary = FocusManager.instance.primaryFocus;
    if (primary == _dialogFocusNode &&
        (event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.numpadEnter)) {
      if (_controller != null && !_applying) unawaited(_apply());
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Widget _buildLoading(BuildContext context, {required bool wide}) {
    return CropDialogFrame(
      wide: wide,
      wideMaxHeight: 320.0,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CropDialogHeader(name: widget.name, preview: null, onClose: _cancel),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _loadingSpinner,
                _gapH12,
                Text(context.l10n.chatCropLoading, style: context.appText.dim),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _canvas(BuildContext context, ImageCropPreview preview) {
    final colors = context.appColors;
    return IgnorePointer(
      ignoring: _applying,
      child: Container(
        decoration: BoxDecoration(
          color: colors.base,
          borderRadius: MvRadius.brLg,
          border: Border.all(color: colors.border),
        ),
        clipBehavior: Clip.antiAlias,
        padding: const EdgeInsets.all(8),
        child: ImageCropView(
          key: const Key('imageCrop.view'),
          previewBytes: preview.previewBytes,
          controller: _controller!,
        ),
      ),
    );
  }

  Widget _ratioBar() => IgnorePointer(
    ignoring: _applying,
    child: ExcludeFocus(
      excluding: _applying,
      child: CropRatioBar(controller: _controller!),
    ),
  );

  Widget _errorText(BuildContext context, Object error) => Text(
    context.l10n.chatCropFailed('$error'),
    key: const Key('imageCrop.error'),
    style: context.appText.dim.copyWith(color: context.appColors.danger),
  );

  Widget _buildContent(
    BuildContext context,
    ImageCropPreview preview,
    bool wide,
  ) {
    final formatLabel = _formatLabels[preview.mimeType] ?? 'JPEG';
    final outputLabel = CropOutputLabel(
      controller: _controller!,
      formatLabel: formatLabel,
    );
    return CropDialogFrame(
      wide: wide,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final textScale = MediaQuery.textScalerOf(context).scale(1.0);
          final tight =
              constraints.maxHeight < (wide ? 420 : 520) || textScale > 1.4;
          final error = _error;
          final canvas = _canvas(context, preview);
          final canvasHeight = wide
              ? 220.0
              : math.max(140.0, math.min(260.0, constraints.maxHeight * 0.4));
          final canvasWidget = tight
              ? SizedBox(height: canvasHeight, child: canvas)
              : Expanded(child: canvas);
          final footer = CropDialogFooter(
            wide: wide,
            wrap: tight,
            stacked: textScale > 1.4,
            applying: _applying,
            canRevertOriginal: widget.canRevertOriginal,
            outputLabel: outputLabel,
            onApply: () => unawaited(_apply()),
            onCancel: _cancel,
            onRevertOriginal: _revertOriginal,
          );
          final children = <Widget>[
            CropDialogHeader(
              name: widget.name,
              preview: preview,
              onClose: _applying ? null : _cancel,
            ),
            if (wide) ...[_gapH12, _ratioBar(), _gapH12] else _gapH8,
            canvasWidget,
            if (wide)
              _gapH12
            else ...[
              const SizedBox(height: 10),
              _ratioBar(),
              _gapH8,
              outputLabel,
            ],
            if (error != null) ...[
              if (!wide) const SizedBox(height: 4),
              _errorText(context, error),
              if (wide) _gapH8,
            ],
            if (!wide) _gapH8,
            footer,
          ];
          final column = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          );
          return tight ? SingleChildScrollView(child: column) : column;
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    final wide = MediaQuery.sizeOf(context).width >= 720;
    final content = preview == null || _controller == null
        ? _buildLoading(context, wide: wide)
        : _buildContent(context, preview, wide);
    return PopScope(
      canPop: !_applying && !_closing,
      onPopInvokedWithResult: (didPop, result) => _closing = _closing || didPop,
      child: Focus(
        focusNode: _dialogFocusNode,
        autofocus: true,
        onKeyEvent: _onKeyEvent,
        child: content,
      ),
    );
  }
}
