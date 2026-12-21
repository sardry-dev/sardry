// 送信待ち添付タイル（PendingAttachmentStrip）の表示・操作の Widget テスト。

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry/features/chat/composer_ui_state.dart';
import 'package:sardry/features/chat/pending_attachment_strip.dart';

import 'composer_attachment_test_helpers.dart';

void main() {
  setUpAll(registerComposerTestFallbacks);

  late ComposerTestHarness harness;
  late FakeFilePicker fakePicker;

  setUp(() {
    harness = ComposerTestHarness();
    fakePicker = harness.fakePicker;
  });

  tearDown(() {
    harness.restore();
  });

  Widget buildApp(ProviderContainer container) =>
      buildComposerApp(container, harness.room);

  group('添付タイル表示', () {
    testWidgets('画像添付はタイル内にサムネイルを表示しファイル名を表示しない', (tester) async {
      final pngBytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      );
      fakePicker.nextFiles = [
        FakePlatformFile(name: 'photo.png', bytes: pngBytes),
      ];

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await tester.tap(find.byTooltip('ファイルを添付'));
      await waitForPump(
        tester,
        () => find.byType(PendingAttachmentTile).evaluate().isNotEmpty,
        reason: 'PendingAttachmentTile',
      );

      expect(find.byType(PendingAttachmentTile), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(PendingAttachmentTile),
          matching: find.byType(Image),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('photo.png'), findsNothing);
    });

    testWidgets('非画像ファイルは種類別アイコンのみ表示しファイル名を表示しない', (tester) async {
      fakePicker.nextFiles = [
        FakePlatformFile(name: 'doc.pdf', bytes: Uint8List.fromList([1])),
        FakePlatformFile(name: 'clip.mp4', bytes: Uint8List.fromList([2])),
        FakePlatformFile(name: 'voice.mp3', bytes: Uint8List.fromList([3])),
        FakePlatformFile(name: 'data.bin', bytes: Uint8List.fromList([4])),
      ];

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await tester.tap(find.byTooltip('ファイルを添付'));
      await waitForPump(
        tester,
        () => find.byType(PendingAttachmentTile).evaluate().length == 4,
        reason: 'PendingAttachmentTile x4',
      );

      expect(
        find.descendant(
          of: find.byType(PendingAttachmentTile),
          matching: find.byType(Image),
        ),
        findsNothing,
      );
      expect(find.byIcon(Icons.description_outlined), findsOneWidget);
      expect(find.byIcon(Icons.movie_outlined), findsOneWidget);
      expect(find.byIcon(Icons.audiotrack), findsOneWidget);
      expect(find.byIcon(Icons.insert_drive_file_outlined), findsOneWidget);
      for (final name in ['doc.pdf', 'clip.mp4', 'voice.mp3', 'data.bin']) {
        expect(find.textContaining(name), findsNothing);
      }
    });

    testWidgets('壊れた画像ファイルはフォールバックアイコンを表示する', (tester) async {
      fakePicker.nextFiles = [
        FakePlatformFile(
          name: 'broken.png',
          bytes: Uint8List.fromList([1, 2, 3]),
        ),
      ];

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await tester.tap(find.byTooltip('ファイルを添付'));
      await waitForPump(
        tester,
        () => find.byType(PendingAttachmentTile).evaluate().isNotEmpty,
        reason: 'PendingAttachmentTile',
      );
      await waitForPump(
        tester,
        () =>
            find.byIcon(Icons.insert_drive_file_outlined).evaluate().isNotEmpty,
        reason: 'fallback icon',
      );

      expect(
        find.descendant(
          of: find.byType(PendingAttachmentTile),
          matching: find.byIcon(Icons.insert_drive_file_outlined),
        ),
        findsOneWidget,
      );
      expect(find.textContaining('broken.png'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('タイルの削除ボタンで該当の添付だけ削除できる', (tester) async {
      fakePicker.nextFiles = [
        FakePlatformFile(name: 'first.txt', bytes: Uint8List.fromList([1])),
        FakePlatformFile(name: 'second.txt', bytes: Uint8List.fromList([2])),
      ];

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await tester.tap(find.byTooltip('ファイルを添付'));
      await waitForPump(
        tester,
        () => find.byType(PendingAttachmentTile).evaluate().length == 2,
        reason: 'PendingAttachmentTile x2',
      );

      final removeButton = find.byKey(
        const Key('composer.pendingAttachment.remove.0'),
      );
      expect(tester.getSize(removeButton), const Size(48, 48));
      final tileRect = tester.getRect(find.byType(PendingAttachmentTile).first);
      final buttonRect = tester.getRect(removeButton);
      expect(buttonRect.left, greaterThanOrEqualTo(tileRect.left));
      expect(buttonRect.top, greaterThanOrEqualTo(tileRect.top));
      expect(buttonRect.right, lessThanOrEqualTo(tileRect.right));
      expect(buttonRect.bottom, lessThanOrEqualTo(tileRect.bottom));

      final circle = find.descendant(
        of: removeButton,
        matching: find.byType(Material),
      );
      expect(circle, findsOneWidget);
      expect(tester.getSize(circle), const Size(20, 20));
      final circleRect = tester.getRect(circle);
      expect(circleRect.top - tileRect.top, 4);
      expect(tileRect.right - circleRect.right, 4);

      await tester.tap(removeButton);
      await tester.pumpAndSettle();

      expect(find.byType(PendingAttachmentTile), findsOneWidget);
      final pending = container
          .read(composerUiProvider('!room:example.org'))
          .pending;
      expect(pending.map((f) => f.name), ['second.txt']);
    });

    testWidgets('タイルはファイル単位のキーを持ち削除後も残りの Element を維持する', (tester) async {
      fakePicker.nextFiles = [
        FakePlatformFile(name: 'first.txt', bytes: Uint8List.fromList([1])),
        FakePlatformFile(name: 'second.txt', bytes: Uint8List.fromList([2])),
        FakePlatformFile(name: 'third.txt', bytes: Uint8List.fromList([3])),
      ];

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await tester.tap(find.byTooltip('ファイルを添付'));
      await waitForPump(
        tester,
        () => find.byType(PendingAttachmentTile).evaluate().length == 3,
        reason: 'PendingAttachmentTile x3',
      );

      final pending = container
          .read(composerUiProvider('!room:example.org'))
          .pending;
      final tiles = find.byType(PendingAttachmentTile);
      for (var i = 0; i < pending.length; i++) {
        expect(
          tester.widget<PendingAttachmentTile>(tiles.at(i)).key,
          ObjectKey(pending[i]),
        );
      }
      final keptElements = [
        for (var i = 1; i < pending.length; i++) tester.element(tiles.at(i)),
      ];

      await tester.tap(
        find.byKey(const Key('composer.pendingAttachment.remove.0')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(PendingAttachmentTile), findsNWidgets(2));
      final remainingTiles = find.byType(PendingAttachmentTile);
      expect(tester.element(remainingTiles.at(0)), same(keptElements[0]));
      expect(tester.element(remainingTiles.at(1)), same(keptElements[1]));
      final remaining = container
          .read(composerUiProvider('!room:example.org'))
          .pending;
      expect(remaining.map((f) => f.name), ['second.txt', 'third.txt']);
    });
  });
}
