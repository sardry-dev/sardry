// Composer の添付選択・送信失敗時の復元（Issue #7 / #39）の Widget テスト。

import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/app.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/chat/attachment_preprocessor.dart';
import 'package:sardry/features/chat/composer.dart';
import 'package:sardry/features/chat/composer_state.dart';
import 'package:sardry/features/chat/composer_ui_state.dart';
import 'package:sardry/features/chat/emoji_packs.dart';
import 'package:sardry/features/chat/emoji_packs_provider.dart';
import 'package:sardry/features/chat/mention_list.dart';
import 'package:sardry/features/chat/pending_attachment_strip.dart';
import 'package:sardry/features/chat/thread_panel.dart';
import 'package:sardry/features/chat/timeline_controller.dart';
import 'package:sardry/features/chat/timeline_view.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'composer_attachment_test_helpers.dart';

class _MockTimeline extends Mock implements Timeline {}

class _FixedTimelineNotifier extends TimelineNotifier {
  _FixedTimelineNotifier(super.roomId, this._initial);

  final TimelineData _initial;

  @override
  Future<TimelineData> build() async => _initial;
}

void main() {
  setUpAll(() {
    registerComposerTestFallbacks();
    registerFallbackValue(<String, dynamic>{});
  });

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

  MockEvent mockEvent(String id, String body, {String senderName = 'Alice'}) {
    final ev = MockEvent();
    final user = MockUser();
    when(() => user.calcDisplayname()).thenReturn(senderName);
    when(() => ev.eventId).thenReturn(EventId(id));
    when(() => ev.body).thenReturn(body);
    when(() => ev.content).thenReturn({'body': body});
    when(
      () => ev.calcLocalizedBody(
        any(),
        hideReply: any(named: 'hideReply'),
        hideEdit: any(named: 'hideEdit'),
      ),
    ).thenReturn(body);
    when(() => ev.senderFromMemoryOrFallback).thenReturn(user);
    return ev;
  }

  Widget buildApp(ProviderContainer container) =>
      buildComposerApp(container, room);

  testWidgets('テキスト送信失敗時に本文と返信先が復元される', (tester) async {
    final replyEvent = mockEvent(r'$reply1', '元のメッセージ');
    when(
      () => room.sendTextEvent(
        any(),
        inReplyTo: any(named: 'inReplyTo'),
        editEventId: any(named: 'editEventId'),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).thenThrow(Exception('network error'));

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    container
        .read(composerTargetProvider('!room:example.org').notifier)
        .reply(replyEvent);
    await tester.pump();

    await tester.enterText(find.byKey(const Key('composer.input')), '送信したい本文');
    await tester.tap(find.byKey(const Key('composer.send')));
    await tester.pumpAndSettle();

    final tf = tester.widget<TextField>(
      find.byKey(const Key('composer.input')),
    );
    expect(tf.controller!.text, '送信したい本文');
    expect(
      container.read(composerTargetProvider('!room:example.org')).replyTo,
      replyEvent,
    );
    expect(find.textContaining('送信できませんでした'), findsOneWidget);
  });

  testWidgets('編集送信失敗時に元本文ではなく編集中の下書きと編集対象が復元される', (tester) async {
    final editEvent = mockEvent(r'$edit1', '編集前の本文');
    when(
      () => room.sendTextEvent(
        any(),
        inReplyTo: any(named: 'inReplyTo'),
        editEventId: any(named: 'editEventId'),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).thenThrow(Exception('edit failed'));

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    container
        .read(composerTargetProvider('!room:example.org').notifier)
        .edit(editEvent);
    await tester.pump();

    await tester.enterText(find.byKey(const Key('composer.input')), '編集後の下書き');
    await tester.tap(find.byKey(const Key('composer.send')));
    await tester.pumpAndSettle();

    final tf = tester.widget<TextField>(
      find.byKey(const Key('composer.input')),
    );
    expect(tf.controller!.text, '編集後の下書き');
    expect(
      container.read(composerTargetProvider('!room:example.org')).editing,
      editEvent,
    );
  });

  testWidgets('複数添付の 2 件目で失敗した場合、未送信の 2 件目と本文のみ復元される', (tester) async {
    fakePicker.nextFiles = [
      FakePlatformFile(name: 'first.png', bytes: Uint8List.fromList([1, 2])),
      FakePlatformFile(name: 'second.png', bytes: Uint8List.fromList([3, 4])),
    ];

    var callCount = 0;
    when(
      () => room.sendFileEvent(
        any(),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).thenAnswer((_) async {
      callCount++;
      if (callCount == 1) return const EventId(r'$sent1');
      throw Exception('upload failed');
    });

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    await tester.tap(find.byTooltip('ファイルを添付'));
    await tester.pumpAndSettle();

    final pending = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    expect(pending.map((f) => f.name), ['first.png', 'second.png']);
    expect(find.byType(PendingAttachmentTile), findsNWidgets(2));

    await tester.enterText(
      find.byKey(const Key('composer.input')),
      '画像付きメッセージ',
    );
    await tester.tap(find.byKey(const Key('composer.send')));
    await tester.pumpAndSettle();

    final remaining = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    expect(remaining.map((f) => f.name), ['second.png']);
    expect(find.byType(PendingAttachmentTile), findsOneWidget);
    final tf = tester.widget<TextField>(
      find.byKey(const Key('composer.input')),
    );
    expect(tf.controller!.text, '画像付きメッセージ');
  });

  testWidgets('送信成功時は本文と添付ファイルがクリアされる', (tester) async {
    fakePicker.nextFiles = [
      FakePlatformFile(name: 'ok.txt', bytes: Uint8List.fromList([65, 66])),
    ];
    when(
      () => room.sendFileEvent(
        any(),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).thenAnswer((_) async => const EventId(r'$file1'));
    when(
      () => room.sendTextEvent(
        any(),
        inReplyTo: any(named: 'inReplyTo'),
        editEventId: any(named: 'editEventId'),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).thenAnswer((_) async => const EventId(r'$text1'));

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    await tester.tap(find.byTooltip('ファイルを添付'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('composer.input')), '正常送信');
    await tester.tap(find.byKey(const Key('composer.send')));
    await tester.pumpAndSettle();

    expect(find.byType(PendingAttachmentTile), findsNothing);
    expect(
      container.read(composerUiProvider('!room:example.org')).pending,
      isEmpty,
    );
    final tf = tester.widget<TextField>(
      find.byKey(const Key('composer.input')),
    );
    expect(tf.controller!.text, isEmpty);
  });

  testWidgets('ファイル選択時に一部ファイル読込が失敗しても他ファイルは添付されエラー通知される', (tester) async {
    fakePicker.nextFiles = [
      FakePlatformFile(name: 'bad.bin', readError: Exception('read error')),
      FakePlatformFile(name: 'good.txt', bytes: Uint8List.fromList([7, 8, 9])),
    ];

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    await tester.tap(find.byTooltip('ファイルを添付'));
    await tester.pumpAndSettle();

    expect(find.textContaining('bad.bin'), findsOneWidget); // SnackBar
    expect(find.byType(PendingAttachmentTile), findsOneWidget);
    expect(
      container
          .read(composerUiProvider('!room:example.org'))
          .pending
          .map((f) => f.name),
      contains('good.txt'),
    );
    expect(find.textContaining('ファイルを読み込めませんでした'), findsOneWidget);
  });

  testWidgets('送信中に dispose された後に失敗しても FocusNode 例外が起きない', (tester) async {
    final completer = Completer<EventId?>();
    when(
      () => room.sendTextEvent(
        any(),
        inReplyTo: any(named: 'inReplyTo'),
        editEventId: any(named: 'editEventId'),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).thenAnswer((_) => completer.future);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    await tester.enterText(find.byKey(const Key('composer.input')), '送信中テキスト');
    await tester.tap(find.byKey(const Key('composer.send')));
    await tester.pump();

    // 送信完了前に Composer を破棄する。
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          scaffoldMessengerKey: rootMessengerKey,
          home: const Scaffold(body: SizedBox.shrink()),
        ),
      ),
    );

    completer.completeError(Exception('failed after dispose'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.textContaining('送信できませんでした'), findsOneWidget);
  });

  testWidgets('送信中に新規入力・新規添付を追加した状態で失敗しても新規入力と返信先を上書きしない', (tester) async {
    final replyEvent = mockEvent(r'$reply1', '元のメッセージ');
    final completer = Completer<EventId?>();
    fakePicker.nextFiles = [
      FakePlatformFile(name: 'old.png', bytes: Uint8List.fromList([1, 2])),
    ];
    when(
      () => room.sendFileEvent(
        any(),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).thenAnswer((_) => completer.future);

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    container
        .read(composerTargetProvider('!room:example.org').notifier)
        .reply(replyEvent);
    await tester.pump();

    await tester.tap(find.byTooltip('ファイルを添付'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('composer.input')), '旧本文');
    await tester.tap(find.byKey(const Key('composer.send')));
    await tester.pump();

    // 送信中にユーザーが新しい本文と添付ファイルを追加する。
    await tester.enterText(find.byKey(const Key('composer.input')), '新しい入力');
    fakePicker.nextFiles = [
      FakePlatformFile(name: 'new.png', bytes: Uint8List.fromList([9, 9])),
    ];
    await tester.tap(find.byTooltip('ファイルを添付'));
    await tester.pumpAndSettle();

    completer.completeError(Exception('upload failed'));
    await tester.pumpAndSettle();

    final tf = tester.widget<TextField>(
      find.byKey(const Key('composer.input')),
    );
    expect(tf.controller!.text, '新しい入力');
    expect(
      container.read(composerTargetProvider('!room:example.org')).isEmpty,
      isTrue,
    );
    final pending = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    expect(pending.map((f) => f.name), ['old.png', 'new.png']);
    expect(find.byType(PendingAttachmentTile), findsNWidgets(2));
  });

  testWidgets('添付送信成功後にテキスト送信のみ失敗した場合、送信済み添付は再添付されず本文と返信先のみ復元される', (
    tester,
  ) async {
    final replyEvent = mockEvent(r'$reply2', '返信対象');
    fakePicker.nextFiles = [
      FakePlatformFile(name: 'sent.png', bytes: Uint8List.fromList([1, 2])),
    ];
    when(
      () => room.sendFileEvent(
        any(),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).thenAnswer((_) async => const EventId(r'$file_ok'));
    when(
      () => room.sendTextEvent(
        any(),
        inReplyTo: any(named: 'inReplyTo'),
        editEventId: any(named: 'editEventId'),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).thenThrow(Exception('text failed'));

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    container
        .read(composerTargetProvider('!room:example.org').notifier)
        .reply(replyEvent);
    await tester.pump();

    await tester.tap(find.byTooltip('ファイルを添付'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('composer.input')), '失敗する本文');
    await tester.tap(find.byKey(const Key('composer.send')));
    await tester.pumpAndSettle();

    expect(find.byType(PendingAttachmentTile), findsNothing);
    expect(
      container.read(composerUiProvider('!room:example.org')).pending,
      isEmpty,
    );
    final tf = tester.widget<TextField>(
      find.byKey(const Key('composer.input')),
    );
    expect(tf.controller!.text, '失敗する本文');
    expect(
      container.read(composerTargetProvider('!room:example.org')).replyTo,
      replyEvent,
    );
  });

  testWidgets('空白のみの本文＋添付ありで失敗した場合、空白文字列や編集対象は復元されない', (tester) async {
    final editEvent = mockEvent(r'$edit2', '元本文');
    fakePicker.nextFiles = [
      FakePlatformFile(name: 'only_file.png', bytes: Uint8List.fromList([1])),
    ];
    when(
      () => room.sendFileEvent(
        any(),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).thenThrow(Exception('upload failed'));

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    container
        .read(composerTargetProvider('!room:example.org').notifier)
        .edit(editEvent);
    await tester.pump();

    await tester.tap(find.byTooltip('ファイルを添付'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('composer.input')), '   ');
    await tester.tap(find.byKey(const Key('composer.send')));
    await tester.pumpAndSettle();

    expect(find.byType(PendingAttachmentTile), findsOneWidget);
    final pending = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    expect(pending.single.name, 'only_file.png');
    final tf = tester.widget<TextField>(
      find.byKey(const Key('composer.input')),
    );
    expect(tf.controller!.text, isEmpty);
    expect(
      container.read(composerTargetProvider('!room:example.org')).isEmpty,
      isTrue,
    );
  });

  testWidgets('FilePicker キャンセル時および例外送出時にクラッシュせず適切に処理される', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));

    // キャンセル（空リスト）
    fakePicker.nextFiles = const [];
    await tester.tap(find.byTooltip('ファイルを添付'));
    await tester.pumpAndSettle();
    expect(find.byType(PendingAttachmentTile), findsNothing);

    // 例外送出
    fakePicker.pickError = Exception('picker error');
    await tester.tap(find.byTooltip('ファイルを添付'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ファイルを選択できませんでした'), findsOneWidget);
  });

  testWidgets('添付前処理が例外を投げた場合 SnackBar でエラーを通知する', (tester) async {
    fakePicker.nextFiles = [
      FakePlatformFile(name: 'photo.jpg', bytes: Uint8List.fromList([1, 2, 3])),
    ];
    final container = ProviderContainer(
      overrides: [
        attachmentPreprocessorProvider.overrideWithValue(
          (files, {required context, required heicConverter}) async =>
              throw StateError('preprocess failed'),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    await tester.tap(find.byTooltip('ファイルを添付'));
    await tester.pumpAndSettle();

    expect(find.textContaining('添付ファイルを処理できませんでした'), findsOneWidget);
    expect(find.textContaining('preprocess failed'), findsOneWidget);
    expect(find.byType(PendingAttachmentTile), findsNothing);
  });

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

      await tester.tap(
        find.byKey(const Key('composer.pendingAttachment.remove.0')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(PendingAttachmentTile), findsOneWidget);
      final pending = container
          .read(composerUiProvider('!room:example.org'))
          .pending;
      expect(pending.map((f) => f.name), ['second.txt']);
    });

    testWidgets('各タイルの key は対応する PendingFile の ObjectKey である', (tester) async {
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
      final tiles = tester
          .widgetList<PendingAttachmentTile>(find.byType(PendingAttachmentTile))
          .toList();
      expect(tiles, hasLength(3));
      for (var i = 0; i < tiles.length; i++) {
        expect(tiles[i].key, ObjectKey(pending[i]));
      }
    });

    testWidgets('先頭の添付を削除しても残りのタイルの Element が維持される', (tester) async {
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

      final tilesBefore = find
          .byType(PendingAttachmentTile)
          .evaluate()
          .toList();
      expect(tilesBefore, hasLength(3));
      final keptElements = tilesBefore.sublist(1);

      await tester.tap(
        find.byKey(const Key('composer.pendingAttachment.remove.0')),
      );
      await tester.pumpAndSettle();

      final remainingTiles = find.byType(PendingAttachmentTile);
      expect(remainingTiles, findsNWidgets(2));
      expect(tester.element(remainingTiles.at(0)), same(keptElements[0]));
      expect(tester.element(remainingTiles.at(1)), same(keptElements[1]));
      final pending = container
          .read(composerUiProvider('!room:example.org'))
          .pending;
      expect(pending.map((f) => f.name), ['second.txt', 'third.txt']);
    });
  });

  group('メンション補完', () {
    MockUser mockUser(String id, String displayName) {
      final u = MockUser();
      when(() => u.id).thenReturn(UserId(id));
      when(() => u.calcDisplayname()).thenReturn(displayName);
      when(() => u.avatarUrl).thenReturn(null);
      return u;
    }

    testWidgets(
      '非暗号化ルーム相当で getParticipants が増えなくても requestParticipants の戻り値で候補を更新する',
      (tester) async {
        final alice = mockUser('@alice:example.org', 'Alice');
        final carol = mockUser('@carol:example.org', 'Carol');
        final completer = Completer<List<User>>();

        // getParticipants はキャッシュ済みの Alice のまま増えない（非暗号化ルームの挙動）。
        when(() => room.getParticipants(const [Membership.join]))
            .thenReturn([alice]);
        when(() => room.requestParticipants(const [Membership.join], true))
            .thenAnswer((_) => completer.future);

        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(buildApp(container));
        await tester.enterText(find.byKey(const Key('composer.input')), '@');
        await tester.pump();

        expect(find.byType(MentionList), findsOneWidget);
        expect(find.text('Alice'), findsOneWidget);
        expect(find.text('Carol'), findsNothing);
        verify(() => room.requestParticipants(const [Membership.join], true))
            .called(1);

        // 取得完了で戻り値に含まれる Carol が候補に現れる。
        completer.complete([alice, carol]);
        await tester.pump();

        expect(find.text('Carol'), findsOneWidget);

        // 続けて入力しても再リクエストしない。
        await tester.enterText(find.byKey(const Key('composer.input')), '@ca');
        await tester.pump();
        verifyNever(
          () => room.requestParticipants(const [Membership.join], true),
        );
        expect(find.text('Carol'), findsOneWidget);
        expect(find.text('Alice'), findsNothing);
      },
    );

    testWidgets('requestParticipants が失敗したら次の @ 入力で再試行する', (tester) async {
      final carol = mockUser('@carol:example.org', 'Carol');
      var attempt = 0;
      when(() => room.getParticipants(const [Membership.join]))
          .thenReturn(const []);
      when(() => room.requestParticipants(const [Membership.join], true))
          .thenAnswer((_) async {
            attempt++;
            if (attempt == 1) throw Exception('network error');
            return [carol];
          });

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await tester.enterText(find.byKey(const Key('composer.input')), '@');
      await tester.pumpAndSettle();
      expect(attempt, 1);
      expect(find.text('Carol'), findsNothing);

      await tester.enterText(find.byKey(const Key('composer.input')), '@c');
      await tester.pumpAndSettle();
      expect(attempt, 2);
      expect(find.text('Carol'), findsOneWidget);
    });

    testWidgets('権限があるときのみ @room が前方一致で候補に出て、@m では誤爆しない', (tester) async {
      final mike = mockUser('@mike:example.org', 'Mike');
      when(() => room.getParticipants(const [Membership.join]))
          .thenReturn([mike]);
      when(
        () => room.canSendNotification(
          const UserId('@me:example.org'),
          notificationType: any(named: 'notificationType'),
        ),
      ).thenReturn(true);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await tester.enterText(find.byKey(const Key('composer.input')), '@m');
      await tester.pump();

      expect(find.text('Mike'), findsOneWidget);
      expect(find.text('@room'), findsNothing);

      await tester.enterText(find.byKey(const Key('composer.input')), '@r');
      await tester.pump();

      expect(find.text('@room'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('composer.input')), '@ro');
      await tester.pump();

      expect(find.text('@room'), findsOneWidget);
      await tester.tap(find.text('@room'));
      await tester.pump();

      final tf = tester.widget<TextField>(
        find.byKey(const Key('composer.input')),
      );
      expect(tf.controller!.text, '@room ');
      expect(find.byType(MentionList), findsNothing);
      expect(tf.focusNode!.hasFocus, isTrue);
    });

    testWidgets('権限があっても空クエリ @ では @room を候補に出さず Enter/Tab で先頭ユーザーを挿入する', (
      tester,
    ) async {
      final alice = mockUser('@alice:example.org', 'Alice');
      final bob = mockUser('@bob:example.org', 'Bob');
      when(() => room.getParticipants(const [Membership.join]))
          .thenReturn([alice, bob]);
      when(
        () => room.canSendNotification(
          const UserId('@me:example.org'),
          notificationType: any(named: 'notificationType'),
        ),
      ).thenReturn(true);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await tester.tap(find.byKey(const Key('composer.input')));
      await tester.enterText(find.byKey(const Key('composer.input')), '@');
      await tester.pump();

      expect(find.byType(MentionList), findsOneWidget);
      expect(find.text('@room'), findsNothing);
      expect(find.text('Alice'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      final tf = tester.widget<TextField>(
        find.byKey(const Key('composer.input')),
      );
      expect(tf.controller!.text, '@alice:example.org ');

      // Tab でも先頭ユーザーが挿入される（@room にはならない）。
      await tester.tap(find.byKey(const Key('composer.input')));
      await tester.enterText(find.byKey(const Key('composer.input')), '@');
      await tester.pump();
      expect(find.text('@room'), findsNothing);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();

      expect(tf.controller!.text, '@alice:example.org ');
    });

    testWidgets('権限がないときは @room が候補に出ない', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await tester.enterText(find.byKey(const Key('composer.input')), '@ro');
      await tester.pump();

      expect(find.text('@room'), findsNothing);
    });

    testWidgets('候補選択中に lazy-load が完了しても選択中インデックスを維持し、Tab で確定できる', (
      tester,
    ) async {
      final alice = mockUser('@alice:example.org', 'Alice');
      final bob = mockUser('@bob:example.org', 'Bob');
      final carol = mockUser('@carol:example.org', 'Carol');
      final completer = Completer<List<User>>();

      when(() => room.getParticipants(const [Membership.join]))
          .thenReturn([alice, bob]);
      when(() => room.requestParticipants(const [Membership.join], true))
          .thenAnswer((_) => completer.future);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await tester.tap(find.byKey(const Key('composer.input')));
      await tester.enterText(find.byKey(const Key('composer.input')), '@');
      await tester.pump();

      // ↓ で 2 番目の Bob を選択。
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();

      // 裏の取得が完了して Carol が増えても Bob の選択が維持される。
      completer.complete([carol, alice, bob]);
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();

      final tf = tester.widget<TextField>(
        find.byKey(const Key('composer.input')),
      );
      expect(tf.controller!.text, '@bob:example.org ');
    });

    testWidgets('selection が無効な状態で候補を選択してもクラッシュしない', (tester) async {
      final alice = mockUser('@alice:example.org', 'Alice');
      when(() => room.getParticipants(const [Membership.join]))
          .thenReturn([alice]);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await tester.enterText(find.byKey(const Key('composer.input')), '@al');
      await tester.pump();
      expect(find.byType(MentionList), findsOneWidget);

      final mentionList = tester.widget<MentionList>(find.byType(MentionList));
      final tf = tester.widget<TextField>(
        find.byKey(const Key('composer.input')),
      );
      tf.controller!.selection = const TextSelection.collapsed(offset: -1);
      await tester.pump();

      // 直接 onSelect を呼んでも RangeError にならない。
      expect(
        () => mentionList.onSelect(UserMentionCandidate(alice)),
        returnsNormally,
      );
    });
  });

  group('入力欄外タップ時のフォーカス', () {
    // Composer が画面全体に引き伸ばされず、外側の余白をタップできるようにする。
    Widget buildShrinkWrappedApp(ProviderContainer container) {
      return UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          scaffoldMessengerKey: rootMessengerKey,
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Align(
              alignment: Alignment.topCenter,
              child: Composer(room: room),
            ),
          ),
        ),
      );
    }

    testWidgets('Composer 外をタップすると入力欄のフォーカスが外れる', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(buildShrinkWrappedApp(container));
      final input = find.byKey(const Key('composer.input'));
      await tester.tap(input);
      await tester.pump();
      final tf = tester.widget<TextField>(input);
      expect(tf.focusNode!.hasFocus, isTrue);

      // composer.box の下の余白をタップする（レイアウト変更に追従する）。
      final boxRect = tester.getRect(find.byKey(const Key('composer.box')));
      final screenHeight =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;
      final outside = Offset(
        boxRect.center.dx,
        (boxRect.bottom + 40).clamp(0.0, screenHeight - 1),
      );
      expect(boxRect.contains(outside), isFalse);
      await tester.tapAt(outside);
      await tester.pump();
      expect(tf.focusNode!.hasFocus, isFalse);
    });

    testWidgets('Composer 内の余白やボタンをタップしてもフォーカスが外れない', (tester) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(buildShrinkWrappedApp(container));
      final input = find.byKey(const Key('composer.input'));
      await tester.tap(input);
      await tester.pump();
      final tf = tester.widget<TextField>(input);
      expect(tf.focusNode!.hasFocus, isTrue);

      // 本文が空なので送信は行われず、フォーカスだけを検証できる。
      await tester.tap(find.byKey(const Key('composer.send')));
      await tester.pump();
      expect(tf.focusNode!.hasFocus, isTrue);

      // ツールバー行のボタン間（展開ボタンと送信ボタンの間の余白）をタップする。
      final expandRect = tester.getRect(
        find.byKey(const Key('composer.expand')),
      );
      final sendRect = tester.getRect(find.byKey(const Key('composer.send')));
      expect(sendRect.left, greaterThan(expandRect.right));
      final gapPoint = Offset(
        (expandRect.right + sendRect.left) / 2,
        sendRect.center.dy,
      );
      await tester.tapAt(gapPoint);
      await tester.pump();
      expect(tf.focusNode!.hasFocus, isTrue);
    });
  });

  group('背景色と外側余白', () {
    testWidgets('ライトテーマおよびダークテーマで入力枠の背景色が palette.card になる', (tester) async {
      for (final palette in [
        AppBuiltinThemes.purple.light,
        AppBuiltinThemes.purple.dark,
      ]) {
        final container = ProviderContainer();
        addTearDown(container.dispose);

        await tester.pumpWidget(
          buildComposerApp(container, room, palette: palette),
        );
        await tester.pumpAndSettle();

        final box = tester.widget<Container>(
          find.byKey(const Key('composer.box')),
        );
        final decoration = box.decoration! as BoxDecoration;
        expect(decoration.color, palette.card);
        expect(decoration.color, isNot(palette.input));
        expect(decoration.border, Border.all(color: palette.border));
      }
    });

    testWidgets(
      'メインタイムライン・ボイスチャット・スレッドのすべてで外側余白が Composer.outerPadding に統一されている',
      (tester) async {
        const roomId = '!room:example.org';
        const rootId = r'$root1';
        final timeline = _MockTimeline();
        when(() => timeline.events).thenReturn(const []);
        when(() => timeline.room).thenReturn(room);
        when(() => timeline.canRequestHistory).thenReturn(false);
        when(() => timeline.aggregatedEvents).thenReturn(const {});
        when(() => timeline.getEventById(const EventId(rootId)))
            .thenAnswer((_) async => null);
        when(() => harness.client.getRoomById(const RoomId(roomId)))
            .thenReturn(room);
        when(() => room.membership).thenReturn(Membership.join);
        when(() => room.topic).thenReturn('');
        when(() => room.getState(any())).thenReturn(null);
        when(() => room.getState(any(), any())).thenReturn(null);

        Future<void> expectOuterPadding(Widget child) async {
          final container = ProviderContainer(
            overrides: [
              clientProvider.overrideWithValue(harness.client),
              syncTickProvider.overrideWith((ref) => const Stream<int>.empty()),
              timelineProvider(roomId).overrideWith(
                () => _FixedTimelineNotifier(
                  roomId,
                  TimelineData(timeline: timeline, version: 1),
                ),
              ),
              threadHistoryProvider((roomId: roomId, rootId: rootId))
                  .overrideWith((ref) async => const []),
            ],
          );
          addTearDown(container.dispose);

          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MaterialApp(
                theme: buildAppTheme(AppBuiltinThemes.purple.dark),
                locale: const Locale('ja'),
                localizationsDelegates: AppLocalizations.localizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: Scaffold(body: child),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final padding = tester.widget<Padding>(
            find
                .ancestor(
                  of: find.byType(Composer),
                  matching: find.byType(Padding),
                )
                .first,
          );
          expect(padding.padding, Composer.outerPadding);
          expect(padding.padding, const EdgeInsets.all(10));

          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
        }

        await expectOuterPadding(const ChatView(roomId: roomId));
        await expectOuterPadding(
          const ChatView(roomId: roomId, sidePane: true),
        );
        await expectOuterPadding(
          const ThreadPanel(roomId: roomId, rootId: rootId),
        );
      },
    );
  });

  group('カスタム絵文字の送信', () {
    EmojiCatalog customCatalog() => EmojiCatalog([
      EmojiPack(
        id: 'room-pack',
        slug: 'room',
        displayName: 'Room Pack',
        images: [
          EmojiImage(
            shortcode: 'wave',
            mxc: Uri.parse('mxc://example.org/wave'),
            packId: 'room-pack',
            packDisplayName: 'Room Pack',
            body: 'waving hand',
          ),
        ],
      ),
    ]);

    testWidgets('stable 画像パックのカスタム絵文字は formatted_body 付き sendEvent で送信される', (
      tester,
    ) async {
      final replyEvent = mockEvent(r'$reply1', '元のメッセージ');
      when(() => replyEvent.senderId)
          .thenReturn(const UserId('@alice:example.org'));
      when(
        () => room.sendEvent(
          any(),
          inReplyTo: any(named: 'inReplyTo'),
          editEventId: any(named: 'editEventId'),
          threadRootEventId: any(named: 'threadRootEventId'),
          threadLastEventId: any(named: 'threadLastEventId'),
        ),
      ).thenAnswer((_) async => const EventId(r'$sent'));

      final container = ProviderContainer(
        overrides: [
          emojiCatalogProvider('!room:example.org')
              .overrideWithValue(customCatalog()),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      container
          .read(composerTargetProvider('!room:example.org').notifier)
          .reply(replyEvent);
      await tester.pump();

      await tester.enterText(
        find.byKey(const Key('composer.input')),
        'こんにちは @bob:example.org :wave:',
      );
      await tester.tap(find.byKey(const Key('composer.send')));
      await tester.pumpAndSettle();

      verifyNever(
        () => room.sendTextEvent(
          any(),
          inReplyTo: any(named: 'inReplyTo'),
          editEventId: any(named: 'editEventId'),
          threadRootEventId: any(named: 'threadRootEventId'),
          threadLastEventId: any(named: 'threadLastEventId'),
        ),
      );
      final captured =
          verify(
                () => room.sendEvent(
                  captureAny(),
                  inReplyTo: any(named: 'inReplyTo'),
                  editEventId: any(named: 'editEventId'),
                  threadRootEventId: any(named: 'threadRootEventId'),
                  threadLastEventId: any(named: 'threadLastEventId'),
                ),
              ).captured.single
              as Map<String, dynamic>;
      expect(captured['msgtype'], MessageTypes.Text);
      expect(captured['body'], 'こんにちは @bob:example.org :wave:');
      expect(captured['format'], 'org.matrix.custom.html');
      final formatted = captured['formatted_body'] as String;
      expect(formatted, contains('data-mx-emoticon=""'));
      expect(formatted, contains('src="mxc://example.org/wave"'));
      expect(formatted, contains('alt=":wave:"'));
      expect(formatted, contains('title=":wave:"'));
      expect(formatted, contains('height="32"'));
      expect(formatted, contains('vertical-align="middle"'));
      expect(formatted, isNot(contains('<p>')));
      final mentions = captured['m.mentions'] as Map<String, dynamic>;
      expect(
        mentions['user_ids'],
        containsAll(['@bob:example.org', '@alice:example.org']),
      );
    });

    testWidgets('表示名メンションフラグメントもカスタム絵文字送信時に m.mentions へ解決される', (tester) async {
      final user = MockUser();
      when(() => user.id).thenReturn(const UserId('@alice:example.org'));
      when(() => user.mentionFragments).thenReturn({'@Alice'});
      when(() => room.getParticipants(any())).thenReturn([user]);
      when(
        () => room.sendEvent(
          any(),
          inReplyTo: any(named: 'inReplyTo'),
          editEventId: any(named: 'editEventId'),
          threadRootEventId: any(named: 'threadRootEventId'),
          threadLastEventId: any(named: 'threadLastEventId'),
        ),
      ).thenAnswer((_) async => const EventId(r'$sent'));

      final container = ProviderContainer(
        overrides: [
          emojiCatalogProvider('!room:example.org')
              .overrideWithValue(customCatalog()),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await tester.enterText(
        find.byKey(const Key('composer.input')),
        '@Alice :wave:',
      );
      await tester.tap(find.byKey(const Key('composer.send')));
      await tester.pumpAndSettle();

      final captured =
          verify(
                () => room.sendEvent(
                  captureAny(),
                  inReplyTo: any(named: 'inReplyTo'),
                  editEventId: any(named: 'editEventId'),
                  threadRootEventId: any(named: 'threadRootEventId'),
                  threadLastEventId: any(named: 'threadLastEventId'),
                ),
              ).captured.single
              as Map<String, dynamic>;
      final formatted = captured['formatted_body'] as String;
      expect(
        formatted,
        contains('<a href="https://matrix.to/#/@alice:example.org">@Alice</a>'),
      );
      final mentions = captured['m.mentions'] as Map<String, dynamic>;
      expect(mentions['user_ids'], contains('@alice:example.org'));
    });

    testWidgets('通常テキストや /me コマンドは sendTextEvent のまま送信される', (tester) async {
      when(
        () => room.sendTextEvent(
          any(),
          inReplyTo: any(named: 'inReplyTo'),
          editEventId: any(named: 'editEventId'),
          threadRootEventId: any(named: 'threadRootEventId'),
          threadLastEventId: any(named: 'threadLastEventId'),
        ),
      ).thenAnswer((_) async => const EventId(r'$sent'));

      final container = ProviderContainer(
        overrides: [
          emojiCatalogProvider('!room:example.org')
              .overrideWithValue(customCatalog()),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(buildApp(container));
      await tester.enterText(
        find.byKey(const Key('composer.input')),
        '通常のテキスト :unknown:',
      );
      await tester.tap(find.byKey(const Key('composer.send')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('composer.input')),
        '/me waves :wave:',
      );
      await tester.tap(find.byKey(const Key('composer.send')));
      await tester.pumpAndSettle();

      verify(
        () => room.sendTextEvent(
          '通常のテキスト :unknown:',
          inReplyTo: any(named: 'inReplyTo'),
          editEventId: any(named: 'editEventId'),
          threadRootEventId: any(named: 'threadRootEventId'),
          threadLastEventId: any(named: 'threadLastEventId'),
        ),
      ).called(1);
      verify(
        () => room.sendTextEvent(
          '/me waves :wave:',
          inReplyTo: any(named: 'inReplyTo'),
          editEventId: any(named: 'editEventId'),
          threadRootEventId: any(named: 'threadRootEventId'),
          threadLastEventId: any(named: 'threadLastEventId'),
        ),
      ).called(1);
      verifyNever(
        () => room.sendEvent(
          any(),
          inReplyTo: any(named: 'inReplyTo'),
          editEventId: any(named: 'editEventId'),
          threadRootEventId: any(named: 'threadRootEventId'),
          threadLastEventId: any(named: 'threadLastEventId'),
        ),
      );
    });
  });
}
