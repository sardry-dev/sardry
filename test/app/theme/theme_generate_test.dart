// パレットの自動生成とテーマ ID 採番のテスト。

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry/app/theme.dart';

void main() {
  group('deriveOtherPalette', () {
    test('決定的で、同じ入力からは同じ結果を返す', () {
      final a = deriveOtherPalette(AppBuiltinThemes.green.dark);
      final b = deriveOtherPalette(AppBuiltinThemes.green.dark);
      expect(a, b);
      final c = deriveOtherPalette(AppBuiltinThemes.green.light);
      final d = deriveOtherPalette(AppBuiltinThemes.green.light);
      expect(c, d);
    });

    test('明暗を反転し、アクセントの色相を保つ', () {
      final light = deriveOtherPalette(AppBuiltinThemes.green.dark);
      expect(light.brightness, Brightness.light);
      expect(light, isNot(AppBuiltinThemes.green.dark));
      final dark = deriveOtherPalette(AppBuiltinThemes.green.light);
      expect(dark.brightness, Brightness.dark);
      expect(dark, isNot(AppBuiltinThemes.green.light));

      final srcHue = HSLColor.fromColor(AppBuiltinThemes.green.dark.accent).hue;
      final dstHue = HSLColor.fromColor(light.accent).hue;
      expect((srcHue - dstHue).abs(), lessThan(2.0));
    });

    test('accentBright の調整分岐に入るケースでも target 範囲近傍に収まる', () {
      final derived = deriveOtherPalette(AppBuiltinThemes.blue.light);
      expect(derived.brightness, Brightness.dark);
      final lightness = HSLColor.fromColor(derived.accentBright).lightness;
      // 元の target 下限 0.52 から 1 段階だけ調整される。
      expect(lightness, lessThan(0.52));
      expect(lightness, greaterThanOrEqualTo(0.48));
      expect(lightness, lessThanOrEqualTo(0.68));
      expect(
        contrastRatio(derived.onAccent, derived.accentBright),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('生成後も onAccent と accentBright のコントラストが 4.5 以上', () {
      for (final def in AppBuiltinThemes.all) {
        for (final src in [def.dark, def.light]) {
          final out = deriveOtherPalette(src);
          expect(out.brightness, isNot(src.brightness));
          expect(
            contrastRatio(out.onAccent, out.accentBright),
            greaterThanOrEqualTo(4.5),
            reason: '${def.id} ${src.brightness.name}',
          );
          expect(out.shadow.a, lessThan(1.0));
        }
      }
    });
  });

  group('theme id', () {
    test('generateCustomThemeId は正規表現を満たし slug を使う', () {
      final id = generateCustomThemeId(name: 'Sakura Night', random: Random(1));
      expect(appThemeIdPattern.hasMatch(id), isTrue);
      expect(id, startsWith('custom-sakura-night-'));
      expect(id.length, lessThanOrEqualTo(64));
    });

    test('日本語名は slug なしで採番し、既存 ID と衝突しない', () {
      final existing = <String>{};
      for (var i = 0; i < 20; i++) {
        final id = generateCustomThemeId(
          name: '夜桜',
          existingIds: existing,
          random: Random(i),
        );
        expect(appThemeIdPattern.hasMatch(id), isTrue);
        expect(id, startsWith('custom-'));
        expect(existing.contains(id), isFalse);
        existing.add(id);
      }
    });

    test('ensureUniqueThemeId は重複時に -2, -3 を付け、長さを超えない', () {
      expect(ensureUniqueThemeId('custom-x', []), 'custom-x');
      expect(ensureUniqueThemeId('custom-x', ['custom-x']), 'custom-x-2');
      expect(
        ensureUniqueThemeId('custom-x', ['custom-x', 'custom-x-2']),
        'custom-x-3',
      );
      final long = 'a' * 64;
      final unique = ensureUniqueThemeId(long, [long]);
      expect(unique.length, lessThanOrEqualTo(64));
      expect(appThemeIdPattern.hasMatch(unique), isTrue);
      expect(unique.endsWith('-2'), isTrue);
    });

    test('resolveImportedThemeId は空き ID を維持し、衝突・組み込み ID は新規採番', () {
      expect(
        resolveImportedThemeId('custom-ok', ['builtin.green']),
        'custom-ok',
      );
      expect(resolveImportedThemeId('custom-ok', ['custom-ok']), 'custom-ok-2');
      final fromBuiltin = resolveImportedThemeId('builtin.green', [
        'builtin.green',
      ]);
      expect(fromBuiltin, isNot(startsWith('builtin.')));
      expect(appThemeIdPattern.hasMatch(fromBuiltin), isTrue);
    });
  });
}
