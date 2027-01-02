// 絵文字ピッカーテスト用の共通モック・ヘルパー。

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/chat/emoji_deck_settings.dart';
import 'package:sardry/features/chat/emoji_item.dart';
import 'package:sardry/features/chat/emoji_packs.dart';
import 'package:sardry/features/chat/emoji_packs_provider.dart';
import 'package:sardry/features/chat/emoji_picker_dialog.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PickerMockClient extends Mock implements Client {}

class PickerMockRoom extends Mock implements Room {}

class PickerMockEvent extends Mock implements Event {}

class PickerMockTimeline extends Mock implements Timeline {}

const pickerRoomId = '!room:example.org';

final pickerL10n = lookupAppLocalizations(const Locale('ja'));

Widget fakePickerImageBuilder(
  BuildContext context,
  String imageUrl,
  String cacheKey,
  Map<String, String> headers,
  Widget fallback,
  VoidCallback onError,
) => const SizedBox(width: 28, height: 28, child: Icon(Icons.image_outlined));

EmojiCatalog testEmojiCatalog() => EmojiCatalog([
  EmojiPack(
    id: 'pack-cat',
    slug: 'cat-pack',
    displayName: 'Cat Pack',
    images: [
      EmojiImage(
        shortcode: 'cat_wave',
        mxc: Uri.parse('mxc://example.org/cat_wave'),
        packId: 'pack-cat',
        packDisplayName: 'Cat Pack',
        body: 'waving cat',
        width: 64,
        height: 64,
      ),
      EmojiImage(
        shortcode: 'party_blob',
        mxc: Uri.parse('mxc://example.org/party_blob'),
        packId: 'pack-cat',
        packDisplayName: 'Cat Pack',
        body: 'party blob',
        width: 64,
        height: 64,
      ),
    ],
  ),
  EmojiPack(
    id: 'pack-other',
    slug: 'other-pack',
    displayName: 'Other Pack',
    images: [
      EmojiImage(
        shortcode: 'other_cat',
        mxc: Uri.parse('mxc://example.org/other_cat'),
        packId: 'pack-other',
        packDisplayName: 'Other Pack',
        body: 'other room cat',
        width: 64,
        height: 64,
      ),
    ],
  ),
]);

final catWaveItem = const EmojiItem.custom(
  mxc: 'mxc://example.org/cat_wave',
  shortcode: 'cat_wave',
  packSlug: 'cat-pack',
);

Map<String, Object> deckPrefs(EmojiDeckState state) => {
  'emoji_deck.v1': jsonEncode(state.toJson()),
};

ProviderContainer createPickerContainer({
  Map<String, Object>? prefs,
  EmojiCatalog? catalog,
}) {
  if (prefs != null) SharedPreferences.setMockInitialValues(prefs);
  final client = PickerMockClient();
  when(() => client.homeserver).thenReturn(Uri.parse('https://example.org'));
  when(() => client.accessToken).thenReturn('token');
  when(() => client.authenticatedMediaSupported())
      .thenAnswer((_) async => false);
  when(() => client.userID).thenReturn(const UserId('@me:example.org'));
  final container = ProviderContainer(
    overrides: [
      clientProvider.overrideWithValue(client),
      if (catalog != null)
        emojiCatalogProvider(pickerRoomId).overrideWithValue(catalog),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

Widget buildPickerApp({
  required ProviderContainer container,
  required EmojiCatalog catalog,
  required ValueChanged<String?> onPicked,
  EmojiPickerMode mode = EmojiPickerMode.text,
}) {
  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      locale: const Locale('ja'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              key: const Key('openPicker'),
              onPressed: () async {
                final result = await pickEmoji(
                  context,
                  catalog: catalog,
                  mode: mode,
                  imageBuilder: fakePickerImageBuilder,
                );
                onPicked(result);
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
}

void useDesktopPickerSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> openEmojiPicker(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('openPicker')));
  await tester.pumpAndSettle();
}
