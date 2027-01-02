// 詳細入力画面モードの Widget テスト。

import 'dart:async';
import 'dart:convert';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/app/widgets/sardry_popup_menu.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/chat/chat_settings.dart';
import 'package:sardry/features/chat/composer.dart';
import 'package:sardry/features/chat/composer_state.dart';
import 'package:sardry/features/chat/composer_ui_state.dart';
import 'package:sardry/features/chat/custom_emoji_view.dart';
import 'package:sardry/features/chat/detailed_composer_toolbar.dart';
import 'package:sardry/features/chat/detailed_composer_view.dart';
import 'package:sardry/features/chat/emoji_packs.dart';
import 'package:sardry/features/chat/emoji_packs_provider.dart';
import 'package:sardry/features/chat/mention_list.dart';
import 'package:sardry/features/chat/mention_view.dart';
import 'package:sardry/features/chat/pending_attachment_list.dart';
import 'package:sardry/features/chat/pending_attachment_preview.dart';
import 'package:sardry/features/chat/pending_attachment_strip.dart';
import 'package:sardry/features/chat/room_link_view.dart';
import 'package:sardry/features/chat/target_bar.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'composer_attachment_test_helpers.dart';
import 'image_crop_test_images.dart';
import 'image_preview_test_helpers.dart';

