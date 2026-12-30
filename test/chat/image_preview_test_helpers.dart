// 画像プレビューテスト用の共通ヘルパー。

import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/responsive.dart';
import 'package:sardry/features/chat/attachment_lightbox.dart';
import 'package:sardry/features/chat/composer_ui_state.dart';
import 'package:sardry/features/chat/pending_attachment_preview.dart';
import 'package:sardry/features/chat/pending_file.dart';
import 'package:sardry/features/chat/zoomable_image_viewport.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

import 'composer_attachment_test_helpers.dart';

PendingFile previewImageFile(String name) =>
    PendingFile(name, fixtureBytes('sample_exif_orient3.png'));

Future<void> pumpComposerWithPendingFiles(
  WidgetTester tester,
  ProviderContainer container,
  MockRoom room,
  List<PendingFile> files,
) async {
  await tester.pumpWidget(buildComposerApp(container, room));
  container
      .read(composerUiProvider('!room:example.org').notifier)
      .addPendingFiles(files);
  await tester.pump();
}

Future<void> openPreviewFromTile(WidgetTester tester, int index) async {
  await tester.tap(find.byKey(Key('composer.pendingAttachment.tile.$index')));
  await tester.pumpAndSettle();
}

/// テスト用の MaterialApp ホストを起動し、ホストの BuildContext を返す。
Future<BuildContext> pumpPreviewHost(
  WidgetTester tester, {
  bool isDesktop = false,
  WidgetBuilder? home,
}) async {
  if (isDesktop) {
    tester.view.physicalSize = const Size(1200, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }
  final container = ProviderContainer(
    overrides: [isDesktopPlatformProvider.overrideWithValue(isDesktop)],
  );
  addTearDown(container.dispose);
  late BuildContext hostContext;
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: const Locale('ja'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: home == null
            ? Scaffold(
                body: Builder(
                  builder: (context) {
                    hostContext = context;
                    return const SizedBox.shrink();
                  },
                ),
              )
            : Builder(
                builder: (context) {
                  hostContext = context;
                  return home(context);
                },
              ),
      ),
    ),
  );
  return hostContext;
}

/// プレビュー本体だけを直接マウントする（配線テスト以外の高速化）。
Future<void> pumpDirectPreview(
  WidgetTester tester, {
  required List<PendingFile> files,
  int initialIndex = 0,
  ValueChanged<PendingFile>? onRemove,
  bool Function(PendingFile oldFile, PendingFile newFile)? onReplace,
  bool isDesktop = false,
}) async {
  await pumpPreviewHost(
    tester,
    isDesktop: isDesktop,
    home: (_) => PendingAttachmentPreview(
      initialFiles: files,
      initialIndex: initialIndex,
      onRemove: onRemove ?? (_) {},
      onReplace: onReplace,
    ),
  );
  await tester.pump();
}

/// 切り抜きダイアログの読み込み完了を待つ。
Future<void> waitForCropDialogReady(WidgetTester tester) async {
  await waitForPump(
    tester,
    () => find.byKey(const Key('imageCrop.apply')).evaluate().isNotEmpty,
    reason: 'imageCrop.apply',
  );
  await tester.pump(const Duration(milliseconds: 250));
}

/// 切り抜きダイアログが閉じるまで待機してアニメーションを進める。
Future<void> waitForCropDialogClosed(WidgetTester tester) async {
  await waitForPump(tester, () {
    final elements = find.byKey(const Key('imageCrop.apply')).evaluate();
    if (elements.isEmpty) return true;
    final route = ModalRoute.of(elements.single);
    return route != null && !route.isCurrent;
  }, reason: 'crop dialog closed');
  await tester.pump(const Duration(milliseconds: 250));
}

/// 比率プリセットを選んで切り抜きを適用し、ダイアログが閉じるまで待つ。
Future<void> applyCropRatio(WidgetTester tester, String ratioKey) async {
  await waitForCropDialogReady(tester);
  await tester.tap(find.byKey(Key('imageCrop.ratio.$ratioKey')));
  await tester.pump();
  await tester.tap(find.byKey(const Key('imageCrop.apply')));
  await tester.pump();
  await waitForCropDialogClosed(tester);
  await tester.pumpAndSettle();
}

