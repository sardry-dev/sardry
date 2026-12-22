// テーマエディタ Widget テスト用の共通ヘルパー。

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

class FailingPreferencesStore extends InMemorySharedPreferencesStore {
  FailingPreferencesStore() : super.empty();

  @override
  Future<bool> setValue(String valueType, String key, Object value) async =>
      false;
}

class BlockingPreferencesStore extends InMemorySharedPreferencesStore {
  BlockingPreferencesStore() : super.empty();

  Completer<void>? gate;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    final currentGate = gate;
    if (currentGate != null) await currentGate.future;
    return super.setValue(valueType, key, value);
  }
}

Future<ProviderContainer> pumpThemeEditor(
  WidgetTester tester, {
  AppThemeDefinition? initial,
  Map<String, Object> prefs = const {},
  Size size = const Size(1200, 900),
  bool failWrites = false,
  SharedPreferencesStorePlatform? store,
}) async {
  if (store != null) {
    final original = SharedPreferencesStorePlatform.instance;
    SharedPreferencesStorePlatform.instance = store;
    SharedPreferences.resetStatic();
    addTearDown(() {
      SharedPreferencesStorePlatform.instance = original;
      SharedPreferences.resetStatic();
    });
  } else if (failWrites) {
    final original = SharedPreferencesStorePlatform.instance;
    SharedPreferencesStorePlatform.instance = FailingPreferencesStore();
    SharedPreferences.resetStatic();
    addTearDown(() {
      SharedPreferencesStorePlatform.instance = original;
      SharedPreferences.resetStatic();
    });
  } else {
    SharedPreferences.setMockInitialValues(prefs);
  }
  final container = ProviderContainer();
  addTearDown(container.dispose);
  await container.read(themeSettingsProvider.future);

  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: buildAppTheme(AppBuiltinThemes.green.dark),
        locale: const Locale('ja'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                key: const Key('openEditor'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ThemeEditorPage(initial: initial),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('openEditor')));
  await tester.pumpAndSettle();
  return container;
}

Future<void> enterThemeName(WidgetTester tester, String name) async {
  await tester.enterText(find.byKey(const Key('themeEditor.name')), name);
  await tester.pump();
}

AppPalette previewPalette(WidgetTester tester) {
  final theme = tester.widget<Theme>(
    find
        .ancestor(
          of: find.byKey(const Key('themeEditor.preview')),
          matching: find.byType(Theme),
        )
        .first,
  );
  return theme.data.extension<AppThemeData>()!.palette;
}