void main() {
  setUpAll(registerComposerTestFallbacks);

  const roomKey = '!room:example.org';
  final l10n = lookupAppLocalizations(const Locale('ja'));
  Finder inDetailed(Finder matching) => find.descendant(
    of: find.byType(DetailedComposerView),
    matching: matching,
  );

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

  ProviderContainer createContainer({EmojiCatalog? emojiCatalog}) {
    final container = ProviderContainer(
      overrides: [
        emojiCatalogProvider(roomKey)
            .overrideWithValue(emojiCatalog ?? EmojiCatalog.empty),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  EmojiCatalog customEmojiCatalog() => EmojiCatalog([
    EmojiPack(
      id: 'pack',
      slug: 'my-pack',
      displayName: 'My Pack',
      images: [
        EmojiImage(
          shortcode: 'wave',
          mxc: Uri.parse('mxc://example.org/wave'),
          packId: 'pack',
          packDisplayName: 'My Pack',
          body: 'waving hand',
          width: 64,
          height: 32,
        ),
      ],
    ),
  ]);

  IconButton detailedIconButton(WidgetTester tester, String tooltip) {
    return tester.widget<IconButton>(
      inDetailed(
        find.byWidgetPredicate(
          (widget) => widget is IconButton && widget.tooltip == tooltip,
        ),
      ),
    );
  }

  testWidgets('詳細入力の開閉で本文・添付・返信先を共有し、確認後に破棄して閉じる', (tester) async {
    fakePicker.nextFiles = [
      FakePlatformFile(name: 'note.txt', bytes: Uint8List.fromList([1, 2])),
    ];
    final replyEvent = mockEvent(r'$reply1', '元のメッセージ');
    final container = createContainer();

    await tester.pumpWidget(buildApp(container));
    container.read(composerTargetProvider(roomKey).notifier).reply(replyEvent);
    await tester.pump();
    await tester.enterText(
      find.byKey(const Key('composer.input')),
      '通常モードの下書き',
    );
    await tester.tap(find.byTooltip(l10n.chatAttachFile));
    await waitForPump(
      tester,
      () => find.byType(PendingAttachmentTile).evaluate().isNotEmpty,
      reason: 'PendingAttachmentTile',
    );

    await openDetailed(tester);

    final normalTf = tester.widget<TextField>(
      find.byKey(const Key('composer.input')),
    );
    final detailedTf = tester.widget<TextField>(
      find.byKey(const Key('detailedComposer.input')),
    );
    expect(detailedTf.controller, same(normalTf.controller));
    expect(detailedTf.controller!.text, '通常モードの下書き');
    expect(detailedTf.focusNode!.hasFocus, isTrue);
    expect(normalTf.focusNode!.hasFocus, isFalse);
    expect(inDetailed(find.byType(TargetBar)), findsOneWidget);
    expect(find.byType(PendingAttachmentList), findsOneWidget);
    expect(find.byKey(const Key('detailedComposer.close')), findsOneWidget);
    expect(find.byKey(const Key('detailedComposer.send')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('detailedComposer.input')),
      '詳細モードで編集',
    );
    await tester.pump();
    expect(normalTf.controller!.text, '詳細モードで編集');

    await tester.tap(find.byKey(const Key('detailedComposer.close')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);

    await tester.tap(find.text(l10n.commonCancel));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('detailedComposer.input')), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    final afterCancelTf = tester.widget<TextField>(
      find.byKey(const Key('detailedComposer.input')),
    );
    expect(afterCancelTf.controller!.text, '詳細モードで編集');
    expect(afterCancelTf.focusNode!.hasFocus, isTrue);
    expect(find.byType(PendingAttachmentList), findsOneWidget);
    expect(container.read(composerTargetProvider(roomKey)).replyTo, replyEvent);

    await tester.tap(find.byKey(const Key('detailedComposer.close')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.chatDetailedComposerDiscardConfirmAction));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('detailedComposer.input')), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
    final normalAfter = tester.widget<TextField>(
      find.byKey(const Key('composer.input')),
    );
    expect(normalAfter.controller!.text, isEmpty);
    expect(normalAfter.focusNode!.hasFocus, isTrue);
    expect(container.read(composerUiProvider(roomKey)).pending, isEmpty);
    expect(container.read(composerTargetProvider(roomKey)).isEmpty, isTrue);
  });

  testWidgets('入力が空なら確認ダイアログを出さず即座に詳細入力を閉じる', (tester) async {
    final container = createContainer();
    await tester.pumpWidget(buildApp(container));
    await openDetailed(tester);
    expect(find.byType(DetailedComposerView), findsOneWidget);

    await tester.tap(find.byKey(const Key('detailedComposer.close')));
    await tester.pump();
    expect(find.byType(AlertDialog), findsNothing);
    await tester.pumpAndSettle();
    expect(find.byType(DetailedComposerView), findsNothing);
  });

  testWidgets('本文・添付・返信のいずれかがあれば閉じる前に確認ダイアログを表示する', (tester) async {
    Future<void> expectConfirmOnClose(
      Future<void> Function(ProviderContainer container) prepare,
      void Function() expectDraftRetained,
    ) async {
      final container = createContainer();
      await tester.pumpWidget(buildApp(container));
      await prepare(container);
      await tester.pump();
      await openDetailed(tester);

      await tester.tap(find.byKey(const Key('detailedComposer.close')));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);

      await tester.tap(find.text(l10n.commonCancel));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(DetailedComposerView), findsOneWidget);
      expectDraftRetained();

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }

    await expectConfirmOnClose(
      (_) async {
        await tester.enterText(find.byKey(const Key('composer.input')), '本文');
      },
      () => expect(
        tester
            .widget<TextField>(find.byKey(const Key('detailedComposer.input')))
            .controller!
            .text,
        '本文',
      ),
    );

    await expectConfirmOnClose((_) async {
      fakePicker.nextFiles = [
        FakePlatformFile(name: 'note.txt', bytes: Uint8List.fromList([1])),
      ];
      await tester.tap(find.byTooltip(l10n.chatAttachFile));
      await waitForPump(
        tester,
        () => find.byType(PendingAttachmentTile).evaluate().isNotEmpty,
        reason: 'PendingAttachmentTile',
      );
    }, () => expect(find.byType(PendingAttachmentList), findsOneWidget));

    await expectConfirmOnClose((container) async {
      container
          .read(composerTargetProvider(roomKey).notifier)
          .reply(mockEvent(r'$reply1', '元のメッセージ'));
    }, () => expect(inDetailed(find.byType(TargetBar)), findsOneWidget));
  });

  testWidgets('投稿不可ルームでは展開ボタンが無効で詳細入力画面を開けない', (tester) async {
    when(() => room.canSendDefaultMessages).thenReturn(false);
    final container = createContainer();

    await tester.pumpWidget(buildApp(container));
    final expand = find.byKey(const Key('composer.expand'));
    expect(tester.widget<IconButton>(expand).onPressed, isNull);

    await tester.tap(expand);
    await tester.pumpAndSettle();
    expect(find.byType(DetailedComposerView), findsNothing);
  });

  testWidgets('詳細入力画面を開いたまま背面 Composer が破棄されると詳細画面が安全に閉じる', (tester) async {
    final container = createContainer();
    await tester.pumpWidget(
      buildComposerApp(
        container,
        room,
        composerKey: const ValueKey('composer-before'),
      ),
    );
    await openDetailed(tester);
    expect(find.byType(DetailedComposerView), findsOneWidget);

    await tester.pumpWidget(
      buildComposerApp(
        container,
        room,
        composerKey: const ValueKey('composer-after'),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(DetailedComposerView), findsNothing);

    // 破棄確認ダイアログを開いた状態でも、背面 Composer の破棄と一緒に
    // ダイアログと詳細画面が残らず閉じる。
    await openDetailed(tester);
    await tester.enterText(
      find.byKey(const Key('detailedComposer.input')),
      '破棄されない下書き',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('detailedComposer.close')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);

    await tester.pumpWidget(
      buildComposerApp(
        container,
        room,
        composerKey: const ValueKey('composer-after-dialog'),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(DetailedComposerView), findsNothing);

    // サブルート上から詳細画面と確認ダイアログを開いたまま背面 Composer が
    // 破棄されても、詳細画面とダイアログだけ閉じてサブルートは残る。
    final showSubComposer = ValueNotifier<bool>(true);
    addTearDown(showSubComposer.dispose);
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: Column(
            children: [
              const Text('sub-route-anchor'),
              ValueListenableBuilder<bool>(
                valueListenable: showSubComposer,
                builder: (_, visible, _) =>
                    visible ? Composer(room: room) : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('sub-route-anchor'), findsOneWidget);

    await tester.tap(find.byKey(const Key('composer.expand')).last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('detailedComposer.input')),
      'サブルートの下書き',
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('detailedComposer.close')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);

    showSubComposer.value = false;
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(DetailedComposerView), findsNothing);
    expect(find.text('sub-route-anchor'), findsOneWidget);
  });

  testWidgets('上部右側の送信ボタンは送信中に無効化され、送信成功で詳細入力が自動で閉じる', (tester) async {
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

    final container = createContainer();
    await tester.pumpWidget(buildApp(container));
    await openDetailed(tester);

    final sendFinder = find.byKey(const Key('detailedComposer.send'));
    final sendRect = tester.getRect(sendFinder);
    final inputRect = tester.getRect(
      find.byKey(const Key('detailedComposer.input')),
    );
    final viewRect = tester.getRect(find.byType(DetailedComposerView));
    expect(sendRect.top, lessThan(inputRect.top));
    expect(sendRect.center.dx, greaterThan(viewRect.center.dx));

    await tester.enterText(
      find.byKey(const Key('detailedComposer.input')),
      '送信成功する本文',
    );
    await tester.tap(sendFinder);
    await tester.pump();

    expect(tester.widget<FilledButton>(sendFinder).onPressed, isNull);
    expect(
      tester
          .widget<IconButton>(find.byKey(const Key('detailedComposer.close')))
          .onPressed,
      isNull,
    );
    expect(detailedIconButton(tester, l10n.chatAttachFile).onPressed, isNull);
    expect(detailedIconButton(tester, l10n.chatEmoji).onPressed, isNull);
    expect(
      detailedIconButton(tester, l10n.chatInsertMention).onPressed,
      isNull,
    );
    expect(find.byType(AlertDialog), findsNothing);

    final inputFinder = find.byKey(const Key('detailedComposer.input'));
    final inputTf = tester.widget<TextField>(inputFinder);
    inputTf.focusNode!.requestFocus();
    await tester.pump();
    expect(inputTf.focusNode!.hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(inputFinder, findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(inputFinder, findsOneWidget);

    completer.complete(const EventId(r'$sent'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('detailedComposer.input')), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
    verify(
      () => room.sendTextEvent(
        '送信成功する本文',
        inReplyTo: any(named: 'inReplyTo'),
        editEventId: any(named: 'editEventId'),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).called(1);
  });

  testWidgets('編集時は保存ボタンになり、送信失敗時は詳細入力を閉じず本文・添付・編集対象を復元する', (tester) async {
    final editEvent = mockEvent(r'$edit1', '編集前の本文');
    fakePicker.nextFiles = [
      FakePlatformFile(name: 'draft.txt', bytes: Uint8List.fromList([1])),
    ];
    when(
      () => room.sendFileEvent(
        any(),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).thenThrow(Exception('upload failed'));

    final container = createContainer();
    await tester.pumpWidget(buildApp(container));
    container.read(composerTargetProvider(roomKey).notifier).edit(editEvent);
    await tester.pump();
    await tester.tap(find.byTooltip(l10n.chatAttachFile));
    await waitForPump(
      tester,
      () => find.byType(PendingAttachmentTile).evaluate().isNotEmpty,
      reason: 'PendingAttachmentTile',
    );
    await tester.enterText(find.byKey(const Key('composer.input')), '編集後の下書き');

    await openDetailed(tester);
    final sendFinder = find.byKey(const Key('detailedComposer.send'));
    expect(inDetailed(find.text(l10n.commonSave)), findsOneWidget);

    await tester.tap(sendFinder);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('detailedComposer.input')), findsOneWidget);
    final detailedTf = tester.widget<TextField>(
      find.byKey(const Key('detailedComposer.input')),
    );
    expect(detailedTf.controller!.text, '編集後の下書き');
    expect(detailedTf.focusNode!.hasFocus, isTrue);
    expect(find.byType(PendingAttachmentList), findsOneWidget);
    expect(
      container.read(composerUiProvider(roomKey)).pending.single.name,
      'draft.txt',
    );
    expect(container.read(composerTargetProvider(roomKey)).editing, editEvent);
    expect(inDetailed(find.text(l10n.commonSave)), findsOneWidget);
  });

  testWidgets('添付を長押しドラッグで並び替えた順のまま送信される', (tester) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    fakePicker.nextFiles = [
      FakePlatformFile(name: 'first.txt', bytes: Uint8List.fromList([1])),
      FakePlatformFile(name: 'second.txt', bytes: Uint8List.fromList([2])),
      FakePlatformFile(name: 'third.txt', bytes: Uint8List.fromList([3])),
    ];
    final sentNames = <String>[];
    when(
      () => room.sendFileEvent(
        any(),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).thenAnswer((invocation) async {
      final file = invocation.positionalArguments.first as MatrixFile;
      sentNames.add(file.name);
      return EventId('$file${sentNames.length}');
    });

    final container = createContainer();
    await tester.pumpWidget(buildApp(container));
    await tester.tap(find.byTooltip(l10n.chatAttachFile));
    await waitForPump(
      tester,
      () => find.byType(PendingAttachmentTile).evaluate().length == 3,
      reason: 'PendingAttachmentTile x3',
    );

    await openDetailed(tester);
    expect(find.byType(PendingAttachmentList), findsOneWidget);

    // 先頭の行を長押しして 3 行目の下までドラッグし、末尾へ移動する。
    final start = tester.getCenter(find.text('first.txt'));
    final end = tester.getCenter(find.text('third.txt')) + const Offset(0, 30);
    final gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 600));
    for (var i = 1; i <= 5; i++) {
      await gesture.moveTo(Offset.lerp(start, end, i / 5)!);
      await tester.pump(const Duration(milliseconds: 50));
    }
    await gesture.up();
    await tester.pumpAndSettle();

    expect(
      container.read(composerUiProvider(roomKey)).pending.map((f) => f.name),
      ['second.txt', 'third.txt', 'first.txt'],
    );

    await tester.tap(find.byKey(const Key('detailedComposer.send')));
    await tester.pumpAndSettle();

    expect(sentNames, ['second.txt', 'third.txt', 'first.txt']);
    expect(find.byKey(const Key('detailedComposer.input')), findsNothing);
  });

  testWidgets('モバイルでは全画面、デスクトップでは中央モーダルで表示される', (tester) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = createContainer();
    await tester.pumpWidget(buildApp(container));
    await openDetailed(tester);

    final mobileScaffold = inDetailed(find.byType(Scaffold));
    expect(mobileScaffold, findsOneWidget);
    expect(inDetailed(find.byType(SafeArea)), findsOneWidget);
    expect(find.byKey(const Key('detailedComposer.modal')), findsNothing);
    expect(tester.getRect(mobileScaffold), Offset.zero & const Size(800, 900));

    tester.view.physicalSize = const Size(1200, 900);
    await tester.pumpAndSettle();

    final modalFinder = find.byKey(const Key('detailedComposer.modal'));
    expect(modalFinder, findsOneWidget);
    final modalRect = tester.getRect(modalFinder);
    const screenRect = Rect.fromLTWH(0, 0, 1200, 900);
    expect(screenRect.contains(modalRect.topLeft), isTrue);
    expect(screenRect.contains(modalRect.bottomRight), isTrue);
    expect(modalRect.width, lessThanOrEqualTo(720));
    expect(modalRect.height, lessThan(screenRect.height));
  });

  testWidgets('デスクトップでパネル外をタップすると詳細入力のフォーカスが外れる', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = createContainer();
    await tester.pumpWidget(buildApp(container));
    await openDetailed(tester);

    final input = find.byKey(const Key('detailedComposer.input'));
    final tf = tester.widget<TextField>(input);
    expect(tf.focusNode!.hasFocus, isTrue);

    // モーダルパネル外の背景をタップする。
    await tester.tapAt(const Offset(10, 10));
    await tester.pump();
    expect(tf.focusNode!.hasFocus, isFalse);
  });

  testWidgets('詳細入力のパネル内の余白をタップしてもフォーカスが外れない', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = createContainer();
    await tester.pumpWidget(buildApp(container));
    await openDetailed(tester);

    final input = find.byKey(const Key('detailedComposer.input'));
    final tf = tester.widget<TextField>(input);
    expect(tf.focusNode!.hasFocus, isTrue);

    // 左側のボタンと右端の「…」ボタンの間の余白をタップする。
    final toolbarFinder = inDetailed(find.byType(DetailedComposerToolbar));
    final toolbarRect = tester.getRect(toolbarFinder);
    final buttons = find.descendant(
      of: toolbarFinder,
      matching: find.byType(IconButton),
    );
    final lastLeftButtonRect = tester.getRect(buttons.at(2));
    final moreActionsRect = tester.getRect(buttons.last);
    final paddingPoint = toolbarRect.center;
    expect(paddingPoint.dx, greaterThan(lastLeftButtonRect.right));
    expect(paddingPoint.dx, lessThan(moreActionsRect.left));

    await tester.tapAt(paddingPoint);
    await tester.pump();
    expect(tf.focusNode!.hasFocus, isTrue);
  });

  testWidgets('詳細入力にのみ Markdown プレビューが既定で表示され、通常入力には表示されない', (tester) async {
    final container = createContainer();
    await tester.pumpWidget(buildApp(container));

    expect(find.byKey(const Key('detailedComposer.preview')), findsNothing);

    await openDetailed(tester);

    expect(
      inDetailed(find.byKey(const Key('detailedComposer.preview'))),
      findsOneWidget,
    );
    expect(
      inDetailed(find.text(l10n.chatDetailedComposerPreviewEmpty)),
      findsOneWidget,
    );
  });

  testWidgets('詳細入力のプレビューは空・空白のみで案内を表示し、入力に合わせて Markdown をライブ更新する', (
    tester,
  ) async {
    final container = createContainer();
    await tester.pumpWidget(buildApp(container));
    await openDetailed(tester);

    final preview = inDetailed(
      find.byKey(const Key('detailedComposer.preview')),
    );
    final input = find.byKey(const Key('detailedComposer.input'));

    expect(
      find.descendant(
        of: preview,
        matching: find.text(l10n.chatDetailedComposerPreviewEmpty),
      ),
      findsOneWidget,
    );

    await tester.enterText(input, '  \n  ');
    await tester.pump();
    expect(
      find.descendant(
        of: preview,
        matching: find.text(l10n.chatDetailedComposerPreviewEmpty),
      ),
      findsOneWidget,
    );

    await tester.enterText(input, '# 見出し');
    await tester.pump();
    expect(
      find.descendant(
        of: preview,
        matching: find.text('見出し', findRichText: true),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: preview,
        matching: find.text('# 見出し', findRichText: true),
      ),
      findsNothing,
    );

    await tester.enterText(input, '**太字**');
    await tester.pump();
    expect(
      find.descendant(
        of: preview,
        matching: find.text('太字', findRichText: true),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: preview,
        matching: find.text('見出し', findRichText: true),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: preview,
        matching: find.text(l10n.chatDetailedComposerPreviewEmpty),
      ),
      findsNothing,
    );
  });

  testWidgets('詳細入力のプレビューは前後の空白を除いた本文を描画する', (tester) async {
    final container = createContainer();
    await tester.pumpWidget(buildApp(container));
    await openDetailed(tester);

    final preview = inDetailed(
      find.byKey(const Key('detailedComposer.preview')),
    );
    final input = find.byKey(const Key('detailedComposer.input'));

    // 先頭 4 スペースは Markdown のコードブロックになるが、送信時と同じく
    // trim してから描画するためコードブロックにならない。
    await tester.enterText(input, '    indented\n\n');
    await tester.pump();

    final body = tester.widget<MarkdownBody>(
      find.descendant(of: preview, matching: find.byType(MarkdownBody)),
    );
    expect(body.data, 'indented');
    expect(
      find.descendant(
        of: preview,
        matching: find.text('indented', findRichText: true),
      ),
      findsOneWidget,
    );

    await tester.enterText(input, '  trailing  \n');
    await tester.pump();
    final bodyAfter = tester.widget<MarkdownBody>(
      find.descendant(of: preview, matching: find.byType(MarkdownBody)),
    );
    expect(bodyAfter.data, 'trailing');
  });

  testWidgets('詳細入力のプレビューはメンションとラベル付きルームリンクをピルで描画する', (tester) async {
    final alice = MockUser();
    when(() => alice.id).thenReturn(const UserId('@alice:example.org'));
    when(() => alice.displayName).thenReturn('Alice');
    when(() => alice.calcDisplayname()).thenReturn('Alice');
    when(() => alice.avatarUrl).thenReturn(null);
    when(
      () => room.unsafeGetUserFromMemoryOrFallback(
        const UserId('@alice:example.org'),
      ),
    ).thenReturn(alice);

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(harness.client),
        syncTickProvider.overrideWithValue(const AsyncData(0)),
        emojiCatalogProvider(roomKey).overrideWithValue(EmojiCatalog.empty),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(buildApp(container));
    await openDetailed(tester);

    await tester.enterText(
      find.byKey(const Key('detailedComposer.input')),
      '@alice:example.org @room [開発](https://matrix.to/#/!other:example.org)',
    );
    await tester.pump();

    final preview = inDetailed(
      find.byKey(const Key('detailedComposer.preview')),
    );
    final mentionPills = tester
        .widgetList<MentionPill>(
          find.descendant(of: preview, matching: find.byType(MentionPill)),
        )
        .toList();
    expect(mentionPills, hasLength(2));
    expect(mentionPills[0].label, '@Alice');
    expect(mentionPills[0].highlight, isFalse);
    expect(mentionPills[1].label, '@room');
    expect(mentionPills[1].highlight, isTrue);
    expect(
      find.descendant(
        of: preview,
        matching: find.textContaining('@alice:example.org', findRichText: true),
      ),
      findsNothing,
    );

    final roomPills = tester
        .widgetList<RoomLinkPill>(
          find.descendant(of: preview, matching: find.byType(RoomLinkPill)),
        )
        .toList();
    expect(roomPills, hasLength(1));
    expect(roomPills.single.target, '!other:example.org');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('詳細入力のプレビューは句読点付きメンションとパーセントエンコードリンクもピルで描画する', (tester) async {
    final alice = MockUser();
    when(() => alice.id).thenReturn(const UserId('@alice:example.org'));
    when(() => alice.displayName).thenReturn('Alice');
    when(() => alice.calcDisplayname()).thenReturn('Alice');
    when(() => alice.avatarUrl).thenReturn(null);
    when(
      () => room.unsafeGetUserFromMemoryOrFallback(
        const UserId('@alice:example.org'),
      ),
    ).thenReturn(alice);

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(harness.client),
        syncTickProvider.overrideWithValue(const AsyncData(0)),
        emojiCatalogProvider(roomKey).overrideWithValue(EmojiCatalog.empty),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(buildApp(container));
    await openDetailed(tester);

    final input = find.byKey(const Key('detailedComposer.input'));
    final preview = inDetailed(
      find.byKey(const Key('detailedComposer.preview')),
    );

    await tester.enterText(input, '@alice:example.org, 確認');
    await tester.pump();
    var mentionPills = tester
        .widgetList<MentionPill>(
          find.descendant(of: preview, matching: find.byType(MentionPill)),
        )
        .toList();
    expect(mentionPills, hasLength(1));
    expect(mentionPills.single.label, '@Alice');

    await tester.enterText(input, '@alice:example.orgさん、確認');
    await tester.pump();
    mentionPills = tester
        .widgetList<MentionPill>(
          find.descendant(of: preview, matching: find.byType(MentionPill)),
        )
        .toList();
    expect(mentionPills, hasLength(1));
    expect(mentionPills.single.label, '@Alice');

    await tester.enterText(
      input,
      '[Alice](https://matrix.to/#/%40alice%3Aexample.org)',
    );
    await tester.pump();
    mentionPills = tester
        .widgetList<MentionPill>(
          find.descendant(of: preview, matching: find.byType(MentionPill)),
        )
        .toList();
    expect(mentionPills, hasLength(1));
    expect(mentionPills.single.label, '@Alice');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('詳細入力の右下の「…」からプレビューを切り替えられ、入力とプレビューが更新される', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = createContainer();
    await tester.pumpWidget(buildApp(container));
    await openDetailed(tester);

    final moreActions = find.byKey(const Key('detailedComposer.moreActions'));
    expect(inDetailed(moreActions), findsOneWidget);
    final toolbarRect = tester.getRect(
      inDetailed(find.byType(DetailedComposerToolbar)),
    );
    final boxRect = tester.getRect(
      find.byKey(const Key('detailedComposer.box')),
    );
    final moreRect = tester.getRect(moreActions);
    expect(moreRect.center.dx, greaterThan(toolbarRect.center.dx));
    expect(moreRect.right, closeTo(toolbarRect.right, 1));
    expect(moreRect.center.dy, greaterThan(boxRect.bottom));

    final preview = inDetailed(
      find.byKey(const Key('detailedComposer.preview')),
    );
    final box = find.byKey(const Key('detailedComposer.box'));
    expect(preview, findsOneWidget);
    expect(find.descendant(of: box, matching: preview), findsNothing);
    final onBoxRect = tester.getRect(box);
    final onPreviewRect = tester.getRect(preview);
    expect(onPreviewRect.top, greaterThanOrEqualTo(onBoxRect.bottom));
    // プレビュー表示中は入力枠とプレビューがほぼ 1:1 で分割される。
    expect(onBoxRect.height, closeTo(onPreviewRect.height, 1));

    await tester.tap(moreActions);
    await tester.pumpAndSettle();
    final previewToggle = find.byKey(
      const Key('detailedComposer.previewToggle'),
    );
    SardryMenuToggleSwitch previewSwitch() =>
        tester.widget<SardryMenuToggleSwitch>(
          find.descendant(
            of: previewToggle,
            matching: find.byType(SardryMenuToggleSwitch),
          ),
        );
    expect(
      tester.widget<SardryPopupMenuToggleItem<Object?>>(previewToggle).icon,
      Icons.visibility_outlined,
    );
    expect(previewSwitch().value, isTrue);

    await tester.tap(previewToggle);
    await tester.pumpAndSettle();
    expect(preview, findsNothing);
    expect(
      (container.read(chatSettingsProvider).value ?? const ChatSettings())
          .showDetailedComposerPreview,
      isFalse,
    );
    // トグル後もメニューは開いたままで、表示が切り替わる。
    expect(previewToggle, findsOneWidget);
    expect(previewSwitch().value, isFalse);

    // プレビューを隠すと入力枠がプレビューの領域まで広がる。
    final offBoxRect = tester.getRect(box);
    expect(offBoxRect.top, closeTo(onBoxRect.top, 1));
    expect(offBoxRect.bottom, greaterThan(onBoxRect.bottom));
    expect(offBoxRect.bottom, closeTo(onPreviewRect.bottom, 1));

    await dismissMenu(tester);
    final input = find.byKey(const Key('detailedComposer.input'));
    expect(tester.widget<TextField>(input).focusNode!.hasFocus, isTrue);
    await tester.enterText(input, '# プレビューなしでも入力できる');
    await tester.pump();
    expect(
      tester.widget<TextField>(input).controller!.text,
      '# プレビューなしでも入力できる',
    );

    await tester.tap(moreActions);
    await tester.pumpAndSettle();
    expect(previewSwitch().value, isFalse);
    await tester.tap(previewToggle);
    await tester.pumpAndSettle();
    expect(preview, findsOneWidget);
    expect(previewToggle, findsOneWidget);
    expect(previewSwitch().value, isTrue);
    expect(find.descendant(of: box, matching: preview), findsNothing);
    final restoredBoxRect = tester.getRect(box);
    final restoredPreviewRect = tester.getRect(preview);
    expect(restoredBoxRect.bottom, closeTo(onBoxRect.bottom, 1));
    expect(
      restoredPreviewRect.top,
      greaterThanOrEqualTo(restoredBoxRect.bottom),
    );
    expect(
      find.descendant(
        of: preview,
        matching: find.text('プレビューなしでも入力できる', findRichText: true),
      ),
      findsOneWidget,
    );

    await dismissMenu(tester);
    await tester.enterText(input, '**ライブ更新**');
    await tester.pump();
    expect(
      find.descendant(
        of: preview,
        matching: find.text('ライブ更新', findRichText: true),
      ),
      findsOneWidget,
    );
  });

  testWidgets('「…」からプレビューを開いたまま連続切替でき、閉じると入力欄へフォーカスが戻る', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = createContainer();
    await tester.pumpWidget(buildApp(container));
    await openDetailed(tester);

    final input = find.byKey(const Key('detailedComposer.input'));
    final preview = inDetailed(
      find.byKey(const Key('detailedComposer.preview')),
    );
    final moreActions = find.byKey(const Key('detailedComposer.moreActions'));
    final toggle = find.byKey(const Key('detailedComposer.previewToggle'));
    expect(tester.widget<TextField>(input).focusNode!.hasFocus, isTrue);
    expect(preview, findsOneWidget);

    await tester.tap(moreActions);
    await tester.pumpAndSettle();
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(preview, findsNothing);
    expect(toggle, findsOneWidget);

    // メニューを開いたまま再トグルできる。
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(preview, findsOneWidget);
    expect(toggle, findsOneWidget);

    // メニューを閉じると入力欄へフォーカスが戻る。
    await dismissMenu(tester);
    expect(tester.widget<TextField>(input).focusNode!.hasFocus, isTrue);
    await tester.enterText(input, 'フォーカス復帰テスト');
    await tester.pump();
    expect(tester.widget<TextField>(input).controller!.text, 'フォーカス復帰テスト');

    // 入力欄を空にすれば確認なしで詳細画面を閉じられる。
    await tester.enterText(input, '');
    await tester.pump();
    await tester.tap(find.byKey(const Key('detailedComposer.close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('detailedComposer.input')), findsNothing);
  });

  testWidgets('詳細入力のプレビュー設定は閉じて再度開いても保持される', (tester) async {
    final container = createContainer();
    await tester.pumpWidget(buildApp(container));
    await openDetailed(tester);

    final moreActions = find.byKey(const Key('detailedComposer.moreActions'));
    final preview = inDetailed(
      find.byKey(const Key('detailedComposer.preview')),
    );
    expect(preview, findsOneWidget);

    await tester.tap(moreActions);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('detailedComposer.previewToggle')));
    await tester.pumpAndSettle();
    expect(preview, findsNothing);
    await dismissMenu(tester);

    final prefs = await SharedPreferences.getInstance();
    final stored = jsonDecode(
      prefs.getString('chat_settings.v1')!,
    ) as Map<String, Object?>;
    expect(stored['showDetailedComposerPreview'], isFalse);

    await tester.tap(find.byKey(const Key('detailedComposer.close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('detailedComposer.input')), findsNothing);

    await openDetailed(tester);
    expect(preview, findsNothing);

    await tester.tap(moreActions);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('detailedComposer.previewToggle')));
    await tester.pumpAndSettle();
    expect(preview, findsOneWidget);
    await dismissMenu(tester);
  });

  testWidgets('送信中でも詳細入力の「…」からプレビューを切り替えられる', (tester) async {
    final container = createContainer();
    await tester.pumpWidget(buildApp(container));
    await openDetailed(tester);

    final input = find.byKey(const Key('detailedComposer.input'));
    expect(tester.widget<TextField>(input).focusNode!.hasFocus, isTrue);

    container.read(composerUiProvider(roomKey).notifier).beginSend();
    await tester.pump();

    final preview = inDetailed(
      find.byKey(const Key('detailedComposer.preview')),
    );
    expect(preview, findsOneWidget);

    await tester.tap(find.byKey(const Key('detailedComposer.moreActions')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('detailedComposer.previewToggle')));
    await tester.pumpAndSettle();
    expect(preview, findsNothing);
    await dismissMenu(tester);
    expect(tester.widget<TextField>(input).focusNode!.hasFocus, isTrue);

    container.read(composerUiProvider(roomKey).notifier).finishSend();
    await tester.pump();
  });

  testWidgets('詳細入力のプレビューをタップしても入力欄のフォーカスが外れない', (tester) async {
    final container = createContainer();
    await tester.pumpWidget(buildApp(container));
    await openDetailed(tester);

    final input = find.byKey(const Key('detailedComposer.input'));
    final tf = tester.widget<TextField>(input);
    expect(tf.focusNode!.hasFocus, isTrue);

    await tester.enterText(input, 'プレビューをタップする本文');
    await tester.pump();

    final preview = inDetailed(
      find.byKey(const Key('detailedComposer.preview')),
    );
    expect(preview, findsOneWidget);
    await tester.tapAt(tester.getCenter(preview));
    await tester.pump();
    expect(tf.focusNode!.hasFocus, isTrue);
  });

  testWidgets('詳細入力のプレビューを長押しして選択しても入力欄のフォーカスが外れない', (tester) async {
    final container = createContainer();
    await tester.pumpWidget(buildApp(container));
    await openDetailed(tester);

    final input = find.byKey(const Key('detailedComposer.input'));
    final tf = tester.widget<TextField>(input);
    await tester.enterText(input, 'プレビューで選択する本文');
    await tester.pump();
    expect(tf.focusNode!.hasFocus, isTrue);

    final preview = inDetailed(
      find.byKey(const Key('detailedComposer.preview')),
    );
    final text = find.descendant(
      of: preview,
      matching: find.text('プレビューで選択する本文', findRichText: true),
    );
    expect(text, findsOneWidget);

    await tester.longPress(text);
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(tf.focusNode!.hasFocus, isTrue);
    final selectionArea = tester.widget<SelectionArea>(
      inDetailed(find.byType(SelectionArea)),
    );
    expect(selectionArea.focusNode?.canRequestFocus, isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('詳細入力のプレビューをマウスでドラッグ選択しても入力欄のフォーカスが外れない', (tester) async {
    final container = createContainer();
    await tester.pumpWidget(buildApp(container));
    await openDetailed(tester);

    final input = find.byKey(const Key('detailedComposer.input'));
    final tf = tester.widget<TextField>(input);
    await tester.enterText(input, 'マウスで選択する本文');
    await tester.pump();
    expect(tf.focusNode!.hasFocus, isTrue);

    final preview = inDetailed(
      find.byKey(const Key('detailedComposer.preview')),
    );
    final text = find.descendant(
      of: preview,
      matching: find.text('マウスで選択する本文', findRichText: true),
    );
    expect(text, findsOneWidget);

    final start = tester.getTopLeft(text) + const Offset(4, 8);
    final gesture = await tester.startGesture(
      start,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    await gesture.moveBy(const Offset(100, 0));
    await tester.pump();
    await gesture.up();
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(tf.focusNode!.hasFocus, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('詳細入力のプレビューにカスタム絵文字カタログが反映される', (tester) async {
    when(() => harness.client.homeserver)
        .thenReturn(Uri.parse('https://example.org'));
    when(() => harness.client.accessToken).thenReturn('token');
    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(harness.client),
        emojiCatalogProvider(roomKey).overrideWithValue(customEmojiCatalog()),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(buildApp(container));
    await openDetailed(tester);

    await tester.enterText(
      find.byKey(const Key('detailedComposer.input')),
      ':wave:',
    );
    await tester.pump();

    final preview = inDetailed(
      find.byKey(const Key('detailedComposer.preview')),
    );
    expect(
      find.descendant(of: preview, matching: find.byType(CustomEmoteImage)),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('高さが短い画面に添付を表示してもプレビューでオーバーフローしない', (tester) async {
    tester.view.physicalSize = const Size(800, 360);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = createContainer();
    await tester.pumpWidget(buildApp(container));
    container.read(composerUiProvider(roomKey).notifier).addPendingFiles([
      PendingFile('note.txt', Uint8List.fromList([1])),
    ]);
    await tester.pump();
    await openDetailed(tester);
    await tester.enterText(
      find.byKey(const Key('detailedComposer.input')),
      '# 見出し\n\n本文',
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(
      inDetailed(find.byKey(const Key('detailedComposer.preview'))),
      findsOneWidget,
    );
  });

  testWidgets('プレビュー表示中でもメンション候補一覧が潰れずに表示される', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final alice = MockUser();
    when(() => alice.id).thenReturn(const UserId('@alice:example.org'));
    when(() => alice.calcDisplayname()).thenReturn('Alice');
    when(() => alice.avatarUrl).thenReturn(null);
    final bob = MockUser();
    when(() => bob.id).thenReturn(const UserId('@bob:example.org'));
    when(() => bob.calcDisplayname()).thenReturn('Bob');
    when(() => bob.avatarUrl).thenReturn(null);
    when(() => room.getParticipants(const [Membership.join]))
        .thenReturn([alice, bob]);

    final container = createContainer();
    await tester.pumpWidget(buildApp(container));
    await openDetailed(tester);

    final preview = inDetailed(
      find.byKey(const Key('detailedComposer.preview')),
    );
    expect(preview, findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('detailedComposer.input')),
      '@',
    );
    await tester.pump();

    final mentionList = inDetailed(find.byType(MentionList));
    expect(mentionList, findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(tester.getRect(mentionList).height, greaterThan(60));

    // 候補表示中も入力枠とプレビューは 1:1 のまま維持される。
    final boxRect = tester.getRect(
      find.byKey(const Key('detailedComposer.box')),
    );
    final previewRect = tester.getRect(preview);
    expect(boxRect.height, closeTo(previewRect.height, 1));
  });

  testWidgets('詳細入力でもメンション補完でき、本文がある状態で Esc を押すと破棄確認を表示する', (tester) async {
    final alice = MockUser();
    when(() => alice.id).thenReturn(const UserId('@alice:example.org'));
    when(() => alice.calcDisplayname()).thenReturn('Alice');
    when(() => alice.avatarUrl).thenReturn(null);
    when(() => room.getParticipants(const [Membership.join]))
        .thenReturn([alice]);
    when(
      () => room.unsafeGetUserFromMemoryOrFallback(
        const UserId('@alice:example.org'),
      ),
    ).thenReturn(alice);

    final container = createContainer();
    await tester.pumpWidget(buildApp(container));
    await openDetailed(tester);

    final inputFinder = find.byKey(const Key('detailedComposer.input'));
    await tester.enterText(inputFinder, '@al');
    await tester.pump();
    expect(inDetailed(find.byType(MentionList)), findsOneWidget);
    expect(inDetailed(find.text('Alice')), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final detailedTf = tester.widget<TextField>(inputFinder);
    expect(detailedTf.controller!.text, '@alice:example.org ');
    expect(find.byType(MentionList), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text(l10n.commonCancel));
    await tester.pumpAndSettle();

    expect(inputFinder, findsOneWidget);
    final detailedTfAfter = tester.widget<TextField>(inputFinder);
    expect(detailedTfAfter.controller!.text, '@alice:example.org ');
    expect(detailedTfAfter.focusNode!.hasFocus, isTrue);
  });

  testWidgets('編集中は 1 回目の Esc で対象をキャンセルして詳細画面に留まり、2 回目の Esc で閉じる', (
    tester,
  ) async {
    final editEvent = mockEvent(r'$edit1', '編集前の本文');
    final container = createContainer();
    await tester.pumpWidget(buildApp(container));
    container.read(composerTargetProvider(roomKey).notifier).edit(editEvent);
    await tester.pump();
    await openDetailed(tester);

    expect(inDetailed(find.byType(TargetBar)), findsOneWidget);
    final inputFinder = find.byKey(const Key('detailedComposer.input'));
    expect(tester.widget<TextField>(inputFinder).controller!.text, '編集前の本文');

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(inputFinder, findsOneWidget);
    expect(container.read(composerTargetProvider(roomKey)).isEmpty, isTrue);
    expect(tester.widget<TextField>(inputFinder).controller!.text, isEmpty);
    expect(tester.widget<TextField>(inputFinder).focusNode!.hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(inputFinder, findsNothing);
  });

  testWidgets('デスクトップでは送信失敗の SnackBar が詳細画面の Scaffold 上に表示される', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    when(
      () => room.sendTextEvent(
        any(),
        inReplyTo: any(named: 'inReplyTo'),
        editEventId: any(named: 'editEventId'),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).thenThrow(Exception('send failed'));

    final container = createContainer();
    await tester.pumpWidget(buildApp(container));
    await openDetailed(tester);
    await tester.enterText(
      find.byKey(const Key('detailedComposer.input')),
      '失敗する本文',
    );
    await tester.tap(find.byKey(const Key('detailedComposer.send')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('detailedComposer.input')), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(DetailedComposerView),
        matching: find.byType(SnackBar),
      ),
      findsOneWidget,
    );
  });

  testWidgets('デスクトップの幅 1200px でキーボード表示時もモーダルがキーボード上端より上に収まる', (tester) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);

    final container = createContainer();
    await tester.pumpWidget(buildApp(container));
    await openDetailed(tester);

    const keyboardHeight = 320.0;
    tester.view.viewInsets = const FakeViewPadding(bottom: keyboardHeight);
    await tester.pumpAndSettle();

    final modalRect = tester.getRect(
      find.byKey(const Key('detailedComposer.modal')),
    );
    expect(modalRect.width, lessThanOrEqualTo(720));
    expect(modalRect.top, greaterThanOrEqualTo(0));
    expect(modalRect.bottom, lessThanOrEqualTo(900 - keyboardHeight));
  });

  testWidgets('詳細入力でも設定された送信キーで送信できる', (tester) async {
    when(
      () => room.sendTextEvent(
        any(),
        inReplyTo: any(named: 'inReplyTo'),
        editEventId: any(named: 'editEventId'),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).thenAnswer((_) async => const EventId(r'$sent'));

    final container = createContainer();
    await tester.pumpWidget(buildApp(container));
    await container
        .read(chatSettingsProvider.notifier)
        .change((s) => s.copyWith(sendKeyMode: SendKeyMode.ctrlEnter));
    await tester.pumpAndSettle();
    await openDetailed(tester);

    await tester.enterText(
      find.byKey(const Key('detailedComposer.input')),
      '送信キーの本文',
    );
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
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

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    verify(
      () => room.sendTextEvent(
        '送信キーの本文',
        inReplyTo: any(named: 'inReplyTo'),
        editEventId: any(named: 'editEventId'),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).called(1);
    expect(find.byKey(const Key('detailedComposer.input')), findsNothing);
  });

  testWidgets('詳細入力の画像サムネイルタップでプレビューが開き、非画像アイコンでは開かない', (tester) async {
    final handle = tester.ensureSemantics();
    final container = createContainer();
    final image = previewImageFile('photo.png');
    final doc = PendingFile('doc.pdf', image.bytes);

    await tester.pumpWidget(buildApp(container));
    container.read(composerUiProvider(roomKey).notifier).addPendingFiles([
      image,
      doc,
    ]);
    await tester.pump();
    await openDetailed(tester);

    final thumbSemantics = tester
        .getSemantics(
          find.byKey(
            const Key('detailedComposer.pendingAttachment.thumbnail.0'),
          ),
        )
        .getSemanticsData();
    expect(thumbSemantics.flagsCollection.isButton, isTrue);
    expect(thumbSemantics.label, contains('photo.png'));
    handle.dispose();

    expect(
      find.byKey(const Key('detailedComposer.pendingAttachment.thumbnail.1')),
      findsNothing,
    );

    await tester.tap(
      find.byKey(const Key('detailedComposer.pendingAttachment.thumbnail.0')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PendingAttachmentPreview), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(PendingAttachmentPreview),
        matching: find.text('photo.png'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('imagePreview.close')));
    await tester.pumpAndSettle();
    expect(find.byType(PendingAttachmentPreview), findsNothing);

    await tester.tap(
      find.descendant(
        of: find.byType(PendingAttachmentList),
        matching: find.byIcon(pendingFileIcon('doc.pdf')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PendingAttachmentPreview), findsNothing);
  });

  testWidgets('長押し並び替え後の順序でプレビューが開き、プレビュー内の削除が詳細入力の添付一覧にも反映される', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = createContainer();
    final files = [
      previewImageFile('a.png'),
      previewImageFile('b.png'),
      previewImageFile('c.png'),
    ];
    await tester.pumpWidget(buildApp(container));
    container.read(composerUiProvider(roomKey).notifier).addPendingFiles(files);
    await tester.pump();
    await openDetailed(tester);

    // 先頭の a.png を長押しドラッグで末尾へ移動する。
    // サムネイル自体から開始し、短タップ用 GestureDetector と長押し並び替えが
    // 両立することを確認する。
    final start = tester.getCenter(
      find.byKey(const Key('detailedComposer.pendingAttachment.thumbnail.0')),
    );
    final end =
        tester.getCenter(inDetailed(find.text('c.png'))) + const Offset(0, 30);
    final gesture = await tester.startGesture(start);
    await tester.pump(const Duration(milliseconds: 600));
    for (var i = 1; i <= 5; i++) {
      await gesture.moveTo(Offset.lerp(start, end, i / 5)!);
      await tester.pump(const Duration(milliseconds: 50));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(
      container.read(composerUiProvider(roomKey)).pending.map((f) => f.name),
      ['b.png', 'c.png', 'a.png'],
    );

    await tester.tap(
      find.byKey(const Key('detailedComposer.pendingAttachment.thumbnail.0')),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(PendingAttachmentPreview),
        matching: find.text('b.png'),
      ),
      findsOneWidget,
    );

    // プレビュー内のサムネイル順も並び替え後と一致する。
    await tester.tap(
      find.byKey(const Key('pendingAttachmentPreview.thumbnail.1')),
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(PendingAttachmentPreview),
        matching: find.text('c.png'),
      ),
      findsOneWidget,
    );

    await tester.tap(
      find.byKey(const Key('pendingAttachmentPreview.thumbnail.0')),
    );
    await tester.pumpAndSettle();
    await removePendingFromMenu(tester);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(PendingAttachmentPreview),
        matching: find.text('c.png'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('imagePreview.close')));
    await tester.pumpAndSettle();
    expect(find.byType(PendingAttachmentPreview), findsNothing);
    expect(
      container.read(composerUiProvider(roomKey)).pending.map((f) => f.name),
      ['c.png', 'a.png'],
    );
    expect(inDetailed(find.text('b.png')), findsNothing);
    expect(inDetailed(find.text('c.png')), findsOneWidget);
    expect(inDetailed(find.text('a.png')), findsOneWidget);
  });

  testWidgets('プレビュー画面を開いたまま背面 Composer が破棄されると詳細画面とプレビューが安全に閉じる', (
    tester,
  ) async {
    final container = createContainer();
    final image = previewImageFile('photo.png');

    await tester.pumpWidget(
      buildComposerApp(
        container,
        room,
        composerKey: const ValueKey('composer-before'),
      ),
    );
    container.read(composerUiProvider(roomKey).notifier).addPendingFiles([
      image,
    ]);
    await tester.pump();
    await openDetailed(tester);

    await tester.tap(
      find.byKey(const Key('detailedComposer.pendingAttachment.thumbnail.0')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PendingAttachmentPreview), findsOneWidget);

    await tester.pumpWidget(
      buildComposerApp(
        container,
        room,
        composerKey: const ValueKey('composer-after'),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(PendingAttachmentPreview), findsNothing);
    expect(find.byType(DetailedComposerView), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('詳細入力の添付一覧は静止画のみクロップ項目を表示し、送信中はメニューが無効化される', (tester) async {
    final container = createContainer();
    final image = previewImageFile('photo.png');
    final gif = PendingFile('anim.gif', makeGif());
    final apng = PendingFile('anim.png', makeApng());
    final animatedWebp = PendingFile('anim.webp', makeAnimatedWebp());
    final doc = PendingFile('doc.pdf', Uint8List.fromList([1, 2, 3, 4]));

    await tester.pumpWidget(buildApp(container));
    container.read(composerUiProvider(roomKey).notifier).addPendingFiles([
      image,
      gif,
      apng,
      animatedWebp,
      doc,
    ]);
    await tester.pump();
    await openDetailed(tester);

    final listScrollable = find
        .descendant(
          of: find.byType(PendingAttachmentList),
          matching: find.byType(Scrollable),
        )
        .first;

    await openAttachmentMenu(tester, 0);
    expect(
      find.byKey(const Key('detailedComposer.pendingAttachment.menu.crop.0')),
      findsOneWidget,
    );
    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();

    for (final index in [1, 2, 3, 4]) {
      await tester.scrollUntilVisible(
        find.byKey(Key('detailedComposer.pendingAttachment.menu.$index')),
        50,
        scrollable: listScrollable,
      );
      await tester.pumpAndSettle();
      await openAttachmentMenu(tester, index);
      expect(
        find.byKey(Key('detailedComposer.pendingAttachment.menu.crop.$index')),
        findsNothing,
        reason: 'index $index',
      );
      await tester.tapAt(const Offset(2, 2));
      await tester.pumpAndSettle();
    }

    await tester.drag(listScrollable, const Offset(0, 500));
    await tester.pumpAndSettle();

    final menuIconFinder = find.descendant(
      of: find.byKey(const Key('detailedComposer.pendingAttachment.menu.0')),
      matching: find.byIcon(Icons.more_horiz),
    );
    final enabledIconColor = tester.widget<Icon>(menuIconFinder).color!;

    final notifier = container.read(composerUiProvider(roomKey).notifier);
    final sendingFiles = notifier.beginSend();
    notifier.prependPending(sendingFiles);
    await tester.pump();
    final menuButton = tester.widget<PopupMenuButton<dynamic>>(
      find.byKey(const Key('detailedComposer.pendingAttachment.menu.0')),
    );
    expect(menuButton.enabled, isFalse);
    final disabledIconColor = tester.widget<Icon>(menuIconFinder).color!;
    expect(disabledIconColor.a, lessThan(enabledIconColor.a));
    await tester.tap(
      find.byKey(const Key('detailedComposer.pendingAttachment.menu.0')),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('detailedComposer.pendingAttachment.menu.crop.0')),
      findsNothing,
    );
  });

  testWidgets('詳細入力の添付一覧のメニューから削除できる', (tester) async {
    final container = createContainer();
    final image = previewImageFile('photo.png');
    final doc = PendingFile('doc.pdf', Uint8List.fromList([1, 2, 3, 4]));
    await tester.pumpWidget(buildApp(container));
    container.read(composerUiProvider(roomKey).notifier).addPendingFiles([
      image,
      doc,
    ]);
    await tester.pump();
    await openDetailed(tester);

    await selectAttachmentMenuAction(tester, 0, 'remove');

    final pending = container.read(composerUiProvider(roomKey)).pending;
    expect(pending, hasLength(1));
    expect(pending.single.name, 'doc.pdf');
    expect(inDetailed(find.text('photo.png')), findsNothing);
  });

  testWidgets('詳細入力の添付一覧から切り抜き・再編集・元画像復元ができる', (tester) async {
    final container = createContainer();
    final original = previewImageFile('photo.png');
    await tester.pumpWidget(buildApp(container));
    container.read(composerUiProvider(roomKey).notifier).addPendingFiles([
      original,
    ]);
    await tester.pump();
    await openDetailed(tester);

    await selectAttachmentMenuAction(tester, 0, 'crop');
    await applyCropRatio(tester, 'square');

    final cropped = container.read(composerUiProvider(roomKey)).pending.single;
    expect(cropped.isCropped, isTrue);
    expect(cropped.name, 'photo.png');
    expect(identical(cropped.originalBytes, original.bytes), isTrue);
    expect(cropped.cropRect, isNotNull);
    expect(cropped.bytes, isNot(equals(original.bytes)));
    expect(inDetailed(find.text('photo.png')), findsOneWidget);

    await openAttachmentMenu(tester, 0);
    expect(find.text(l10n.chatCropEdit), findsOneWidget);
    await tester.tap(
      find.byKey(const Key('detailedComposer.pendingAttachment.menu.crop.0')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await waitForCropDialogReady(tester);
    expect(find.byKey(const Key('imageCrop.revertOriginal')), findsOneWidget);
    await tester.tap(find.byKey(const Key('imageCrop.revertOriginal')));
    await tester.pump();
    await waitForCropDialogClosed(tester);
    await tester.pumpAndSettle();

    final restored = container.read(composerUiProvider(roomKey)).pending.single;
    expect(restored.isCropped, isFalse);
    expect(restored.name, 'photo.png');
    expect(identical(restored.bytes, original.bytes), isTrue);
    expect(inDetailed(find.text('photo.png')), findsOneWidget);
  });

  testWidgets('詳細入力でクロップダイアログ表示中に送信状態へ切り替わると pending を置き換えない', (tester) async {
    final container = createContainer();
    final original = previewImageFile('photo.png');
    await tester.pumpWidget(buildApp(container));
    container.read(composerUiProvider(roomKey).notifier).addPendingFiles([
      original,
    ]);
    await tester.pump();
    await openDetailed(tester);

    await selectAttachmentMenuAction(tester, 0, 'crop');
    await waitForCropDialogReady(tester);

    // ダイアログ表示中に送信状態へ切り替える。
    final notifier = container.read(composerUiProvider(roomKey).notifier);
    final sendingFiles = notifier.beginSend();
    notifier.prependPending(sendingFiles);
    expect(container.read(composerUiProvider(roomKey)).sending, isTrue);

    await tester.tap(find.byKey(const Key('imageCrop.ratio.square')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('imageCrop.apply')));
    await tester.pump();
    await waitForCropDialogClosed(tester);
    await tester.pumpAndSettle();

    final pending = container.read(composerUiProvider(roomKey)).pending;
    expect(pending, hasLength(1));
    expect(identical(pending.single, original), isTrue);
    expect(pending.single.isCropped, isFalse);
    expect(pending.single.name, 'photo.png');
  });

  group('背景色', () {
    testWidgets('ライトテーマおよびダークテーマで本文入力枠の背景色が palette.card になる', (tester) async {
      for (final palette in [
        AppBuiltinThemes.purple.light,
        AppBuiltinThemes.purple.dark,
      ]) {
        final container = createContainer();

        await tester.pumpWidget(
          buildComposerApp(container, room, palette: palette),
        );
        await openDetailed(tester);

        final box = tester.widget<Container>(
          find.byKey(const Key('detailedComposer.box')),
        );
        final decoration = box.decoration! as BoxDecoration;
        expect(decoration.color, palette.card);
        expect(decoration.color, isNot(palette.input));
        expect(decoration.border, Border.all(color: palette.border));

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    });
  });
}