Future<void> pumpPendingPreviewRoute(
  WidgetTester tester, {
  required List<PendingFile> files,
  bool isDesktop = false,
}) async {
  final hostContext = await pumpPreviewHost(tester, isDesktop: isDesktop);
  unawaited(
    showPendingAttachmentPreview(
      hostContext,
      files: files,
      initialFile: files.first,
      onRemove: (_) {},
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> scrollPreviewAt(
  WidgetTester tester,
  Offset position,
  Offset delta,
) async {
  final pointer = TestPointer(1, PointerDeviceKind.mouse);
  pointer.hover(position);
  await tester.sendEventToBinding(pointer.scroll(delta));
  await tester.pump();
}

Future<void> doubleTapPreviewAt(WidgetTester tester, Offset position) async {
  await tester.tapAt(position);
  await tester.pump(const Duration(milliseconds: 50));
  await tester.tapAt(position);
  await tester.pumpAndSettle();
}

Future<void> singleTapPreviewAt(WidgetTester tester, Offset position) async {
  await tester.tapAt(position);
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pumpAndSettle();
}

void expectTopBarVisible(WidgetTester tester, bool visible) {
  expect(
    tester
        .widget<AnimatedOpacity>(
          find.byKey(const Key('imagePreview.topBar.opacity')),
        )
        .opacity,
    visible ? 1.0 : 0.0,
  );
  expect(
    tester
        .widget<IgnorePointer>(
          find.byKey(const Key('imagePreview.topBar.ignorePointer')),
        )
        .ignoring,
    !visible,
  );
}

void expectThumbnailsVisible(WidgetTester tester, bool visible) {
  expect(
    tester
        .widget<AnimatedOpacity>(
          find.byKey(const Key('pendingAttachmentPreview.thumbnails.opacity')),
        )
        .opacity,
    visible ? 1.0 : 0.0,
  );
  expect(
    tester
        .widget<IgnorePointer>(
          find.byKey(
            const Key('pendingAttachmentPreview.thumbnails.ignorePointer'),
          ),
        )
        .ignoring,
    !visible,
  );
}

Future<void> removePendingFromMenu(WidgetTester tester) async {
  final l10n = lookupAppLocalizations(const Locale('ja'));
  await tester.tap(find.byKey(const Key('imagePreview.menu')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(l10n.chatPendingPreviewRemove));
  await tester.pump();
}

double currentPreviewPage(WidgetTester tester) =>
    tester.widget<PageView>(find.byType(PageView)).controller!.page!;

Finder zoomableForFile(PendingFile file) => find.ancestor(
  of: find.byWidgetPredicate(
    (widget) =>
        widget is Image &&
        widget.image is MemoryImage &&
        identical((widget.image as MemoryImage).bytes, file.bytes),
  ),
  matching: find.byType(ZoomableImageViewport),
);

final lightboxFixtureFile = File('test/chat/fixtures/sample_exif_orient3.png');

MockEvent attachmentEvent({
  String filename = 'photo.png',
  int size = 2048,
  String eventId = r'$event',
}) {
  final event = MockEvent();
  when(() => event.eventId).thenReturn(EventId(eventId));
  when(() => event.content).thenReturn({'filename': filename});
  when(() => event.body).thenReturn('fallback');
  when(() => event.infoMap).thenReturn({'size': size});
  when(() => event.hasThumbnail).thenReturn(false);
  return event;
}

Future<void> openLightbox(
  WidgetTester tester, {
  required MockEvent event,
  required AttachmentFileLoader fileLoader,
  AttachmentSaveCallback? onSave,
  bool isDesktop = false,
  bool settle = true,
}) async {
  final hostContext = await pumpPreviewHost(tester, isDesktop: isDesktop);
  unawaited(
    showAttachmentLightbox(
      hostContext,
      event: event,
      onSave: onSave ?? (_, {isCancelled}) async {},
      fileLoader: fileLoader,
    ),
  );
  await tester.pump();
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

AttachmentFileLoader lightboxLoader(File file) =>
    (event, {required thumbnail, bool forceRefresh = false}) async => file;
