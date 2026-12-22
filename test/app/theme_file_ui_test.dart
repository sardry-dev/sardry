// 設定「外観」とエディタからのテーマ JSON 書き出し・読み込みの Widget テスト。

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/settings/settings_page.dart';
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

class _FakePicker implements ThemeFilePicker {
  ThemePickedFile? pickResult;
  Object? pickError;
  bool saveResult = true;
  Object? saveError;

  int pickCalls = 0;
  int saveCalls = 0;
  String? dialogTitle;
  String? fileName;
  String? mimeType;
  Uint8List? bytes;

  @override
  Future<ThemePickedFile?> pickFile({String? dialogTitle}) async {
    pickCalls++;
    this.dialogTitle = dialogTitle;
    if (pickError != null) throw pickError!;
    return pickResult;
  }

  @override
  Future<bool> saveFile({
    required String dialogTitle,
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    saveCalls++;
    this.dialogTitle = dialogTitle;
    this.fileName = fileName;
    this.mimeType = mimeType;
    this.bytes = bytes;
    if (saveError != null) throw saveError!;
    return saveResult;
  }
}

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));
  late _MockClient client;
  late _FakePicker picker;

  final sakura = AppBuiltinThemes.pink.copyWith(
    id: 'custom-sakura-1a2b3c',
    name: '夜桜',
  );

  setUp(() {
    picker = _FakePicker();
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
    String? rejectWriteContaining,
  }) async {
    final settings = ThemeSettings(customThemes: custom);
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
        themeFileServiceProvider.overrideWithValue(
          ThemeFileService(picker: picker),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(themeSettingsProvider.future);

    tester.view.physicalSize = const Size(1000, 1000);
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

  testWidgets('ファイルから読み込むと ID 衝突を採番して追加・選択し成功表示する', (tester) async {
    final imported = AppBuiltinThemes.orange.copyWith(
      id: sakura.id,
      name: 'Imported',
    );
    picker.pickResult = ThemePickedFile(
      name: 'import.json',
      bytes: Uint8List.fromList(utf8.encode(encodeThemeDefinition(imported))),
    );
    final container = await pumpSettings(tester, custom: [sakura]);

    await tester.tap(find.byKey(const Key('settings.themeCustom.import')));
    await tester.pumpAndSettle();

    expect(picker.pickCalls, 1);
    expect(picker.dialogTitle, l10n.settingsThemeImportDialogTitle);
    final settings = container.read(themeSettingsProvider).value!;
    expect(settings.customThemes, hasLength(2));
    final added = settings.customThemes.last;
    expect(added.id, 'custom-sakura-1a2b3c-2');
    expect(added.name, 'Imported');
    expect(added.dark, imported.dark);
    expect(settings.colorThemeId, added.id);
    expect(
      find.text(l10n.settingsThemeImportSuccess('Imported')),
      findsOneWidget,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('theme_settings.v1'), contains(added.id));
  });

  testWidgets('読み込み失敗は理由を SnackBar に表示し追加しない', (tester) async {
    picker.pickResult = ThemePickedFile(
      name: 'bad.json',
      bytes: Uint8List.fromList(utf8.encode('{broken')),
    );
    final container = await pumpSettings(tester);
    await tester.tap(find.byKey(const Key('settings.themeCustom.import')));
    await tester.pumpAndSettle();

    expect(
      find.text(
        l10n.settingsThemeImportFailed(
          formatThemeFileError(l10n, ThemeFileErrorKind.invalidJson),
        ),
      ),
      findsOneWidget,
    );
    expect(container.read(themeSettingsProvider).value?.customThemes, isEmpty);
  });

  testWidgets('読み込みキャンセル時は何も追加せず SnackBar も出さない', (tester) async {
    picker.pickResult = null;
    final container = await pumpSettings(tester);
    await tester.tap(find.byKey(const Key('settings.themeCustom.import')));
    await tester.pumpAndSettle();

    expect(picker.pickCalls, 1);
    expect(container.read(themeSettingsProvider).value?.customThemes, isEmpty);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('組み込みテーマのファイルを読み込むと custom-* ID に変換して追加する', (tester) async {
    picker.pickResult = ThemePickedFile(
      name: 'pink.json',
      bytes: Uint8List.fromList(
        utf8.encode(encodeThemeDefinition(AppBuiltinThemes.pink)),
      ),
    );
    final container = await pumpSettings(tester);
    await tester.tap(find.byKey(const Key('settings.themeCustom.import')));
    await tester.pumpAndSettle();

    final settings = container.read(themeSettingsProvider).value!;
    expect(settings.customThemes, hasLength(1));
    final added = settings.customThemes.single;
    expect(added.id, 'custom-pink');
    expect(added.id, isNot(startsWith('builtin.')));
    expect(added.name, AppBuiltinThemes.pink.name);
    expect(added.dark, AppBuiltinThemes.pink.dark);
    expect(settings.colorThemeId, 'custom-pink');
    expect(
      find.text(l10n.settingsThemeImportSuccess(AppBuiltinThemes.pink.name)),
      findsOneWidget,
    );
  });

  testWidgets('読み込み結果の保存に失敗したらエラーを表示し追加しない', (tester) async {
    final imported = AppBuiltinThemes.orange.copyWith(
      id: 'custom-imported',
      name: 'Imported',
    );
    picker.pickResult = ThemePickedFile(
      name: 'import.json',
      bytes: Uint8List.fromList(utf8.encode(encodeThemeDefinition(imported))),
    );
    final container = await pumpSettings(
      tester,
      rejectWriteContaining: '"name":"Imported"',
    );
    await tester.tap(find.byKey(const Key('settings.themeCustom.import')));
    await tester.pumpAndSettle();

    expect(
      find.text(
        l10n.settingsThemeImportFailed(l10n.settingsThemeErrorSaveFailed),
      ),
      findsOneWidget,
    );
    expect(container.read(themeSettingsProvider).value?.customThemes, isEmpty);
  });

  testWidgets('カスタムテーマ行のメニューから書き出せる', (tester) async {
    await pumpSettings(tester, custom: [sakura]);
    await tester.ensureVisible(
      find.byKey(Key('settings.themeCustom.menu.${sakura.id}')),
    );
    await tester.tap(find.byKey(Key('settings.themeCustom.menu.${sakura.id}')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(Key('settings.themeCustom.export.${sakura.id}')),
    );
    await tester.pumpAndSettle();

    expect(picker.saveCalls, 1);
    expect(picker.dialogTitle, l10n.settingsThemeExportDialogTitle);
    expect(picker.fileName, 'sardry-theme-${sakura.id}.json');
    expect(picker.mimeType, 'application/json');
    expect(
      decodeThemeDefinition(utf8.decode(picker.bytes!)).definition,
      sakura,
    );
    expect(
      find.text(l10n.settingsThemeExportSuccess(picker.fileName!)),
      findsOneWidget,
    );
  });

  testWidgets('組み込みテーマカードからも書き出せる', (tester) async {
    await pumpSettings(tester);
    await tester.tap(
      find.byKey(const Key('settings.themeExport.builtin.green')),
    );
    await tester.pumpAndSettle();

    expect(picker.saveCalls, 1);
    expect(picker.dialogTitle, l10n.settingsThemeExportDialogTitle);
    expect(picker.fileName, 'sardry-theme-builtin.green.json');
    expect(picker.mimeType, 'application/json');
    expect(
      decodeThemeDefinition(utf8.decode(picker.bytes!)).definition,
      AppBuiltinThemes.green,
    );
    expect(
      find.text(l10n.settingsThemeExportSuccess(picker.fileName!)),
      findsOneWidget,
    );
  });

  testWidgets('書き出しキャンセル時は SnackBar を出さない', (tester) async {
    picker.saveResult = false;
    await pumpSettings(tester, custom: [sakura]);
    await tester.ensureVisible(
      find.byKey(Key('settings.themeCustom.menu.${sakura.id}')),
    );
    await tester.tap(find.byKey(Key('settings.themeCustom.menu.${sakura.id}')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(Key('settings.themeCustom.export.${sakura.id}')),
    );
    await tester.pumpAndSettle();

    expect(picker.saveCalls, 1);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('設定画面からの書き出し失敗は理由を SnackBar に表示する', (tester) async {
    picker.saveError = StateError('disk full');
    await pumpSettings(tester, custom: [sakura]);
    await tester.ensureVisible(
      find.byKey(Key('settings.themeCustom.menu.${sakura.id}')),
    );
    await tester.tap(find.byKey(Key('settings.themeCustom.menu.${sakura.id}')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(Key('settings.themeCustom.export.${sakura.id}')),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        l10n.settingsThemeExportFailed(
          formatThemeFileError(l10n, ThemeFileErrorKind.writeFailed),
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('非選択の組み込みテーマの書き出しアイコンを押しても選択テーマは変わらない', (tester) async {
    final container = await pumpSettings(tester);
    final export = find.byKey(const Key('settings.themeExport.builtin.pink'));
    await tester.ensureVisible(export);
    await tester.tap(export);
    await tester.pumpAndSettle();

    expect(picker.saveCalls, 1);
    expect(picker.fileName, 'sardry-theme-builtin.pink.json');
    expect(
      container.read(themeSettingsProvider).value?.colorThemeId,
      AppBuiltinThemes.greenId,
    );
    expect(
      find.text(
        l10n.settingsThemeExportSuccess('sardry-theme-builtin.pink.json'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('エディタから書き出せる（未入力なら書き出さずエラー）', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(
      overrides: [
        themeFileServiceProvider.overrideWithValue(
          ThemeFileService(picker: picker),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(themeSettingsProvider.future);

    tester.view.physicalSize = const Size(1200, 900);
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
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  key: const Key('openEditor'),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ThemeEditorPage(),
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

    // 名前が空なら書き出さずエラー表示。
    await tester.tap(find.byKey(const Key('themeEditor.export')));
    await tester.pumpAndSettle();
    expect(picker.saveCalls, 0);
    expect(find.text(l10n.settingsThemeEditorNameInvalid), findsOneWidget);

    await tester.enterText(find.byKey(const Key('themeEditor.name')), 'Ocean');
    await tester.pump();
    await tester.tap(find.byKey(const Key('themeEditor.export')));
    await tester.pumpAndSettle();

    expect(picker.saveCalls, 1);
    expect(picker.dialogTitle, l10n.settingsThemeExportDialogTitle);
    expect(picker.fileName, startsWith('sardry-theme-custom-ocean-'));
    expect(picker.fileName, endsWith('.json'));
    final exported = decodeThemeDefinition(utf8.decode(picker.bytes!))
        .definition!;
    expect(exported.name, 'Ocean');
    expect(appThemeIdPattern.hasMatch(exported.id), isTrue);
    expect(
      find.text(l10n.settingsThemeExportSuccess(picker.fileName!)),
      findsOneWidget,
    );

    // 保存失敗時はエラー SnackBar。
    ScaffoldMessenger.of(
      tester.element(find.byKey(const Key('themeEditor.export'))),
    ).clearSnackBars();
    await tester.pumpAndSettle();
    picker.saveError = StateError('disk full');
    await tester.tap(find.byKey(const Key('themeEditor.export')));
    await tester.pumpAndSettle();
    expect(
      find.text(
        l10n.settingsThemeExportFailed(
          formatThemeFileError(l10n, ThemeFileErrorKind.writeFailed),
        ),
      ),
      findsOneWidget,
    );
  });
}
