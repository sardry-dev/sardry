// Composer 送信時の画像自動リサイズ（長辺 2048px 超の縮小・設定 ON/OFF）の Widget テスト。

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/app.dart';
import 'package:sardry/features/chat/attachment_preprocessor.dart';
import 'package:sardry/features/chat/composer_ui_state.dart';
import 'package:sardry/features/chat/pending_attachment_strip.dart';
import 'package:sardry/features/settings/general_settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'composer_attachment_test_helpers.dart';

class _ControllableGeneralSettingsNotifier extends GeneralSettingsNotifier {
  _ControllableGeneralSettingsNotifier(this._build);

  final Future<GeneralSettings> Function() _build;

  @override
  Future<GeneralSettings> build() => _build();
}

void main() {
  setUpAll(registerComposerTestFallbacks);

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

  Widget buildApp(ProviderContainer container) =>
      buildComposerApp(container, room);

  Uint8List makeJpeg(int width, int height) {
    final image = img.Image(width: width, height: height);
    img.fill(image, color: img.ColorRgb8(120, 80, 200));
    return img.encodeJpg(image, quality: 80);
  }

  Future<void> attachFiles(
    WidgetTester tester,
    List<({String name, Uint8List bytes})> files,
  ) async {
    fakePicker.nextFiles = [
      for (final f in files) FakePlatformFile(name: f.name, bytes: f.bytes),
    ];
    await tester.tap(find.byTooltip('ファイルを添付'));
    await waitForPump(
      tester,
      () =>
          find.byType(PendingAttachmentTile).evaluate().length == files.length,
      reason: 'PendingAttachmentTile x${files.length}',
    );
  }

  Future<Uint8List> attachImage(
    WidgetTester tester,
    ProviderContainer container,
    Uint8List bytes, {
    String name = 'photo.jpg',
  }) async {
    await attachFiles(tester, [(name: name, bytes: bytes)]);
    return container
        .read(composerUiProvider('!room:example.org'))
        .pending
        .single
        .bytes;
  }

  /// sendFileEvent をモックし、送信された MatrixFile を順に記録して返す。
  /// [failAtCall] を指定すると、その呼び出し回数目で例外を投げる。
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

  Future<void> tapSendAndWait(
    WidgetTester tester,
    bool Function() done, {
    String reason = 'send complete',
  }) async {
    await tester.tap(find.byKey(const Key('composer.send')));
    await waitForPump(tester, done, reason: reason);
    await tester.pumpAndSettle();
  }

  testWidgets('テキストのみの送信は一般設定の読み込みを待たずに送信される', (tester) async {
    final settingsCompleter = Completer<GeneralSettings>();
    var textSent = false;
    when(
      () => room.sendTextEvent(
        any(),
        inReplyTo: any(named: 'inReplyTo'),
        editEventId: any(named: 'editEventId'),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).thenAnswer((_) async {
      textSent = true;
      return const EventId(r'$text');
    });

    final container = ProviderContainer(
      overrides: [
        generalSettingsProvider.overrideWith(
          () => _ControllableGeneralSettingsNotifier(
            () => settingsCompleter.future,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    await tester.enterText(find.byKey(const Key('composer.input')), 'テキストのみ');
    await tapSendAndWait(tester, () => textSent, reason: 'sendTextEvent');

    expect(textSent, isTrue);
    expect(
      container.read(composerUiProvider('!room:example.org')).sending,
      isFalse,
    );
  });

  testWidgets('添付送信は一般設定の読み込み完了を待ち、OFF ならリサイズせず元バイト列を送信する', (tester) async {
    final settingsCompleter = Completer<GeneralSettings>();
    var resizeCalls = 0;
    final container = ProviderContainer(
      overrides: [
        generalSettingsProvider.overrideWith(
          () => _ControllableGeneralSettingsNotifier(
            () => settingsCompleter.future,
          ),
        ),
        uploadImageResizerProvider.overrideWithValue((
          bytes, {
          required maxDimension,
        }) async {
          resizeCalls++;
          return Uint8List.fromList([9]);
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    final pendingBytes = await attachImage(
      tester,
      container,
      makeJpeg(2100, 100),
    );
    final sentFiles = mockSendFileEvents();

    await tester.tap(find.byKey(const Key('composer.send')));
    await tester.pump();

    expect(
      container.read(composerUiProvider('!room:example.org')).sending,
      isTrue,
    );
    expect(sentFiles, isEmpty);
    expect(resizeCalls, 0);

    settingsCompleter.complete(
      const GeneralSettings(autoResizeUploadImages: false),
    );
    await waitForPump(
      tester,
      () => sentFiles.isNotEmpty,
      reason: 'sendFileEvent',
    );
    await tester.pumpAndSettle();

    expect(resizeCalls, 0);
    expect(sentFiles.single.bytes, orderedEquals(pendingBytes));
    expect(
      container.read(composerUiProvider('!room:example.org')).sending,
      isFalse,
    );
  });

  testWidgets('一般設定の読み込み失敗時は既定値（自動リサイズ ON）にフォールバックして送信する', (tester) async {
    var resizeCalls = 0;
    final container = ProviderContainer(
      overrides: [
        generalSettingsProvider.overrideWith(
          () => _ControllableGeneralSettingsNotifier(
            () async => throw StateError('settings load failed'),
          ),
        ),
        uploadImageResizerProvider.overrideWithValue((
          bytes, {
          required maxDimension,
        }) async {
          resizeCalls++;
          return Uint8List.fromList([7, 7]);
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    await attachImage(tester, container, makeJpeg(100, 100));
    final sentFiles = mockSendFileEvents();

    await tapSendAndWait(tester, () => sentFiles.isNotEmpty);

    expect(resizeCalls, 1);
    expect(sentFiles.single.bytes, orderedEquals([7, 7]));
    expect(
      container.read(composerUiProvider('!room:example.org')).sending,
      isFalse,
    );
    expect(find.textContaining('送信できませんでした'), findsNothing);
  });

  testWidgets('リサイズ処理が例外を投げても元バイト列で送信しエラー通知しない', (tester) async {
    final container = ProviderContainer(
      overrides: [
        uploadImageResizerProvider.overrideWithValue((
          bytes, {
          required maxDimension,
        }) async {
          throw StateError('resize failed');
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    final pendingBytes = await attachImage(
      tester,
      container,
      makeJpeg(100, 100),
    );
    final sentFiles = mockSendFileEvents();

    await tapSendAndWait(tester, () => sentFiles.isNotEmpty);

    expect(sentFiles.single.bytes, orderedEquals(pendingBytes));
    expect(find.textContaining('送信できませんでした'), findsNothing);
    expect(
      container.read(composerUiProvider('!room:example.org')).pending,
      isEmpty,
    );
    expect(
      container.read(composerUiProvider('!room:example.org')).sending,
      isFalse,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('自動リサイズ ON で長辺 2048px 超の画像は縮小されて送信される', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    final original = makeJpeg(2100, 100);
    await attachImage(tester, container, original);
    final sentFiles = mockSendFileEvents();

    await tapSendAndWait(tester, () => sentFiles.isNotEmpty);

    expect(sentFiles, hasLength(1));
    final decoded = img.decodeImage(sentFiles.single.bytes);
    expect(decoded, isNotNull);
    expect(decoded!.width, lessThanOrEqualTo(2048));
    expect(decoded.height, lessThanOrEqualTo(2048));
    expect(decoded.width, 2048);
  });

  testWidgets('自動リサイズ ON でも長辺 2048px 以下の画像は元バイト列のまま送信される', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    final original = makeJpeg(320, 240);
    final pendingBytes = await attachImage(tester, container, original);
    final sentFiles = mockSendFileEvents();

    await tapSendAndWait(tester, () => sentFiles.isNotEmpty);

    expect(sentFiles.single.bytes, orderedEquals(pendingBytes));
  });

  testWidgets('自動リサイズ OFF では長辺 2048px 超の画像もリサイズせず元バイト列のまま送信される', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'general_settings.v1': '{"autoResizeUploadImages":false}',
    });
    var resizeCalls = 0;
    final container = ProviderContainer(
      overrides: [
        uploadImageResizerProvider.overrideWithValue((
          bytes, {
          required maxDimension,
        }) async {
          resizeCalls++;
          return Uint8List.fromList([0]);
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    final original = makeJpeg(2100, 100);
    final pendingBytes = await attachImage(tester, container, original);
    final sentFiles = mockSendFileEvents();

    await tapSendAndWait(tester, () => sentFiles.isNotEmpty);

    expect(resizeCalls, 0);
    expect(sentFiles.single.bytes, orderedEquals(pendingBytes));
  });

  testWidgets('複数添付は自動リサイズ ON で各ファイルを 2048px 指定でリサイズし順番に送信する', (tester) async {
    final resizedInputs = <Uint8List>[];
    final maxDimensions = <int>[];
    final container = ProviderContainer(
      overrides: [
        uploadImageResizerProvider.overrideWithValue((
          bytes, {
          required maxDimension,
        }) async {
          resizedInputs.add(bytes);
          maxDimensions.add(maxDimension);
          return Uint8List.fromList([...bytes, 0xFF]);
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [
      (name: 'first.jpg', bytes: makeJpeg(100, 100)),
      (name: 'second.jpg', bytes: makeJpeg(120, 120)),
    ]);
    final pending = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    final firstBytes = pending[0].bytes;
    final secondBytes = pending[1].bytes;
    final sentFiles = mockSendFileEvents();

    await tapSendAndWait(tester, () => sentFiles.length == 2);

    expect(maxDimensions, [2048, 2048]);
    expect(sentFiles.map((f) => f.name), ['first.jpg', 'second.jpg']);
    expect(resizedInputs[0], orderedEquals(firstBytes));
    expect(resizedInputs[1], orderedEquals(secondBytes));
    expect(sentFiles[0].bytes, orderedEquals([...firstBytes, 0xFF]));
    expect(sentFiles[1].bytes, orderedEquals([...secondBytes, 0xFF]));
    expect(
      container.read(composerUiProvider('!room:example.org')).sending,
      isFalse,
    );
  });

  testWidgets('複数添付で 2 件目の送信に失敗すると未送信の 2 件目と本文のみ復元され送信状態が解除される', (
    tester,
  ) async {
    final container = ProviderContainer(
      overrides: [
        uploadImageResizerProvider.overrideWithValue((
          bytes, {
          required maxDimension,
        }) async {
          return Uint8List.fromList([...bytes, 0xEE]);
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    await attachFiles(tester, [
      (name: 'first.jpg', bytes: makeJpeg(100, 100)),
      (name: 'second.jpg', bytes: makeJpeg(120, 120)),
    ]);
    final pendingBefore = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    final sentFiles = mockSendFileEvents(failAtCall: 2);

    await tester.enterText(find.byKey(const Key('composer.input')), '添付付き本文');
    await tester.tap(find.byKey(const Key('composer.send')));
    await waitForPump(
      tester,
      () =>
          !container.read(composerUiProvider('!room:example.org')).sending &&
          container
              .read(composerUiProvider('!room:example.org'))
              .pending
              .isNotEmpty,
      reason: 'restore after failure',
    );
    await tester.pumpAndSettle();

    expect(sentFiles.map((f) => f.name), ['first.jpg']);
    final remaining = container
        .read(composerUiProvider('!room:example.org'))
        .pending;
    expect(remaining.map((f) => f.name), ['second.jpg']);
    expect(remaining.single.bytes, orderedEquals(pendingBefore[1].bytes));
    final tf = tester.widget<TextField>(
      find.byKey(const Key('composer.input')),
    );
    expect(tf.controller!.text, '添付付き本文');
    expect(
      container.read(composerUiProvider('!room:example.org')).sending,
      isFalse,
    );
    expect(find.textContaining('送信できませんでした'), findsOneWidget);
  });

  testWidgets('リサイズ待機中に Composer を dispose しても送信せず例外も起きない', (tester) async {
    final resizeCompleter = Completer<Uint8List>();
    final container = ProviderContainer(
      overrides: [
        uploadImageResizerProvider.overrideWithValue(
          (bytes, {required maxDimension}) => resizeCompleter.future,
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    await attachImage(tester, container, makeJpeg(100, 100));
    final sentFiles = mockSendFileEvents();

    await tester.tap(find.byKey(const Key('composer.send')));
    await tester.pump();
    expect(resizeCompleter.isCompleted, isFalse);

    // リサイズ完了前に Composer を破棄する。
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          scaffoldMessengerKey: rootMessengerKey,
          home: const Scaffold(body: SizedBox.shrink()),
        ),
      ),
    );

    resizeCompleter.complete(Uint8List.fromList([1, 2, 3]));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(sentFiles, isEmpty);
    verifyNever(
      () => room.sendFileEvent(
        any(),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    );
  });

  testWidgets('送信中に別ルームへ切り替わっても例外なく完了する', (tester) async {
    final textCompleter = Completer<EventId?>();
    when(
      () => room.sendTextEvent(
        any(),
        inReplyTo: any(named: 'inReplyTo'),
        editEventId: any(named: 'editEventId'),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
      ),
    ).thenAnswer((_) => textCompleter.future);

    final room2 = MockRoom();
    configureMockRoom(room2, harness.client);
    when(() => room2.id).thenReturn(const RoomId('!room2:example.org'));

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(buildComposerApp(container, room));
    await tester.enterText(
      find.byKey(const Key('composer.input')),
      '送信中にルーム切替',
    );
    await tester.tap(find.byKey(const Key('composer.send')));
    await tester.pump();

    expect(
      container.read(composerUiProvider('!room:example.org')).sending,
      isTrue,
    );

    // 同じ State を再利用して別ルームへ切り替える。
    await tester.pumpWidget(buildComposerApp(container, room2));
    await tester.pump();

    textCompleter.complete(const EventId(r'$sentText'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
      container.read(composerUiProvider('!room:example.org')).sending,
      isFalse,
    );
    expect(
      container.read(composerUiProvider('!room2:example.org')).sending,
      isFalse,
    );
  });

  test('既定の uploadImageResizerProvider は破損・非画像データをそのまま返す', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final resize = container.read(uploadImageResizerProvider);
    final samples = [
      Uint8List.fromList([1, 2, 3, 4]),
      Uint8List.fromList([
        0x89,
        0x50,
        0x4E,
        0x47,
        0x0D,
        0x0A,
        0x1A,
        0x0A,
        1,
        2,
        3,
      ]),
    ];
    for (final bytes in samples) {
      final result = await resize(
        bytes,
        maxDimension: kDefaultMaxImageDimension,
      );
      expect(result, orderedEquals(bytes));
    }
  });
}
