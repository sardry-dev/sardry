// 設定画面の一般セクション（画像の自動読み込み条件）の Widget テスト。

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/settings/general_settings.dart';
import 'package:sardry/features/settings/settings_page.dart';
import 'package:sardry/features/voice/voice_providers.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MockClient extends Mock implements Client {}

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));
  late _MockClient client;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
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
    Size size = const Size(1000, 700),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(
      overrides: [
        clientProvider.overrideWithValue(client),
        voiceScreenShareUiSupportedProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);
    await container.read(generalSettingsProvider.future);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          locale: Locale('ja'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('広い画面では「一般」が先頭・初期表示され、画像の読み込み条件を変更・永続化できる', (tester) async {
    final container = await pumpSettings(tester);

    expect(find.text(l10n.settingsSectionGeneral), findsOneWidget);
    expect(find.text(l10n.settingsGeneralImageLoadTitle), findsOneWidget);
    expect(
      container.read(generalSettingsProvider).value?.imageAutoLoadMode,
      ImageAutoLoadMode.always,
    );

    final generalY = tester
        .getTopLeft(find.text(l10n.settingsSectionGeneral))
        .dy;
    final accountY = tester
        .getTopLeft(find.text(l10n.settingsSectionAccount))
        .dy;
    expect(generalY, lessThan(accountY));

    await tester.tap(find.byKey(const Key('settings.imageAutoLoad.wifiOnly')));
    await tester.pumpAndSettle();
    expect(
      container.read(generalSettingsProvider).value?.imageAutoLoadMode,
      ImageAutoLoadMode.wifiOnly,
    );

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('general_settings.v1'), contains('wifiOnly'));

    await tester.tap(find.byKey(const Key('settings.imageAutoLoad.never')));
    await tester.pumpAndSettle();
    expect(
      container.read(generalSettingsProvider).value?.imageAutoLoadMode,
      ImageAutoLoadMode.never,
    );
  });

  testWidgets('狭い画面でも「一般」サブページを開いて画像の読み込み条件を切り替えられる', (tester) async {
    final container = await pumpSettings(tester, size: const Size(500, 700));

    await tester.tap(find.text(l10n.settingsSectionGeneral));
    await tester.pumpAndSettle();

    expect(
      find.widgetWithText(AppBar, l10n.settingsSectionGeneral),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('settings.imageAutoLoad.wifiOnly')));
    await tester.pumpAndSettle();
    expect(
      container.read(generalSettingsProvider).value?.imageAutoLoadMode,
      ImageAutoLoadMode.wifiOnly,
    );
  });

  testWidgets('広い画面でボイスチャット映像配信の自動再生スイッチを切り替え・永続化できる', (tester) async {
    final container = await pumpSettings(tester);

    expect(find.text(l10n.settingsGeneralVoiceTitle), findsOneWidget);
    expect(
      find.text(l10n.settingsGeneralAutoWatchVideoStreams),
      findsOneWidget,
    );
    expect(
      container.read(generalSettingsProvider).value?.autoWatchVideoStreams,
      isFalse,
    );

    final toggle = find.byKey(const Key('settings.autoWatchVideoStreams'));
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(
      container.read(generalSettingsProvider).value?.autoWatchVideoStreams,
      isTrue,
    );

    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('general_settings.v1'),
      contains('"autoWatchVideoStreams":true'),
    );

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(
      container.read(generalSettingsProvider).value?.autoWatchVideoStreams,
      isFalse,
    );
  });

  testWidgets('狭い画面でも「一般」サブページから映像配信の自動再生スイッチを切り替えられる', (tester) async {
    final container = await pumpSettings(tester, size: const Size(500, 700));

    await tester.tap(find.text(l10n.settingsSectionGeneral));
    await tester.pumpAndSettle();

    final toggle = find.byKey(const Key('settings.autoWatchVideoStreams'));
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(
      container.read(generalSettingsProvider).value?.autoWatchVideoStreams,
      isTrue,
    );
  });
}
