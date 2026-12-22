// 外観設定（外観モード・組み込みカラーテーマ）の Widget テスト。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/app.dart';
import 'package:sardry/app/l10n.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/settings/settings_page.dart';
import 'package:sardry/features/settings/settings_theme_cards.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockClient extends Mock implements Client {}

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));
  late _MockClient client;

  setUp(() {
    client = _MockClient();
    when(() => client.userID).thenReturn(const UserId('@me:example.org'));
    when(() => client.deviceName).thenReturn('device');
    when(() => client.deviceID).thenReturn(const DeviceId('DEV1'));
    when(() => client.fetchOwnProfile()).thenAnswer(
      (_) async =>
          Profile(userId: const UserId('@me:example.org'), displayName: 'Me'),
    );
  });

  Future<ProviderContainer> pumpApp(
    WidgetTester tester, {
    Map<String, Object> prefs = const {},
    Brightness platformBrightness = Brightness.light,
  }) async {
    SharedPreferences.setMockInitialValues(prefs);
    tester.platformDispatcher.platformBrightnessTestValue = platformBrightness;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        loginStateProvider.overrideWith(
          (ref) => Stream.value(LoginState.loggedOut),
        ),
        voiceCameraUiSupportedProvider.overrideWithValue(false),
        voiceScreenShareUiSupportedProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);
    await container.read(themeSettingsProvider.future);
    await container.read(localeSettingsProvider.future);

    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const SardryApp()),
    );
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> openAppearance(WidgetTester tester) async {
    rootNavigatorKey.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.settingsSectionTheme));
    await tester.pumpAndSettle();
  }

  MaterialApp app(WidgetTester tester) =>
      tester.widget<MaterialApp>(find.byType(MaterialApp));

  BuildContext probeContext(WidgetTester tester) =>
      tester.element(find.byType(Scaffold).last);

  Brightness probeBrightness(WidgetTester tester) =>
      Theme.of(probeContext(tester)).brightness;

  AppPalette probePalette(WidgetTester tester) =>
      Theme.of(probeContext(tester)).extension<AppThemeData>()!.palette;

  testWidgets('外観モードの切替が themeMode と明るさに反映され、システムは OS に従う', (tester) async {
    final container = await pumpApp(
      tester,
      platformBrightness: Brightness.light,
    );

    expect(app(tester).themeMode, ThemeMode.system);
    expect(probeBrightness(tester), Brightness.light);

    // システム追従は OS の明暗変更に自動で追従する。
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(probeBrightness(tester), Brightness.dark);

    await openAppearance(tester);

    await tester.tap(find.byKey(const Key('settings.themeMode.light')));
    await tester.pumpAndSettle();
    expect(
      container.read(themeSettingsProvider).value?.mode,
      AppThemeMode.light,
    );
    expect(app(tester).themeMode, ThemeMode.light);
    expect(probeBrightness(tester), Brightness.light);
    expect(
      find.text(l10n.settingsThemeModeCurrent(l10n.settingsThemeModeLight)),
      findsOneWidget,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('theme_settings.v1'), contains('"mode":"light"'));

    await tester.tap(find.byKey(const Key('settings.themeMode.dark')));
    await tester.pumpAndSettle();
    expect(app(tester).themeMode, ThemeMode.dark);
    expect(probeBrightness(tester), Brightness.dark);
    expect(prefs.getString('theme_settings.v1'), contains('"mode":"dark"'));

    await tester.tap(find.byKey(const Key('settings.themeMode.system')));
    await tester.pumpAndSettle();
    expect(app(tester).themeMode, ThemeMode.system);
    expect(probeBrightness(tester), Brightness.dark);

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await tester.pumpAndSettle();
    expect(probeBrightness(tester), Brightness.light);
  });

  testWidgets('組み込みカラーテーマを選ぶと適用パレットが変わり保存される', (tester) async {
    final container = await pumpApp(
      tester,
      platformBrightness: Brightness.dark,
    );
    await openAppearance(tester);

    expect(probePalette(tester).accent, AppBuiltinThemes.green.dark.accent);

    await tester.tap(find.byKey(const Key('settings.themeColor.builtin.pink')));
    await tester.pumpAndSettle();

    expect(
      container.read(themeSettingsProvider).value?.colorThemeId,
      AppBuiltinThemes.pinkId,
    );
    expect(probePalette(tester).accent, AppBuiltinThemes.pink.dark.accent);
    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('theme_settings.v1'),
      contains('"colorThemeId":"builtin.pink"'),
    );

    // ライトモードに切り替えるとピンクのライトパレットが適用される。
    await tester.tap(find.byKey(const Key('settings.themeMode.light')));
    await tester.pumpAndSettle();
    expect(probePalette(tester).accent, AppBuiltinThemes.pink.light.accent);
  });

  testWidgets('SettingsThemeCard はライト/ダークで選択・非選択の配色が切り替わる', (tester) async {
    await pumpApp(tester, platformBrightness: Brightness.dark);
    await openAppearance(tester);
    expect(probeBrightness(tester), Brightness.dark);

    SettingsThemeCard cardOf(String id) => tester.widget<SettingsThemeCard>(
      find.byWidgetPredicate(
        (widget) =>
            widget is SettingsThemeCard &&
            widget.tapKey == Key('settings.themeColor.$id'),
      ),
    );
    Color cardColor(String id) {
      final card = find.byWidgetPredicate(
        (widget) =>
            widget is SettingsThemeCard &&
            widget.tapKey == Key('settings.themeColor.$id'),
      );
      return tester
              .widget<Material>(
                find
                    .descendant(of: card, matching: find.byType(Material))
                    .first,
              )
              .color ??
          Colors.transparent;
    }

    expect(cardOf('builtin.green').selected, isTrue);
    expect(cardOf('builtin.green').palette, AppBuiltinThemes.green.dark);
    expect(cardOf('builtin.pink').selected, isFalse);
    expect(cardOf('builtin.pink').palette, AppBuiltinThemes.pink.dark);
    expect(
      cardColor('builtin.green'),
      AppBuiltinThemes.green.dark.accentSurface.withValues(alpha: 0.45),
    );
    expect(cardColor('builtin.pink'), AppBuiltinThemes.green.dark.cardRaised);
    expect(
      find.descendant(
        of: find.byKey(const Key('settings.themeColor.builtin.green')),
        matching: find.byIcon(Icons.check_circle),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('settings.themeColor.builtin.pink')),
        matching: find.byIcon(Icons.check_circle),
      ),
      findsNothing,
    );

    await tester.tap(find.byKey(const Key('settings.themeMode.light')));
    await tester.pumpAndSettle();
    expect(probeBrightness(tester), Brightness.light);
    expect(probePalette(tester).accent, AppBuiltinThemes.green.light.accent);
    expect(cardOf('builtin.green').selected, isTrue);
    expect(cardOf('builtin.green').palette, AppBuiltinThemes.green.light);
    expect(cardOf('builtin.pink').selected, isFalse);
    expect(cardOf('builtin.pink').palette, AppBuiltinThemes.pink.light);
    expect(
      cardColor('builtin.green'),
      AppBuiltinThemes.green.light.accentSurface.withValues(alpha: 0.45),
    );
    expect(cardColor('builtin.pink'), AppBuiltinThemes.green.light.cardRaised);
  });

  testWidgets('保存された不明なカラーテーマ ID はグリーンにフォールバックする', (tester) async {
    final container = await pumpApp(
      tester,
      platformBrightness: Brightness.dark,
      prefs: const {
        'theme_settings.v1': '{"mode":"dark","colorThemeId":"missing.theme"}',
      },
    );
    expect(
      container.read(themeSettingsProvider).value?.colorThemeId,
      AppBuiltinThemes.greenId,
    );
    expect(
      resolveThemeDefinition(container.read(themeSettingsProvider).value!).id,
      AppBuiltinThemes.greenId,
    );
    expect(probePalette(tester).accent, AppBuiltinThemes.green.dark.accent);
    expect(app(tester).themeMode, ThemeMode.dark);

    await openAppearance(tester);
    expect(
      find.descendant(
        of: find.byKey(const Key('settings.themeColor.builtin.green')),
        matching: find.byIcon(Icons.check_circle),
      ),
      findsOneWidget,
    );
  });
}
