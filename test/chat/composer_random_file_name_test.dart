// 送信時の添付ファイル名ランダム化（設定・添付ごとの上書き・送信処理）の Widget テスト。

import 'dart:typed_data';
import 'dart:ui' show Tristate;

import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/widgets/sardry_popup_menu.dart';
import 'package:sardry/features/chat/attachment_preprocessor.dart';
import 'package:sardry/features/chat/composer_ui_state.dart';
import 'package:sardry/features/chat/emoji_packs.dart';
import 'package:sardry/features/chat/emoji_packs_provider.dart';
import 'package:sardry/features/chat/pending_attachment_list.dart';
import 'package:sardry/features/chat/pending_attachment_preview.dart';
import 'package:sardry/features/chat/pending_attachment_strip.dart';
import 'package:sardry/features/settings/general_settings.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'composer_attachment_test_helpers.dart';
import 'image_preview_test_helpers.dart';

class _FixedGeneralSettingsNotifier extends GeneralSettingsNotifier {
  _FixedGeneralSettingsNotifier(this._initial);

  final GeneralSettings _initial;

  @override
  Future<GeneralSettings> build() async => _initial;
}

void main() {
  setUpAll(registerComposerTestFallbacks);

  const roomKey = '!room:example.org';
  final l10n = lookupAppLocalizations(const Locale('ja'));

  late ComposerTestHarness harness;
  late MockRoom room;
  late FakeFilePicker fakePicker;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    harness = ComposerTestHarness();
    room = harness.room;
    fakePicker = harness.fakePicker;
  });

  tearDown(() {
    harness.restore();
  });

  final pdfBytes = Uint8List.fromList([0x25, 0x50, 0x44, 0x46, 0x2D, 0x31]);
  final videoBytes = Uint8List.fromList([
    0,
    0,
    0,
    0x18,
    0x66,
    0x74,
    0x79,
    0x70,
  ]);
  final textBytes = Uint8List.fromList([104, 101, 108, 108, 111]);
  final ebmlBytes = Uint8List.fromList([
    0x1A,
    0x45,
    0xDF,
    0xA3,
    0x9F,
    0x42,
    0x86,
    0x81,
    0x01,
  ]);
  final randomBasePattern = RegExp(r'^[A-Za-z0-9_-]+$');

  ProviderContainer createContainer({
    GeneralSettings settings = const GeneralSettings(),
    bool identityImageProcessor = true,
    bool failingImageProcessor = false,
  }) {
    final container = ProviderContainer(
      overrides: [
        emojiCatalogProvider(roomKey).overrideWithValue(EmojiCatalog.empty),
        generalSettingsProvider.overrideWith(
          () => _FixedGeneralSettingsNotifier(settings),
        ),
        if (failingImageProcessor)
          uploadImageProcessorProvider.overrideWithValue(
            (
              bytes, {
              required name,
              required maxDimension,
              required convertJpegAndPngToWebp,
            }) async => throw StateError('image preprocessing failed'),
          )
        else if (identityImageProcessor)
          uploadImageProcessorProvider.overrideWithValue(
            (
              bytes, {
              required name,
              required maxDimension,
              required convertJpegAndPngToWebp,
            }) async => (bytes: bytes, name: name),
          ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  Widget buildApp(ProviderContainer container) =>
      buildComposerApp(container, room);

  List<MatrixFile> mockSendFileEvents({int? failAtCall}) {
    final sentFiles = <MatrixFile>[];
    var callCount = 0;
    when(
      () => room.sendFileEvent(
        any(),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).thenAnswer((invocation) async {
      callCount++;
      if (failAtCall != null && callCount == failAtCall) {
        throw Exception('upload failed');
      }
      final file = invocation.positionalArguments.first as MatrixFile;
      sentFiles.add(file);
      return EventId('\$sent${sentFiles.length}');
    });
    return sentFiles;
  }

  Future<void> attachFiles(
    WidgetTester tester,
    List<({String name, Uint8List bytes})> files,
  ) async {
    fakePicker.nextFiles = [
      for (final f in files) FakePlatformFile(name: f.name, bytes: f.bytes),
    ];
    await tester.tap(find.byTooltip(l10n.chatAttachFile));
    await waitForPump(
      tester,
      () =>
          find.byType(PendingAttachmentTile).evaluate().length == files.length,
      reason: 'PendingAttachmentTile x${files.length}',
    );
  }

  Future<void> sendAndWait(
    WidgetTester tester,
    bool Function() done, {
    Finder? sendButton,
  }) async {
    await tester.tap(sendButton ?? find.byKey(const Key('composer.send')));
    await waitForPump(tester, done, reason: 'send complete');
    await tester.pumpAndSettle();
  }

  Future<void> openDetailed(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('composer.expand')));
    await tester.pumpAndSettle();
  }

  Future<void> openAttachmentMenu(WidgetTester tester, int index) async {
    await tester.tap(
      find.byKey(Key('detailedComposer.pendingAttachment.menu.$index')),
    );
    await tester.pumpAndSettle();
  }

  Future<void> dismissMenu(WidgetTester tester) async {
    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();
  }

  Future<void> toggleRandomNameViaMenu(WidgetTester tester, int index) async {
    await openAttachmentMenu(tester, index);
    await tester.tap(
      find.byKey(
        Key('detailedComposer.pendingAttachment.menu.randomName.$index'),
      ),
    );
    await tester.pumpAndSettle();
    await dismissMenu(tester);
  }

  Future<void> selectAttachmentMenuAction(
    WidgetTester tester,
    int index,
    String action,
  ) async {
    await openAttachmentMenu(tester, index);
    await tester.tap(
      find.byKey(Key('detailedComposer.pendingAttachment.menu.$action.$index')),
    );
    if (action == 'crop') {
      // 切り抜きダイアログは読み込み中に進捗表示が回り続けるため、
      // pumpAndSettle せずに開くところまで進める。
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    } else {
      await tester.pumpAndSettle();
    }
  }

  SardryPopupMenuToggleItem<dynamic> randomNameMenuItem(
    WidgetTester tester,
    int index,
  ) => tester.widget<SardryPopupMenuToggleItem<dynamic>>(
    find.byKey(
      Key('detailedComposer.pendingAttachment.menu.randomName.$index'),
    ),
  );

  bool randomNameMenuValue(WidgetTester tester, int index) {
    final itemFinder = find.byKey(
      Key('detailedComposer.pendingAttachment.menu.randomName.$index'),
    );
    return tester
        .widget<SardryMenuToggleSwitch>(
          find.descendant(
            of: itemFinder,
            matching: find.byType(SardryMenuToggleSwitch),
          ),
        )
        .value;
  }

  void expectRandomFileName(
    String name, {
    required String extension,
    List<String> notContaining = const [],
  }) {
    expect(name, endsWith(extension));
    final base = name.substring(0, name.length - extension.length);
    expect(base, isNotEmpty);
    expect(base, matches(randomBasePattern));
    for (final forbidden in notContaining) {
      expect(base, isNot(contains(forbidden)));
    }
  }

  testWidgets('既定（none）では元のファイル名のまま送信される', (tester) async {
    final container = createContainer();
    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [
      (name: 'photo.jpg', bytes: fixtureBytes('sample_exif_gps_orient6.jpg')),
      (name: 'clip.mp4', bytes: videoBytes),
      (name: 'doc.pdf', bytes: pdfBytes),
    ]);
    expect(
      container.read(composerUiProvider(roomKey)).pending.map((f) => f.name),
      ['photo.jpg', 'clip.mp4', 'doc.pdf'],
    );

    final sentFiles = mockSendFileEvents();
    await sendAndWait(tester, () => sentFiles.length == 3);

    expect(sentFiles.map((f) => f.name), ['photo.jpg', 'clip.mp4', 'doc.pdf']);
    expect(sentFiles.map((f) => f.mimeType), [
      'image/jpeg',
      'video/mp4',
      'application/pdf',
    ]);
  });

  testWidgets('all では全添付のファイル名が拡張子を保ったまま一意にランダム化される', (tester) async {
    final container = createContainer(
      settings: const GeneralSettings(
        autoResizeUploadImages: false,
        randomFileNameMode: RandomFileNameMode.all,
      ),
    );
    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [
      (name: 'photo.jpg', bytes: fixtureBytes('sample_exif_gps_orient6.jpg')),
      (name: 'clip.mp4', bytes: videoBytes),
      (name: 'doc.pdf', bytes: pdfBytes),
    ]);
    expect(
      container.read(composerUiProvider(roomKey)).pending.map((f) => f.name),
      ['photo.jpg', 'clip.mp4', 'doc.pdf'],
    );

    final sentFiles = mockSendFileEvents();
    await sendAndWait(tester, () => sentFiles.length == 3);

    expectRandomFileName(
      sentFiles[0].name,
      extension: '.jpg',
      notContaining: ['photo'],
    );
    expectRandomFileName(
      sentFiles[1].name,
      extension: '.mp4',
      notContaining: ['clip'],
    );
    expectRandomFileName(
      sentFiles[2].name,
      extension: '.pdf',
      notContaining: ['doc'],
    );
    expect(sentFiles.map((f) => f.name).toSet(), hasLength(3));
    expect(sentFiles.map((f) => f.mimeType), [
      'image/jpeg',
      'video/mp4',
      'application/pdf',
    ]);
  });

  testWidgets('mediaOnly では画像・動画だけランダム化し PDF は元の名前のまま送信される', (tester) async {
    final container = createContainer(
      settings: const GeneralSettings(
        autoResizeUploadImages: false,
        randomFileNameMode: RandomFileNameMode.mediaOnly,
      ),
    );
    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [
      (name: 'photo.jpg', bytes: fixtureBytes('sample_exif_gps_orient6.jpg')),
      (name: 'clip.mp4', bytes: videoBytes),
      (name: 'clip.webm', bytes: ebmlBytes),
      (name: 'clip.mkv', bytes: ebmlBytes),
      (name: 'doc.pdf', bytes: pdfBytes),
    ]);

    final sentFiles = mockSendFileEvents();
    await sendAndWait(tester, () => sentFiles.length == 5);

    expectRandomFileName(
      sentFiles[0].name,
      extension: '.jpg',
      notContaining: ['photo'],
    );
    expectRandomFileName(
      sentFiles[1].name,
      extension: '.mp4',
      notContaining: ['clip'],
    );
    expectRandomFileName(
      sentFiles[2].name,
      extension: '.webm',
      notContaining: ['clip'],
    );
    expectRandomFileName(
      sentFiles[3].name,
      extension: '.mkv',
      notContaining: ['clip'],
    );
    expect(sentFiles[4].name, 'doc.pdf');
  });

  testWidgets('通常コンポーザの添付タイルにはランダム名ボタンがなく、削除とプレビューは従来どおり操作できる', (tester) async {
    final container = createContainer(
      settings: const GeneralSettings(autoResizeUploadImages: false),
    );
    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [
      (name: 'photo.jpg', bytes: fixtureBytes('sample_exif_gps_orient6.jpg')),
      (name: 'doc.pdf', bytes: pdfBytes),
    ]);

    expect(
      find.descendant(
        of: find.byType(PendingAttachmentTile),
        matching: find.byIcon(Icons.shuffle),
      ),
      findsNothing,
    );

    await tester.tap(
      find.byKey(const Key('composer.pendingAttachment.tile.0')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PendingAttachmentPreview), findsOneWidget);
    await tester.tap(find.byKey(const Key('imagePreview.close')));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const Key('composer.pendingAttachment.remove.1')),
    );
    await tester.pump();
    final pending = container.read(composerUiProvider(roomKey)).pending;
    expect(pending.map((f) => f.name), ['photo.jpg']);
    expect(find.byType(PendingAttachmentTile), findsOneWidget);
  });

  testWidgets('詳細入力画面の添付メニューから上書きでき、設定と同じ値に戻すと上書きが解除される', (tester) async {
    final container = createContainer(
      settings: const GeneralSettings(autoResizeUploadImages: false),
    );
    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [
      (name: 'photo.jpg', bytes: fixtureBytes('sample_exif_gps_orient6.jpg')),
      (name: 'doc.pdf', bytes: pdfBytes),
    ]);
    await openDetailed(tester);

    final menuButton = tester.widget<PopupMenuButton<dynamic>>(
      find.byKey(const Key('detailedComposer.pendingAttachment.menu.0')),
    );
    expect(menuButton.tooltip, l10n.chatPendingAttachmentMoreActions);
    expect(
      find.textContaining(l10n.chatPendingAttachmentRandomNameIndicator),
      findsNothing,
    );

    await openAttachmentMenu(tester, 0);
    expect(randomNameMenuItem(tester, 0).icon, Icons.shuffle);
    expect(randomNameMenuValue(tester, 0), isFalse);
    final randomNameToggle = find.byKey(
      const Key('detailedComposer.pendingAttachment.menu.randomName.0'),
    );
    await tester.tap(randomNameToggle);
    await tester.pumpAndSettle();
    expect(
      container
          .read(composerUiProvider(roomKey))
          .pending[0]
          .randomizeFileNameOverride,
      isTrue,
    );
    expect(
      find.textContaining(l10n.chatPendingAttachmentRandomNameIndicator),
      findsOneWidget,
    );
    expect(randomNameToggle, findsOneWidget);
    expect(randomNameMenuValue(tester, 0), isTrue);

    await tester.tap(randomNameToggle);
    await tester.pumpAndSettle();
    // もう一度押すとグローバル設定（none）と同じ false になるため上書きを解除する。
    expect(
      container
          .read(composerUiProvider(roomKey))
          .pending[0]
          .randomizeFileNameOverride,
      isNull,
    );
    expect(
      find.textContaining(l10n.chatPendingAttachmentRandomNameIndicator),
      findsNothing,
    );
    expect(randomNameMenuValue(tester, 0), isFalse);
    expect(randomNameToggle, findsOneWidget);

    // 開いたまま 3 回目をタップして再び ON にできる。
    await tester.tap(randomNameToggle);
    await tester.pumpAndSettle();
    expect(
      container
          .read(composerUiProvider(roomKey))
          .pending[0]
          .randomizeFileNameOverride,
      isTrue,
    );
    expect(randomNameMenuValue(tester, 0), isTrue);
    await dismissMenu(tester);

    final sentFiles = mockSendFileEvents();
    await sendAndWait(
      tester,
      () => sentFiles.length == 2,
      sendButton: find.byKey(const Key('detailedComposer.send')),
    );

    expectRandomFileName(
      sentFiles[0].name,
      extension: '.jpg',
      notContaining: ['photo'],
    );
    expect(sentFiles[1].name, 'doc.pdf');
  });

  testWidgets('all の設定でも添付メニューから元のファイル名に戻せる', (tester) async {
    final container = createContainer(
      settings: const GeneralSettings(
        autoResizeUploadImages: false,
        randomFileNameMode: RandomFileNameMode.all,
      ),
    );
    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [
      (name: 'doc.pdf', bytes: pdfBytes),
      (name: 'note.txt', bytes: textBytes),
    ]);
    await openDetailed(tester);

    await toggleRandomNameViaMenu(tester, 0);
    final pending = container.read(composerUiProvider(roomKey)).pending;
    expect(pending[0].randomizeFileNameOverride, isFalse);
    expect(pending[1].randomizeFileNameOverride, isNull);

    final sentFiles = mockSendFileEvents();
    await sendAndWait(
      tester,
      () => sentFiles.length == 2,
      sendButton: find.byKey(const Key('detailedComposer.send')),
    );

    expect(sentFiles[0].name, 'doc.pdf');
    expectRandomFileName(
      sentFiles[1].name,
      extension: '.txt',
      notContaining: ['note'],
    );
  });

  testWidgets('詳細入力画面の添付一覧のメニューで上書きでき、チェック状態と表示が反映される', (tester) async {
    final container = createContainer(
      settings: const GeneralSettings(autoResizeUploadImages: false),
    );
    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [
      (name: 'photo.jpg', bytes: fixtureBytes('sample_exif_gps_orient6.jpg')),
      (name: 'doc.pdf', bytes: pdfBytes),
    ]);
    await openDetailed(tester);

    await openAttachmentMenu(tester, 0);
    expect(randomNameMenuValue(tester, 0), isFalse);
    expect(find.text(l10n.chatPendingAttachmentRandomFileName), findsOneWidget);
    await dismissMenu(tester);

    await toggleRandomNameViaMenu(tester, 0);
    expect(
      container
          .read(composerUiProvider(roomKey))
          .pending[0]
          .randomizeFileNameOverride,
      isTrue,
    );
    await openAttachmentMenu(tester, 0);
    expect(randomNameMenuValue(tester, 0), isTrue);
    await dismissMenu(tester);
    expect(
      find.textContaining(l10n.chatPendingAttachmentRandomNameIndicator),
      findsOneWidget,
    );

    await openAttachmentMenu(tester, 1);
    expect(randomNameMenuValue(tester, 1), isFalse);
    await dismissMenu(tester);

    final sentFiles = mockSendFileEvents();
    await sendAndWait(
      tester,
      () => sentFiles.length == 2,
      sendButton: find.byKey(const Key('detailedComposer.send')),
    );
    expectRandomFileName(
      sentFiles[0].name,
      extension: '.jpg',
      notContaining: ['photo'],
    );
    expect(sentFiles[1].name, 'doc.pdf');
  });

  testWidgets('送信中は添付メニューが無効になり、通常タイルにもランダム名ボタンはない', (tester) async {
    final container = createContainer(
      settings: const GeneralSettings(autoResizeUploadImages: false),
    );
    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [(name: 'doc.pdf', bytes: pdfBytes)]);

    final notifier = container.read(composerUiProvider(roomKey).notifier);
    final sendingFiles = notifier.beginSend();
    notifier.prependPending(sendingFiles);
    await tester.pump();

    expect(
      find.descendant(
        of: find.byType(PendingAttachmentTile),
        matching: find.byIcon(Icons.shuffle),
      ),
      findsNothing,
    );

    await openDetailed(tester);
    final menuButton = tester.widget<PopupMenuButton<dynamic>>(
      find.byKey(const Key('detailedComposer.pendingAttachment.menu.0')),
    );
    expect(menuButton.enabled, isFalse);
    await tester.tap(
      find.byKey(const Key('detailedComposer.pendingAttachment.menu.0')),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(
        const Key('detailedComposer.pendingAttachment.menu.randomName.0'),
      ),
      findsNothing,
    );
    expect(
      container
          .read(composerUiProvider(roomKey))
          .pending
          .single
          .randomizeFileNameOverride,
      isNull,
    );
  });

  testWidgets('WebP 変換後のファイル名はランダムなベース名 + .webp になり元の名前を漏らさない', (tester) async {
    final container = createContainer(
      settings: const GeneralSettings(
        autoResizeUploadImages: false,
        convertUploadImagesToWebp: true,
        randomFileNameMode: RandomFileNameMode.all,
      ),
      identityImageProcessor: false,
    );
    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [
      (name: 'secret.png', bytes: fixtureBytes('sample_exif_orient3.png')),
    ]);
    expect(
      container.read(composerUiProvider(roomKey)).pending.single.name,
      'secret.png',
    );

    final sentFiles = mockSendFileEvents();
    await sendAndWait(tester, () => sentFiles.length == 1);

    final sent = sentFiles.single;
    expectRandomFileName(
      sent.name,
      extension: '.webp',
      notContaining: ['secret'],
    );
    expect(sent.mimeType, 'image/webp');
    expect(sent.bytes.length, greaterThanOrEqualTo(16));
    expect(String.fromCharCodes(sent.bytes.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(sent.bytes.sublist(8, 12)), 'WEBP');
  });

  testWidgets('切り抜き・元画像復元後も添付ごとの上書きが保持される', (tester) async {
    final container = createContainer(
      settings: const GeneralSettings(autoResizeUploadImages: false),
    );
    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [
      (name: 'photo.png', bytes: fixtureBytes('sample_exif_orient3.png')),
    ]);
    await openDetailed(tester);

    await toggleRandomNameViaMenu(tester, 0);
    expect(
      container
          .read(composerUiProvider(roomKey))
          .pending
          .single
          .randomizeFileNameOverride,
      isTrue,
    );

    await tester.tap(
      find.byKey(const Key('detailedComposer.pendingAttachment.thumbnail.0')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pendingAttachmentPreview.crop')));
    await tester.pump();
    await applyCropRatio(tester, 'square');
    await tester.tap(find.byKey(const Key('imagePreview.close')));
    await tester.pumpAndSettle();

    final cropped = container.read(composerUiProvider(roomKey)).pending.single;
    expect(cropped.isCropped, isTrue);
    expect(cropped.randomizeFileNameOverride, isTrue);

    await tester.tap(
      find.byKey(const Key('detailedComposer.pendingAttachment.thumbnail.0')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pendingAttachmentPreview.crop')));
    await tester.pump();
    await waitForCropDialogReady(tester);
    await tester.tap(find.byKey(const Key('imageCrop.revertOriginal')));
    await tester.pump();
    await waitForCropDialogClosed(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('imagePreview.close')));
    await tester.pumpAndSettle();

    final restored = container.read(composerUiProvider(roomKey)).pending.single;
    expect(restored.isCropped, isFalse);
    expect(restored.randomizeFileNameOverride, isTrue);
  });

  testWidgets('送信失敗時は未送信の添付と添付ごとの上書きが復元される', (tester) async {
    final container = createContainer(
      settings: const GeneralSettings(autoResizeUploadImages: false),
    );
    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [
      (name: 'photo.jpg', bytes: fixtureBytes('sample_exif_gps_orient6.jpg')),
      (name: 'doc.pdf', bytes: pdfBytes),
    ]);
    await openDetailed(tester);

    await toggleRandomNameViaMenu(tester, 0);
    await toggleRandomNameViaMenu(tester, 1);

    final sentFiles = mockSendFileEvents(failAtCall: 2);
    await tester.tap(find.byKey(const Key('detailedComposer.send')));
    await waitForPump(
      tester,
      () =>
          !container.read(composerUiProvider(roomKey)).sending &&
          container.read(composerUiProvider(roomKey)).pending.length == 1,
      reason: 'send failure restoration',
    );
    await tester.pumpAndSettle();

    expectRandomFileName(
      sentFiles.single.name,
      extension: '.jpg',
      notContaining: ['photo'],
    );
    final remaining = container.read(composerUiProvider(roomKey)).pending;
    expect(remaining, hasLength(1));
    expect(remaining.single.name, 'doc.pdf');
    expect(remaining.single.randomizeFileNameOverride, isTrue);
    expect(find.byType(PendingAttachmentList), findsOneWidget);

    // 再送信しても上書きが維持され、ランダム名で送信される。
    final retrySent = mockSendFileEvents();
    await sendAndWait(
      tester,
      () => retrySent.length == 1,
      sendButton: find.byKey(const Key('detailedComposer.send')),
    );
    expectRandomFileName(
      retrySent.single.name,
      extension: '.pdf',
      notContaining: ['doc'],
    );
    expect(container.read(composerUiProvider(roomKey)).pending, isEmpty);
  });

  testWidgets('画像前処理が失敗しても元の拡張子を保ってランダム名で送信される', (tester) async {
    final container = createContainer(
      settings: const GeneralSettings(
        autoResizeUploadImages: true,
        randomFileNameMode: RandomFileNameMode.all,
      ),
      failingImageProcessor: true,
    );
    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [
      (name: 'photo.jpg', bytes: fixtureBytes('sample_exif_gps_orient6.jpg')),
    ]);
    final pendingBytes = container
        .read(composerUiProvider(roomKey))
        .pending
        .single
        .bytes;

    final sentFiles = mockSendFileEvents();
    await sendAndWait(tester, () => sentFiles.length == 1);

    expectRandomFileName(
      sentFiles.single.name,
      extension: '.jpg',
      notContaining: ['photo'],
    );
    expect(sentFiles.single.bytes, orderedEquals(pendingBytes));
  });

  testWidgets('詳細入力画面の切り抜き後も添付ごとの上書きが保持される', (tester) async {
    final container = createContainer(
      settings: const GeneralSettings(autoResizeUploadImages: false),
    );
    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [
      (name: 'photo.png', bytes: fixtureBytes('sample_exif_orient3.png')),
    ]);
    await openDetailed(tester);
    await toggleRandomNameViaMenu(tester, 0);
    await selectAttachmentMenuAction(tester, 0, 'crop');
    await applyCropRatio(tester, 'square');

    final cropped = container.read(composerUiProvider(roomKey)).pending.single;
    expect(cropped.isCropped, isTrue);
    expect(cropped.randomizeFileNameOverride, isTrue);

    final sentFiles = mockSendFileEvents();
    await sendAndWait(
      tester,
      () => sentFiles.length == 1,
      sendButton: find.byKey(const Key('detailedComposer.send')),
    );
    expectRandomFileName(
      sentFiles.single.name,
      extension: '.png',
      notContaining: ['photo'],
    );
  });

  testWidgets('グローバル設定変更後も上書きのない添付は設定に従い、明示的な上書きは維持される', (tester) async {
    final container = createContainer(
      settings: const GeneralSettings(
        autoResizeUploadImages: false,
        randomFileNameMode: RandomFileNameMode.all,
      ),
    );
    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [
      (name: 'photo.jpg', bytes: fixtureBytes('sample_exif_gps_orient6.jpg')),
      (name: 'doc.pdf', bytes: pdfBytes),
    ]);
    await openDetailed(tester);

    // doc.pdf だけ OFF にする（明示的な上書き false）。
    await toggleRandomNameViaMenu(tester, 1);
    expect(
      container
          .read(composerUiProvider(roomKey))
          .pending[1]
          .randomizeFileNameOverride,
      isFalse,
    );

    await container
        .read(generalSettingsProvider.notifier)
        .change(
          (_) => const GeneralSettings(
            autoResizeUploadImages: false,
            randomFileNameMode: RandomFileNameMode.mediaOnly,
          ),
        );
    await tester.pumpAndSettle();

    final pending = container.read(composerUiProvider(roomKey)).pending;
    expect(pending[0].randomizeFileNameOverride, isNull);
    expect(pending[1].randomizeFileNameOverride, isFalse);
    expect(
      find.textContaining(l10n.chatPendingAttachmentRandomNameIndicator),
      findsOneWidget,
    );

    await openAttachmentMenu(tester, 0);
    expect(randomNameMenuValue(tester, 0), isTrue);
    await dismissMenu(tester);
    await openAttachmentMenu(tester, 1);
    expect(randomNameMenuValue(tester, 1), isFalse);
    await dismissMenu(tester);

    final sentFiles = mockSendFileEvents();
    await sendAndWait(
      tester,
      () => sentFiles.length == 2,
      sendButton: find.byKey(const Key('detailedComposer.send')),
    );
    expectRandomFileName(
      sentFiles[0].name,
      extension: '.jpg',
      notContaining: ['photo'],
    );
    expect(sentFiles[1].name, 'doc.pdf');
  });

  testWidgets('添付メニューのセマンティクスにラベルとタップアクションがあり操作できる', (tester) async {
    final handle = tester.ensureSemantics();
    final container = createContainer(
      settings: const GeneralSettings(autoResizeUploadImages: false),
    );
    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [(name: 'doc.pdf', bytes: pdfBytes)]);
    expect(
      find.descendant(
        of: find.byType(PendingAttachmentTile),
        matching: find.byIcon(Icons.shuffle),
      ),
      findsNothing,
    );
    await openDetailed(tester);

    final menuNode = tester.getSemantics(
      find.descendant(
        of: find.byKey(const Key('detailedComposer.pendingAttachment.menu.0')),
        matching: find.byType(IconButton),
      ),
    );
    expect(
      menuNode.getSemanticsData().tooltip,
      l10n.chatPendingAttachmentMoreActions,
    );
    expect(menuNode.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
    menuNode.owner!.performAction(menuNode.id, SemanticsAction.tap);
    await tester.pumpAndSettle();

    expect(
      randomNameMenuItem(tester, 0).label,
      l10n.chatPendingAttachmentRandomFileName,
    );
    expect(randomNameMenuValue(tester, 0), isFalse);
    final itemNode = find.semantics
        .byLabel(l10n.chatPendingAttachmentRandomFileName)
        .evaluate()
        .single;
    final itemData = itemNode.getSemanticsData();
    expect(itemData.hasAction(SemanticsAction.tap), isTrue);
    expect(itemData.role, SemanticsRole.menuItem);
    expect(itemData.flagsCollection.isButton, isTrue);
    expect(itemData.flagsCollection.isToggled, Tristate.isFalse);
    itemNode.owner!.performAction(itemNode.id, SemanticsAction.tap);
    await tester.pumpAndSettle();
    expect(
      container
          .read(composerUiProvider(roomKey))
          .pending
          .single
          .randomizeFileNameOverride,
      isTrue,
    );
    expect(randomNameMenuValue(tester, 0), isTrue);
    final toggledNode = find.semantics
        .byLabel(l10n.chatPendingAttachmentRandomFileName)
        .evaluate()
        .single;
    expect(
      toggledNode.getSemanticsData().flagsCollection.isToggled,
      Tristate.isTrue,
    );
    await dismissMenu(tester);
    handle.dispose();
  });

  testWidgets('メニューを開いた後にグローバル設定が all へ変わっても最新モードで上書きを計算する', (tester) async {
    final container = createContainer(
      settings: const GeneralSettings(autoResizeUploadImages: false),
    );
    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [
      (name: 'photo.jpg', bytes: fixtureBytes('sample_exif_gps_orient6.jpg')),
    ]);
    await openDetailed(tester);
    await openAttachmentMenu(tester, 0);

    await container
        .read(generalSettingsProvider.notifier)
        .change(
          (_) => const GeneralSettings(
            autoResizeUploadImages: false,
            randomFileNameMode: RandomFileNameMode.all,
          ),
        );
    await tester.pumpAndSettle();

    final toggle = find.byKey(
      const Key('detailedComposer.pendingAttachment.menu.randomName.0'),
    );
    expect(randomNameMenuValue(tester, 0), isFalse);

    // 1 回目 ON: 最新モード all の既定値 true と一致するため上書きは null。
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(
      container
          .read(composerUiProvider(roomKey))
          .pending
          .single
          .randomizeFileNameOverride,
      isNull,
    );
    expect(randomNameMenuValue(tester, 0), isTrue);

    // 2 回目 OFF: 明示的な false 上書きになり、表示も OFF のまま。
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(
      container
          .read(composerUiProvider(roomKey))
          .pending
          .single
          .randomizeFileNameOverride,
      isFalse,
    );
    expect(randomNameMenuValue(tester, 0), isFalse);
    await dismissMenu(tester);

    final sentFiles = mockSendFileEvents();
    await sendAndWait(
      tester,
      () => sentFiles.length == 1,
      sendButton: find.byKey(const Key('detailedComposer.send')),
    );
    expect(sentFiles.single.name, 'photo.jpg');
  });

  testWidgets('メニューを開いたままランダム名を ON にした直後に切り抜きでき、適用後も上書きが維持される', (tester) async {
    final container = createContainer(
      settings: const GeneralSettings(autoResizeUploadImages: false),
    );
    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [
      (name: 'photo.png', bytes: fixtureBytes('sample_exif_orient3.png')),
    ]);
    await openDetailed(tester);
    final originalId = container
        .read(composerUiProvider(roomKey))
        .pending
        .single
        .id;
    await openAttachmentMenu(tester, 0);

    await tester.tap(
      find.byKey(
        const Key('detailedComposer.pendingAttachment.menu.randomName.0'),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      container
          .read(composerUiProvider(roomKey))
          .pending
          .single
          .randomizeFileNameOverride,
      isTrue,
    );

    // メニューを閉じずに切り抜きを実行する。
    await tester.tap(
      find.byKey(const Key('detailedComposer.pendingAttachment.menu.crop.0')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await applyCropRatio(tester, 'square');

    final cropped = container.read(composerUiProvider(roomKey)).pending.single;
    expect(cropped.isCropped, isTrue);
    expect(cropped.randomizeFileNameOverride, isTrue);
    expect(identical(cropped.id, originalId), isTrue);
  });

  testWidgets('メニューを開いたままランダム名を ON にした直後に削除できる', (tester) async {
    final container = createContainer(
      settings: const GeneralSettings(autoResizeUploadImages: false),
    );
    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [(name: 'doc.pdf', bytes: pdfBytes)]);
    await openDetailed(tester);
    await openAttachmentMenu(tester, 0);

    await tester.tap(
      find.byKey(
        const Key('detailedComposer.pendingAttachment.menu.randomName.0'),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      container
          .read(composerUiProvider(roomKey))
          .pending
          .single
          .randomizeFileNameOverride,
      isTrue,
    );

    await tester.tap(
      find.byKey(const Key('detailedComposer.pendingAttachment.menu.remove.0')),
    );
    await tester.pumpAndSettle();
    expect(container.read(composerUiProvider(roomKey)).pending, isEmpty);
    expect(find.text('doc.pdf'), findsNothing);
  });
}
