// カスタム絵文字の Markdown インライン描画のテスト。

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:file/file.dart' as pfile;
import 'package:file/local.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/widgets/mxc_image.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/features/chat/custom_emoji_cache.dart';
import 'package:sardry/features/chat/custom_emoji_view.dart';
import 'package:sardry/features/chat/emoji_packs.dart';
import 'package:sardry/features/chat/reactions.dart';

import 'attachment_cache_test_helpers.dart';

class _MockClient extends Mock implements Client {}

class _MockEvent extends Mock implements Event {}

class _MockRoom extends Mock implements Room {}

class _MockTimeline extends Mock implements Timeline {}

/// 2x2 の 3 フレーム（赤・青・緑）のアニメーション GIF（各フレーム 0ms）。
final _animatedGifBytes = base64Decode(
  'R0lGODlhAgACAIEAAP8AAAAAAAAAAAAAACH/C05FVFNDQVBFMi4wAwEAAAAh+QQIAAAAACwA'
  'AAAAAgACAAAIBgABCAQQEAAh+QQIAAAAACwAAAAAAgACAIEAAP8AAAAAAAAAAAAIBgABCAQQ'
  'EAAh+QQIAAAAACwAAAAAAgACAIEA/wAAAAAAAAAAAAAIBgABCAQQEAA7',
);

/// 2x2 の 2 フレーム（赤・青）のアニメーション GIF（各フレーム 30ms）。
final _normalDelayGifBytes = () {
  final first = img.Image(width: 2, height: 2)..frameDuration = 30;
  img.fill(first, color: img.ColorRgb8(255, 0, 0));
  final second = img.Image(width: 2, height: 2)..frameDuration = 30;
  img.fill(second, color: img.ColorRgb8(0, 0, 255));
  first.addFrame(second);
  return img.encodeGif(first);
}();

class _GifCacheManager extends Fake implements BaseCacheManager {
  _GifCacheManager(this.file);

  final pfile.File file;

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) => Stream.value(
    FileInfo(
      file,
      FileSource.Cache,
      DateTime.now().add(const Duration(days: 1)),
      url,
    ),
  );

  @override
  Future<void> removeFile(String key) async {}
}

EmojiCatalog _catalog() => EmojiCatalog([
  EmojiPack(
    id: 'pack',
    slug: 'my-pack',
    displayName: 'My Pack',
    images: [
      EmojiImage(
        shortcode: 'wave',
        mxc: Uri(scheme: 'mxc', host: 'example.org', path: '/wave'),
        packId: 'pack',
        packDisplayName: 'My Pack',
        body: 'waving hand',
        width: 64,
        height: 32,
      ),
    ],
  ),
]);

List<md.Node> _parseInline(
  String text,
  EmojiCatalog catalog, {
  SenderEmoteSet? senderEmotes,
}) => md.Document(
  inlineSyntaxes: [CustomEmoteSyntax(catalog, senderEmotes: senderEmotes)],
).parseInline(text);

Iterable<md.Element> _elements(md.Node node) sync* {
  if (node is! md.Element) return;
  yield node;
  for (final child in node.children ?? const <md.Node>[]) {
    yield* _elements(child);
  }
}

