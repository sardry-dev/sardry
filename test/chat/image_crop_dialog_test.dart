// 画像切り抜きダイアログとファイル名ヘルパーのテスト。

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/features/chat/image_crop_dialog.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:sardry_image_tools/sardry_image_tools.dart';

import 'composer_attachment_test_helpers.dart' show waitForPump;
import 'image_crop_test_images.dart';

Widget _buildTestApp(Widget home) => MaterialApp(
  key: UniqueKey(),
  theme: buildAppTheme(AppBuiltinThemes.green.dark),
  locale: const Locale('ja'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: home,
);

class _ResultCapture {
  ImageCropDialogResult? result;
  bool completed = false;

  void call(ImageCropDialogResult? value) {
    result = value;
    completed = true;
  }
}

ImageCropPrepare _fakePrepare({int width = 40, int height = 20}) =>
    (bytes) async => ImageCropPreview(
      previewBytes: bytes,
      imageWidth: width,
      imageHeight: height,
      mimeType: 'image/png',
    );

ImageCropApply _fakeCrop({int width = 40, int height = 20}) =>
    (bytes, {required rect, quality = kDefaultJpegQuality}) async {
      final pixel = rect.toPixelRect(width, height);
      return CroppedImage(
        bytes: bytes,
        mimeType: 'image/png',
        format: ImageCropFormat.png,
        width: pixel.width,
        height: pixel.height,
        isOriginal: false,
      );
    };

Future<void> _pumpOpenDialog(
  WidgetTester tester, {
  required _ResultCapture capture,
  Uint8List? bytes,
  String name = 'photo.png',
  CropRect? initialRect,
  bool canRevertOriginal = false,
  ImageCropPrepare? prepare,
  ImageCropApply? crop,
  bool waitForReady = true,
}) async {
  final previewBytes = bytes ?? makeOpaquePng();
  await tester.pumpWidget(
    _buildTestApp(
      Scaffold(
        body: Builder(
          builder: (context) => ElevatedButton(
            key: const Key('open'),
            onPressed: () async {
              final result = await showImageCropDialog(
                context,
                bytes: previewBytes,
                name: name,
                initialRect: initialRect,
                canRevertOriginal: canRevertOriginal,
                prepare: prepare ?? _fakePrepare(),
                crop: crop ?? _fakeCrop(),
              );
              capture.call(result);
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('open')));
  await tester.pump();
  if (waitForReady) await tester.pumpAndSettle();
}

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));

  group('ImageCropDialog', () {
    final openButton = find.byKey(const Key('open'));
    final applyButton = find.byKey(const Key('imageCrop.apply'));
    final cancelButton = find.byKey(const Key('imageCrop.cancel'));
    final revertButton = find.byKey(const Key('imageCrop.revertOriginal'));
    final viewFinder = find.byKey(const Key('imageCrop.view'));
    final squareChip = find.byKey(const Key('imageCrop.ratio.square'));
    testWidgets('読み込み表示のあと比率チップ・リセット・initialRect が反映される', (tester) async {
      final capture = _ResultCapture();
      final completer = Completer<ImageCropPreview>();
      await _pumpOpenDialog(
        tester,
        capture: capture,
        prepare: (_) => completer.future,
        waitForReady: false,
      );
      expect(find.text(l10n.chatCropLoading), findsOneWidget);
      completer.complete(
        ImageCropPreview(
          previewBytes: makeOpaquePng(),
          imageWidth: 40,
          imageHeight: 20,
          mimeType: 'image/png',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(l10n.chatCropTitle), findsOneWidget);
      expect(
        find.text(l10n.chatCropSubtitle('photo.png', 40, 20)),
        findsOneWidget,
      );
      for (final id in ['free', 'square', '4x3', '16x9', '3x4', '9x16']) {
        expect(find.byKey(Key('imageCrop.ratio.$id')), findsOneWidget);
      }
      expect(find.text(l10n.chatCropOutput(40, 20, 'PNG')), findsOneWidget);
      await tester.tap(find.byKey(const Key('imageCrop.ratio.16x9')));
      await tester.pump();
      expect(find.text(l10n.chatCropOutput(36, 20, 'PNG')), findsOneWidget);
      await tester.tap(squareChip);
      await tester.pump();
      expect(find.text(l10n.chatCropOutput(20, 20, 'PNG')), findsOneWidget);
      await tester.tap(find.byKey(const Key('imageCrop.reset')));
      await tester.pump();
      expect(find.text(l10n.chatCropOutput(40, 20, 'PNG')), findsOneWidget);

      await _pumpOpenDialog(
        tester,
        capture: _ResultCapture(),
        initialRect: const CropRect(
          left: 0.25,
          top: 0.5,
          width: 0.5,
          height: 0.5,
        ),
      );
      expect(find.text(l10n.chatCropOutput(20, 10, 'PNG')), findsOneWidget);
    });

    testWidgets('閉じる操作・連打ガード・元に戻すボタンの出し分け', (tester) async {
      for (final action in <Future<void> Function()>[
        () => tester.tap(cancelButton),
        () => tester.tap(find.byKey(const Key('imageCrop.close'))),
        () => tester.sendKeyEvent(LogicalKeyboardKey.escape),
      ]) {
        final capture = _ResultCapture();
        await _pumpOpenDialog(tester, capture: capture);
        await action();
        await tester.pumpAndSettle();
        expect(capture.result, isNull);
        expect(openButton, findsOneWidget);
      }
      final byEsc = _ResultCapture();
      await _pumpOpenDialog(tester, capture: byEsc);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(byEsc.result, isNull);
      expect(openButton, findsOneWidget);

      final byCancel = _ResultCapture();
      await _pumpOpenDialog(tester, capture: byCancel);
      await tester.tap(cancelButton);
      await tester.tap(cancelButton, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(byCancel.result, isNull);
      expect(openButton, findsOneWidget);

      await _pumpOpenDialog(tester, capture: _ResultCapture());
      expect(revertButton, findsNothing);
      final revert = _ResultCapture();
      await _pumpOpenDialog(tester, capture: revert, canRevertOriginal: true);
      expect(revertButton, findsOneWidget);
      await tester.tap(revertButton);
      await tester.pumpAndSettle();
      expect(revert.result, isA<ImageCropDialogRevertOriginal>());
    });

    testWidgets('Enter で適用し、キャンセルボタンの Enter はキャンセルする', (tester) async {
      final applied = _ResultCapture();
      await _pumpOpenDialog(tester, capture: applied);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(applied.result, isA<ImageCropDialogApplied>());

      final cancelled = _ResultCapture();
      await _pumpOpenDialog(tester, capture: cancelled);
      var focused = false;
      for (var i = 0; i < 30 && !focused; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        focused =
            FocusManager.instance.primaryFocus?.context
                ?.findAncestorWidgetOfExactType<TextButton>()
                ?.key ==
            const Key('imageCrop.cancel');
      }
      expect(focused, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(cancelled.result, isNull);
    });

    testWidgets('適用中は二重送信を防ぎバック・チップ・ビュー操作が無効になる', (tester) async {
      final capture = _ResultCapture();
      final cropCompleter = Completer<CroppedImage>();
      await _pumpOpenDialog(
        tester,
        capture: capture,
        bytes: makeOpaquePng(width: 400, height: 300),
        prepare: _fakePrepare(width: 400, height: 300),
        crop: (_, {required rect, quality = kDefaultJpegQuality}) =>
            cropCompleter.future,
      );
      await tester.tap(applyButton);
      await tester.pump();
      expect(tester.widget<FilledButton>(applyButton).onPressed, isNull);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(applyButton, findsOneWidget);
      await tester.tap(squareChip, warnIfMissed: false);
      await tester.pump();
      final viewRect = tester.getRect(viewFinder);
      final gesture = await tester.startGesture(viewRect.center);
      await gesture.moveBy(const Offset(60, 40));
      await tester.pump();
      await gesture.up();
      await tester.pump();
      expect(find.text(l10n.chatCropOutput(400, 300, 'PNG')), findsOneWidget);
      cropCompleter.complete(
        CroppedImage(
          bytes: makeOpaquePng(width: 400, height: 300),
          mimeType: 'image/png',
          format: ImageCropFormat.png,
          width: 400,
          height: 300,
          isOriginal: false,
        ),
      );
      await tester.pumpAndSettle();
      final applied = capture.result! as ImageCropDialogApplied;
      expect(applied.rect, CropRect.full);
    });

    testWidgets('読み込み失敗は ImageCropDialogFailed で閉じる', (tester) async {
      final capture = _ResultCapture();
      await _pumpOpenDialog(
        tester,
        capture: capture,
        prepare: (_) async => throw StateError('broken'),
      );
      expect(capture.result, isA<ImageCropDialogFailed>());
      expect(find.text(l10n.chatCropTitle), findsNothing);
    });

    testWidgets('広幅・狭幅・極小画面・文字拡大 2.0x でオーバーフローしない', (tester) async {
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      tester.view.physicalSize = const Size(1000, 800);
      tester.view.devicePixelRatio = 1.0;
      await _pumpOpenDialog(tester, capture: _ResultCapture());
      final wide = tester.getRect(viewFinder);
      expect(wide.left, greaterThan(30));
      expect(wide.right, lessThan(970));
      await tester.tap(cancelButton);
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(400, 700);
      await tester.pump();
      await _pumpOpenDialog(tester, capture: _ResultCapture());
      final narrow = tester.getRect(viewFinder);
      expect(narrow.left, lessThan(30));
      expect(narrow.right, greaterThan(370));
      expect(tester.takeException(), isNull);

      for (final (size, scale) in [
        (const Size(800, 250), 1.0),
        (const Size(400, 300), 1.0),
        (const Size(400, 700), 2.0),
      ]) {
        tester.view.physicalSize = size;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        await _pumpOpenDialog(tester, capture: _ResultCapture());
        expect(tester.takeException(), isNull, reason: '$size x$scale');
        expect(viewFinder, findsOneWidget);
        expect(applyButton, findsOneWidget);
      }
    });

    testWidgets('PNG と JPEG を実処理で切り抜くと入力形式とピクセルを維持する', (tester) async {
      final pngCapture = _ResultCapture();
      await _pumpOpenDialog(
        tester,
        capture: pngCapture,
        prepare: prepareImageForCrop,
        crop: cropImageBytes,
      );
      await tester.tap(squareChip);
      await tester.pump();
      await tester.tap(applyButton);
      await tester.pump();
      await waitForPump(
        tester,
        () => pngCapture.completed,
        reason: 'png crop applied',
      );
      final png = pngCapture.result! as ImageCropDialogApplied;
      expect(png.image.format, ImageCropFormat.png);
      expect(png.image.mimeType, 'image/png');
      expect(png.image.width, 20);
      expect(png.image.height, 20);
      expect(png.image.bytes.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
      final decoded = img.decodePng(png.image.bytes)!;
      expect(decoded.getPixel(5, 5).r, greaterThan(180));
      expect(decoded.getPixel(15, 5).g, greaterThan(150));

      final jpegCapture = _ResultCapture();
      await _pumpOpenDialog(
        tester,
        capture: jpegCapture,
        bytes: makeOpaqueJpeg(),
        name: 'photo.jpg',
        prepare: prepareImageForCrop,
        crop: cropImageBytes,
      );
      expect(find.text(l10n.chatCropOutput(40, 20, 'JPEG')), findsOneWidget);
      await tester.tap(squareChip);
      await tester.pump();
      await tester.tap(applyButton);
      await tester.pump();
      await waitForPump(
        tester,
        () => jpegCapture.completed,
        reason: 'jpeg crop applied',
      );
      final jpeg = jpegCapture.result! as ImageCropDialogApplied;
      expect(jpeg.image.format, ImageCropFormat.jpeg);
      expect(jpeg.image.mimeType, 'image/jpeg');
      expect(jpeg.image.width, 20);
      expect(jpeg.image.height, 20);
      expect(jpeg.image.bytes.sublist(0, 3), [0xFF, 0xD8, 0xFF]);
    });
  });
}
