// MxcImage 再試行・MvAvatar プロフィールフォールバック（Issue #24）のテスト。

import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:file/file.dart' as pfile;
import 'package:file/local.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:matrix/matrix.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sardry/app/session_reset.dart';
import 'package:sardry/app/widgets/mv_avatar.dart';
import 'package:sardry/app/widgets/mxc_image.dart';
import 'package:sardry/core/client_manager.dart';
import 'package:sardry/core/image_disk_cache.dart';

import '../chat/attachment_cache_test_helpers.dart';

class _MockClient extends Mock implements Client {}

class _RecordingCacheManager extends Fake implements CacheManager {
  final removed = <String>[];

  @override
  Future<void> removeFile(String key) async {
    removed.add(key);
  }

  @override
  Stream<FileResponse> getFileStream(
    String url, {
    String? key,
    Map<String, String>? headers,
    bool withProgress = false,
  }) => const Stream<FileResponse>.empty();
}

class _FileCacheManager extends _RecordingCacheManager {
  _FileCacheManager(this.file);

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
}

void main() {
  setUpAll(() {
    registerFallbackValue(const UserId('@fallback:example.org'));
  });

  setUp(() {
    clearMxcThumbCache();
    useFakeAttachmentCache();
  });

  group('MxcImage', () {
    testWidgets('サムネイル URI 解決の初回失敗はキャッシュされず、自動リトライで表示される', (tester) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');

      var resolveCalls = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [clientProvider.overrideWithValue(client)],
          child: MaterialApp(
            home: Scaffold(
              body: MxcImage(
                uri: Uri.parse('mxc://example.org/abc'),
                size: 40,
                placeholder: const Text('FALLBACK'),
                retryDelay: (_) => const Duration(milliseconds: 50),
                resolveUri: (_, _, _) async {
                  resolveCalls++;
                  if (resolveCalls == 1) throw Exception('504');
                  return Uri.parse('https://example.org/media/abc');
                },
                imageBuilder: (_, url, _, _, _, _) => Text('IMG:$url'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('FALLBACK'), findsOneWidget);
      expect(resolveCalls, 1);

      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump();

      expect(resolveCalls, 2);
      expect(find.text('IMG:https://example.org/media/abc'), findsOneWidget);
    });

    testWidgets('画像取得エラー (401/404/504) 後に自動リトライし成功する', (tester) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');

      var renderCount = 0;
      final evicted = <String>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [clientProvider.overrideWithValue(client)],
          child: MaterialApp(
            home: Scaffold(
              body: MxcImage(
                uri: Uri.parse('mxc://example.org/xyz'),
                size: 40,
                placeholder: const Text('FALLBACK'),
                retryDelay: (_) => const Duration(milliseconds: 50),
                evictCache: (url, {cacheKey}) async =>
                    evicted.add(cacheKey ?? url),
                resolveUri: (_, _, _) async =>
                    Uri.parse('https://example.org/media/xyz'),
                imageBuilder: (_, url, _, _, fallback, onError) {
                  renderCount++;
                  if (renderCount == 1) {
                    onError();
                    return fallback;
                  }
                  return Text('LOADED:$url');
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('FALLBACK'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 60));
      await tester.pumpAndSettle();

      expect(evicted, hasLength(1));
      expect(renderCount, greaterThanOrEqualTo(2));
      expect(find.text('LOADED:https://example.org/media/xyz'), findsOneWidget);
    });

    testWidgets('親の再ビルドではバックオフをバイパスせず maxRetries で停止する', (tester) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');

      var resolveCalls = 0;
      Widget buildTree(int tick) => ProviderScope(
        overrides: [clientProvider.overrideWithValue(client)],
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                Text('tick:$tick'),
                MxcImage(
                  uri: Uri.parse('mxc://example.org/always_fail'),
                  size: 40,
                  placeholder: const Text('FALLBACK'),
                  retryDelay: (_) => const Duration(milliseconds: 50),
                  resolveUri: (_, _, _) async {
                    resolveCalls++;
                    throw Exception('fail');
                  },
                ),
              ],
            ),
          ),
        ),
      );

      await tester.pumpWidget(buildTree(0));
      await tester.pump();
      expect(resolveCalls, 1);

      // バックオフ待機中に親が再ビルドされても即座に再実行されない
      await tester.pumpWidget(buildTree(1));
      await tester.pump();
      expect(resolveCalls, 1);

      // maxRetries (3回) 分リトライして合計 4 回で停止する
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 60));
        await tester.pump();
      }
      expect(resolveCalls, 1 + MxcImage.maxRetries);
    });

    testWidgets('accessToken が null から非 null に変わると即座に再試行される', (tester) async {
      final client = _MockClient();
      String? token;
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenAnswer((_) => token);

      var renderCount = 0;
      Widget buildTree() => ProviderScope(
        overrides: [clientProvider.overrideWithValue(client)],
        child: MaterialApp(
          home: Scaffold(
            body: MxcImage(
              uri: Uri.parse('mxc://example.org/auth_retry'),
              size: 40,
              placeholder: const Text('FALLBACK'),
              retryDelay: (_) => const Duration(seconds: 30),
              evictCache: (_, {cacheKey}) async {},
              resolveUri: (_, _, _) async =>
                  Uri.parse('https://example.org/media/auth_retry'),
              imageBuilder: (_, url, _, headers, fallback, onError) {
                renderCount++;
                if (headers['authorization'] == null) {
                  onError();
                  return fallback;
                }
                return Text('OK:${headers['authorization']}');
              },
            ),
          ),
        ),
      );

      await tester.pumpWidget(buildTree());
      await tester.pump();
      expect(find.text('FALLBACK'), findsOneWidget);
      expect(renderCount, 1);

      // トークンが設定されると 30 秒待たずに即座に再描画・成功する
      token = 'fresh_token';
      await tester.pumpWidget(buildTree());
      await tester.pump();
      expect(find.text('OK:Bearer fresh_token'), findsOneWidget);
    });

    testWidgets('空 URI が返った場合はキャッシュせずリトライで成功する', (tester) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');

      var calls = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [clientProvider.overrideWithValue(client)],
          child: MaterialApp(
            home: Scaffold(
              body: MxcImage(
                uri: Uri.parse('mxc://example.org/empty_first'),
                size: 40,
                placeholder: const Text('FALLBACK'),
                retryDelay: (_) => const Duration(milliseconds: 50),
                resolveUri: (_, _, _) async {
                  calls++;
                  if (calls == 1) return Uri();
                  return Uri.parse('https://example.org/media/ok');
                },
                imageBuilder: (_, url, _, _, _, _) => Text('IMG:$url'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('FALLBACK'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump();
      expect(calls, 2);
      expect(find.text('IMG:https://example.org/media/ok'), findsOneWidget);
    });

    testWidgets('thumbnailMethod と animated でキャッシュキーが分かれる', (tester) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');

      final keys = <String>[];
      Widget image(ThumbnailMethod method, bool animated) => MxcImage(
        uri: Uri.parse('mxc://example.org/shared'),
        size: 20,
        thumbnailMethod: method,
        animated: animated,
        resolveUri: (_, _, _) async =>
            Uri.parse('https://example.org/media/shared'),
        imageBuilder: (_, url, cacheKey, _, _, _) {
          keys.add(cacheKey);
          return Text(cacheKey);
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [clientProvider.overrideWithValue(client)],
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  image(ThumbnailMethod.crop, false),
                  image(ThumbnailMethod.scale, false),
                  image(ThumbnailMethod.scale, true),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(keys.toSet(), hasLength(3));
      expect(keys.any((k) => k.contains('#crop')), isTrue);
      expect(keys.any((k) => k.contains('#scale')), isTrue);
      expect(keys.any((k) => k.contains('-animated')), isTrue);
    });

    testWidgets('animated はサムネイル URI に animated=true を付ける', (tester) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.authenticatedMediaSupported())
          .thenAnswer((_) async => false);

      String? requested;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [clientProvider.overrideWithValue(client)],
          child: MaterialApp(
            home: Scaffold(
              body: MxcImage(
                uri: Uri.parse('mxc://example.org/emoji'),
                size: 20,
                thumbnailMethod: ThumbnailMethod.scale,
                animated: true,
                imageBuilder: (_, url, _, _, _, _) {
                  requested = url;
                  return Text(url);
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(requested, isNotNull);
      final query = Uri.parse(requested!).queryParameters;
      expect(query['animated'], 'true');
      expect(query['method'], 'scale');
    });

    testWidgets('cacheManager を渡すとエラー時のキャッシュ削除に removeFile を使う', (
      tester,
    ) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');
      final manager = _RecordingCacheManager();
      var renderCount = 0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [clientProvider.overrideWithValue(client)],
          child: MaterialApp(
            home: Scaffold(
              body: MxcImage(
                uri: Uri.parse('mxc://example.org/cached'),
                size: 40,
                cacheManager: manager,
                placeholder: const Text('FALLBACK'),
                retryDelay: (_) => const Duration(milliseconds: 50),
                resolveUri: (_, _, _) async =>
                    Uri.parse('https://example.org/media/cached'),
                imageBuilder: (_, url, cacheKey, _, fallback, onError) {
                  renderCount++;
                  if (renderCount == 1) {
                    onError();
                    return fallback;
                  }
                  return Text('LOADED:$cacheKey');
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('FALLBACK'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 60));
      await tester.pumpAndSettle();

      expect(manager.removed, hasLength(1));
      expect(manager.removed.single, contains('mxc://example.org/cached@'));
      expect(find.textContaining('LOADED:'), findsOneWidget);
    });

    testWidgets('cacheManager 未指定時は ImageDiskCache のマネージャを使う', (tester) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');
      final manager = _RecordingCacheManager();
      ImageDiskCache.instance = ImageDiskCache(
        cacheManagerFactory: () => manager,
      );
      addTearDown(resetImageDiskCacheForTest);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [clientProvider.overrideWithValue(client)],
          child: MaterialApp(
            home: Scaffold(
              body: MxcImage(
                uri: Uri.parse('mxc://example.org/default_cache'),
                size: 40,
                resolveUri: (_, _, _) async =>
                    Uri.parse('https://example.org/media/default_cache'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      final image = tester.widget<CachedNetworkImage>(
        find.byType(CachedNetworkImage),
      );
      expect(image.cacheManager, same(manager));

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('cacheManager 未指定時のエラー eviction は ImageDiskCache のマネージャに向く', (
      tester,
    ) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');
      final manager = _RecordingCacheManager();
      ImageDiskCache.instance = ImageDiskCache(
        cacheManagerFactory: () => manager,
      );
      addTearDown(resetImageDiskCacheForTest);
      var renderCount = 0;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [clientProvider.overrideWithValue(client)],
          child: MaterialApp(
            home: Scaffold(
              body: MxcImage(
                uri: Uri.parse('mxc://example.org/default_evict'),
                size: 40,
                placeholder: const Text('FALLBACK'),
                retryDelay: (_) => const Duration(milliseconds: 50),
                resolveUri: (_, _, _) async =>
                    Uri.parse('https://example.org/media/default_evict'),
                imageBuilder: (_, url, cacheKey, _, fallback, onError) {
                  renderCount++;
                  if (renderCount == 1) {
                    onError();
                    return fallback;
                  }
                  return Text('LOADED:$cacheKey');
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('FALLBACK'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 60));
      await tester.pumpAndSettle();

      expect(manager.removed, hasLength(1));
      expect(
        manager.removed.single,
        contains('mxc://example.org/default_evict@'),
      );
      expect(find.textContaining('LOADED:'), findsOneWidget);
    });

    testWidgets('同じ cacheKey でも別の cacheManager なら重複排除しない', (tester) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');
      final firstManager = _RecordingCacheManager();
      final secondManager = _RecordingCacheManager();
      final errored = <_RecordingCacheManager>{};

      Widget image(_RecordingCacheManager manager) => MxcImage(
        uri: Uri.parse('mxc://example.org/shared-evict'),
        size: 40,
        cacheManager: manager,
        placeholder: const Text('FALLBACK'),
        retryDelay: (_) => const Duration(milliseconds: 50),
        resolveUri: (_, _, _) async =>
            Uri.parse('https://example.org/media/shared-evict'),
        imageBuilder: (_, url, cacheKey, _, fallback, onError) {
          if (errored.add(manager)) onError();
          return fallback;
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [clientProvider.overrideWithValue(client)],
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: [image(firstManager), image(secondManager)],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pump();

      expect(firstManager.removed, hasLength(1));
      expect(secondManager.removed, hasLength(1));
      expect(firstManager.removed.single, secondManager.removed.single);
    });

    testWidgets('uri 切替の待機中に古い URL が新しい cacheKey で渡されない', (tester) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');

      final secondCompleter = Completer<Uri>();
      final calls = <(String url, String cacheKey)>[];

      Widget buildTree(Uri uri) => ProviderScope(
        overrides: [clientProvider.overrideWithValue(client)],
        child: MaterialApp(
          home: Scaffold(
            body: MxcImage(
              uri: uri,
              size: 22,
              placeholder: const Text('FALLBACK'),
              resolveUri: (_, target, _) {
                if (target.path == '/first') {
                  return Future.value(
                    Uri.parse('https://example.org/media/first'),
                  );
                }
                return secondCompleter.future;
              },
              imageBuilder: (_, url, cacheKey, _, _, _) {
                calls.add((url, cacheKey));
                return Text('IMG:$url');
              },
            ),
          ),
        ),
      );

      await tester.pumpWidget(buildTree(Uri.parse('mxc://example.org/first')));
      await tester.pump();
      expect(find.text('IMG:https://example.org/media/first'), findsOneWidget);
      expect(calls, hasLength(1));
      expect(calls.single.$1, 'https://example.org/media/first');
      expect(calls.single.$2, startsWith('mxc://example.org/first@'));

      // 同一 MxcImage インスタンスの uri を未完了 Future の別画像へ差し替える。
      await tester.pumpWidget(buildTree(Uri.parse('mxc://example.org/second')));
      expect(find.text('FALLBACK'), findsOneWidget);
      // 待機中に古い URL + 新しい cacheKey で imageBuilder が呼ばれてはいけない。
      expect(calls, hasLength(1));

      secondCompleter.complete(Uri.parse('https://example.org/media/second'));
      await tester.pumpAndSettle();
      expect(find.text('IMG:https://example.org/media/second'), findsOneWidget);
      expect(calls, hasLength(2));
      expect(calls.last.$1, 'https://example.org/media/second');
      expect(calls.last.$2, startsWith('mxc://example.org/second@'));
    });

    testWidgets('uri 切替先がエラーになっても前の画像を表示し続けない', (tester) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');

      final secondCompleter = Completer<Uri>();
      final calls = <(String url, String cacheKey)>[];

      Widget buildTree(Uri uri) => ProviderScope(
        overrides: [clientProvider.overrideWithValue(client)],
        child: MaterialApp(
          home: Scaffold(
            body: MxcImage(
              uri: uri,
              size: 22,
              placeholder: const Text('FALLBACK'),
              retryDelay: (_) => const Duration(seconds: 30),
              resolveUri: (_, target, _) {
                if (target.path == '/first') {
                  return Future.value(
                    Uri.parse('https://example.org/media/first'),
                  );
                }
                return secondCompleter.future;
              },
              imageBuilder: (_, url, cacheKey, _, _, _) {
                calls.add((url, cacheKey));
                return Text('IMG:$url');
              },
            ),
          ),
        ),
      );

      await tester.pumpWidget(buildTree(Uri.parse('mxc://example.org/first')));
      await tester.pump();
      expect(find.text('IMG:https://example.org/media/first'), findsOneWidget);
      expect(calls, hasLength(1));

      await tester.pumpWidget(buildTree(Uri.parse('mxc://example.org/broken')));
      expect(find.text('FALLBACK'), findsOneWidget);
      expect(calls, hasLength(1));

      secondCompleter.completeError(Exception('404'));
      await tester.pump();
      expect(find.text('FALLBACK'), findsOneWidget);
      expect(calls, hasLength(1));
    });

    testWidgets('useOriginal: true は /download/ URL を解決する', (tester) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');
      when(() => client.authenticatedMediaSupported())
          .thenAnswer((_) async => false);

      final urls = <String>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [clientProvider.overrideWithValue(client)],
          child: MaterialApp(
            home: Scaffold(
              body: MxcImage(
                uri: Uri.parse('mxc://example.org/original'),
                size: 20,
                useOriginal: true,
                imageBuilder: (_, url, _, _, _, _) {
                  urls.add(url);
                  return Text(url);
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(urls, hasLength(1));
      expect(
        Uri.parse(urls.single).path,
        '/_matrix/media/v3/download/example.org/original',
      );
    });

    testWidgets(
      'useOriginal: true は size や thumbnailMethod が違っても #original のキャッシュキーを共有する',
      (tester) async {
        final client = _MockClient();
        when(() => client.homeserver)
            .thenReturn(Uri.parse('https://example.org'));
        when(() => client.accessToken).thenReturn('tok1');

        final originalKeys = <String>[];
        final thumbKeys = <String>[];
        final resolveCalls = <int>[];
        Future<Uri> resolve(Client _, Uri mxc, int px) async {
          resolveCalls.add(px);
          return Uri.parse(
            'https://example.org/media/${mxc.pathSegments.last}',
          );
        }

        Widget original({
          required double size,
          required ThumbnailMethod method,
          bool animated = false,
        }) => MxcImage(
          uri: Uri.parse('mxc://example.org/shared'),
          size: size,
          thumbnailMethod: method,
          animated: animated,
          useOriginal: true,
          resolveUri: resolve,
          imageBuilder: (_, url, cacheKey, _, _, _) {
            originalKeys.add(cacheKey);
            return Text('ORIG:$cacheKey');
          },
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [clientProvider.overrideWithValue(client)],
            child: MaterialApp(
              home: Scaffold(
                body: Column(
                  children: [
                    original(size: 18, method: ThumbnailMethod.scale),
                    original(
                      size: 20,
                      method: ThumbnailMethod.scale,
                      animated: true,
                    ),
                    original(size: 36, method: ThumbnailMethod.crop),
                    MxcImage(
                      uri: Uri.parse('mxc://example.org/shared'),
                      size: 20,
                      thumbnailMethod: ThumbnailMethod.scale,
                      resolveUri: resolve,
                      imageBuilder: (_, url, cacheKey, _, _, _) {
                        thumbKeys.add(cacheKey);
                        return Text('THUMB:$cacheKey');
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(originalKeys, hasLength(3));
        expect(originalKeys, everyElement('mxc://example.org/shared#original'));
        expect(thumbKeys, hasLength(1));
        expect(thumbKeys.single, isNot('mxc://example.org/shared#original'));
        expect(thumbKeys.single, startsWith('mxc://example.org/shared@'));
        // 元画像はサイズ・メソッドによらず 1 回だけ解決し、サムネイルは別キー。
        expect(resolveCalls, hasLength(2));
      },
    );

    testWidgets('useOriginal を false と true で切り替えると再解決される', (tester) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');

      var calls = 0;
      final rendered = <(String, String)>[];
      Widget buildTree(bool useOriginal) => ProviderScope(
        overrides: [clientProvider.overrideWithValue(client)],
        child: MaterialApp(
          home: Scaffold(
            body: MxcImage(
              uri: Uri.parse('mxc://example.org/toggle'),
              size: 20,
              useOriginal: useOriginal,
              resolveUri: (_, _, _) async {
                calls++;
                return Uri.parse(
                  'https://example.org/media/'
                  '${useOriginal ? 'original' : 'thumb'}-$calls',
                );
              },
              imageBuilder: (_, url, cacheKey, _, _, _) {
                rendered.add((url, cacheKey));
                return Text('IMG:$url|$cacheKey');
              },
            ),
          ),
        ),
      );

      await tester.pumpWidget(buildTree(false));
      await tester.pump();
      expect(calls, 1);
      expect(rendered, hasLength(1));
      expect(rendered.last.$1, 'https://example.org/media/thumb-1');
      expect(rendered.last.$2, isNot(contains('#original')));

      await tester.pumpWidget(buildTree(true));
      await tester.pump();
      expect(calls, 2);
      expect(rendered, hasLength(2));
      expect(rendered.last.$1, 'https://example.org/media/original-2');
      expect(rendered.last.$2, 'mxc://example.org/toggle#original');

      await tester.pumpWidget(buildTree(false));
      await tester.pump();
      expect(rendered, hasLength(3));
      expect(rendered.last.$1, 'https://example.org/media/thumb-1');
      expect(rendered.last.$2, isNot(contains('#original')));
    });

    testWidgets('useOriginal または animated では minFrameDuration が 100ms になる', (
      tester,
    ) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');
      addTearDown(() {
        PaintingBinding.instance.imageCache.clear();
        PaintingBinding.instance.imageCache.clearLiveImages();
      });
      final manager = _RecordingCacheManager();

      Widget image(
        String id, {
        required bool useOriginal,
        required bool animated,
      }) => MxcImage(
        key: ValueKey(id),
        uri: Uri.parse('mxc://example.org/$id'),
        size: 20,
        useOriginal: useOriginal,
        animated: animated,
        cacheManager: manager,
        retryDelay: (_) => const Duration(seconds: 30),
        resolveUri: (_, _, _) async =>
            Uri.parse('https://example.org/media/$id'),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [clientProvider.overrideWithValue(client)],
          child: MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  image('original', useOriginal: true, animated: false),
                  image('animated', useOriginal: false, animated: true),
                  image('static', useOriginal: false, animated: false),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      CachedNetworkImage imageOf(String id) =>
          tester.widget<CachedNetworkImage>(
            find.descendant(
              of: find.byKey(ValueKey(id)),
              matching: find.byType(CachedNetworkImage),
            ),
          );

      final originalImage = tester.widget<Image>(
        find.descendant(
          of: find.byKey(const ValueKey('original')),
          matching: find.byType(Image),
        ),
      );
      final originalResized = originalImage.image as ResizeImage;
      expect(
        (originalResized.imageProvider as CachedNetworkImageProvider)
            .minFrameDuration,
        const Duration(milliseconds: 100),
      );
      expect(
        imageOf('animated').minFrameDuration,
        const Duration(milliseconds: 100),
      );
      expect(imageOf('static').minFrameDuration, isNull);

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets(
      'useOriginal: true は ResizeImage(fit) で CachedNetworkImageProvider をラップする',
      (tester) async {
        final client = _MockClient();
        when(() => client.homeserver)
            .thenReturn(Uri.parse('https://example.org'));
        when(() => client.accessToken).thenReturn('tok1');
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(() {
          PaintingBinding.instance.imageCache.clear();
          PaintingBinding.instance.imageCache.clearLiveImages();
        });
        final manager = _RecordingCacheManager();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [clientProvider.overrideWithValue(client)],
            child: MaterialApp(
              home: Scaffold(
                body: MxcImage(
                  uri: Uri.parse('mxc://example.org/wrapped'),
                  size: 20,
                  useOriginal: true,
                  cacheManager: manager,
                  resolveUri: (_, _, _) async =>
                      Uri.parse('https://example.org/media/wrapped'),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();

        final image = tester.widget<Image>(
          find.descendant(
            of: find.byType(MxcImage),
            matching: find.byType(Image),
          ),
        );
        final resized = image.image as ResizeImage;
        expect(resized.policy, ResizeImagePolicy.fit);
        expect(resized.width, 32);
        expect(resized.height, 32);
        expect(resized.allowUpscaling, isFalse);
        final base = resized.imageProvider as CachedNetworkImageProvider;
        expect(base.url, 'https://example.org/media/wrapped');
        expect(base.cacheKey, 'mxc://example.org/wrapped#original');
        expect(base.cacheManager, same(manager));
        expect(base.minFrameDuration, const Duration(milliseconds: 100));
        expect(image.fit, BoxFit.cover);

        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets('useOriginal: true は高解像度の非正方形静止画を px 以内にアスペクト比維持でデコードする', (
      tester,
    ) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);

      final tempDir = Directory.systemTemp.createTempSync(
        'sardry_mxc_decode_test_',
      );
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      addTearDown(() {
        PaintingBinding.instance.imageCache.clear();
        PaintingBinding.instance.imageCache.clearLiveImages();
      });
      final png = img.encodePng(img.Image(width: 400, height: 200));
      final file = File('${tempDir.path}/wide.png')..writeAsBytesSync(png);
      final manager = _FileCacheManager(
        const LocalFileSystem().file(file.path),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [clientProvider.overrideWithValue(client)],
          child: MaterialApp(
            home: Scaffold(
              body: MxcImage(
                uri: Uri.parse('mxc://example.org/wide'),
                size: 20,
                useOriginal: true,
                cacheManager: manager,
                placeholder: const Text('FALLBACK'),
                resolveUri: (_, _, _) async =>
                    Uri.parse('https://example.org/media/wide'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      for (var i = 0; i < 100; i++) {
        if (find.byType(RawImage).evaluate().isNotEmpty) break;
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump();
      }
      final raw = tester.widget<RawImage>(find.byType(RawImage));
      final decoded = raw.image!;
      expect(decoded.width, 32);
      expect(decoded.height, 16);
      expect(decoded.width / decoded.height, 2.0);
      expect(decoded.width, lessThanOrEqualTo(32));
      expect(decoded.height, lessThanOrEqualTo(32));

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('useOriginal: true は極端なアスペクト比でも 0px にならず最低 1px でデコードする', (
      tester,
    ) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);

      final tempDir = Directory.systemTemp.createTempSync(
        'sardry_mxc_extreme_test_',
      );
      addTearDown(() {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      addTearDown(() {
        PaintingBinding.instance.imageCache.clear();
        PaintingBinding.instance.imageCache.clearLiveImages();
      });

      final cases = <(String, int, int, int, int)>[
        ('wide', 100, 1, 32, 1),
        ('tall', 1, 100, 1, 32),
      ];
      for (final (id, width, height, expectedWidth, expectedHeight) in cases) {
        final png = img.encodePng(img.Image(width: width, height: height));
        final file = File('${tempDir.path}/$id.png')..writeAsBytesSync(png);
        final manager = _FileCacheManager(
          const LocalFileSystem().file(file.path),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [clientProvider.overrideWithValue(client)],
            child: MaterialApp(
              home: Scaffold(
                body: MxcImage(
                  key: ValueKey(id),
                  uri: Uri.parse('mxc://example.org/$id'),
                  size: 20,
                  useOriginal: true,
                  cacheManager: manager,
                  placeholder: const Text('FALLBACK'),
                  resolveUri: (_, _, _) async =>
                      Uri.parse('https://example.org/media/$id'),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.pump();

        for (var i = 0; i < 100; i++) {
          if (find.byType(RawImage).evaluate().isNotEmpty) break;
          await tester.runAsync(() => Future<void>.delayed(Duration.zero));
          await tester.pump();
        }
        final raw = tester.widget<RawImage>(find.byType(RawImage));
        final decoded = raw.image!;
        expect(decoded.width, expectedWidth);
        expect(decoded.height, expectedHeight);
        expect(decoded.width, greaterThanOrEqualTo(1));
        expect(decoded.height, greaterThanOrEqualTo(1));
        expect(decoded.width, lessThanOrEqualTo(32));
        expect(decoded.height, lessThanOrEqualTo(32));

        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('useOriginal: true のエラーリトライは ResizeImage のメモリキャッシュも evict する', (
      tester,
    ) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      PaintingBinding.instance.imageCache.clear();

      final tempDir = Directory.systemTemp.createTempSync(
        'sardry_mxc_evict_test_',
      );
      addTearDown(() {
        PaintingBinding.instance.imageCache.clear();
        PaintingBinding.instance.imageCache.clearLiveImages();
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });
      final png = img.encodePng(img.Image(width: 64, height: 32));
      final file = File('${tempDir.path}/emoji.png')..writeAsBytesSync(png);
      final manager = _FileCacheManager(
        const LocalFileSystem().file(file.path),
      );

      const url = 'https://example.org/media/evict-original';
      const cacheKey = 'mxc://example.org/evict-original#original';
      final baseProvider = CachedNetworkImageProvider(
        url,
        cacheKey: cacheKey,
        cacheManager: manager,
        minFrameDuration: const Duration(milliseconds: 100),
      );
      final resizedProvider = ResizeImage(
        baseProvider,
        width: 32,
        height: 32,
        policy: ResizeImagePolicy.fit,
      );
      final resizedKey = await resizedProvider.obtainKey(
        ImageConfiguration.empty,
      );

      final loaded = Completer<void>();
      final stream = resizedProvider.resolve(ImageConfiguration.empty);
      final listener = ImageStreamListener(
        (info, _) {
          if (!loaded.isCompleted) loaded.complete();
        },
        onError: (Object error, StackTrace? stackTrace) {
          if (!loaded.isCompleted) loaded.completeError(error, stackTrace);
        },
      );
      stream.addListener(listener);
      for (var i = 0; i < 100 && !loaded.isCompleted; i++) {
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump();
      }
      expect(loaded.isCompleted, isTrue);
      await loaded.future;
      stream.removeListener(listener);
      expect(
        PaintingBinding.instance.imageCache.containsKey(resizedKey),
        isTrue,
      );

      var renderCount = 0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [clientProvider.overrideWithValue(client)],
          child: MaterialApp(
            home: Scaffold(
              body: MxcImage(
                uri: Uri.parse('mxc://example.org/evict-original'),
                size: 20,
                useOriginal: true,
                cacheManager: manager,
                placeholder: const Text('FALLBACK'),
                retryDelay: (_) => const Duration(milliseconds: 50),
                resolveUri: (_, _, _) async => Uri.parse(url),
                imageBuilder: (_, url, cacheKey, _, fallback, onError) {
                  renderCount++;
                  if (renderCount == 1) onError();
                  return fallback;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(
        PaintingBinding.instance.imageCache.containsKey(resizedKey),
        isTrue,
      );

      await tester.pump(const Duration(milliseconds: 60));
      await tester.pumpAndSettle();

      expect(manager.removed, contains(cacheKey));
      expect(
        PaintingBinding.instance.imageCache.containsKey(resizedKey),
        isFalse,
      );

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('useOriginal: true は認証付きメディア対応時に v1 /download/ URL を解決する', (
      tester,
    ) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');
      when(() => client.authenticatedMediaSupported())
          .thenAnswer((_) async => true);

      String? requested;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [clientProvider.overrideWithValue(client)],
          child: MaterialApp(
            home: Scaffold(
              body: MxcImage(
                uri: Uri.parse('mxc://example.org/auth-original'),
                size: 20,
                useOriginal: true,
                imageBuilder: (_, url, _, _, _, _) {
                  requested = url;
                  return Text(url);
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(requested, isNotNull);
      expect(
        Uri.parse(requested!).path,
        '/_matrix/client/v1/media/download/example.org/auth-original',
      );
    });

    testWidgets('useOriginal: true は size や thumbnailMethod 変更で再読み込みしない', (
      tester,
    ) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');

      var resolveCalls = 0;
      final subtreeKeys = <Key?>[];
      Widget buildTree({
        required double size,
        required ThumbnailMethod method,
        required bool animated,
      }) => ProviderScope(
        overrides: [clientProvider.overrideWithValue(client)],
        child: MaterialApp(
          home: Scaffold(
            body: MxcImage(
              uri: Uri.parse('mxc://example.org/keep-anim'),
              size: size,
              thumbnailMethod: method,
              animated: animated,
              useOriginal: true,
              resolveUri: (_, _, _) async {
                resolveCalls++;
                return Uri.parse('https://example.org/media/keep-anim');
              },
              imageBuilder: (context, url, _, _, _, _) {
                final subtree = context
                    .findAncestorWidgetOfExactType<KeyedSubtree>();
                subtreeKeys.add(subtree?.key);
                return Text('IMG:$url');
              },
            ),
          ),
        ),
      );

      await tester.pumpWidget(
        buildTree(size: 20, method: ThumbnailMethod.scale, animated: false),
      );
      await tester.pumpAndSettle();
      expect(resolveCalls, 1);

      await tester.pumpWidget(
        buildTree(size: 36, method: ThumbnailMethod.crop, animated: true),
      );
      await tester.pumpAndSettle();
      expect(resolveCalls, 1);
      expect(subtreeKeys.length, greaterThanOrEqualTo(2));
      expect(subtreeKeys.last, subtreeKeys.first);
    });

    testWidgets('useOriginal: true は px 変更で保留中のエラーリトライを破棄する', (tester) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() {
        PaintingBinding.instance.imageCache.clear();
        PaintingBinding.instance.imageCache.clearLiveImages();
      });
      final manager = _RecordingCacheManager();

      var resolveCalls = 0;
      Widget buildTree(double size) => ProviderScope(
        overrides: [clientProvider.overrideWithValue(client)],
        child: MaterialApp(
          home: Scaffold(
            body: MxcImage(
              uri: Uri.parse('mxc://example.org/px-cancel'),
              size: size,
              useOriginal: true,
              cacheManager: manager,
              placeholder: const Text('FALLBACK'),
              retryDelay: (_) => const Duration(milliseconds: 50),
              resolveUri: (_, _, _) async {
                resolveCalls++;
                return Uri.parse('https://example.org/media/px-cancel');
              },
              imageBuilder: (_, _, cacheKey, _, _, onError) {
                if (size == 20) onError();
                return Text('IMG:$cacheKey');
              },
            ),
          ),
        ),
      );
      Key? subtreeKey() {
        final subtrees = find.descendant(
          of: find.byType(MxcImage),
          matching: find.byType(KeyedSubtree),
        );
        if (subtrees.evaluate().isEmpty) return null;
        return tester.widget<KeyedSubtree>(subtrees.first).key;
      }

      await tester.pumpWidget(buildTree(20));
      await tester.pump();
      expect(resolveCalls, 1);
      expect(
        subtreeKey(),
        const ValueKey('mxc://example.org/px-cancel#original#0'),
      );
      final initialKey = subtreeKey();

      // 50ms 未満で px を変更し、新 px ではエラーを起こさない。
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pumpWidget(buildTree(100));
      await tester.pump();
      expect(resolveCalls, 1);
      expect(subtreeKey(), initialKey);

      // 旧タイマーが発火するはずだった 50ms を過ぎても eviction されない。
      await tester.pump(const Duration(milliseconds: 40));
      await tester.pump();
      expect(manager.removed, isEmpty);
      expect(resolveCalls, 1);
      expect(subtreeKey(), initialKey);

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('useOriginal: true は px 変更後のエラーで新しいリトライに置き換える', (tester) async {
      final client = _MockClient();
      when(() => client.homeserver)
          .thenReturn(Uri.parse('https://example.org'));
      when(() => client.accessToken).thenReturn('tok1');
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(() {
        PaintingBinding.instance.imageCache.clear();
        PaintingBinding.instance.imageCache.clearLiveImages();
      });
      final manager = _RecordingCacheManager();
      const cacheKey = 'mxc://example.org/px-replace#original';

      var resolveCalls = 0;
      final renderedSizes = <double>[];
      Widget buildTree(double size) => ProviderScope(
        overrides: [clientProvider.overrideWithValue(client)],
        child: MaterialApp(
          home: Scaffold(
            body: MxcImage(
              uri: Uri.parse('mxc://example.org/px-replace'),
              size: size,
              useOriginal: true,
              cacheManager: manager,
              placeholder: const Text('FALLBACK'),
              retryDelay: (_) => const Duration(milliseconds: 50),
              resolveUri: (_, _, _) async {
                resolveCalls++;
                return Uri.parse('https://example.org/media/px-replace');
              },
              imageBuilder: (_, _, _, _, fallback, onError) {
                renderedSizes.add(size);
                onError();
                return fallback;
              },
            ),
          ),
        ),
      );

      await tester.pumpWidget(buildTree(20));
      await tester.pump();
      expect(resolveCalls, 1);
      expect(renderedSizes, [20]);

      // t=20ms: 旧リトライ (t=50ms) の予約中に px を変更し、新 px でもエラー。
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pumpWidget(buildTree(100));
      await tester.pump();
      expect(resolveCalls, 1);
      expect(renderedSizes, [20, 100]);

      // t=50ms: 旧タイマーの発火時刻ではまだ evict されない。
      await tester.pump(const Duration(milliseconds: 30));
      await tester.pump();
      expect(manager.removed, isEmpty);

      // t=69ms: 新しいタイマー (t=70ms) の直前でもまだ evict されない。
      await tester.pump(const Duration(milliseconds: 19));
      await tester.pump();
      expect(manager.removed, isEmpty);

      // t=71ms: 新しいタイマーが発火して 1 回だけ evict する。
      await tester.pump(const Duration(milliseconds: 2));
      await tester.pump();
      expect(manager.removed, [cacheKey]);

      await tester.pumpWidget(const SizedBox());
    });
  });

  group('userAvatarFallbackProvider / MvAvatar', () {
    test('プロフィール取得失敗は永続キャッシュされず次回再試行で成功する', () async {
      final client = _MockClient();
      var calls = 0;
      when(
        () => client.getProfileFromUserId(const UserId('@alice:example.org')),
      ).thenAnswer((_) async {
        calls++;
        if (calls == 1) throw Exception('temporary error');
        return Profile(
          userId: const UserId('@alice:example.org'),
          avatarUrl: Uri.parse('mxc://example.org/alice'),
        );
      });

      final container = ProviderContainer(
        overrides: [clientProvider.overrideWithValue(client)],
      );
      addTearDown(container.dispose);

      // 1 回目失敗
      await expectLater(
        container.read(userAvatarFallbackProvider('@alice:example.org').future),
        throwsA(isA<Exception>()),
      );

      // autoDispose により破棄されるため、再購読時に再試行して成功する
      await Future<void>.delayed(Duration.zero);
      final uri = await container.read(
        userAvatarFallbackProvider('@alice:example.org').future,
      );
      expect(uri, Uri.parse('mxc://example.org/alice'));
      expect(calls, 2);
    });

    testWidgets('roomId が seed の MvAvatar はプロフィール API を呼ばない', (tester) async {
      final client = _MockClient();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [clientProvider.overrideWithValue(client)],
          child: const MaterialApp(
            home: Scaffold(
              body: MvAvatar(name: 'General', seed: '!room:example.org'),
            ),
          ),
        ),
      );
      await tester.pump();

      verifyNever(() => client.getProfileFromUserId(any()));
      expect(find.text('G'), findsOneWidget);
    });

    test(
      'resetSessionProviders が userAvatarFallbackProvider を invalidate する',
      () async {
        final client = _MockClient();
        var calls = 0;
        when(
          () => client.getProfileFromUserId(const UserId('@alice:example.org')),
        ).thenAnswer((_) async {
          calls++;
          return Profile(
            userId: const UserId('@alice:example.org'),
            avatarUrl: Uri.parse('mxc://example.org/v$calls'),
          );
        });

        final container = ProviderContainer(
          overrides: [clientProvider.overrideWithValue(client)],
        );
        addTearDown(container.dispose);

        expect(
          await container.read(
            userAvatarFallbackProvider('@alice:example.org').future,
          ),
          Uri.parse('mxc://example.org/v1'),
        );
        await resetSessionProviders(container);
        expect(
          await container.read(
            userAvatarFallbackProvider('@alice:example.org').future,
          ),
          Uri.parse('mxc://example.org/v2'),
        );
      },
    );
  });
}
