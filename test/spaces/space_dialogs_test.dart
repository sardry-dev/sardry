// スペース追加ダイアログの参加エラー表示のウィジェットテスト。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/app.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/spaces/space_dialogs.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockClient extends Mock implements Client {}

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));

  late _MockClient client;

  setUpAll(() {
    registerFallbackValue(<String>[]);
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    client = _MockClient();
  });

  Future<void> openDialog(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [clientProvider.overrideWithValue(client)],
        child: MaterialApp(
          scaffoldMessengerKey: rootMessengerKey,
          locale: const Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Consumer(
            builder: (context, ref, _) => Scaffold(
              body: Center(
                child: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => showAddSpaceDialog(context, ref),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> submitJoinAddress(WidgetTester tester, String input) async {
    await tester.tap(find.text(l10n.spacesTabJoin));
    await tester.pumpAndSettle();
    final field = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.hintText == l10n.spacesJoinHint,
    );
    expect(field, findsOneWidget);
    await tester.enterText(field, input);
    await tester.tap(find.widgetWithText(FilledButton, l10n.spacesJoin));
    await tester.pumpAndSettle();
  }

  testWidgets('参加タブで M_FORBIDDEN が返ったら整形済み文言を SnackBar に表示する', (tester) async {
    when(() => client.joinRoom(any(), via: any(named: 'via'))).thenThrow(
      MatrixException.fromJson({
        'errcode': 'M_FORBIDDEN',
        'error': 'not allowed',
      }),
    );

    await openDialog(tester);
    await submitJoinAddress(tester, '#space:example.org');

    expect(
      find.widgetWithText(SnackBar, l10n.spacesJoinErrorForbidden),
      findsOneWidget,
    );
  });

  testWidgets('参加タブで M_BAD_JSON が返ったら詳細付きの互換エラー文言を表示する', (tester) async {
    when(() => client.joinRoom(any(), via: any(named: 'via'))).thenThrow(
      MatrixException.fromJson({
        'errcode': 'M_BAD_JSON',
        'error': 'M_BAD_JSON: broken',
      }),
    );

    await openDialog(tester);
    await submitJoinAddress(tester, '#space:example.org');

    expect(
      find.widgetWithText(
        SnackBar,
        l10n.spacesJoinErrorServerCompat('M_BAD_JSON: broken'),
      ),
      findsOneWidget,
    );
  });
}
