import 'dart:typed_data';

import 'package:flutter/gestures.dart'
    show DragStartBehavior, PointerExitEvent, PointerHoverEvent;
import 'package:material_ui/material_ui.dart';

import 'package:sardry_image_tools/sardry_image_tools.dart'
    show CropHandle, CropRect, ImageCropController;

import '../../app/theme.dart';

const double _borderWidth = 2.0;
const double _handleRadius = 6.0;
const double _edgeHandleRadius = 5.0;
const double _handleBorderWidth = 2.0;
const double _gridLineWidth = 1.0;
const double _handleTouchRadius = 24.0;

/// 文字を含まない対話的な切り抜きビュー。
///
/// このウィジェットは [previewBytes] を制約内に収まるよう表示し、選択範囲外を
/// 暗くし、三分割グリッドと 8 個のハンドルを描画し、[controller] が保持する
/// 選択範囲をユーザーが移動・リサイズできるようにする。
///
/// このウィジェットは [controller] を所有しない。破棄するのは呼び出し側の
/// 責務である。ボタン・ラベル・ダイアログ・ファイル I/O はここでは提供しない。
///
/// このウィジェットには両軸の制約を有限にすること（例えば `Expanded` や
/// `SizedBox` の中に置く）。制約が無い軸はサイズ 0 に潰れる。
class ImageCropView extends StatefulWidget {
  const ImageCropView({
    super.key,
    required this.previewBytes,
    required this.controller,
    this.showGrid = true,
  });

  /// エンコード済みのプレビュー画像バイト列（例: `prepareImageForCrop` の結果）。
  final Uint8List previewBytes;

  /// 切り抜き選択範囲を保持し、変更時にリスナーへ通知する。
  final ImageCropController controller;

  /// 選択範囲内に三分割グリッドを描画するかどうか。
  final bool showGrid;

  @override
  State<ImageCropView> createState() => _ImageCropViewState();
}

class _ImageCropViewState extends State<ImageCropView> {
  CropHandle? _activeHandle;
  bool _moving = false;
  Offset? _lastPosition;
  MouseCursor _cursor = SystemMouseCursors.basic;