void main() {
  test('既知の shortcode はカスタム要素になる', () {
    final nodes = _parseInline('hello :wave:', _catalog());
    final elements = nodes.whereType<md.Element>().toList();
    expect(elements, hasLength(1));
    expect(elements.single.tag, kCustomEmoteTag);
    expect(elements.single.attributes['mxc'], 'mxc://example.org/wave');
    expect(elements.single.textContent, ':wave:');
  });

  test(':pack~shortcode: もカスタム要素になる', () {
    final nodes = _parseInline(':my-pack~wave:', _catalog());
    final element = nodes.whereType<md.Element>().single;
    expect(element.tag, kCustomEmoteTag);
    expect(element.attributes['shortcode'], 'wave');
  });

  test('未知の shortcode は文字のまま残る', () {
    final nodes = _parseInline('hello :unknown:', _catalog());
    expect(nodes.whereType<md.Element>(), isEmpty);
    expect(nodes.map((n) => n.textContent).join(), 'hello :unknown:');
  });

  test('パック指定が解決できない shortcode は文字のまま残る', () {
    final nodes = _parseInline(':nope~wave:', _catalog());
    expect(nodes.whereType<md.Element>(), isEmpty);
    expect(nodes.map((n) => n.textContent).join(), ':nope~wave:');
  });

  test('送信者が formatted_body で指定した画像をカタログより優先する', () {
    final sender = parseSenderEmotes(
      '<img data-mx-emoticon src="mxc://example.org/sender-wave" '
      'title="wave">',
    );
    final nodes = _parseInline(':wave:', _catalog(), senderEmotes: sender);
    final element = nodes.whereType<md.Element>().single;
    expect(element.tag, kCustomEmoteTag);
    expect(element.attributes['mxc'], 'mxc://example.org/sender-wave');
  });

  test('インラインコード内は置換しない', () {
    final nodes = _parseInline('`:wave:`', _catalog());
    final elements = _elements(md.Element('p', nodes)).toList();
    expect(elements.any((e) => e.tag == kCustomEmoteTag), isFalse);
    expect(elements.any((e) => e.tag == 'code'), isTrue);
  });

  test('フェンスコード内は置換しない', () {
    final doc = md.Document(inlineSyntaxes: [CustomEmoteSyntax(_catalog())]);
    final nodes = doc.parse('```\n:wave:\n```\n');
    expect(
      nodes.any((n) => _elements(n).any((e) => e.tag == kCustomEmoteTag)),
      isFalse,
    );
    expect(nodes.any((n) => _elements(n).any((e) => e.tag == 'code')), isTrue);
  });

  group('ウィジェット', () {
    late _MockClient client;

    setUp(() {
      useFakeCustomEmojiCache();
      // グローバルキャッシュに残った Future は前のテストの FakeAsync ゾーンに
      // 紐づき、次のテストで完了コールバックが走らないため毎回クリアする。
      clearMxcThumbCache();
      client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('token');
      when(() => client.authenticatedMediaSupported())
          .thenAnswer((_) async => false);
    });

    Widget wrap(Widget child) => ProviderScope(
      overrides: [clientProvider.overrideWithValue(client)],
      child: MaterialApp(home: Scaffold(body: child)),
    );

    Widget image(double size) => const SizedBox();

    testWidgets('MarkdownBody が CustomEmoteImage を描画する', (tester) async {
      final catalog = _catalog();
      await tester.pumpWidget(
        wrap(
          MarkdownBody(
            data: 'hello :wave:!',
            inlineSyntaxes: [CustomEmoteSyntax(catalog)],
            builders: {
              kCustomEmoteTag: CustomEmoteBuilder(
                catalog: catalog,
                imageBuilder: (_, _, _, _, _, _) =>
                    image(kCustomEmoteInlineSize),
              ),
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CustomEmoteImage), findsOneWidget);
      expect(
        tester.widget<MxcImage>(find.byType(MxcImage)).cacheManager,
        same(CustomEmojiCache.instance.manager),
      );
    });

    testWidgets('ジャンボ表示も CustomEmoteImage を並べる', (tester) async {
      await tester.pumpWidget(
        wrap(
          JumboEmoteText(
            body: ':wave:',
            catalog: _catalog(),
            imageBuilder: (_, _, _, _, _, _) => image(kCustomEmoteJumboSize),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CustomEmoteImage), findsOneWidget);
    });

    testWidgets('ジャンボ表示で Unicode とカスタム絵文字を混在できる', (tester) async {
      await tester.pumpWidget(
        wrap(
          JumboEmoteText(
            body: '😀 :wave:',
            catalog: _catalog(),
            imageBuilder: (_, _, _, _, _, _) => image(kCustomEmoteJumboSize),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(CustomEmoteImage), findsOneWidget);
      expect(find.textContaining('😀'), findsOneWidget);
    });

    testWidgets('画像を表示できないときは :shortcode: を出す', (tester) async {
      await tester.pumpWidget(
        wrap(
          CustomEmoteImage(
            mxc: Uri(scheme: 'mxc', host: 'example.org', path: '/wave'),
            shortcode: 'wave',
            size: kCustomEmoteInlineSize,
            imageBuilder: (_, _, _, _, fallback, _) => fallback,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(':wave:'), findsOneWidget);
    });

    testWidgets(
      'CustomEmoteImage / MarkdownBody / JumboEmoteText は元画像の /download/ URL を要求する',
      (tester) async {
        final urls = <String>[];
        Widget recordingBuilder(
          BuildContext _,
          String url,
          String _,
          Map<String, String> _,
          Widget _,
          VoidCallback _,
        ) {
          urls.add(url);
          return const SizedBox();
        }

        final catalog = _catalog();

        await tester.pumpWidget(
          wrap(
            CustomEmoteImage(
              mxc: Uri(scheme: 'mxc', host: 'example.org', path: '/wave'),
              shortcode: 'wave',
              size: kCustomEmoteInlineSize,
              imageBuilder: recordingBuilder,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.widget<MxcImage>(find.byType(MxcImage)).useOriginal,
          isTrue,
        );
        expect(
          Uri.parse(urls.last).path,
          '/_matrix/media/v3/download/example.org/wave',
        );

        urls.clear();
        await tester.pumpWidget(
          wrap(
            MarkdownBody(
              data: 'hello :wave:!',
              inlineSyntaxes: [CustomEmoteSyntax(catalog)],
              builders: {
                kCustomEmoteTag: CustomEmoteBuilder(
                  catalog: catalog,
                  imageBuilder: recordingBuilder,
                ),
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.widget<MxcImage>(find.byType(MxcImage)).useOriginal,
          isTrue,
        );
        expect(
          Uri.parse(urls.last).path,
          '/_matrix/media/v3/download/example.org/wave',
        );

        urls.clear();
        await tester.pumpWidget(
          wrap(
            JumboEmoteText(
              body: ':wave:',
              catalog: catalog,
              imageBuilder: recordingBuilder,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          tester.widget<MxcImage>(find.byType(MxcImage)).useOriginal,
          isTrue,
        );
        expect(
          Uri.parse(urls.last).path,
          '/_matrix/media/v3/download/example.org/wave',
        );
      },
    );

    testWidgets('JumboEmoteText の senderEmotes でもカタログの属性を補完する', (tester) async {
      final catalog = EmojiCatalog([
        EmojiPack(
          id: 'pack',
          slug: 'my-pack',
          displayName: 'My Pack',
          images: [
            EmojiImage(
              shortcode: 'wave',
              mxc: Uri.parse('mxc://example.org/sender-wave'),
              packId: 'pack',
              packDisplayName: 'My Pack',
              body: 'waving hand',
              width: 64,
              height: 32,
              animated: true,
            ),
          ],
        ),
      ]);
      final sender = parseSenderEmotes(
        '<img data-mx-emoticon src="mxc://example.org/sender-wave" '
        'title="wave">',
      );
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          wrap(
            JumboEmoteText(
              body: ':wave:',
              catalog: catalog,
              senderEmotes: sender,
              imageBuilder: (_, _, _, _, _, _) => const SizedBox(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final image = tester.widget<CustomEmoteImage>(
          find.byType(CustomEmoteImage),
        );
        expect(image.body, 'waving hand');
        expect(image.width, 64);
        expect(image.height, 32);
        expect(image.animated, isTrue);
        expect(tester.getSize(find.byType(MxcImage)), const Size(36, 18));
        expect(find.bySemanticsLabel('waving hand'), findsOneWidget);
      } finally {
        handle.dispose();
      }
    });

    testWidgets('ReactionChips は未知の mxc リアクションを元画像で描画する', (tester) async {
      final event = _MockEvent();
      final room = _MockRoom();
      final timeline = _MockTimeline();
      when(() => event.room).thenReturn(room);
      when(() => room.client).thenReturn(client);
      when(() => room.canSendEvent(EventTypes.Reaction)).thenReturn(false);

      await tester.pumpWidget(
        wrap(
          ReactionChips(
            event: event,
            timeline: timeline,
            groups: [ReactionGroup('mxc://example.org/unknown')],
            onPickMore: () {},
            catalog: _catalog(),
          ),
        ),
      );
      await tester.pump();

      final image = tester.widget<MxcImage>(find.byType(MxcImage));
      expect(image.useOriginal, isTrue);
      expect(image.uri, Uri.parse('mxc://example.org/unknown'));

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('アニメーション GIF のカスタム絵文字はフレームが切り替わる', (tester) async {
      final tempDir = Directory.systemTemp.createTempSync(
        'sardry_animated_emoji_test_',
      );
      ImageStream? stream;
      ImageStreamListener? listener;
      addTearDown(() {
        if (stream != null && listener != null) {
          stream.removeListener(listener);
        }
        PaintingBinding.instance.imageCache.clear();
        PaintingBinding.instance.imageCache.clearLiveImages();
        resetCustomEmojiCacheForTest();
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final file = File('${tempDir.path}/emoji.gif')
        ..writeAsBytesSync(_animatedGifBytes);
      CustomEmojiCache.instance = CustomEmojiCache(
        cacheManagerFactory: () =>
            _GifCacheManager(const LocalFileSystem().file(file.path)),
        deleteCacheDirectory: () async {},
      );

      await tester.pumpWidget(
        wrap(
          CustomEmoteImage(
            mxc: Uri.parse('mxc://example.org/animated-gif-regression'),
            shortcode: 'anim',
            size: kCustomEmoteInlineSize,
          ),
        ),
      );

      // URI 解決後に Image（ResizeImage でラップされた元画像プロバイダ）が
      // 構築されるまで決定的に pump する。
      for (var i = 0; i < 10; i++) {
        await tester.pump();
        if (find.byType(Image).evaluate().isNotEmpty) break;
      }
      final imageWidget = tester.widget<Image>(find.byType(Image));
      final provider = imageWidget.image as ResizeImage;
      expect(provider.policy, ResizeImagePolicy.fit);
      final baseProvider = provider.imageProvider as CachedNetworkImageProvider;
      expect(baseProvider.minFrameDuration, const Duration(milliseconds: 100));

      // ウィジェットと同じ ResizeImage プロバイダを resolve し、最初の
      // フレームと次のフレームの変化を Completer で待つ。
      final firstFrame = Completer<ui.Image>();
      final nextFrame = Completer<ui.Image>();
      ui.Image? firstImage;
      stream = provider.resolve(ImageConfiguration.empty);
      listener = ImageStreamListener(
        (info, _) {
          if (firstImage == null) {
            firstImage = info.image;
            if (!firstFrame.isCompleted) firstFrame.complete(info.image);
          } else if (!identical(info.image, firstImage) &&
              !nextFrame.isCompleted) {
            nextFrame.complete(info.image);
          }
        },
        onError: (error, stackTrace) {
          if (!firstFrame.isCompleted) {
            firstFrame.completeError(error, stackTrace);
          }
          if (!nextFrame.isCompleted) {
            nextFrame.completeError(error, stackTrace);
          }
        },
      );
      stream.addListener(listener);

      Future<void> pumpUntilFrame(Completer<ui.Image> target) async {
        for (var i = 0; i < 50 && !target.isCompleted; i++) {
          // 実時間のスリープではなく、デコード完了のイベントループに譲る。
          await tester.runAsync(() => Future<void>.delayed(Duration.zero));
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(target.isCompleted, isTrue);
        await target.future;
      }

      await pumpUntilFrame(firstFrame);
      final first = await firstFrame.future;
      await pumpUntilFrame(nextFrame);
      final next = await nextFrame.future;
      expect(next, isNot(same(first)));

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('通常フレーム遅延のアニメーション GIF は minFrameDuration 100ms でも減速されない', (
      tester,
    ) async {
      final tempDir = Directory.systemTemp.createTempSync(
        'sardry_normal_delay_gif_test_',
      );
      ImageStream? stream;
      ImageStreamListener? listener;
      addTearDown(() {
        if (stream != null && listener != null) {
          stream.removeListener(listener);
        }
        PaintingBinding.instance.imageCache.clear();
        PaintingBinding.instance.imageCache.clearLiveImages();
        resetCustomEmojiCacheForTest();
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final file = File('${tempDir.path}/normal.gif')
        ..writeAsBytesSync(_normalDelayGifBytes);
      CustomEmojiCache.instance = CustomEmojiCache(
        cacheManagerFactory: () =>
            _GifCacheManager(const LocalFileSystem().file(file.path)),
        deleteCacheDirectory: () async {},
      );

      await tester.pumpWidget(
        wrap(
          CustomEmoteImage(
            mxc: Uri.parse('mxc://example.org/normal-delay-gif'),
            shortcode: 'anim',
            size: kCustomEmoteInlineSize,
          ),
        ),
      );

      for (var i = 0; i < 10; i++) {
        await tester.pump();
        if (find.byType(Image).evaluate().isNotEmpty) break;
      }
      final imageWidget = tester.widget<Image>(find.byType(Image));
      final provider = imageWidget.image as ResizeImage;
      final baseProvider = provider.imageProvider as CachedNetworkImageProvider;
      expect(baseProvider.minFrameDuration, const Duration(milliseconds: 100));

      final firstFrame = Completer<ui.Image>();
      final nextFrame = Completer<ui.Image>();
      ui.Image? firstImage;
      stream = provider.resolve(ImageConfiguration.empty);
      listener = ImageStreamListener(
        (info, _) {
          if (firstImage == null) {
            firstImage = info.image;
            if (!firstFrame.isCompleted) firstFrame.complete(info.image);
          } else if (!identical(info.image, firstImage) &&
              !nextFrame.isCompleted) {
            nextFrame.complete(info.image);
          }
        },
        onError: (error, stackTrace) {
          if (!firstFrame.isCompleted) {
            firstFrame.completeError(error, stackTrace);
          }
          if (!nextFrame.isCompleted) {
            nextFrame.completeError(error, stackTrace);
          }
        },
      );
      stream.addListener(listener);

      // 実時間のスリープを使わず、デコード完了のイベントループに譲りながら
      // 偽の時計を進めずに最初のフレームを待つ。
      for (var i = 0; i < 50 && !firstFrame.isCompleted; i++) {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump(Duration.zero);
      }
      expect(firstFrame.isCompleted, isTrue);
      final first = await firstFrame.future;

      // 2 フレーム目のデコードを進めつつ、30ms のフレーム遅延は経過させない。
      for (var i = 0; i < 50 && !nextFrame.isCompleted; i++) {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump(Duration.zero);
      }
      expect(nextFrame.isCompleted, isFalse);

      // 30ms の通常フレームは 40ms 経過で切り替わる（100ms に減速されない）。
      await tester.pump(const Duration(milliseconds: 40));
      expect(nextFrame.isCompleted, isTrue);
      final next = await nextFrame.future;
      expect(next, isNot(same(first)));

      await tester.pumpWidget(const SizedBox());
    });
  });
}
