// 送信時の添付ファイル名ランダム化ロジックの単体テスト。

import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sardry/features/chat/random_file_name.dart';
import 'package:sardry/features/settings/general_settings.dart';

class _CounterRandom implements Random {
  int _next = 0;

  @override
  int nextInt(int max) {
    final value = _next % max;
    _next++;
    return value;
  }

  @override
  bool nextBool() => false;

  @override
  double nextDouble() => 0;
}

void main() {
  final imageBytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0, 0]);
  final videoBytes = Uint8List.fromList([0, 0, 0, 0]);
  final pdfBytes = Uint8List.fromList([0x25, 0x50, 0x44, 0x46]);
  final ebmlBytes = Uint8List.fromList([
    0x1A,
    0x45,
    0xDF,
    0xA3,
    0x9F,
    0x42,
    0x86,
    0x81,
    0x01,
  ]);
  final safeBase = RegExp(r'^[A-Za-z0-9_-]+$');

  group('shouldRandomizeFileName', () {
    test('none は上書きがない限り常に false、mediaOnly は画像・動画のみ true', () {
      expect(
        shouldRandomizeFileName(
          mode: RandomFileNameMode.none,
          name: 'photo.jpg',
          bytes: imageBytes,
        ),
        isFalse,
      );
      expect(
        shouldRandomizeFileName(
          mode: RandomFileNameMode.mediaOnly,
          name: 'photo.jpg',
          bytes: imageBytes,
        ),
        isTrue,
      );
      expect(
        shouldRandomizeFileName(
          mode: RandomFileNameMode.mediaOnly,
          name: 'clip.mp4',
          bytes: videoBytes,
        ),
        isTrue,
      );
      expect(
        shouldRandomizeFileName(
          mode: RandomFileNameMode.mediaOnly,
          name: 'doc.pdf',
          bytes: pdfBytes,
        ),
        isFalse,
      );
      expect(
        shouldRandomizeFileName(
          mode: RandomFileNameMode.all,
          name: 'doc.pdf',
          bytes: pdfBytes,
        ),
        isTrue,
      );
    });

    test('EBML ヘッダーの .webm / .mkv は拡張子ベースで動画と判定する', () {
      expect(isImageOrVideoAttachment('clip.webm', ebmlBytes), isTrue);
      expect(isImageOrVideoAttachment('clip.mkv', ebmlBytes), isTrue);
      expect(
        shouldRandomizeFileName(
          mode: RandomFileNameMode.mediaOnly,
          name: 'clip.webm',
          bytes: ebmlBytes,
        ),
        isTrue,
      );
      expect(
        shouldRandomizeFileName(
          mode: RandomFileNameMode.mediaOnly,
          name: 'clip.mkv',
          bytes: ebmlBytes,
        ),
        isTrue,
      );
      // EBML ヘッダー単体は audio/weba 扱いなので、拡張子がなければ動画にしない。
      expect(isImageOrVideoAttachment('clip', ebmlBytes), isFalse);
    });

    test('拡張子がなくてもヘッダーバイトから画像と判定する', () {
      final pngHeader = Uint8List.fromList([
        0x89,
        0x50,
        0x4E,
        0x47,
        0x0D,
        0x0A,
        0x1A,
        0x0A,
        0,
        0,
        0,
        0x0D,
      ]);
      expect(
        shouldRandomizeFileName(
          mode: RandomFileNameMode.mediaOnly,
          name: 'noextension',
          bytes: pngHeader,
        ),
        isTrue,
      );
    });

    test('上書きはグローバル設定より優先される（全組み合わせ）', () {
      final samples = <({String name, Uint8List bytes, bool media})>[
        (name: 'photo.jpg', bytes: imageBytes, media: true),
        (name: 'clip.mp4', bytes: videoBytes, media: true),
        (name: 'doc.pdf', bytes: pdfBytes, media: false),
      ];
      for (final mode in RandomFileNameMode.values) {
        for (final sample in samples) {
          final byMode = switch (mode) {
            RandomFileNameMode.none => false,
            RandomFileNameMode.mediaOnly => sample.media,
            RandomFileNameMode.all => true,
          };
          for (final override in [null, true, false]) {
            expect(
              shouldRandomizeFileName(
                mode: mode,
                name: sample.name,
                bytes: sample.bytes,
                override: override,
              ),
              override ?? byMode,
              reason: '$mode ${sample.name} override=$override',
            );
          }
        }
      }
    });
  });

  group('randomizeFileNameOverrideFor', () {
    test('グローバル設定の既定値と同じ希望値は null に戻し、異なる場合だけ上書き値を返す', () {
      expect(
        randomizeFileNameOverrideFor(
          mode: RandomFileNameMode.none,
          name: 'photo.jpg',
          bytes: imageBytes,
          randomize: true,
        ),
        isTrue,
      );
      expect(
        randomizeFileNameOverrideFor(
          mode: RandomFileNameMode.none,
          name: 'photo.jpg',
          bytes: imageBytes,
          randomize: false,
        ),
        isNull,
      );
      expect(
        randomizeFileNameOverrideFor(
          mode: RandomFileNameMode.all,
          name: 'doc.pdf',
          bytes: pdfBytes,
          randomize: false,
        ),
        isFalse,
      );
      expect(
        randomizeFileNameOverrideFor(
          mode: RandomFileNameMode.all,
          name: 'doc.pdf',
          bytes: pdfBytes,
          randomize: true,
        ),
        isNull,
      );
      expect(
        randomizeFileNameOverrideFor(
          mode: RandomFileNameMode.mediaOnly,
          name: 'doc.pdf',
          bytes: pdfBytes,
          randomize: true,
        ),
        isTrue,
      );
      expect(
        randomizeFileNameOverrideFor(
          mode: RandomFileNameMode.mediaOnly,
          name: 'photo.jpg',
          bytes: imageBytes,
          randomize: false,
        ),
        isFalse,
      );
      expect(
        randomizeFileNameOverrideFor(
          mode: RandomFileNameMode.mediaOnly,
          name: 'photo.jpg',
          bytes: imageBytes,
          randomize: true,
        ),
        isNull,
      );
    });
  });

  group('generateRandomFileName', () {
    test('パディングなしの安全なランダムなベース名と元の拡張子を保持する', () {
      final name = generateRandomFileName(
        originalName: 'secret-photo.JPG',
        random: Random(42),
      );
      expect(name, endsWith('.JPG'));
      final base = name.substring(0, name.length - '.JPG'.length);
      expect(base, isNotEmpty);
      expect(base, matches(safeBase));
      expect(base, isNot(contains('secret')));
      expect(base, isNot(contains('photo')));
      expect(name, isNot(contains('secret-photo')));
    });

    test('拡張子がないファイル名には拡張子を付けない', () {
      final name = generateRandomFileName(
        originalName: 'secretfile',
        random: Random(42),
      );
      expect(name, isNot(contains('.')));
      expect(name, matches(safeBase));
      expect(name, isNot(contains('secret')));
    });

    test('拡張子の境界ケースを安全に扱う', () {
      final secretTxt = generateRandomFileName(
        originalName: '.secret.txt',
        random: Random(1),
      );
      expect(secretTxt, endsWith('.txt'));
      expect(
        secretTxt.substring(0, secretTxt.length - '.txt'.length),
        matches(safeBase),
      );
      expect(secretTxt, isNot(contains('secret')));

      final bashrc = generateRandomFileName(
        originalName: '.bashrc',
        random: Random(1),
      );
      expect(bashrc, isNot(contains('.')));
      expect(bashrc, matches(safeBase));
      expect(bashrc, isNot(contains('bashrc')));

      final tarGz = generateRandomFileName(
        originalName: 'archive.tar.gz',
        random: Random(1),
      );
      expect(tarGz, endsWith('.gz'));
      expect(tarGz, isNot(contains('archive')));
      expect(tarGz, isNot(endsWith('.tar.gz')));

      final trailingDot = generateRandomFileName(
        originalName: 'file.',
        random: Random(1),
      );
      expect(trailingDot, isNot(contains('.')));
      expect(trailingDot, matches(safeBase));
      expect(trailingDot, isNot(endsWith('.')));

      final hiddenPng = generateRandomFileName(
        originalName: '.png',
        random: Random(1),
      );
      expect(hiddenPng, isNot(contains('.')));
      expect(hiddenPng, matches(safeBase));
      expect(hiddenPng, isNot(contains('png')));
    });

    test('元のファイル名のベース部分を漏らさず、バッチ内で一意になる', () {
      final names = <String>{};
      for (var i = 0; i < 200; i++) {
        final name = generateRandomFileName(
          originalName: 'private-document.pdf',
          usedNames: names,
        );
        expect(name, endsWith('.pdf'));
        final base = name.substring(0, name.length - '.pdf'.length);
        expect(base, matches(safeBase));
        expect(base, isNot(contains('private')));
        expect(base, isNot(contains('document')));
      }
      expect(names, hasLength(200));
    });

    test('usedNames に含まれる名前と重複した場合は再生成する', () {
      final rng = _CounterRandom();
      final first = generateRandomFileName(
        originalName: 'photo.png',
        random: rng,
        usedNames: <String>{},
      );
      final second = generateRandomFileName(
        originalName: 'photo.png',
        random: rng,
        usedNames: {first},
      );
      expect(second, isNot(first));
      expect(second, endsWith('.png'));
      expect(
        second.substring(0, second.length - '.png'.length),
        matches(safeBase),
      );
    });
  });
}
