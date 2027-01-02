// 送信待ちの添付ファイル。

import 'dart:typed_data';

import 'package:sardry_image_tools/sardry_image_tools.dart' show CropRect;

class PendingFile {
  PendingFile(
    this.name,
    this.bytes, {
    this.originalBytes,
    this.cropRect,
    this.randomizeFileNameOverride,
    Object? id,
  }) : id = id ?? Object();

  /// 添付ファイルの差し替えや切り抜きをまたいで維持する安定識別子。
  final Object id;

  final String name;
  final Uint8List bytes;

  /// 切り抜き前の元画像バイト列。切り抜き済みなら非 null。
  final Uint8List? originalBytes;

  /// 最後に適用した切り抜き範囲（正規化座標）。
  final CropRect? cropRect;

  /// この添付ファイルだけファイル名をランダム化するかの上書き。
  ///
  /// `null` はグローバル設定に従うことを表す。
  final bool? randomizeFileNameOverride;

  bool get isCropped => originalBytes != null;
}
