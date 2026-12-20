// Composer の添付選択・送信失敗時の復元（Issue #7 / #39）の Widget テスト。

import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
// ignore: depend_on_referenced_packages
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:sardry/app/app.dart';
import 'package:sardry/features/chat/composer.dart';
import 'package:sardry/features/chat/composer_state.dart';
import 'package:sardry/features/chat/mention_list.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

class _MockRoom extends Mock implements Room {}

class _MockClient extends Mock implements Client {}

class _MockEvent extends Mock implements Event {}

class _MockUser extends Mock implements User {}

class _FakeMatrixFile extends Fake implements MatrixFile {}

class _FakeMatrixLocalizations extends Fake implements MatrixLocalizations {}

final class _FakePlatformFile extends PlatformFile {
  _FakePlatformFile({required this.name, this.bytes, this.readError});

  @override
  final String name;
  final Uint8List? bytes;
  final Object? readError;

  @override
  Uri get uri => Uri.file('/tmp/$name');

  @override
  Never get xFile => throw UnimplementedError();

  @override
  int? lengthSync() => bytes?.length;

  @override
  Future<int?> length() async => bytes?.length;

  @override
  Future<Uint8List> readAsBytes() async {
    if (readError != null) throw readError!;
    return bytes!;
  }

  @override
  Stream<Uint8List> readAsByteStream() async* {
    yield await readAsBytes();
  }
}

class _FakeFilePicker extends Fake
    with MockPlatformInterfaceMixin
    implements FilePickerPlatform {
  List<PlatformFile> nextFiles = const [];
  Object? pickError;

  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    if (pickError != null) throw pickError!;
    return nextFiles;
  }
}

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeMatrixFile());
    registerFallbackValue(_FakeMatrixLocalizations());
  });

  late _MockRoom room;
  late _MockClient client;
  late _FakeFilePicker fakePicker;
  late FilePickerPlatform originalPicker;

  setUp(() {
    room = _MockRoom();
    client = _MockClient();
    when(() => room.id).thenReturn(const RoomId('!room:example.org'));
    when(() => room.client).thenReturn(client);
    when(() => room.canSendDefaultMessages).thenReturn(true);
    when(() => room.encrypted).thenReturn(false);
    when(() => room.getLocalizedDisplayname()).thenReturn('general');
    when(() => room.getParticipants(any())).thenReturn([]);
    when(() => room.requestParticipants(any(), any()))
        .thenAnswer((_) async => []);
    when(
      () => room.canSendNotification(
        any(),
        notificationType: any(named: 'notificationType'),
      ),
    ).thenReturn(false);
    when(() => client.userID).thenReturn(const UserId('@me:example.org'));
    when(() => client.encryptionEnabled).thenReturn(true);

    originalPicker = FilePickerPlatform.instance;
    fakePicker = _FakeFilePicker();
    FilePickerPlatform.instance = fakePicker;
  });

  tearDown(() {
    FilePickerPlatform.instance = originalPicker;
  });

  _MockEvent mockEvent(String id, String body, {String senderName = 'Alice'}) {
    final ev = _MockEvent();
    final user = _MockUser();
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

  Widget buildApp(ProviderContainer container) {
    return UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        scaffoldMessengerKey: rootMessengerKey,
        locale: const Locale('ja'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: Composer(room: room)),
      ),
    );
  }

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
      _FakePlatformFile(name: 'first.png', bytes: Uint8List.fromList([1, 2])),
      _FakePlatformFile(name: 'second.png', bytes: Uint8List.fromList([3, 4])),
    ];

    var callCount = 0;
    when(
      () => room.sendFileEvent(
        any(),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
        shrinkImageMaxDimension: any(named: 'shrinkImageMaxDimension'),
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

    expect(find.textContaining('first.png'), findsOneWidget);
    expect(find.textContaining('second.png'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('composer.input')),
      '画像付きメッセージ',
    );
    await tester.tap(find.byKey(const Key('composer.send')));
    await tester.pumpAndSettle();

    expect(find.textContaining('first.png'), findsNothing);
    expect(find.textContaining('second.png'), findsOneWidget);
    final tf = tester.widget<TextField>(
      find.byKey(const Key('composer.input')),
    );
    expect(tf.controller!.text, '画像付きメッセージ');
  });

  testWidgets('送信成功時は本文と添付ファイルがクリアされる', (tester) async {
    fakePicker.nextFiles = [
      _FakePlatformFile(name: 'ok.txt', bytes: Uint8List.fromList([65, 66])),
    ];
    when(
      () => room.sendFileEvent(
        any(),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
        shrinkImageMaxDimension: any(named: 'shrinkImageMaxDimension'),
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

    expect(find.textContaining('ok.txt'), findsNothing);
    final tf = tester.widget<TextField>(
      find.byKey(const Key('composer.input')),
    );
    expect(tf.controller!.text, isEmpty);
  });

  testWidgets('ファイル選択時に一部ファイル読込が失敗しても他ファイルは添付されエラー通知される', (tester) async {
    fakePicker.nextFiles = [
      _FakePlatformFile(name: 'bad.bin', readError: Exception('read error')),
      _FakePlatformFile(name: 'good.txt', bytes: Uint8List.fromList([7, 8, 9])),
    ];

    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(buildApp(container));
    await tester.tap(find.byTooltip('ファイルを添付'));
    await tester.pumpAndSettle();

    expect(find.textContaining('bad.bin'), findsOneWidget); // SnackBar
    expect(find.textContaining('good.txt'), findsOneWidget); // InputChip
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
      _FakePlatformFile(name: 'old.png', bytes: Uint8List.fromList([1, 2])),
    ];
    when(
      () => room.sendFileEvent(
        any(),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
        shrinkImageMaxDimension: any(named: 'shrinkImageMaxDimension'),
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
      _FakePlatformFile(name: 'new.png', bytes: Uint8List.fromList([9, 9])),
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
    expect(find.textContaining('old.png'), findsOneWidget);
    expect(find.textContaining('new.png'), findsOneWidget);
  });

  testWidgets('添付送信成功後にテキスト送信のみ失敗した場合、送信済み添付は再添付されず本文と返信先のみ復元される', (
    tester,
  ) async {
    final replyEvent = mockEvent(r'$reply2', '返信対象');
    fakePicker.nextFiles = [
      _FakePlatformFile(name: 'sent.png', bytes: Uint8List.fromList([1, 2])),
    ];
    when(
      () => room.sendFileEvent(
        any(),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
        shrinkImageMaxDimension: any(named: 'shrinkImageMaxDimension'),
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

    expect(find.textContaining('sent.png'), findsNothing);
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
      _FakePlatformFile(name: 'only_file.png', bytes: Uint8List.fromList([1])),
    ];
    when(
      () => room.sendFileEvent(
        any(),
        threadRootEventId: any(named: 'threadRootEventId'),
        threadLastEventId: any(named: 'threadLastEventId'),
        shrinkImageMaxDimension: any(named: 'shrinkImageMaxDimension'),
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

    expect(find.textContaining('only_file.png'), findsOneWidget);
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
    expect(find.byType(InputChip), findsNothing);

    // 例外送出
    fakePicker.pickError = Exception('picker error');
    await tester.tap(find.byTooltip('ファイルを添付'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ファイルを選択できませんでした'), findsOneWidget);
  });

  group('メンション補完', () {
    _MockUser mockUser(String id, String displayName) {
      final u = _MockUser();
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
}
