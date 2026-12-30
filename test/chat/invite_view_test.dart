// 招待されているルームの参加・辞退画面のウィジェットテスト。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/features/chat/invite_view.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockRoom extends Mock implements Room {}

class _MockClient extends Mock implements Client {}

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));

  late _MockClient client;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    client = _MockClient();
  });

  _MockRoom mockRoom(String id, {String name = '招待ルーム'}) {
    final room = _MockRoom();
    when(() => room.id).thenReturn(RoomId(id));
    when(() => room.client).thenReturn(client);
    when(() => room.canonicalAlias).thenReturn(const RoomAlias(''));
    when(() => room.getLocalizedDisplayname()).thenReturn(name);
    return room;
  }

  Widget app(Room room) => ProviderScope(
    child: MaterialApp(
      locale: const Locale('ja'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: InviteView(room: room)),
    ),
  );

  Finder joinFinder() => find.widgetWithText(FilledButton, l10n.chatJoin);

  Finder declineFinder() =>
      find.widgetWithText(OutlinedButton, l10n.chatDeclineInvite);

  FilledButton joinButton(WidgetTester tester) =>
      tester.widget<FilledButton>(joinFinder());

  OutlinedButton declineButton(WidgetTester tester) =>
      tester.widget<OutlinedButton>(declineFinder());

  testWidgets('参加ボタンの二重タップで room.join は 1 回だけ呼ばれる', (tester) async {
    final room = mockRoom('!room:example.org');
    final joinCompleter = Completer<void>();
    when(() => room.join()).thenAnswer((_) => joinCompleter.future);

    await tester.pumpWidget(app(room));
    await tester.tap(joinFinder());
    await tester.tap(joinFinder());
    await tester.pump();

    verify(() => room.join()).called(1);
    expect(joinButton(tester).onPressed, isNull);

    joinCompleter.complete();
    await tester.pumpAndSettle();
    expect(joinButton(tester).onPressed, isNotNull);
  });

  testWidgets('別ルームへの切替では旧ルームの進行中状態が新ルームをロックせず解除しない', (tester) async {
    final roomA = mockRoom('!a:example.org', name: 'ルーム A');
    final roomB = mockRoom('!b:example.org', name: 'ルーム B');
    final joinA = Completer<void>();
    final joinB = Completer<void>();
    when(() => roomA.join()).thenAnswer((_) => joinA.future);
    when(() => roomB.join()).thenAnswer((_) => joinB.future);

    await tester.pumpWidget(app(roomA));
    await tester.tap(joinFinder());
    await tester.pump();
    expect(joinButton(tester).onPressed, isNull);

    // 同じ InviteView 型を room B で pump し直し、State を再利用させる。
    await tester.pumpWidget(app(roomB));
    await tester.pump();
    expect(joinButton(tester).onPressed, isNotNull);

    await tester.tap(joinFinder());
    await tester.pump();
    expect(joinButton(tester).onPressed, isNull);
    verify(() => roomA.join()).called(1);
    verify(() => roomB.join()).called(1);

    // 旧ルーム A の完了で新ルーム B の進行中状態が解除されない。
    joinA.complete();
    await tester.pump();
    await tester.pump();
    expect(joinButton(tester).onPressed, isNull);

    joinB.complete();
    await tester.pumpAndSettle();
    expect(joinButton(tester).onPressed, isNotNull);
  });

  testWidgets('参加失敗時に整形済み文言を SnackBar に表示しボタンを再度有効にする', (tester) async {
    final room = mockRoom('!room:example.org');
    final error = MatrixException.fromJson({
      'errcode': 'M_BAD_JSON',
      'error': 'M_BAD_JSON: broken',
    });
    when(() => room.join()).thenThrow(error);

    await tester.pumpWidget(app(room));
    await tester.tap(joinFinder());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      find.widgetWithText(
        SnackBar,
        l10n.spacesJoinErrorServerCompat('M_BAD_JSON: broken'),
      ),
      findsOneWidget,
    );
    expect(joinButton(tester).onPressed, isNotNull);
  });

  testWidgets('M_FORBIDDEN の参加失敗も専用文言を SnackBar に表示する', (tester) async {
    final room = mockRoom('!room:example.org');
    final error = MatrixException.fromJson({
      'errcode': 'M_FORBIDDEN',
      'error': 'not allowed',
    });
    when(() => room.join()).thenThrow(error);

    await tester.pumpWidget(app(room));
    await tester.tap(joinFinder());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(
      find.widgetWithText(SnackBar, l10n.spacesJoinErrorForbidden),
      findsOneWidget,
    );
    expect(joinButton(tester).onPressed, isNotNull);
  });

  testWidgets('辞退ボタンの二重タップでも room.leave は 1 回だけ呼ばれる', (tester) async {
    final room = mockRoom('!room:example.org');
    final leaveCompleter = Completer<void>();
    when(() => room.leave()).thenAnswer((_) => leaveCompleter.future);

    await tester.pumpWidget(app(room));
    await tester.tap(declineFinder());
    await tester.tap(declineFinder());
    await tester.pump();

    verify(() => room.leave()).called(1);
    expect(declineButton(tester).onPressed, isNull);

    leaveCompleter.complete();
    await tester.pumpAndSettle();
    expect(declineButton(tester).onPressed, isNotNull);
  });
}
