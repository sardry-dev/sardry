// 送信時の添付ファイル名ランダム化（判定・上書き・生成）。

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;

import '../settings/general_settings.dart';

bool _isImageOrVideoMime(String? mimeType) {
  if (mimeType == null) return false;
  return mimeType.startsWith('image/') || mimeType.startsWith('video/');
}

/// [name] と [bytes] から画像または動画の添付ファイルかどうかを判定する。
///
/// `mime` のマジックバイト判定は EBML ヘッダーを `audio/weba` とみなすため、
/// 拡張子ベースの MIME とヘッダーベースの MIME のどちらかが画像・動画なら
/// 画像・動画として扱う（`.webm` / `.mkv` など）。
bool isImageOrVideoAttachment(String name, Uint8List bytes) {
  final extensionMime = lookupMimeType(name);
  if (_isImageOrVideoMime(extensionMime)) return true;
  final headerMime = lookupMimeType(name, headerBytes: bytes);
  return _isImageOrVideoMime(headerMime);
}

/// グローバル設定だけから、この添付ファイルをランダム名で送るべきかを判定する。
bool shouldRandomizeFileNameByMode({
  required RandomFileNameMode mode,
  required String name,
  required Uint8List bytes,
}) => switch (mode) {
  RandomFileNameMode.none => false,
  RandomFileNameMode.mediaOnly => isImageOrVideoAttachment(name, bytes),
  RandomFileNameMode.all => true,
};

/// 添付ファイルごとの上書き（`null` はグローバル設定に従う）を加味して
/// ランダム名で送るべきかを判定する。
bool shouldRandomizeFileName({
  required RandomFileNameMode mode,
  required String name,
  required Uint8List bytes,
  bool? override,
}) =>
    override ??
    shouldRandomizeFileNameByMode(mode: mode, name: name, bytes: bytes);

/// 添付ファイルごとの希望値 [randomize] に対応する上書き値を返す。
///
/// 希望値がグローバル設定から決まる既定値と同じなら `null`（設定に従う）へ
/// 戻し、異なるなら明示的な真偽値を保持する。
bool? randomizeFileNameOverrideFor({
  required RandomFileNameMode mode,
  required String name,
  required Uint8List bytes,
  required bool randomize,
}) {
  final globalDefault = shouldRandomizeFileNameByMode(
    mode: mode,
    name: name,
    bytes: bytes,
  );
  return randomize == globalDefault ? null : randomize;
}

const _randomBaseNameBytes = 12;

/// 元の拡張子だけを保ち、暗号学的に安全なランダムなベース名を生成する。
///
/// 元のファイル名のベース部分は一切含めない。拡張子がなければ拡張子も付けない。
/// [usedNames] を渡した場合、そこに含まれる名前と重複しない名前を生成して追加する。
String generateRandomFileName({
  required String originalName,
  Random? random,
  Set<String>? usedNames,
}) {
  final extension = _preservedExtension(originalName);
  final rng = random ?? Random.secure();
  for (var attempt = 0; attempt < 1024; attempt++) {
    final bytes = Uint8List(_randomBaseNameBytes);
    for (var i = 0; i < bytes.length; i++) {
      bytes[i] = rng.nextInt(256);
    }
    final base = base64Url.encode(bytes).replaceAll('=', '');
    final candidate = '$base$extension';
    if (usedNames == null || usedNames.add(candidate)) return candidate;
  }
  throw StateError('ランダムなファイル名を生成できませんでした');
}

/// 元のファイル名から保持すべき拡張子を取り出す。
///
/// `file.` のようにドットだけで終わる名前や、`.bashrc` / `.png` のような
/// 先頭ドットのみの隠しファイル名では拡張子なし（空文字）を返す。
String _preservedExtension(String name) {
  final extension = p.extension(name);
  if (extension.length <= 1) return '';
  return extension;
}
