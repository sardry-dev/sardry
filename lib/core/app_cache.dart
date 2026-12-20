// 一時ディレクトリ配下のキャッシュ使用量の計算とクリア。

import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../app/widgets/mxc_image.dart';
import '../features/chat/attachment_cache.dart';
import '../features/chat/custom_emoji_cache.dart';

/// アプリのキャッシュ使用量の計算とクリアを行う。
final appCacheProvider = Provider<AppCache>((ref) => AppCache());

Future<void> _clearDefaultImageCache() async {
  final manager = DefaultCacheManager();
  try {
    await manager.emptyCache();
  } finally {
    manager.store.emptyMemoryCache();
  }
}

void _clearDefaultMemoryImageCache() {
  PaintingBinding.instance.imageCache
    ..clear()
    ..clearLiveImages();
  clearMxcThumbCache();
}

class AppCache {
  AppCache({
    Future<Directory> Function()? temporaryDirectory,
    Future<void> Function()? clearAttachmentCache,
    Future<void> Function()? clearImageCache,
    Future<void> Function()? clearCustomEmojiCache,
    void Function()? clearMemoryImageCache,
  }) : _temporaryDirectory = temporaryDirectory ?? getTemporaryDirectory,
       _clearAttachmentCache =
           clearAttachmentCache ?? (() => AttachmentCache.instance.clear()),
       _clearImageCache = clearImageCache ?? _clearDefaultImageCache,
       _clearCustomEmojiCache =
           clearCustomEmojiCache ?? (() => CustomEmojiCache.instance.clear()),
       _clearMemoryImageCache =
           clearMemoryImageCache ?? _clearDefaultMemoryImageCache;

  final Future<Directory> Function() _temporaryDirectory;
  final Future<void> Function() _clearAttachmentCache;
  final Future<void> Function() _clearImageCache;
  final Future<void> Function() _clearCustomEmojiCache;
  final void Function() _clearMemoryImageCache;

  /// 添付画像・画像キャッシュ・カスタム絵文字キャッシュのディスク使用量
  /// （バイト数）を合算する。
  ///
  /// ディレクトリやファイルが無ければ 0。シンボリックリンクは追わない。
  Future<int> usageBytes() async {
    final baseDir = await _temporaryDirectory();
    final attachmentBytes = await _directoryBytes(
      p.join(baseDir.path, attachmentCacheKey),
    );
    final imageBytes = await _directoryBytes(
      p.join(baseDir.path, DefaultCacheManager.key),
    );
    final customEmojiBytes = await _directoryBytes(
      p.join(baseDir.path, customEmojiCacheKey),
    );
    return attachmentBytes + imageBytes + customEmojiBytes;
  }

  Future<int> _directoryBytes(String path) async {
    try {
      final type = await FileSystemEntity.type(path, followLinks: false);
      if (type != FileSystemEntityType.directory) return 0;
      var total = 0;
      // 走査中にディレクトリが消えた場合などのストリームエラーは無視する。
      final entities = Directory(path)
          .list(recursive: true, followLinks: false)
          .handleError((Object _) {});
      await for (final entity in entities) {
        if (entity is! File) continue;
        try {
          total += await entity.length();
        } on FileSystemException {
          // 走査中に消えたファイルは数えない。
        }
      }
      return total;
    } on FileSystemException {
      return 0;
    }
  }

  /// 添付画像・画像キャッシュ・カスタム絵文字キャッシュ・メモリ上の画像
  /// キャッシュをすべて破棄する。
  ///
  /// 途中で失敗しても残りのクリアは続行し、最初の例外を最後に再送出する。
  Future<void> clear() async {
    Object? firstError;
    StackTrace? firstStack;

    Future<void> attempt(Future<void> Function() action) async {
      try {
        await action();
      } catch (e, s) {
        firstError ??= e;
        firstStack ??= s;
      }
    }

    try {
      await attempt(_clearAttachmentCache);
      await attempt(_clearImageCache);
      await attempt(_clearCustomEmojiCache);
    } finally {
      try {
        _clearMemoryImageCache();
      } catch (e, s) {
        firstError ??= e;
        firstStack ??= s;
      }
    }

    if (firstError != null) {
      Error.throwWithStackTrace(firstError!, firstStack!);
    }
  }
}
