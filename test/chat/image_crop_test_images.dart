// 画像切り抜きテスト用の小さな画像フィクスチャ。

import 'dart:typed_data';

import 'package:image/image.dart' as img;

final _cache = <String, Uint8List>{};

Uint8List _cached(String key, Uint8List Function() build) {
  final cached = _cache[key] ??= build();
  return Uint8List.fromList(cached);
}

img.Image _quadrantImage(int width, int height) {
  final image = img.Image(width: width, height: height, numChannels: 3);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final left = x < width ~/ 2;
      final top = y < height ~/ 2;
      if (top && left) {
        image.setPixelRgb(x, y, 255, 0, 0);
      } else if (top && !left) {
        image.setPixelRgb(x, y, 0, 255, 0);
      } else if (!top && left) {
        image.setPixelRgb(x, y, 0, 0, 255);
      } else {
        image.setPixelRgb(x, y, 255, 255, 255);
      }
    }
  }
  return image;
}

/// 不透明な PNG 画像を作る（左上が赤、右上が緑、左下が青、右下が白）。
Uint8List makeOpaquePng({int width = 40, int height = 20}) {
  return _cached(
    'opaque-png:$width:$height',
    () => Uint8List.fromList(img.encodePng(_quadrantImage(width, height))),
  );
}

/// 不透明な JPEG 画像を作る。
Uint8List makeOpaqueJpeg({int width = 40, int height = 20}) {
  return _cached(
    'opaque-jpeg:$width:$height',
    () => Uint8List.fromList(
      img.encodeJpg(_quadrantImage(width, height), quality: 90),
    ),
  );
}

/// 1 画素の GIF 画像（切り抜き非対応）。
Uint8List makeGif() {
  return _cached(
    'gif',
    () => Uint8List.fromList(img.encodeGif(img.Image(width: 1, height: 1))),
  );
}

/// 1 画素の BMP 画像（切り抜き非対応）。
Uint8List makeBmp() {
  return _cached(
    'bmp',
    () => Uint8List.fromList(img.encodeBmp(img.Image(width: 1, height: 1))),
  );
}

/// 2 フレームの APNG 画像（切り抜き非対応）。
Uint8List makeApng() {
  return _cached('apng', () {
    final first = img.Image(width: 2, height: 2, numChannels: 4)
      ..frameDuration = 100;
    img.fill(first, color: img.ColorRgba8(255, 0, 0, 255));
    final second = img.Image(width: 2, height: 2, numChannels: 4)
      ..frameDuration = 100;
    img.fill(second, color: img.ColorRgba8(0, 255, 0, 255));
    first.addFrame(second);
    return Uint8List.fromList(img.encodePng(first));
  });
}

/// 2 フレームのアニメーション WebP 画像（切り抜き非対応）。
Uint8List makeAnimatedWebp() {
  return _cached('animated-webp', () {
    final first = img.Image(width: 2, height: 2);
    img.fill(first, color: img.ColorRgb8(255, 0, 0));
    final second = img.Image(width: 2, height: 2);
    img.fill(second, color: img.ColorRgb8(0, 255, 0));
    first.addFrame(second);
    return Uint8List.fromList(
      img.encodeWebP(first, lossless: true, singleFrame: false),
    );
  });
}

/// コンテナとしては完結しているがヘッダを解釈できない壊れた JPEG。
Uint8List makeCorruptJpeg() {
  return _cached(
    'corrupt-jpeg',
    () => Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xDA, 0x00, 0x02, 0xFF, 0xD9]),
  );
}
