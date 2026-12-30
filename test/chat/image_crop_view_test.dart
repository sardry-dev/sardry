import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry/features/chat/image_crop_view.dart';
import 'package:sardry_image_tools/sardry_image_tools.dart';

import 'image_crop_test_images.dart';

const Size _viewSize = Size(400, 300);
const int _imageWidth = 40;
const int _imageHeight = 20;

/// 40x20 の画像が 400x300 の枠に収まると 400x200 になり、縦方向に中央揃えされる。
Rect _imageRectInView() => const Rect.fromLTWH(0, 50, 400, 200);

Future<void> _pumpView(
  WidgetTester tester, {
  required Uint8List previewBytes,
  required ImageCropController controller,
  bool showGrid = true,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: _viewSize.width,
            height: _viewSize.height,
            child: ImageCropView(
              previewBytes: previewBytes,
              controller: controller,
              showGrid: showGrid,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

Offset _globalPoint(WidgetTester tester, double nx, double ny) {
  final Rect viewRect = tester.getRect(find.byType(ImageCropView));
  final Rect image = _imageRectInView().shift(viewRect.topLeft);
  return Offset(image.left + nx * image.width, image.top + ny * image.height);
}

Future<void> _drag(WidgetTester tester, Offset from, Offset delta) async {
  final gesture = await tester.startGesture(from);
  await tester.pump();
  await gesture.moveBy(delta);
  await tester.pump();
  await gesture.up();
  await tester.pump();
}

Finder _overlayFinder() => find.descendant(
  of: find.byType(ImageCropView),
  matching: find.byType(CustomPaint),
);

ImageCropController _halfController() => ImageCropController(
  imageWidth: _imageWidth,
  imageHeight: _imageHeight,
  initialRect: const CropRect(left: 0.25, top: 0.25, width: 0.5, height: 0.5),
);

void main() {
  group('ImageCropView レイアウト', () {
    testWidgets('収まった画像・オーバーレイ・全体選択を描画する', (tester) async {
      final controller = ImageCropController(
        imageWidth: _imageWidth,
        imageHeight: _imageHeight,
      );
      addTearDown(controller.dispose);
      await _pumpView(
        tester,
        previewBytes: makeOpaquePng(),
        controller: controller,
      );
      expect(find.byType(ImageCropView), findsOneWidget);
      final image = tester.widget<Image>(find.byType(Image));
      expect(image.fit, BoxFit.contain);
      expect(image.gaplessPlayback, isTrue);
      expect(
        tester.getRect(find.byType(Image)),
        const Rect.fromLTWH(200, 200, 400, 200),
      );
      expect(tester.widget<CustomPaint>(_overlayFinder()).painter, isNotNull);
      expect(controller.rect, CropRect.full);
      expect(tester.takeException(), isNull);
    });

    testWidgets('コントローラを破棄しない', (tester) async {
      final controller = _halfController();
      addTearDown(controller.dispose);
      await _pumpView(
        tester,
        previewBytes: makeOpaquePng(),
        controller: controller,
      );
      await tester.pumpWidget(const SizedBox());
      controller.moveBy(0.1, 0.1);
      expect(controller.rect.left, closeTo(0.35, 1e-9));
    });
  });

  group('ImageCropView ジェスチャー', () {
    testWidgets('角ハンドルのドラッグで矩形をリサイズする', (tester) async {
      final controller = _halfController();
      addTearDown(controller.dispose);
      var notifications = 0;
      controller.addListener(() => notifications++);
      await _pumpView(
        tester,
        previewBytes: makeOpaquePng(),
        controller: controller,
      );
      await _drag(
        tester,
        _globalPoint(tester, 0.75, 0.75),
        const Offset(40, 20),
      );
      expect(controller.rect.left, closeTo(0.25, 1e-9));
      expect(controller.rect.top, closeTo(0.25, 1e-9));
      expect(controller.rect.width, closeTo(0.6, 1e-9));
      expect(controller.rect.height, closeTo(0.6, 1e-9));
      expect(notifications, 1);
      await _drag(
        tester,
        _globalPoint(tester, 0.25, 0.25),
        const Offset(-40, -20),
      );
      expect(controller.rect.left, closeTo(0.15, 1e-9));
      expect(controller.rect.top, closeTo(0.15, 1e-9));
      expect(controller.rect.right, closeTo(0.85, 1e-9));
      expect(controller.rect.bottom, closeTo(0.85, 1e-9));
      expect(notifications, 2);
    });

    testWidgets('辺ハンドルのドラッグでその辺だけをリサイズする', (tester) async {
      final controller = _halfController();
      addTearDown(controller.dispose);
      await _pumpView(
        tester,
        previewBytes: makeOpaquePng(),
        controller: controller,
      );
      await _drag(tester, _globalPoint(tester, 0.75, 0.5), const Offset(40, 0));
      expect(controller.rect.width, closeTo(0.6, 1e-9));
      expect(controller.rect.height, closeTo(0.5, 1e-9));
      await _drag(
        tester,
        _globalPoint(tester, 0.55, 0.25),
        const Offset(0, 20),
      );
      expect(controller.rect.top, closeTo(0.35, 1e-9));
      expect(controller.rect.height, closeTo(0.4, 1e-9));
      expect(controller.rect.width, closeTo(0.6, 1e-9));
    });

    testWidgets('タッチ半径がハンドルのヒット領域を本体より広げる', (tester) async {
      final controller = _halfController();
      addTearDown(controller.dispose);
      await _pumpView(
        tester,
        previewBytes: makeOpaquePng(),
        controller: controller,
      );
      final corner = _globalPoint(tester, 0.75, 0.75);
      await _drag(tester, corner - const Offset(10, 8), const Offset(40, 20));
      expect(controller.rect.width, closeTo(0.6, 1e-9));
      expect(controller.rect.height, closeTo(0.6, 1e-9));
    });

    testWidgets('選択範囲内のドラッグで矩形を移動する', (tester) async {
      final controller = _halfController();
      addTearDown(controller.dispose);
      await _pumpView(
        tester,
        previewBytes: makeOpaquePng(),
        controller: controller,
      );
      final viewRect = tester.getRect(find.byType(ImageCropView));
      final center = _imageRectInView().shift(viewRect.topLeft).center;
      await _drag(tester, center, const Offset(20, 10));
      expect(controller.rect.left, closeTo(0.3, 1e-9));
      expect(controller.rect.top, closeTo(0.3, 1e-9));
      await _drag(tester, center, const Offset(400, 300));
      expect(controller.rect.left, closeTo(0.5, 1e-9));
      expect(controller.rect.top, closeTo(0.5, 1e-9));
      expect(controller.rect.width, closeTo(0.5, 1e-9));
      expect(controller.rect.height, closeTo(0.5, 1e-9));
    });

    testWidgets('選択範囲外のドラッグでは何も起きない', (tester) async {
      final controller = _halfController();
      addTearDown(controller.dispose);
      var notifications = 0;
      controller.addListener(() => notifications++);
      await _pumpView(
        tester,
        previewBytes: makeOpaquePng(),
        controller: controller,
      );
      await _drag(
        tester,
        _globalPoint(tester, 0.05, 0.1),
        const Offset(40, 40),
      );
      final viewRect = tester.getRect(find.byType(ImageCropView));
      await _drag(
        tester,
        Offset(viewRect.center.dx, viewRect.top + 10),
        const Offset(40, 40),
      );
      await _drag(tester, const Offset(20, 20), const Offset(40, 40));
      expect(controller.rect.left, closeTo(0.25, 1e-9));
      expect(controller.rect.top, closeTo(0.25, 1e-9));
      expect(controller.rect.width, closeTo(0.5, 1e-9));
      expect(controller.rect.height, closeTo(0.5, 1e-9));
      expect(notifications, 0);
    });

    testWidgets('setAspectRatio と reset でジェスチャーを制約する', (tester) async {
      final controller = ImageCropController(
        imageWidth: _imageWidth,
        imageHeight: _imageHeight,
        initialRect: const CropRect(
          left: 0.1,
          top: 0.1,
          width: 0.8,
          height: 0.4,
        ),
      );
      addTearDown(controller.dispose);
      await _pumpView(
        tester,
        previewBytes: makeOpaquePng(),
        controller: controller,
      );
      controller.setAspectRatio(CropAspectRatio.square);
      await tester.pump();
      expect(controller.rect.left, closeTo(0.4, 1e-9));
      expect(controller.rect.width, closeTo(0.2, 1e-9));
      expect(controller.rect.height, closeTo(0.4, 1e-9));
      await _drag(tester, _globalPoint(tester, 0.6, 0.3), const Offset(40, 0));
      expect(controller.rect.width, closeTo(0.3, 1e-9));
      expect(controller.rect.height, closeTo(0.6, 1e-9));
      expect(controller.outputWidth, 12);
      expect(controller.outputHeight, 12);
      controller.setAspectRatio(CropAspectRatio.ratio16x9);
      controller.reset();
      await tester.pump();
      expect(
        controller.rect,
        CropRect.full.withAspectRatio(
          CropAspectRatio((16 / 9) * _imageHeight / _imageWidth, 1),
        ),
      );
      expect(controller.outputWidth, 36);
      expect(controller.outputHeight, 20);
    });
  });

  group('ImageCropView マウスカーソル', () {
    testWidgets('角・辺・選択本体・範囲外でカーソルを切り替える', (tester) async {
      final controller = _halfController();
      addTearDown(controller.dispose);
      await _pumpView(
        tester,
        previewBytes: makeOpaquePng(),
        controller: controller,
      );
      final mouseRegionFinder = find.descendant(
        of: find.byType(ImageCropView),
        matching: find.byType(MouseRegion),
      );
      MouseCursor currentCursor() =>
          tester.widget<MouseRegion>(mouseRegionFinder).cursor;
      expect(currentCursor(), SystemMouseCursors.basic);
      final mouse = await tester.createGesture(
        kind: ui.PointerDeviceKind.mouse,
      );
      await mouse.addPointer(location: const Offset(10, 10));
      addTearDown(mouse.removePointer);
      for (final (point, cursor) in [
        (
          _globalPoint(tester, 0.75, 0.75),
          SystemMouseCursors.resizeUpLeftDownRight,
        ),
        (_globalPoint(tester, 0.5, 0.25), SystemMouseCursors.resizeUpDown),
        (_globalPoint(tester, 0.5, 0.5), SystemMouseCursors.move),
        (_globalPoint(tester, 0.05, 0.1), SystemMouseCursors.basic),
      ]) {
        await mouse.moveTo(point);
        await tester.pump();
        expect(currentCursor(), cursor, reason: 'hover at $point');
      }
    });
  });
}
