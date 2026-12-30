// 添付画像プレビュー（送信待ち・タイムライン）のロジックと Widget のテスト。

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:sardry/features/chat/attachment_lightbox.dart';
import 'package:sardry/features/chat/attachments.dart' show formatBytes;
import 'package:sardry/features/chat/composer_ui_state.dart';
import 'package:sardry/features/chat/image_preview_logic.dart';
import 'package:sardry/features/chat/image_preview_scaffold.dart';
import 'package:sardry/features/chat/image_preview_top_bar.dart';
import 'package:sardry/features/chat/pending_attachment_preview.dart';
import 'package:sardry/features/chat/pending_attachment_strip.dart';
import 'package:sardry/features/chat/pending_file.dart';
import 'package:sardry/features/chat/scale_gated_interactive_viewer.dart';
import 'package:sardry/features/chat/zoomable_image_viewport.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

import 'composer_attachment_test_helpers.dart';
import 'image_crop_test_images.dart';
import 'image_preview_test_helpers.dart';

void main() {
  setUpAll(registerComposerTestFallbacks);

  group('pending attachment preview logic', () {
    test('keepHiddenUntilPageChange / reshowAtMinZoom の表示遷移', () {
      var visible = nextThumbnailStripVisibility(
        currentlyVisible: true,
        isZoomed: true,
        behavior: PreviewThumbnailZoomBehavior.keepHiddenUntilPageChange,
      );
      expect(visible, isFalse);
      visible = nextThumbnailStripVisibility(
        currentlyVisible: visible,
        isZoomed: false,
        behavior: PreviewThumbnailZoomBehavior.keepHiddenUntilPageChange,
      );
      expect(visible, isFalse);

      expect(
        nextThumbnailStripVisibility(
          currentlyVisible: false,
          isZoomed: false,
          behavior: PreviewThumbnailZoomBehavior.reshowAtMinZoom,
        ),
        isTrue,
      );

      expect(
        nextTopBarVisibility(isZoomed: false, chromeVisible: true),
        isTrue,
      );
      expect(
        nextTopBarVisibility(isZoomed: false, chromeVisible: false),
        isFalse,
      );
      expect(
        nextTopBarVisibility(isZoomed: true, chromeVisible: true),
        isFalse,
      );
      expect(
        nextTopBarVisibility(isZoomed: true, chromeVisible: false),
        isFalse,
      );
    });

    test('isPreviewZoomed / canSwipePreviewPage の境界判定', () {
      expect(isPreviewZoomed(1.0), isFalse);
      expect(isPreviewZoomed(1.01), isFalse);
      expect(isPreviewZoomed(1.02), isTrue);
      expect(
        canSwipePreviewPage(isDoubleTap: false, scale: 1.0, pointersCount: 1),
        isTrue,
      );
      expect(
        canSwipePreviewPage(isDoubleTap: true, scale: 1.0, pointersCount: 1),
        isFalse,
      );
      expect(
        canSwipePreviewPage(isDoubleTap: false, scale: 1.02, pointersCount: 1),
        isFalse,
      );
      expect(
        canSwipePreviewPage(isDoubleTap: false, scale: 1.0, pointersCount: 2),
        isFalse,
      );
    });

    test('ズーム倍率・クランプ行列の計算', () {
      expect(computeDoubleTapSwipeScale(startScale: 1.0, deltaDy: 75.0), 2.0);
      expect(
        computeDoubleTapSwipeScale(startScale: 2.0, deltaDy: -1000.0),
        kPreviewMinScale,
      );
      expect(
        computeDoubleTapSwipeScale(startScale: 7.0, deltaDy: 1000.0),
        kPreviewMaxScale,
      );

      const viewport = Size(100, 100);
      final zoomed = computeClampedZoomMatrix(
        current: Matrix4.identity(),
        focalPoint: const Offset(50, 50),
        viewportSize: viewport,
        targetScale: 2.0,
      );
      expect(zoomed.getMaxScaleOnAxis(), closeTo(2.0, 1e-9));
      expect(zoomed.storage[12], closeTo(-50.0, 1e-9));
      expect(zoomed.storage[13], closeTo(-50.0, 1e-9));

      expect(
        computeClampedZoomMatrix(
          current: zoomed,
          focalPoint: const Offset(50, 50),
          viewportSize: viewport,
          targetScale: 1.0,
        ),
        equals(Matrix4.identity()),
      );

      final clamped = computeClampedTranslateMatrix(
        current: zoomed,
        delta: const Offset(100, -1000),
        viewportSize: viewport,
      );
      expect(clamped.storage[12], closeTo(0.0, 1e-9));
      expect(clamped.storage[13], closeTo(-100.0, 1e-9));
      expect(
        computeClampedTranslateMatrix(
          current: Matrix4.identity(),
          delta: const Offset(30, 30),
          viewportSize: viewport,
        ),
        equals(Matrix4.identity()),
      );
    });

    test('画像抽出・インデックス検索・削除後の次位置算出', () {
      final a = previewImageFile('a.png');
      final pdf = PendingFile('b.pdf', a.bytes);
      final c = previewImageFile('c.JPG');
      expect(extractPreviewableImages([a, pdf, c]), [a, c]);
      expect(indexOfPendingFile([a, c], c), 1);
      expect(indexOfPendingFile([a, c], PendingFile('z.png', a.bytes)), 0);
      expect(
        nextPreviewIndexAfterRemoval(currentIndex: 0, remainingCount: 2),
        0,
      );
      expect(
        nextPreviewIndexAfterRemoval(currentIndex: 2, remainingCount: 2),
        1,
      );
      expect(
        nextPreviewIndexAfterRemoval(currentIndex: 0, remainingCount: 0),
        isNull,
      );
    });

    test('previewDismissBackdropOpacity は進捗に応じて 1.0→0.0 に減衰する', () {
      expect(previewDismissBackdropOpacity(0.0), 1.0);
      expect(previewDismissBackdropOpacity(0.4), closeTo(0.6, 1e-9));
      expect(previewDismissBackdropOpacity(1.0), 0.0);
      expect(previewDismissBackdropOpacity(-0.5), 1.0);
      expect(previewDismissBackdropOpacity(1.5), 0.0);
    });
  });

  group('image preview scaffold', () {
    testWidgets('上部バーの × 連打と Esc でも onClose は 1 回だけ呼ばれる', (tester) async {
      var closeCalls = 0;
      await pumpPreviewHost(
        tester,
        home: (_) => ImagePreviewScaffold(
          onClose: () => closeCalls++,
          topBarBuilder: (context, close) => ImagePreviewTopBar(
            title: 'photo.png',
            onClose: close,
            menuButton: const SizedBox.shrink(),
          ),
          body: const SizedBox.expand(),
        ),
      );
      await tester.pump();
      final closeFinder = find.byKey(const Key('imagePreview.close'));
      await tester.tap(closeFinder);
      await tester.pump();
      await tester.tap(closeFinder);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(closeCalls, 1);
    });

    testWidgets('途中で離した縦ドラッグは背景不透明度が 1.0 に戻る', (tester) async {
      await pumpPreviewHost(
        tester,
        home: (_) => ImagePreviewScaffold(
          onClose: () {},
          topBarBuilder: (_, _) => const SizedBox.shrink(),
          body: const SizedBox.expand(),
        ),
      );
      await tester.pump();
      final backdropFinder = find.byKey(
        const ValueKey('imagePreview.backdrop'),
      );
      double backdropAlpha() =>
          tester.widget<ColoredBox>(backdropFinder).color.a;
      expect(backdropAlpha(), closeTo(1.0, 1e-6));

      final gesture = await tester.startGesture(const Offset(400, 300));
      await gesture.moveBy(const Offset(0, 120));
      await tester.pump();
      expect(backdropAlpha(), lessThan(1.0));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(backdropAlpha(), closeTo(1.0, 1e-6));
    });

    testWidgets('ドラッグ中に canVerticalDismiss が false になると背景と方向が戻る', (
      tester,
    ) async {
      final canDismiss = ValueNotifier<bool>(true);
      addTearDown(canDismiss.dispose);
      await pumpPreviewHost(
        tester,
        home: (_) => ValueListenableBuilder<bool>(
          valueListenable: canDismiss,
          builder: (_, enabled, _) => ImagePreviewScaffold(
            onClose: () {},
            canVerticalDismiss: enabled,
            topBarBuilder: (_, _) => const SizedBox.shrink(),
            body: const SizedBox.expand(),
          ),
        ),
      );
      await tester.pump();
      final backdropFinder = find.byKey(
        const ValueKey('imagePreview.backdrop'),
      );
      final dismissibleFinder = find.byKey(
        const ValueKey('imagePreview.dismissible'),
      );
      double backdropAlpha() =>
          tester.widget<ColoredBox>(backdropFinder).color.a;
      expect(backdropAlpha(), closeTo(1.0, 1e-6));

      final gesture = await tester.startGesture(const Offset(400, 300));
      await gesture.moveBy(const Offset(0, 120));
      await tester.pump();
      expect(backdropAlpha(), lessThan(1.0));

      canDismiss.value = false;
      await tester.pump();
      expect(backdropAlpha(), closeTo(1.0, 1e-6));
      expect(
        tester.widget<Dismissible>(dismissibleFinder).direction,
        DismissDirection.none,
      );
      expect(tester.takeException(), isNull);

      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('composer attachment preview wiring', () {
    late ComposerTestHarness harness;
    late MockRoom room;

    setUp(() {
      harness = ComposerTestHarness();
      room = harness.room;
    });

    tearDown(() {
      harness.restore();
    });

    testWidgets('画像タイルタップで開き、非画像と右上 × では開かない', (tester) async {
      final handle = tester.ensureSemantics();
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final image = previewImageFile('photo.png');
      await pumpComposerWithPendingFiles(tester, container, room, [
        image,
        PendingFile('doc.pdf', image.bytes),
      ]);

      final tileSemantics = tester
          .getSemantics(
            find.byKey(const Key('composer.pendingAttachment.tile.0')),
          )
          .getSemanticsData();
      expect(tileSemantics.flagsCollection.isButton, isTrue);
      expect(tileSemantics.label, contains('photo.png'));
      handle.dispose();

      await openPreviewFromTile(tester, 0);
      expect(find.byType(PendingAttachmentPreview), findsOneWidget);
      expect(find.text('photo.png'), findsOneWidget);

      await tester.tap(find.byKey(const Key('imagePreview.close')));
      await tester.pumpAndSettle();
      expect(find.byType(PendingAttachmentPreview), findsNothing);

      // 非画像タイルはプレビューを開かない。
      expect(
        find.byKey(const Key('composer.pendingAttachment.tile.1')),
        findsNothing,
      );
      await tester.tap(find.byType(PendingAttachmentTile).at(1));
      await tester.pumpAndSettle();
      expect(find.byType(PendingAttachmentPreview), findsNothing);

      // 右上 × はプレビューを開かず削除のみ行う。
      await tester.tap(
        find.byKey(const Key('composer.pendingAttachment.remove.0')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PendingAttachmentPreview), findsNothing);
      expect(
        container
            .read(composerUiProvider('!room:example.org'))
            .pending
            .map((f) => f.name),
        ['doc.pdf'],
      );
    });

    testWidgets('メニューから先頭・中間・末尾を削除するとコンポーザとページ位置が同期し最後で閉じる', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final bytes = fixtureBytes('sample_exif_orient3.png');
      await pumpComposerWithPendingFiles(tester, container, room, [
        PendingFile('a.png', bytes),
        PendingFile('b.png', bytes),
        PendingFile('c.png', bytes),
        PendingFile('d.png', bytes),
      ]);

      // 先頭削除（a.png, index 0） → b.png（index 0）へ同期
      await openPreviewFromTile(tester, 0);
      await removePendingFromMenu(tester);
      expect(find.text('b.png'), findsOneWidget);
      expect(currentPreviewPage(tester), closeTo(0, 1e-6));
      expect(find.byType(ZoomableImageViewport), findsWidgets);
      await tester.pumpAndSettle();

      // 中間削除（c.png, index 1） → d.png が index 1 へ繰り上がりサムネイル選択も同期
      await tester.tap(
        find.byKey(const Key('pendingAttachmentPreview.thumbnail.1')),
      );
      await tester.pumpAndSettle();
      expect(find.text('c.png'), findsOneWidget);
      await removePendingFromMenu(tester);
      expect(find.text('d.png'), findsOneWidget);
      expect(currentPreviewPage(tester), closeTo(1, 1e-6));
      final selectedThumb = tester.widget<Semantics>(
        find
            .descendant(
              of: find.byKey(const Key('pendingAttachmentPreview.thumbnail.1')),
              matching: find.byType(Semantics),
            )
            .first,
      );
      expect(selectedThumb.properties.selected, isTrue);
      await tester.pumpAndSettle();

      // 末尾削除（d.png, index 1） → b.png（index 0）へ同期
      await removePendingFromMenu(tester);
      expect(find.text('b.png'), findsOneWidget);
      expect(currentPreviewPage(tester), closeTo(0, 1e-6));
      await tester.pumpAndSettle();

      // 最後の 1 枚（b.png）を削除して自動で閉じる
      await removePendingFromMenu(tester);
      await tester.pumpAndSettle();
      expect(find.byType(PendingAttachmentPreview), findsNothing);
      expect(
        container.read(composerUiProvider('!room:example.org')).pending,
        isEmpty,
      );
    });

    testWidgets('入力欄フォーカス中に画像プレビューを開くとフォーカスが外れ、閉じても戻らない (Issue #226)', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final image = previewImageFile('photo.png');
      await pumpComposerWithPendingFiles(tester, container, room, [image]);

      final input = find.byKey(const Key('composer.input'));
      await tester.tap(input);
      await tester.pump();
      final tf = tester.widget<TextField>(input);
      expect(tf.focusNode!.hasFocus, isTrue);

      await openPreviewFromTile(tester, 0);
      expect(find.byType(PendingAttachmentPreview), findsOneWidget);
      expect(tf.focusNode!.hasFocus, isFalse);

      await tester.tap(find.byKey(const Key('imagePreview.close')));
      await tester.pumpAndSettle();
      expect(find.byType(PendingAttachmentPreview), findsNothing);
      final afterCloseTf = tester.widget<TextField>(input);
      expect(afterCloseTf.focusNode!.hasFocus, isFalse);
    });

    testWidgets('テキスト入力以外のフォーカスはプレビューを開閉しても失われない', (tester) async {
      final focusNode = FocusNode();
      addTearDown(focusNode.dispose);
      final hostContext = await pumpPreviewHost(
        tester,
        home: (_) => Scaffold(
          body: Center(
            child: Focus(
              focusNode: focusNode,
              child: const SizedBox(
                key: Key('nonTextFocus'),
                width: 100,
                height: 40,
              ),
            ),
          ),
        ),
      );
      focusNode.requestFocus();
      await tester.pump();
      expect(focusNode.hasFocus, isTrue);

      final image = previewImageFile('photo.png');
      unawaited(
        showPendingAttachmentPreview(
          hostContext,
          files: [image],
          initialFile: image,
          onRemove: (_) {},
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PendingAttachmentPreview), findsOneWidget);

      await tester.tap(find.byKey(const Key('imagePreview.close')));
      await tester.pumpAndSettle();
      expect(find.byType(PendingAttachmentPreview), findsNothing);
      expect(focusNode.hasFocus, isTrue);
    });

    testWidgets('showPendingAttachmentPreview は別ダイアログ前面時・非画像時は開かない', (
      tester,
    ) async {
      final hostContext = await pumpPreviewHost(tester);
      final image = previewImageFile('photo.png');
      final pdf = PendingFile('doc.pdf', image.bytes);

      await showPendingAttachmentPreview(
        hostContext,
        files: [image, pdf],
        initialFile: pdf,
        onRemove: (_) {},
      );
      await tester.pumpAndSettle();
      expect(find.byType(PendingAttachmentPreview), findsNothing);

      unawaited(
        showDialog<void>(
          context: hostContext,
          builder: (_) => const AlertDialog(content: Text('dialog')),
        ),
      );
      await tester.pumpAndSettle();
      await showPendingAttachmentPreview(
        hostContext,
        files: [image],
        initialFile: image,
        onRemove: (_) {},
      );
      await tester.pumpAndSettle();
      expect(find.byType(PendingAttachmentPreview), findsNothing);
      expect(find.byType(AlertDialog), findsOneWidget);
    });
  });

  group('pending attachment preview widget', () {
    testWidgets('Desktop / Mobile ともに × は左側にあり、Desktop は Esc で閉じる', (
      tester,
    ) async {
      await pumpDirectPreview(tester, files: [previewImageFile('photo.png')]);
      final closeFinder = find.byKey(const Key('imagePreview.close'));
      final mobileWidth =
          tester.view.physicalSize.width / tester.view.devicePixelRatio;
      expect(tester.getCenter(closeFinder).dx, lessThan(mobileWidth / 2));

      // Desktop では route 上で開き、左側配置と Esc クローズを確認する。
      final hostContext = await pumpPreviewHost(tester, isDesktop: true);
      final image = previewImageFile('photo.png');
      unawaited(
        showPendingAttachmentPreview(
          hostContext,
          files: [image],
          initialFile: image,
          onRemove: (_) {},
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.getCenter(closeFinder).dx, lessThan(600));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(PendingAttachmentPreview), findsNothing);
    });

    testWidgets('拡大で下部サムネイルが非表示になり、1.0x 復帰後も維持されページ切替で再表示される', (tester) async {
      await pumpDirectPreview(
        tester,
        files: [
          previewImageFile('a.png'),
          previewImageFile('b.png'),
          previewImageFile('c.png'),
        ],
        isDesktop: true,
      );
      expectThumbnailsVisible(tester, true);
      expectTopBarVisible(tester, true);
      // サムネイルは中央寄せで、非選択のみグレー暗転フィルタが掛かり選択中には掛からない。
      final thumb0 = find.byKey(
        const Key('pendingAttachmentPreview.thumbnail.0'),
      );
      final thumb1 = find.byKey(
        const Key('pendingAttachmentPreview.thumbnail.1'),
      );
      final thumb2 = find.byKey(
        const Key('pendingAttachmentPreview.thumbnail.2'),
      );
      final stripMidX =
          (tester.getTopLeft(thumb0).dx + tester.getTopRight(thumb2).dx) / 2;
      expect(stripMidX, closeTo(600, 1.0));
      expect(
        find.descendant(of: thumb0, matching: find.byType(ColorFiltered)),
        findsNothing,
      );
      expect(
        find.descendant(of: thumb1, matching: find.byType(ColorFiltered)),
        findsOneWidget,
      );

      final center = tester.getCenter(
        find.byType(ScaleGatedInteractiveViewer).first,
      );
      await scrollPreviewAt(tester, center, const Offset(0, -120));
      expectTopBarVisible(tester, false);
      expectThumbnailsVisible(tester, false);

      await scrollPreviewAt(tester, center, const Offset(0, 400));
      expectTopBarVisible(tester, true);
      expectThumbnailsVisible(tester, false);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(find.text('b.png'), findsOneWidget);
      expectThumbnailsVisible(tester, true);
      expect(
        find.descendant(of: thumb0, matching: find.byType(ColorFiltered)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: thumb1, matching: find.byType(ColorFiltered)),
        findsNothing,
      );

      await scrollPreviewAt(tester, center, const Offset(0, -120));
      expectThumbnailsVisible(tester, false);
      await tester.tap(find.byKey(const Key('pendingAttachmentPreview.next')));
      await tester.pumpAndSettle();
      expect(find.text('c.png'), findsOneWidget);
      expectThumbnailsVisible(tester, true);
    });

    testWidgets('等倍タップでヘッダー切替・サムネイル非表示維持、拡大中タップ無効、フリック切替で復帰', (tester) async {
      await pumpDirectPreview(
        tester,
        files: [previewImageFile('a.png'), previewImageFile('b.png')],
      );
      final thumbImage = tester.widget<Image>(
        find.descendant(
          of: find.byKey(const Key('pendingAttachmentPreview.thumbnail.0')),
          matching: find.byType(Image),
        ),
      );
      expect(thumbImage.image, isA<ResizeImage>());
      expect((thumbImage.image as ResizeImage).width, greaterThan(0));

      final center = tester.getCenter(find.byType(ZoomableImageViewport));
      expectTopBarVisible(tester, true);
      expectThumbnailsVisible(tester, true);

      // 等倍でシングルタップ → ヘッダー・下部サムネイルとも非表示
      await singleTapPreviewAt(tester, center);
      expectTopBarVisible(tester, false);
      expectThumbnailsVisible(tester, false);

      // 再タップ → ヘッダーは再表示、下部サムネイルは非表示のまま維持
      await singleTapPreviewAt(tester, center);
      expectTopBarVisible(tester, true);
      expectThumbnailsVisible(tester, false);

      // 拡大中のシングルタップではヘッダー・サムネイルとも非表示のまま
      await doubleTapPreviewAt(tester, center);
      expectTopBarVisible(tester, false);
      expectThumbnailsVisible(tester, false);
      await singleTapPreviewAt(tester, center);
      expectTopBarVisible(tester, false);
      expectThumbnailsVisible(tester, false);

      // 1.0x に戻してから再度タップで非表示にし、フリック切替で両方再表示される
      await doubleTapPreviewAt(tester, center);
      expectTopBarVisible(tester, true);
      await singleTapPreviewAt(tester, center);
      expectTopBarVisible(tester, false);
      expectThumbnailsVisible(tester, false);

      await tester.drag(find.byType(PageView), const Offset(-500, 0));
      await tester.pumpAndSettle();
      expect(find.text('b.png'), findsOneWidget);
      expectTopBarVisible(tester, true);
      expectThumbnailsVisible(tester, true);
    });

    testWidgets('モバイル等倍時の速いフリック切替・速い下スワイプ終了・2 本指ピンチが両立する', (tester) async {
      await pumpDirectPreview(
        tester,
        files: [previewImageFile('a.png'), previewImageFile('b.png')],
      );
      final center = tester.getCenter(find.byType(PageView));

      // 1 回の移動量が pan slop (36px) を超える速い水平フリックで次ページへ切り替わる。
      final flick = await tester.startGesture(center, pointer: 10);
      await flick.moveBy(
        const Offset(-80, 0),
        timeStamp: const Duration(milliseconds: 16),
      );
      await flick.moveBy(
        const Offset(-450, 0),
        timeStamp: const Duration(milliseconds: 32),
      );
      await flick.up(timeStamp: const Duration(milliseconds: 48));
      await tester.pumpAndSettle();
      expect(find.text('b.png'), findsOneWidget);

      // 等倍から 2 本指ピンチで拡大できる。
      final viewerFinder = find.byType(ScaleGatedInteractiveViewer).first;
      final controller = tester
          .widget<ScaleGatedInteractiveViewer>(viewerFinder)
          .controller;
      final p1 = await tester.startGesture(
        center + const Offset(-30, 0),
        pointer: 11,
      );
      final p2 = await tester.startGesture(
        center + const Offset(30, 0),
        pointer: 12,
      );
      await p1.moveBy(const Offset(-60, 0));
      await p2.moveBy(const Offset(60, 0));
      await tester.pump();
      expect(controller.value.getMaxScaleOnAxis(), greaterThan(1.5));
      await p1.up();
      await p2.up();
      await tester.pumpAndSettle();

      // 等倍で 1 回の移動量が pan slop を超える速い下スワイプで閉じる。
      await pumpPendingPreviewRoute(tester, files: [previewImageFile('a.png')]);
      final routeCenter = tester.getCenter(find.byType(PageView));
      final swipe = await tester.startGesture(routeCenter, pointer: 13);
      await swipe.moveBy(const Offset(0, 80));
      await swipe.moveBy(const Offset(0, 360));
      await swipe.up();
      await tester.pumpAndSettle();
      expect(find.byType(PendingAttachmentPreview), findsNothing);
    });

    testWidgets('デスクトップ等倍時はスケールジェスチャーが無効で、ホイール拡大で有効になりパン・縮小できる', (
      tester,
    ) async {
      await pumpDirectPreview(
        tester,
        files: [previewImageFile('photo.png')],
        isDesktop: true,
      );
      final viewerFinder = find.byType(ScaleGatedInteractiveViewer);
      RawGestureDetector innerDetector() => tester.widget<RawGestureDetector>(
        find.descendant(
          of: viewerFinder,
          matching: find.byType(RawGestureDetector),
        ),
      );
      expect(innerDetector().gestures, isEmpty);

      final center = tester.getCenter(viewerFinder);
      await scrollPreviewAt(tester, center, const Offset(0, -120));
      final controller = tester
          .widget<ScaleGatedInteractiveViewer>(viewerFinder)
          .controller;
      expect(controller.value.getMaxScaleOnAxis(), greaterThan(1.0));
      expect(innerDetector().gestures, isNotEmpty);

      final beforePan = controller.value.storage[12];
      await tester.drag(viewerFinder, const Offset(80, 40));
      await tester.pump();
      expect(controller.value.storage[12], greaterThan(beforePan));

      await scrollPreviewAt(tester, center, const Offset(0, 1000));
      expect(controller.value, equals(Matrix4.identity()));
      expect(innerDetector().gestures, isEmpty);
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('外部 controller リセットで慣性が止まり再ズーム後も移動しない', (tester) async {
      await pumpDirectPreview(
        tester,
        files: [previewImageFile('photo.png')],
        isDesktop: true,
      );
      final viewerFinder = find.byType(ScaleGatedInteractiveViewer);
      final center = tester.getCenter(viewerFinder);
      final controller = tester
          .widget<ScaleGatedInteractiveViewer>(viewerFinder)
          .controller;
      for (var i = 0; i < 3; i++) {
        await scrollPreviewAt(tester, center, const Offset(0, -120));
      }

      await tester.fling(viewerFinder, const Offset(-60, 0), 800);
      await tester.pump(const Duration(milliseconds: 16));
      final t1 = controller.value.storage[12];
      await tester.pump(const Duration(milliseconds: 100));
      expect(controller.value.storage[12], isNot(closeTo(t1, 1e-6)));

      controller.value = Matrix4.identity();
      await tester.pump();
      await scrollPreviewAt(tester, center, const Offset(0, -120));
      final zoomedTx = controller.value.storage[12];
      await tester.pump(const Duration(milliseconds: 200));
      expect(controller.value.storage[12], closeTo(zoomedTx, 1e-6));
    });

    testWidgets('ダブルタップ 3.0x ⇔ 1.0x と上下スワイプ拡大・元の高さへの復帰', (tester) async {
      await pumpDirectPreview(tester, files: [previewImageFile('photo.png')]);
      final controller = tester
          .widget<ScaleGatedInteractiveViewer>(
            find.byType(ScaleGatedInteractiveViewer),
          )
          .controller;
      final center = tester.getCenter(find.byType(ZoomableImageViewport));

      await doubleTapPreviewAt(tester, center);
      expect(
        controller.value.getMaxScaleOnAxis(),
        closeTo(kPreviewDoubleTapScale, 0.01),
      );
      await doubleTapPreviewAt(tester, center);
      expect(controller.value.getMaxScaleOnAxis(), closeTo(1.0, 0.01));

      // ダブルタップ → 下へスワイプで拡大 → 元の高さへ戻して 1.0x 復帰
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 50));
      final gesture = await tester.startGesture(center);
      await tester.pump(const Duration(milliseconds: 20));
      await gesture.moveBy(const Offset(0, 150));
      await tester.pump();
      expect(controller.value.getMaxScaleOnAxis(), closeTo(3.0, 0.05));
      await gesture.moveBy(const Offset(0, -150));
      await tester.pump();
      expect(controller.value.getMaxScaleOnAxis(), closeTo(1.0, 0.01));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(controller.value.getMaxScaleOnAxis(), closeTo(1.0, 0.01));
    });

    testWidgets('ダブルタップスワイプで端クランプ後も開始行列基準で位置が戻る', (tester) async {
      await pumpDirectPreview(tester, files: [previewImageFile('photo.png')]);
      final controller = tester
          .widget<ScaleGatedInteractiveViewer>(
            find.byType(ScaleGatedInteractiveViewer),
          )
          .controller;
      final size = tester.getSize(find.byType(ZoomableImageViewport));
      await doubleTapPreviewAt(tester, Offset(2, size.height / 2));
      final startTx = controller.value.storage[12];
      final startTy = controller.value.storage[13];

      final right = Offset(size.width - 2, size.height / 2);
      await tester.tapAt(right);
      await tester.pump(const Duration(milliseconds: 50));
      final gesture = await tester.startGesture(right);
      await tester.pump(const Duration(milliseconds: 20));
      await gesture.moveBy(const Offset(0, -30));
      await tester.pump();
      expect(controller.value.getMaxScaleOnAxis(), closeTo(2.6, 0.02));
      await gesture.moveBy(const Offset(0, 30));
      await tester.pump();
      expect(controller.value.storage[12], closeTo(startTx, 0.5));
      expect(controller.value.storage[13], closeTo(startTy, 0.5));
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('ダブルタップのキャンセルや 2 本指遷移でポインタ数・PageView が破綻しない', (tester) async {
      await pumpDirectPreview(
        tester,
        files: [previewImageFile('a.png'), previewImageFile('b.png')],
      );
      final viewerFinder = find.byType(ScaleGatedInteractiveViewer);
      final controller = tester
          .widget<ScaleGatedInteractiveViewer>(viewerFinder)
          .controller;
      final center = tester.getCenter(find.byType(ZoomableImageViewport));

      // 横移動でダブルタップがキャンセルされてもポインタ数が二重に減らない。
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 50));
      final first = await tester.startGesture(center, pointer: 1);
      await tester.pump(const Duration(milliseconds: 20));
      await first.moveBy(const Offset(30, 0));
      await tester.pump();
      final second = await tester.startGesture(
        center + const Offset(0, 60),
        pointer: 2,
      );
      await tester.pump();
      expect(
        tester.widget<PageView>(find.byType(PageView)).physics,
        isA<NeverScrollableScrollPhysics>(),
      );
      await second.up();
      await first.up();
      await tester.pumpAndSettle();
      expect(
        tester.widget<PageView>(find.byType(PageView)).physics,
        isA<PageScrollPhysics>(),
      );

      // ダブルタップスワイプ中に 2 本目の指が触れたら canChangeScale に復帰する。
      await tester.tapAt(center);
      await tester.pump(const Duration(milliseconds: 50));
      final g1 = await tester.startGesture(center, pointer: 3);
      await tester.pump(const Duration(milliseconds: 20));
      await g1.moveBy(const Offset(0, 150));
      await tester.pump();
      final g2 = await tester.startGesture(
        center + const Offset(0, 60),
        pointer: 4,
      );
      await tester.pump();
      expect(
        tester.widget<ScaleGatedInteractiveViewer>(viewerFinder).canChangeScale,
        isTrue,
      );
      await g2.up();
      await g1.up();
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        await scrollPreviewAt(tester, center, const Offset(0, 600));
      }
      expect(controller.value.getMaxScaleOnAxis(), closeTo(1.0, 1e-6));
      expect(
        tester.widget<PageView>(find.byType(PageView)).physics,
        isA<PageScrollPhysics>(),
      );
    });

    testWidgets('旧ページの resetZoom がアクティブページの状態を上書きしない', (tester) async {
      final a = PendingFile('a.png', fixtureBytes('sample_exif_orient3.png'));
      final b = PendingFile('b.png', fixtureBytes('sample_exif_orient8.webp'));
      await pumpDirectPreview(tester, files: [a, b]);
      final size = tester.getSize(find.byType(PageView));
      final oldState = tester.state<ZoomableImageViewportState>(
        zoomableForFile(a),
      );

      final gesture = await tester.startGesture(
        Offset(size.width / 2, size.height / 2),
        pointer: 5,
      );
      await gesture.moveBy(const Offset(-20, 0));
      await gesture.moveBy(Offset(-size.width * 0.7 + 20, 0));
      await tester.pump();
      expect(find.text('b.png'), findsOneWidget);
      expect(oldState.mounted, isTrue);

      final page1Controller = tester
          .widget<ScaleGatedInteractiveViewer>(
            find.descendant(
              of: zoomableForFile(b),
              matching: find.byType(ScaleGatedInteractiveViewer),
            ),
          )
          .controller;
      page1Controller.value = Matrix4.diagonal3Values(2.0, 2.0, 1.0)
        ..setTranslationRaw(-100.0, -100.0, 0.0);
      await tester.pump();
      expect(
        tester.widget<PageView>(find.byType(PageView)).physics,
        isA<NeverScrollableScrollPhysics>(),
      );

      oldState.resetZoom();
      await tester.pump();
      expect(page1Controller.value.getMaxScaleOnAxis(), closeTo(2.0, 1e-6));
      expect(
        tester.widget<PageView>(find.byType(PageView)).physics,
        isA<NeverScrollableScrollPhysics>(),
      );

      page1Controller.value = Matrix4.identity();
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('等倍時は上下スワイプで閉じ、拡大中は Dismissible が無効になる', (tester) async {
      await pumpPendingPreviewRoute(
        tester,
        files: [previewImageFile('photo.png')],
        isDesktop: true,
      );
      final dismissible = find.byKey(
        const ValueKey('imagePreview.dismissible'),
      );
      final viewer = find.byType(ScaleGatedInteractiveViewer);
      final center = tester.getCenter(viewer);
      await scrollPreviewAt(tester, center, const Offset(0, -120));
      expect(
        tester.widget<Dismissible>(dismissible).direction,
        DismissDirection.none,
      );
      await tester.drag(
        find.byType(ZoomableImageViewport),
        const Offset(0, 400),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PendingAttachmentPreview), findsOneWidget);

      await scrollPreviewAt(tester, center, const Offset(0, 1000));
      expect(
        tester.widget<Dismissible>(dismissible).direction,
        DismissDirection.vertical,
      );
      await tester.drag(
        find.byType(ZoomableImageViewport),
        const Offset(0, 400),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PendingAttachmentPreview), findsNothing);

      await pumpPendingPreviewRoute(
        tester,
        files: [previewImageFile('photo.png')],
        isDesktop: true,
      );
      await tester.drag(
        find.byType(ZoomableImageViewport),
        const Offset(0, -400),
      );
      await tester.pumpAndSettle();
      expect(find.byType(PendingAttachmentPreview), findsNothing);
    });
  });

  group('pending attachment preview crop', () {
    final l10n = lookupAppLocalizations(const Locale('ja'));
    final cropButton = find.byKey(const Key('pendingAttachmentPreview.crop'));

    Future<List<(PendingFile, PendingFile)>> openCrop(
      WidgetTester tester,
      PendingFile original,
    ) async {
      final replaced = <(PendingFile, PendingFile)>[];
      await pumpDirectPreview(
        tester,
        files: [original],
        onReplace: (o, n) {
          replaced.add((o, n));
          return true;
        },
      );
      await tester.tap(cropButton);
      await tester.pump();
      return replaced;
    }

    testWidgets('静止画のみクロップボタンを表示し GIF/BMP/APNG/アニメ WebP は非表示', (tester) async {
      final image = previewImageFile('photo.png');
      final unsupported = [
        PendingFile('anim.gif', makeGif()),
        PendingFile('bitmap.bmp', makeBmp()),
        PendingFile('anim.png', makeApng()),
        PendingFile('anim.webp', makeAnimatedWebp()),
      ];
      await pumpDirectPreview(
        tester,
        files: [image, ...unsupported],
        onReplace: (_, _) => true,
      );
      expect(cropButton, findsOneWidget);
      for (var i = 0; i < unsupported.length; i++) {
        await tester.tap(
          find.byKey(Key('pendingAttachmentPreview.thumbnail.${i + 1}')),
        );
        await tester.pumpAndSettle();
        expect(find.text(unsupported[i].name), findsOneWidget);
        expect(cropButton, findsNothing, reason: unsupported[i].name);
      }
    });

    testWidgets('切り抜き即時更新と再編集からの元画像復元', (tester) async {
      final original = previewImageFile('photo.png');
      final replaced = await openCrop(tester, original);
      await applyCropRatio(tester, 'square');

      expect(replaced, hasLength(1));
      expect(identical(replaced.single.$1, original), isTrue);
      final cropped = replaced.single.$2;
      expect(cropped.isCropped, isTrue);
      expect(cropped.name, 'photo.png');
      expect(identical(cropped.originalBytes, original.bytes), isTrue);
      expect(cropped.bytes, isNot(equals(original.bytes)));
      expect(find.text('photo.png'), findsOneWidget);
      expect(find.byTooltip(l10n.chatCropEdit), findsOneWidget);
      expect(zoomableForFile(cropped), findsOneWidget);

      await tester.tap(cropButton);
      await tester.pump();
      await waitForCropDialogReady(tester);
      expect(find.byKey(const Key('imageCrop.revertOriginal')), findsOneWidget);
      await tester.tap(find.byKey(const Key('imageCrop.revertOriginal')));
      await tester.pump();
      await waitForCropDialogClosed(tester);
      await tester.pumpAndSettle();

      expect(replaced, hasLength(2));
      expect(identical(replaced.last.$1, cropped), isTrue);
      final restored = replaced.last.$2;
      expect(restored.isCropped, isFalse);
      expect(restored.name, 'photo.png');
      expect(identical(restored.bytes, original.bytes), isTrue);
      expect(find.text('photo.png'), findsOneWidget);
    });

    testWidgets('全範囲適用とキャンセルで未切り抜き状態を維持・復帰する', (tester) async {
      final original = previewImageFile('photo.png');
      final replaced = await openCrop(tester, original);
      await waitForCropDialogReady(tester);
      await tester.tap(find.byKey(const Key('imageCrop.apply')));
      await tester.pump();
      await waitForCropDialogClosed(tester);
      await tester.pumpAndSettle();

      expect(replaced, hasLength(1));
      final fullApplied = replaced.single.$2;
      expect(fullApplied.isCropped, isFalse);
      expect(fullApplied.name, 'photo.png');
      expect(identical(fullApplied.bytes, original.bytes), isTrue);

      await tester.tap(cropButton);
      await tester.pump();
      await waitForCropDialogReady(tester);
      await tester.tap(find.byKey(const Key('imageCrop.cancel')));
      await tester.pump();
      await waitForCropDialogClosed(tester);
      await tester.pumpAndSettle();
      expect(replaced, hasLength(1));

      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      final again = await openCrop(tester, original);
      await applyCropRatio(tester, 'square');
      await tester.tap(cropButton);
      await tester.pump();
      await waitForCropDialogReady(tester);
      await tester.tap(find.byKey(const Key('imageCrop.reset')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('imageCrop.apply')));
      await tester.pump();
      await waitForCropDialogClosed(tester);
      await tester.pumpAndSettle();

      expect(again, hasLength(2));
      final restored = again.last.$2;
      expect(restored.isCropped, isFalse);
      expect(restored.name, 'photo.png');
      expect(identical(restored.bytes, original.bytes), isTrue);
    });

    testWidgets('壊れた JPEG は失敗 SnackBar を表示し pending を置き換えない', (tester) async {
      const key = '!room:example.org';
      final harness = ComposerTestHarness();
      addTearDown(harness.restore);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final original = PendingFile('broken.jpg', makeCorruptJpeg());
      await pumpComposerWithPendingFiles(tester, container, harness.room, [
        original,
      ]);
      await openPreviewFromTile(tester, 0);
      await tester.tap(cropButton);
      await tester.pump();
      await waitForPump(
        tester,
        () => find.byType(SnackBar).evaluate().isNotEmpty,
        reason: 'crop failed SnackBar',
      );

      expect(find.textContaining(l10n.chatCropFailed('')), findsWidgets);
      final pending = container.read(composerUiProvider(key)).pending;
      expect(pending, hasLength(1));
      expect(identical(pending.single, original), isTrue);
      // プレビュー側のローカル表示も切り抜き後に置き換わらず元のまま維持される。
      expect(zoomableForFile(original), findsOneWidget);
      expect(find.byTooltip(l10n.chatCropAction), findsOneWidget);
      expect(find.byTooltip(l10n.chatCropEdit), findsNothing);
    });

    testWidgets('送信中は切り抜き結果で添付を置き換えない', (tester) async {
      const key = '!room:example.org';
      final harness = ComposerTestHarness();
      addTearDown(harness.restore);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final original = previewImageFile('photo.png');
      await pumpComposerWithPendingFiles(tester, container, harness.room, [
        original,
      ]);
      await openPreviewFromTile(tester, 0);
      final notifier = container.read(composerUiProvider(key).notifier);
      final sending = notifier.beginSend();
      notifier.prependPending(sending);

      await tester.tap(cropButton);
      await tester.pump();
      await applyCropRatio(tester, 'square');

      final pending = container.read(composerUiProvider(key)).pending;
      expect(pending, hasLength(1));
      expect(identical(pending.single, original), isTrue);
      // プレビュー側のローカル表示も切り抜き後に置き換わらず元のまま維持される。
      expect(zoomableForFile(original), findsOneWidget);
      expect(find.byTooltip(l10n.chatCropAction), findsOneWidget);
      expect(find.byTooltip(l10n.chatCropEdit), findsNothing);
    });
  });

  group('attachment lightbox', () {
    testWidgets('非同期ロード後に画像・ファイル名・容量を表示し、メニューの保存で onSave が呼ばれる', (
      tester,
    ) async {
      final completer = Completer<File>();
      var saved = 0;
      await openLightbox(
        tester,
        event: attachmentEvent(),
        fileLoader: (e, {required thumbnail, bool forceRefresh = false}) =>
            completer.future,
        onSave: (_, {isCancelled}) async {
          saved++;
        },
        settle: false,
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      completer.complete(lightboxFixtureFile);
      await tester.pump();
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        find.descendant(
          of: find.byType(ZoomableImageViewport),
          matching: find.byType(Image),
        ),
        findsOneWidget,
      );
      expect(find.text('photo.png'), findsOneWidget);
      expect(find.text(formatBytes(2048)), findsOneWidget);
      final l10n = lookupAppLocalizations(const Locale('ja'));
      await tester.tap(find.byKey(const Key('imagePreview.menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.commonSave));
      await tester.pump();
      expect(saved, 1);
    });

    testWidgets('ダブルタップ・ホイールズームと拡大中のスワイプ無効・等倍時の下スワイプクローズ', (tester) async {
      final loader = lightboxLoader(lightboxFixtureFile);
      final event = attachmentEvent();
      await openLightbox(
        tester,
        event: event,
        fileLoader: loader,
        isDesktop: true,
      );
      final controller = tester
          .widget<ScaleGatedInteractiveViewer>(
            find.byType(ScaleGatedInteractiveViewer),
          )
          .controller;
      final center = tester.getCenter(find.byType(ZoomableImageViewport));
      expectTopBarVisible(tester, true);

      await doubleTapPreviewAt(tester, center);
      expect(
        controller.value.getMaxScaleOnAxis(),
        closeTo(kPreviewDoubleTapScale, 0.01),
      );
      expectTopBarVisible(tester, false);

      await doubleTapPreviewAt(tester, center);
      expect(controller.value.getMaxScaleOnAxis(), closeTo(1.0, 0.01));
      expectTopBarVisible(tester, true);

      // 等倍時のシングルタップでヘッダーが非表示⇔再表示に切り替わる
      await singleTapPreviewAt(tester, center);
      expectTopBarVisible(tester, false);
      await singleTapPreviewAt(tester, center);
      expectTopBarVisible(tester, true);

      await scrollPreviewAt(tester, center, const Offset(0, -120));
      expect(controller.value.getMaxScaleOnAxis(), greaterThan(1.0));
      expectTopBarVisible(tester, false);
      // 拡大中のシングルタップでは再表示されない
      await singleTapPreviewAt(tester, center);
      expectTopBarVisible(tester, false);
      final dismissible = find.byKey(
        const ValueKey('imagePreview.dismissible'),
      );
      expect(
        tester.widget<Dismissible>(dismissible).direction,
        DismissDirection.none,
      );
      await tester.drag(
        find.byType(ZoomableImageViewport),
        const Offset(0, 400),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AttachmentLightbox), findsOneWidget);
      await scrollPreviewAt(tester, center, const Offset(0, 1000));
      expect(
        tester.widget<Dismissible>(dismissible).direction,
        DismissDirection.vertical,
      );
      await tester.drag(
        find.byType(ZoomableImageViewport),
        const Offset(0, 400),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AttachmentLightbox), findsNothing);
    });

    testWidgets('filename が空のときは event.body をタイトルに使う', (tester) async {
      await openLightbox(
        tester,
        event: attachmentEvent(filename: ''),
        fileLoader: lightboxLoader(lightboxFixtureFile),
      );
      expect(find.text('fallback'), findsOneWidget);
    });

    testWidgets('eventId が変わるとファイルを読み直しタイトルも更新する', (tester) async {
      var calls = 0;
      Future<File> loader(
        Event event, {
        required bool thumbnail,
        bool forceRefresh = false,
      }) async {
        calls++;
        return lightboxFixtureFile;
      }

      final events = ValueNotifier<MockEvent>(
        attachmentEvent(filename: 'first.png', eventId: r'$first'),
      );
      addTearDown(events.dispose);
      await pumpPreviewHost(
        tester,
        home: (_) => ValueListenableBuilder<MockEvent>(
          valueListenable: events,
          builder: (_, event, _) => AttachmentLightbox(
            event: event,
            onSave: (_, {isCancelled}) async {},
            fileLoader: loader,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(find.text('first.png'), findsOneWidget);

      events.value = attachmentEvent(
        filename: 'second.png',
        eventId: r'$second',
      );
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.text('first.png'), findsNothing);
      expect(find.text('second.png'), findsOneWidget);
    });

    testWidgets('保存中はローディング表示で連打を防ぎ、キャンセルボタンと Esc で取り消せる', (tester) async {
      final l10n = lookupAppLocalizations(const Locale('ja'));
      final completers = <Completer<void>>[];
      final cancelChecks = <bool Function()?>[];
      await openLightbox(
        tester,
        event: attachmentEvent(),
        fileLoader: lightboxLoader(lightboxFixtureFile),
        onSave: (_, {isCancelled}) {
          final c = Completer<void>();
          completers.add(c);
          cancelChecks.add(isCancelled);
          return c.future;
        },
      );

      Future<void> triggerSave() async {
        await tester.tap(find.byKey(const Key('imagePreview.menu')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l10n.commonSave));
        await tester.pump();
      }

      // 1 回目: 保存開始 → ローディング表示・連打ブロック・スワイプ無効
      await triggerSave();
      expect(completers, hasLength(1));
      expect(
        find.byKey(const Key('attachmentLightbox.savingOverlay')),
        findsOneWidget,
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text(l10n.chatSavingFile), findsOneWidget);
      expect(
        tester
            .widget<Dismissible>(
              find.byKey(const ValueKey('imagePreview.dismissible')),
            )
            .direction,
        DismissDirection.none,
      );
      // オーバーレイ越しにメニューをタップしても再実行されない。
      await tester.tap(
        find.byKey(const Key('imagePreview.menu')),
        warnIfMissed: false,
      );
      await tester.pump();
      expect(completers, hasLength(1));
      expect(cancelChecks[0]?.call(), isFalse);

      // キャンセルボタンで即座にローディングを解除し、キャンセルフラグが立つ。
      await tester.tap(find.byKey(const Key('attachmentLightbox.cancelSave')));
      await tester.pump();
      expect(
        find.byKey(const Key('attachmentLightbox.savingOverlay')),
        findsNothing,
      );
      expect(cancelChecks[0]?.call(), isTrue);

      // 2 回目: 再度保存を開始し、Esc ではプレビューを閉じず保存だけキャンセル。
      await triggerSave();
      expect(completers, hasLength(2));
      expect(
        find.byKey(const Key('attachmentLightbox.savingOverlay')),
        findsOneWidget,
      );
      // 1 回目の古い処理が完了しても 2 回目のローディングは消えない。
      completers[0].complete();
      await tester.pump();
      expect(
        find.byKey(const Key('attachmentLightbox.savingOverlay')),
        findsOneWidget,
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.byType(AttachmentLightbox), findsOneWidget);
      expect(
        find.byKey(const Key('attachmentLightbox.savingOverlay')),
        findsNothing,
      );
      expect(cancelChecks[1]?.call(), isTrue);

      // 3 回目: 狭幅画面でもオーバーフローせず表示でき、正常完了でローディングが閉じる。
      tester.view.physicalSize = const Size(280, 600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pump();
      await triggerSave();
      expect(completers, hasLength(3));
      expect(
        find.byKey(const Key('attachmentLightbox.savingOverlay')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      completers[2].complete();
      await tester.pump();
      expect(
        find.byKey(const Key('attachmentLightbox.savingOverlay')),
        findsNothing,
      );
      completers[1].complete();
      await tester.pump();
    });

    testWidgets('Esc と左の × ボタンで閉じる', (tester) async {
      final loader = lightboxLoader(lightboxFixtureFile);
      final event = attachmentEvent();
      await openLightbox(tester, event: event, fileLoader: loader);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(AttachmentLightbox), findsNothing);
      await openLightbox(tester, event: event, fileLoader: loader);
      final closeFinder = find.byKey(const Key('imagePreview.close'));
      expect(tester.getCenter(closeFinder).dx, lessThan(400));
      await tester.tap(closeFinder);
      await tester.pumpAndSettle();
      expect(find.byType(AttachmentLightbox), findsNothing);
    });
  });
}
