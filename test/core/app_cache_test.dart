// アプリのキャッシュ使用量計算とクリアのテスト。

import 'dart:io';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/core/app_cache.dart';
import 'package:sardry/features/chat/attachment_cache.dart';
import 'package:sardry/features/chat/custom_emoji_cache.dart';

void main() {
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('sardry_app_cache_test_');
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  AppCache createCache({
    Future<void> Function()? clearAttachmentCache,
    Future<void> Function()? clearImageCache,
    Future<void> Function()? clearCustomEmojiCache,
    void Function()? clearMemoryImageCache,
  }) => AppCache(
    temporaryDirectory: () async => tempDir,
    clearAttachmentCache: clearAttachmentCache ?? () async {},
    clearImageCache: clearImageCache ?? () async {},
    clearCustomEmojiCache: clearCustomEmojiCache ?? () async {},
    clearMemoryImageCache: clearMemoryImageCache ?? () {},
  );

  test('添付・画像・カスタム絵文字キャッシュのファイルサイズを再帰的に合算する', () async {
    final cache = createCache();
    expect(await cache.usageBytes(), 0);

    final attachments = Directory('${tempDir.path}/$attachmentCacheKey')
      ..createSync(recursive: true);
    final nested = Directory('${attachments.path}/nested')
      ..createSync(recursive: true);
    File('${attachments.path}/a.bin').writeAsBytesSync(List.filled(10, 1));
    File('${nested.path}/b.bin').writeAsBytesSync(List.filled(20, 2));

    final images = Directory('${tempDir.path}/${DefaultCacheManager.key}')
      ..createSync(recursive: true);
    File('${images.path}/c.bin').writeAsBytesSync(List.filled(30, 3));

    final customEmojis = Directory('${tempDir.path}/$customEmojiCacheKey')
      ..createSync(recursive: true);
    File('${customEmojis.path}/emoji.bin').writeAsBytesSync(List.filled(40, 5));

    // 対象外のファイルは数えない。
    File('${tempDir.path}/other.bin').writeAsBytesSync(List.filled(100, 4));

    expect(await cache.usageBytes(), 100);
  });

  test('シンボリックリンクは追わない', () async {
    final cache = createCache();
    final outsideDir = Directory('${tempDir.path}/outside')..createSync();
    File('${outsideDir.path}/big.bin').writeAsBytesSync(List.filled(1000, 1));
    final attachments = Directory('${tempDir.path}/$attachmentCacheKey')
      ..createSync();
    Link('${attachments.path}/link_dir').createSync(outsideDir.path);
    Link('${attachments.path}/link_file')
        .createSync('${outsideDir.path}/big.bin');

    expect(await cache.usageBytes(), 0);

    // キャッシュディレクトリ自体がシンボリックリンクでも追わない。
    Link('${tempDir.path}/${DefaultCacheManager.key}')
        .createSync(outsideDir.path);
    expect(await cache.usageBytes(), 0);
  });

  test('キャッシュのパスがディレクトリでない場合は 0 として扱う', () async {
    final cache = createCache();
    File('${tempDir.path}/$attachmentCacheKey')
        .writeAsBytesSync(List.filled(100, 1));
    File('${tempDir.path}/${DefaultCacheManager.key}')
        .writeAsBytesSync(List.filled(100, 1));
    File('${tempDir.path}/$customEmojiCacheKey')
        .writeAsBytesSync(List.filled(100, 1));

    expect(await cache.usageBytes(), 0);
  });

  test('clear は添付・画像・カスタム絵文字・メモリ画像キャッシュを順にクリアする', () async {
    final calls = <String>[];
    final cache = createCache(
      clearAttachmentCache: () async => calls.add('attachment'),
      clearImageCache: () async => calls.add('image'),
      clearCustomEmojiCache: () async => calls.add('customEmoji'),
      clearMemoryImageCache: () => calls.add('memory'),
    );

    await cache.clear();

    expect(calls, ['attachment', 'image', 'customEmoji', 'memory']);
  });

  test('clear は管理外の孤児ファイルも含めてキャッシュディレクトリを削除する', () async {
    final cache = createCache();
    for (final key in [
      attachmentCacheKey,
      DefaultCacheManager.key,
      customEmojiCacheKey,
    ]) {
      final dir = Directory('${tempDir.path}/$key')..createSync();
      File('${dir.path}/orphan.bin').writeAsBytesSync(List.filled(10, 1));
    }
    final other = File('${tempDir.path}/other.bin')
      ..writeAsBytesSync(List.filled(10, 1));

    expect(await cache.usageBytes(), 30);
    await cache.clear();

    expect(
      Directory('${tempDir.path}/$attachmentCacheKey').existsSync(),
      isFalse,
    );
    expect(
      Directory('${tempDir.path}/${DefaultCacheManager.key}').existsSync(),
      isFalse,
    );
    expect(
      Directory('${tempDir.path}/$customEmojiCacheKey').existsSync(),
      isFalse,
    );
    expect(other.existsSync(), isTrue);
    expect(await cache.usageBytes(), 0);
  });

  test('clear はキャッシュディレクトリがシンボリックリンクでもリンクだけを消す', () async {
    final cache = createCache();
    final outsideDir = Directory('${tempDir.path}/outside')..createSync();
    final outsideFile = File('${outsideDir.path}/keep.bin')
      ..writeAsBytesSync(List.filled(10, 1));
    for (final key in [
      attachmentCacheKey,
      DefaultCacheManager.key,
      customEmojiCacheKey,
    ]) {
      Link('${tempDir.path}/$key').createSync(outsideDir.path);
    }

    await cache.clear();

    for (final key in [
      attachmentCacheKey,
      DefaultCacheManager.key,
      customEmojiCacheKey,
    ]) {
      expect(
        FileSystemEntity.typeSync('${tempDir.path}/$key', followLinks: false),
        FileSystemEntityType.notFound,
      );
    }
    expect(outsideFile.existsSync(), isTrue);
  });

  test('キャッシュ管理のクリアが失敗しても孤児ファイルは削除し、最初の例外を伝播する', () async {
    final error = StateError('empty failed');
    final cache = createCache(clearImageCache: () async => throw error);
    final dir = Directory('${tempDir.path}/${DefaultCacheManager.key}')
      ..createSync();
    File('${dir.path}/orphan.bin').writeAsBytesSync(List.filled(10, 1));

    await expectLater(cache.clear(), throwsA(same(error)));
    expect(dir.existsSync(), isFalse);
  });

  test('クリアの途中失敗でも残りを続行し、最初の例外を伝播する', () async {
    final firstError = StateError('attachment failed');
    final secondError = StateError('custom emoji failed');
    final calls = <String>[];
    final cache = createCache(
      clearAttachmentCache: () async {
        calls.add('attachment');
        throw firstError;
      },
      clearImageCache: () async => calls.add('image'),
      clearCustomEmojiCache: () async {
        calls.add('customEmoji');
        throw secondError;
      },
      clearMemoryImageCache: () => calls.add('memory'),
    );

    await expectLater(cache.clear(), throwsA(same(firstError)));
    expect(calls, ['attachment', 'image', 'customEmoji', 'memory']);
  });

  test('ディスククリアが失敗してもメモリ画像キャッシュはクリアされる', () async {
    final error = StateError('image failed');
    var memoryCleared = false;
    final cache = createCache(
      clearImageCache: () async => throw error,
      clearMemoryImageCache: () => memoryCleared = true,
    );

    await expectLater(cache.clear(), throwsA(same(error)));
    expect(memoryCleared, isTrue);
  });

  test('一時ディレクトリの取得に失敗すると usageBytes は例外を伝播する', () async {
    final error = StateError('no temp dir');
    final cache = AppCache(
      temporaryDirectory: () async => throw error,
      clearAttachmentCache: () async {},
      clearImageCache: () async {},
      clearCustomEmojiCache: () async {},
      clearMemoryImageCache: () {},
    );

    await expectLater(cache.usageBytes(), throwsA(same(error)));
  });
}