  @override
  void didUpdateWidget(covariant ImageCropView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _endGesture();
    }
  }

  void _endGesture() {
    _activeHandle = null;
    _moving = false;
    _lastPosition = null;
  }

  static Rect _fitImageRect(Size available, int imageWidth, int imageHeight) {
    if (available.width <= 0 ||
        available.height <= 0 ||
        imageWidth <= 0 ||
        imageHeight <= 0) {
      return Rect.zero;
    }
    final double imageAspect = imageWidth / imageHeight;
    final double availableAspect = available.width / available.height;
    final double width;
    final double height;
    if (availableAspect > imageAspect) {
      height = available.height;
      width = height * imageAspect;
    } else {
      width = available.width;
      height = width / imageAspect;
    }
    return Rect.fromLTWH(
      (available.width - width) / 2.0,
      (available.height - height) / 2.0,
      width,
      height,
    );
  }

  static Rect _selectionRect(Rect imageRect, CropRect rect) {
    return Rect.fromLTWH(
      imageRect.left + rect.left * imageRect.width,
      imageRect.top + rect.top * imageRect.height,
      rect.width * imageRect.width,
      rect.height * imageRect.height,
    );
  }

  static bool _containsInclusive(Rect rect, Offset point) {
    return point.dx >= rect.left &&
        point.dx <= rect.right &&
        point.dy >= rect.top &&
        point.dy <= rect.bottom;
  }

  static CropHandle? _hitTestHandle(
    Offset position,
    Rect imageRect,
    CropRect rect,
  ) {
    final Rect selection = _selectionRect(imageRect, rect);
    // 角のハンドルを辺のハンドルより優先する。
    final List<(CropHandle, Offset)> handles = <(CropHandle, Offset)>[
      (CropHandle.topLeft, selection.topLeft),
      (CropHandle.topRight, selection.topRight),
      (CropHandle.bottomRight, selection.bottomRight),
      (CropHandle.bottomLeft, selection.bottomLeft),
      (CropHandle.top, selection.topCenter),
      (CropHandle.right, selection.centerRight),
      (CropHandle.bottom, selection.bottomCenter),
      (CropHandle.left, selection.centerLeft),
    ];
    for (final (handle, center) in handles) {
      if ((position - center).distance <= _handleTouchRadius) {
        return handle;
      }
    }
    return null;
  }

  static MouseCursor _cursorForHandle(CropHandle handle) {
    return switch (handle) {
      CropHandle.topLeft ||
      CropHandle.bottomRight => SystemMouseCursors.resizeUpLeftDownRight,
      CropHandle.topRight ||
      CropHandle.bottomLeft => SystemMouseCursors.resizeUpRightDownLeft,
      CropHandle.top || CropHandle.bottom => SystemMouseCursors.resizeUpDown,
      CropHandle.left || CropHandle.right => SystemMouseCursors.resizeLeftRight,
    };
  }

  void _handlePanStart(DragStartDetails details, Rect imageRect) {
    final Offset local = details.localPosition;
    final CropRect rect = widget.controller.rect;
    final CropHandle? handle = _hitTestHandle(local, imageRect, rect);
    if (handle != null) {
      _activeHandle = handle;
      _moving = false;
      _lastPosition = local;
      return;
    }
    final Rect selection = _selectionRect(imageRect, rect);
    if (_containsInclusive(selection, local)) {
      _activeHandle = null;
      _moving = true;
      _lastPosition = local;
      return;
    }
    _endGesture();
  }

  void _handlePanUpdate(DragUpdateDetails details, Rect imageRect) {
    final Offset? last = _lastPosition;
    if (last == null || imageRect.width <= 0 || imageRect.height <= 0) return;
    final Offset local = details.localPosition;
    final double dx = (local.dx - last.dx) / imageRect.width;
    final double dy = (local.dy - last.dy) / imageRect.height;
    _lastPosition = local;
    final CropHandle? handle = _activeHandle;
    if (handle != null) {
      widget.controller.resize(handle, dx, dy);
    } else if (_moving) {
      widget.controller.moveBy(dx, dy);
    }
  }

  void _handleHover(PointerHoverEvent event, Rect imageRect) {
    final Offset local = event.localPosition;
    final CropRect rect = widget.controller.rect;
    final CropHandle? handle = _hitTestHandle(local, imageRect, rect);
    final MouseCursor next;
    if (handle != null) {
      next = _cursorForHandle(handle);
    } else if (_containsInclusive(_selectionRect(imageRect, rect), local)) {
      next = SystemMouseCursors.move;
    } else {
      next = SystemMouseCursors.basic;
    }
    if (next != _cursor) {
      setState(() => _cursor = next);
    }
  }

  void _handleExit(PointerExitEvent event) {
    if (_cursor != SystemMouseCursors.basic) {
      setState(() => _cursor = SystemMouseCursors.basic);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final dimColor = colors.background.withValues(alpha: 0.62);
    final borderColor = colors.accentText;
    final handleColor = colors.accentText;
    final handleBorderColor = colors.accentSurfaceDeep;
    final gridColor = colors.textStrong.withValues(alpha: 0.32);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Size available = Size(
          constraints.hasBoundedWidth ? constraints.maxWidth : 0,
          constraints.hasBoundedHeight ? constraints.maxHeight : 0,
        );
        final ImageCropController controller = widget.controller;
        final Rect imageRect = _fitImageRect(
          available,
          controller.imageWidth,
          controller.imageHeight,
        );

        return MouseRegion(
          cursor: _cursor,
          onHover: (PointerHoverEvent event) => _handleHover(event, imageRect),
          onExit: _handleExit,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            dragStartBehavior: DragStartBehavior.down,
            onPanStart: (DragStartDetails details) =>
                _handlePanStart(details, imageRect),
            onPanUpdate: (DragUpdateDetails details) =>
                _handlePanUpdate(details, imageRect),
            onPanEnd: (DragEndDetails details) => _endGesture(),
            onPanCancel: _endGesture,
            child: SizedBox(
              width: available.width,
              height: available.height,
              child: Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  Positioned.fromRect(
                    rect: imageRect,
                    child: Image.memory(
                      widget.previewBytes,
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                      filterQuality: FilterQuality.medium,
                    ),
                  ),
                  Positioned.fill(
                    child: ListenableBuilder(
                      listenable: controller,
                      builder: (BuildContext context, Widget? child) {
                        return CustomPaint(
                          painter: _CropOverlayPainter(
                            imageRect: imageRect,
                            selectionRect: _selectionRect(
                              imageRect,
                              controller.rect,
                            ),
                            dimColor: dimColor,
                            borderColor: borderColor,
                            handleColor: handleColor,
                            handleBorderColor: handleBorderColor,
                            gridColor: gridColor,
                            showGrid: widget.showGrid,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CropOverlayPainter extends CustomPainter {
  const _CropOverlayPainter({
    required this.imageRect,
    required this.selectionRect,
    required this.dimColor,
    required this.borderColor,
    required this.handleColor,
    required this.handleBorderColor,
    required this.gridColor,
    required this.showGrid,
  });

  final Rect imageRect;
  final Rect selectionRect;
  final Color dimColor;
  final Color borderColor;
  final Color handleColor;
  final Color handleBorderColor;
  final Color gridColor;
  final bool showGrid;

  @override
  void paint(Canvas canvas, Size size) {
    if (imageRect.isEmpty) return;

    // 画像の範囲にクリップして、選択範囲外を暗くする。
    canvas.save();
    canvas.clipRect(imageRect);
    final Path dimPath = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(imageRect)
      ..addRect(selectionRect);
    canvas.drawPath(
      dimPath,
      Paint()
        ..color = dimColor
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );

    // 選択枠。
    canvas.drawRect(
      selectionRect,
      Paint()
        ..color = borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = _borderWidth
        ..isAntiAlias = true,
    );

    // 三分割グリッド。
    if (showGrid) {
      final Paint gridPaint = Paint()
        ..color = gridColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = _gridLineWidth
        ..isAntiAlias = true;
      for (var i = 1; i <= 2; i++) {
        final double fraction = i / 3.0;
        final double x = selectionRect.left + selectionRect.width * fraction;
        final double y = selectionRect.top + selectionRect.height * fraction;
        canvas.drawLine(
          Offset(x, selectionRect.top),
          Offset(x, selectionRect.bottom),
          gridPaint,
        );
        canvas.drawLine(
          Offset(selectionRect.left, y),
          Offset(selectionRect.right, y),
          gridPaint,
        );
      }
    }
    canvas.restore();

    // ハンドルは画像端でも見えるようクリップせずに描画する。
    final Paint handleFill = Paint()
      ..color = handleColor
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    final Paint handleStroke = Paint()
      ..color = handleBorderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = _handleBorderWidth
      ..isAntiAlias = true;

    final List<(Offset, double)> handles = <(Offset, double)>[
      (selectionRect.topLeft, _handleRadius),
      (selectionRect.topRight, _handleRadius),
      (selectionRect.bottomRight, _handleRadius),
      (selectionRect.bottomLeft, _handleRadius),
      (selectionRect.topCenter, _edgeHandleRadius),
      (selectionRect.centerRight, _edgeHandleRadius),
      (selectionRect.bottomCenter, _edgeHandleRadius),
      (selectionRect.centerLeft, _edgeHandleRadius),
    ];
    for (final (Offset center, double radius) in handles) {
      canvas.drawCircle(center, radius, handleFill);
      canvas.drawCircle(center, radius, handleStroke);
    }
  }

  @override
  bool shouldRepaint(covariant _CropOverlayPainter oldDelegate) {
    return oldDelegate.imageRect != imageRect ||
        oldDelegate.selectionRect != selectionRect ||
        oldDelegate.dimColor != dimColor ||
        oldDelegate.borderColor != borderColor ||
        oldDelegate.handleColor != handleColor ||
        oldDelegate.handleBorderColor != handleBorderColor ||
        oldDelegate.gridColor != gridColor ||
        oldDelegate.showGrid != showGrid;
  }
}
