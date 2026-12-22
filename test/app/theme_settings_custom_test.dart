// 設定「外観」のカスタムテーマ節（作成・編集・複製・削除・選択）の Widget テスト。

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/settings/settings_page.dart';
import 'package:sardry/features/settings/settings_theme_cards.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

class _MockClient extends Mock implements Client {}

class _RejectingPreferencesStore extends InMemorySharedPreferencesStore {
  // ignore: use_super_parameters
  _RejectingPreferencesStore(Map<String, Object> data, this.rejectSubstring)
    : super.withData(data);

  final String rejectSubstring;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (value.toString().contains(rejectSubstring)) return false;
    return super.setValue(valueType, key, value);
  }
}

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));
  late _MockClient client;

  final sakura = AppBuiltinThemes.pink.copyWith(
    id: 'custom-sakura-1a2b3c',
    name: '夜桜',
  );
  final ocean = AppBuiltinThemes.blue.copyWith(
    id: 'custom-ocean-1a2b3c',
    name: '深海',
  );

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

  Future<ProviderContainer> pumpSettings(
    WidgetTester tester, {
    List<AppThemeDefinition> custom = const [],
    String colorThemeId = AppBuiltinThemes.greenId,
    Size size = const Size(1000, 1000),
    String? rejectWriteContaining,
  }) async {
    final settings = ThemeSettings(
      colorThemeId: colorThemeId,
      customThemes: custom,
    );
    final rawSettings = jsonEncode(settings.toJson());
    if (rejectWriteContaining != null) {
      final original = SharedPreferencesStorePlatform.instance;
      SharedPreferencesStorePlatform.instance = _RejectingPreferencesStore({
        'flutter.theme_settings.v1': rawSettings,
      }, rejectWriteContaining);
      SharedPreferences.resetStatic();
      addTearDown(() {
        SharedPreferencesStorePlatform.instance = original;
        SharedPreferences.resetStatic();
      });
    } else {
      SharedPreferences.setMockInitialValues({
        'theme_settings.v1': rawSettings,
      });
    }
    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        voiceCameraUiSupportedProvider.overrideWithValue(false),
        voiceScreenShareUiSupportedProvider.overrideWithValue(false),
      ],
    );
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
          home: const SettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.settingsSectionTheme));
    await tester.pumpAndSettle();
    return container;
  }

  Future<void> openMenu(WidgetTester tester, String id) async {
    final menu = find.byKey(Key('settings.themeCustom.menu.$id'));
    await tester.ensureVisible(menu);
    await tester.tap(menu);
    await tester.pumpAndSettle();
  }

  testWidgets('空状態から新規作成して保存するとカスタムテーマが追加・選択される', (tester) async {
    final container = await pumpSettings(tester);
    expect(find.text(l10n.settingsThemeCustomEmpty), findsOneWidget);
    expect(find.text(l10n.settingsThemeCustomNote), findsOneWidget);
    expect(
      find.byKey(const Key('settings.themeCustom.create')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('settings.themeCustom.import')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('settings.themeCustom.create')));
    await tester.pumpAndSettle();
    expect(find.byType(ThemeEditorPage), findsOneWidget);

    await tester.enterText(find.byKey(const Key('themeEditor.name')), 'Ocean');
    await tester.tap(find.byKey(const Key('themeEditor.save')));
    await tester.pumpAndSettle();

    expect(find.byType(ThemeEditorPage), findsNothing);
    final settings = container.read(themeSettingsProvider).value!;
    expect(settings.customThemes, hasLength(1));
    expect(settings.customThemes.single.name, 'Ocean');
    expect(settings.colorThemeId, settings.customThemes.single.id);
    expect(find.text('Ocean'), findsOneWidget);
  });

  testWidgets('カスタムテーマ行のタップで即時選択され保存される', (tester) async {
    final container = await pumpSettings(tester, custom: [sakura, ocean]);
    final row = find.byKey(
      const Key('settings.themeColor.custom-ocean-1a2b3c'),
    );
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();

    expect(container.read(themeSettingsProvider).value?.colorThemeId, ocean.id);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('theme_settings.v1'), contains(ocean.id));
  });

  testWidgets('複製すると新しい ID と「のコピー」名で追加・選択される', (tester) async {
    final container = await pumpSettings(
      tester,
      custom: [sakura],
      colorThemeId: sakura.id,
    );
    await openMenu(tester, sakura.id);
    await tester.tap(
      find.byKey(Key('settings.themeCustom.duplicate.${sakura.id}')),
    );
    await tester.pumpAndSettle();

    final settings = container.read(themeSettingsProvider).value!;
    expect(settings.customThemes, hasLength(2));
    final copy = settings.customThemes.last;
    expect(copy.id, isNot(sakura.id));
    expect(appThemeIdPattern.hasMatch(copy.id), isTrue);
    expect(copy.name, '夜桜のコピー');
    expect(copy.dark, sakura.dark);
    expect(settings.colorThemeId, copy.id);
  });

  testWidgets('メニューの編集から既存テーマを編集できる', (tester) async {
    final container = await pumpSettings(tester, custom: [sakura]);
    await openMenu(tester, sakura.id);
    await tester.tap(find.byKey(Key('settings.themeCustom.edit.${sakura.id}')));
    await tester.pumpAndSettle();
    expect(find.byType(ThemeEditorPage), findsOneWidget);
    expect(find.text('ID: ${sakura.id}'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('themeEditor.name')), '夜桜 改');
    await tester.tap(find.byKey(const Key('themeEditor.save')));
    await tester.pumpAndSettle();

    final settings = container.read(themeSettingsProvider).value!;
    expect(settings.customThemes, hasLength(1));
    expect(settings.customThemes.single.id, sakura.id);
    expect(settings.customThemes.single.name, '夜桜 改');
    expect(find.text('夜桜 改'), findsOneWidget);
  });

  testWidgets('狭い画面でも外観サブページを開いて新規作成できる', (tester) async {
    final container = await pumpSettings(tester, size: const Size(420, 800));
    expect(
      find.widgetWithText(AppBar, l10n.settingsSectionTheme),
      findsOneWidget,
    );
    final create = find.byKey(const Key('settings.themeCustom.create'));
    await tester.ensureVisible(create);
    await tester.pumpAndSettle();
    await tester.tap(create);
    await tester.pumpAndSettle();
    expect(find.byType(ThemeEditorPage), findsOneWidget);

    await tester.enterText(find.byKey(const Key('themeEditor.name')), 'Narrow');
    await tester.tap(find.byKey(const Key('themeEditor.save')));
    await tester.pumpAndSettle();
    expect(
      container.read(themeSettingsProvider).value?.customThemes.single.name,
      'Narrow',
    );
  });

  testWidgets('40 文字のテーマを複製しても名前が 40 文字以内に収まる', (tester) async {
    final longName = 'あ' * 40;
    final longTheme = AppBuiltinThemes.pink.copyWith(
      id: 'custom-long-1a2b3c',
      name: longName,
    );
    final container = await pumpSettings(tester, custom: [longTheme]);
    await openMenu(tester, longTheme.id);
    await tester.tap(
      find.byKey(Key('settings.themeCustom.duplicate.${longTheme.id}')),
    );
    await tester.pumpAndSettle();
    final copy = container.read(themeSettingsProvider).value!.customThemes.last;
    expect(copy.id, isNot(longTheme.id));
    expect(copy.name.runes.length, lessThanOrEqualTo(40));
    expect(copy.name.characters.length, lessThanOrEqualTo(40));
    expect(copy.name, isNot(longName));
  });

  testWidgets('ZWJ 絵文字 40 文字のテーマを複製しても書記素を分割しない', (tester) async {
    const family = '👨‍👩‍👧‍👦';
    final longName = family * 40;
    final longTheme = AppBuiltinThemes.pink.copyWith(
      id: 'custom-family-1a2b3c',
      name: longName,
    );
    final container = await pumpSettings(tester, custom: [longTheme]);
    await openMenu(tester, longTheme.id);
    await tester.tap(
      find.byKey(Key('settings.themeCustom.duplicate.${longTheme.id}')),
    );
    await tester.pumpAndSettle();
    final copy = container.read(themeSettingsProvider).value!.customThemes.last;
    expect(copy.id, isNot(longTheme.id));
    expect(copy.name.characters.length, 40);
    expect(copy.name, '${family * 36}のコピー');
  });

  testWidgets('カスタムテーマ行のコンパクトスウォッチは高さを持つ', (tester) async {
    await pumpSettings(tester, custom: [sakura]);
    final swatches = find.descendant(
      of: find.byType(SettingsCustomThemeRow),
      matching: find.byType(ColoredBox),
    );
    expect(swatches, findsNWidgets(4));
    for (var i = 0; i < 4; i++) {
      final size = tester.getSize(swatches.at(i));
      expect(size.width, greaterThan(0), reason: 'swatch $i width');
      expect(size.height, greaterThan(0), reason: 'swatch $i height');
    }
  });

  testWidgets('外観モードの保存に失敗したらエラーを表示し元のモードを維持する', (tester) async {
    final container = await pumpSettings(
      tester,
      rejectWriteContaining: '"mode":"light"',
    );
    await tester.tap(find.byKey(const Key('settings.themeMode.light')));
    await tester.pumpAndSettle();

    expect(find.text(l10n.settingsThemeErrorSaveFailed), findsOneWidget);
    expect(
      container.read(themeSettingsProvider).value?.mode,
      AppThemeMode.system,
    );
  });

  testWidgets('カラーテーマ選択の保存に失敗したらエラーを表示し選択を維持する', (tester) async {
    final container = await pumpSettings(
      tester,
      rejectWriteContaining: '"colorThemeId":"builtin.pink"',
    );
    await tester.tap(find.byKey(const Key('settings.themeColor.builtin.pink')));
    await tester.pumpAndSettle();

    expect(find.text(l10n.settingsThemeErrorSaveFailed), findsOneWidget);
    expect(
      container.read(themeSettingsProvider).value?.colorThemeId,
      AppBuiltinThemes.greenId,
    );
  });

  testWidgets('カスタムテーマの削除に失敗したらエラーを表示しテーマを残す', (tester) async {
    final container = await pumpSettings(
      tester,
      custom: [sakura],
      colorThemeId: sakura.id,
      rejectWriteContaining: '"customThemes":[]',
    );
    await openMenu(tester, sakura.id);
    await tester.tap(
      find.byKey(Key('settings.themeCustom.delete.${sakura.id}')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const Key('settings.themeCustom.deleteConfirm')),
    );
    await tester.pumpAndSettle();

    expect(find.text(l10n.settingsThemeErrorSaveFailed), findsOneWidget);
    final settings = container.read(themeSettingsProvider).value!;
    expect(settings.customThemes, hasLength(1));
    expect(settings.colorThemeId, sakura.id);
  });

  testWidgets('非選択のカスタムテーマを編集しても現在の選択を維持する', (tester) async {
    final container = await pumpSettings(
      tester,
      custom: [sakura, ocean],
      colorThemeId: sakura.id,
    );
    await openMenu(tester, ocean.id);
    await tester.tap(find.byKey(Key('settings.themeCustom.edit.${ocean.id}')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('themeEditor.name')), '深海 改');
    await tester.tap(find.byKey(const Key('themeEditor.save')));
    await tester.pumpAndSettle();

    final settings = container.read(themeSettingsProvider).value!;
    expect(settings.colorThemeId, sakura.id);
    expect(
      settings.customThemes.firstWhere((t) => t.id == ocean.id).name,
      '深海 改',
    );
  });

  testWidgets('複製の保存に失敗したらエラーを表示し追加しない', (tester) async {
    final container = await pumpSettings(
      tester,
      custom: [sakura],
      rejectWriteContaining: '夜桜のコピー',
    );
    await openMenu(tester, sakura.id);
    await tester.tap(
      find.byKey(Key('settings.themeCustom.duplicate.${sakura.id}')),
    );
    await tester.pumpAndSettle();

    expect(find.text(l10n.settingsThemeErrorSaveFailed), findsOneWidget);
    final settings = container.read(themeSettingsProvider).value!;
    expect(settings.customThemes, hasLength(1));
    expect(settings.colorThemeId, AppBuiltinThemes.greenId);
  });

  testWidgets('削除は確認ダイアログを出し、選択中ならグリーンへ戻る', (tester) async {
    final container = await pumpSettings(
      tester,
      custom: [sakura],
      colorThemeId: sakura.id,
    );
    await openMenu(tester, sakura.id);
    await tester.tap(
      find.byKey(Key('settings.themeCustom.delete.${sakura.id}')),
    );
    await tester.pumpAndSettle();
    expect(find.text(l10n.settingsThemeDeleteConfirmTitle), findsOneWidget);
    expect(
      find.text(l10n.settingsThemeDeleteConfirmBody('夜桜')),
      findsOneWidget,
    );

    // キャンセルでは削除しない。
    await tester.tap(find.text(l10n.commonCancel));
    await tester.pumpAndSettle();
    expect(
      container.read(themeSettingsProvider).value?.customThemes,
      hasLength(1),
    );

    await openMenu(tester, sakura.id);
    await tester.tap(
      find.byKey(Key('settings.themeCustom.delete.${sakura.id}')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const Key('settings.themeCustom.deleteConfirm')),
    );
    await tester.pumpAndSettle();

    final settings = container.read(themeSettingsProvider).value!;
    expect(settings.customThemes, isEmpty);
    expect(settings.colorThemeId, AppBuiltinThemes.greenId);
    expect(find.text(l10n.settingsThemeCustomEmpty), findsOneWidget);
  });
}
