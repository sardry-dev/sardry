// AppPalette / AppThemeDefinition の JSON 変換・検証、組み込みテーマの
// コントラスト、ThemeData 組み立てのテスト。

import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry/app/theme.dart';

AppThemeDefinition _withId(AppThemeDefinition base, String id) =>
    base.copyWith(id: id, name: 'テスト');

void main() {
  group('色文字列の変換', () {
    test('#RRGGBB は不透明として読み込み、書き出しは 6 桁になる', () {
      final c = parseAppColor('#86b300');
      expect(c, const Color(0xFF86B300));
      expect(formatAppColor(c), '#86B300');
    });

    test('#AARRGGBB はアルファ付きで読み書きできる', () {
      final c = parseAppColor('#52000000');
      expect(c, const Color(0x52000000));
      expect(formatAppColor(c), '#52000000');
    });

    test('不正な形式は FormatException', () {
      for (final raw in [
        '',
        '#',
        '#123',
        '#12345',
        '#1234567',
        '86B300',
        '#GGGGGG',
        ' #86B300',
      ]) {
        expect(() => parseAppColor(raw), throwsFormatException, reason: raw);
      }
    });
  });

  group('AppPalette JSON', () {
    test('組み込み全パレットが往復し、キー数が 28 で固定される', () {
      for (final def in AppBuiltinThemes.all) {
        for (final p in [def.dark, def.light]) {
          final json = p.toJson();
          expect(json.keys.toList(), appPaletteTokenKeys);
          expect(json, hasLength(28));
          final restored = AppPalette.fromJson(json, brightness: p.brightness);
          expect(restored, p, reason: '${def.id} ${p.brightness}');
          expect(restored.brightness, p.brightness);
        }
      }
    });

    test('未知キーは無視し、8 桁の shadow を保持する', () {
      final json = {
        ...AppBuiltinThemes.green.dark.toJson(),
        'futureToken': '#123456',
      };
      final p = AppPalette.fromJson(json, brightness: Brightness.dark);
      expect(p, AppBuiltinThemes.green.dark);
      expect(p.toJson()['shadow'], '#52000000');
    });

    test('欠落キーはキー名を含む FormatException', () {
      final json = {...AppBuiltinThemes.green.dark.toJson()}..remove('accent');
      expect(
        () => AppPalette.fromJson(json, brightness: Brightness.dark),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('accent'),
          ),
        ),
      );
    });

    test('型不正・色形式不正は FormatException', () {
      final wrongType = {...AppBuiltinThemes.green.dark.toJson(), 'card': 123};
      expect(
        () => AppPalette.fromJson(wrongType, brightness: Brightness.dark),
        throwsFormatException,
      );
      final badColor = {
        ...AppBuiltinThemes.green.dark.toJson(),
        'danger': '#RGB',
      };
      expect(
        () => AppPalette.fromJson(badColor, brightness: Brightness.dark),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            contains('danger'),
          ),
        ),
      );
    });
  });

  group('AppThemeDefinition JSON', () {
    test('組み込み全テーマが定義 JSON として往復する', () {
      for (final def in AppBuiltinThemes.all) {
        final json = def.toJson();
        expect(json['schema'], 'sardry.theme');
        expect(json['version'], 1);
        expect(json['id'], def.id);
        expect(json['name'], def.name);
        final restored = AppThemeDefinition.fromJson(json);
        expect(restored, def);
        expect(restored.isBuiltin, isTrue);
      }
    });

    test('未知キーはルート・パレットとも無視する', () {
      final json = {
        ...AppBuiltinThemes.pink.toJson(),
        'extra': true,
        'palettes': {
          'dark': {...AppBuiltinThemes.pink.dark.toJson(), 'future': '#000000'},
          'light': AppBuiltinThemes.pink.light.toJson(),
        },
      };
      final restored = AppThemeDefinition.fromJson(json);
      expect(restored, AppBuiltinThemes.pink);
    });

    test('schema / version / id / name / palettes の不正を拒否する', () {
      final base = AppBuiltinThemes.pink.toJson();

      Map<String, Object?> mutated(
        void Function(Map<String, Object?> j) change,
      ) {
        final copy = {...base};
        change(copy);
        return copy;
      }

      expect(
        () => AppThemeDefinition.fromJson(mutated((j) => j['schema'] = 'x')),
        throwsFormatException,
      );
      expect(
        () => AppThemeDefinition.fromJson(mutated((j) => j['version'] = 2)),
        throwsFormatException,
      );
      expect(
        () => AppThemeDefinition.fromJson(mutated((j) => j['version'] = '1')),
        throwsFormatException,
      );
      for (final badId in ['', 'Upper', '-start', 'a b', 'a' * 65]) {
        expect(
          () => AppThemeDefinition.fromJson(mutated((j) => j['id'] = badId)),
          throwsFormatException,
          reason: badId,
        );
      }
      for (final badName in ['', '   ', 'あ' * 41]) {
        expect(
          () =>
              AppThemeDefinition.fromJson(mutated((j) => j['name'] = badName)),
          throwsFormatException,
          reason: badName,
        );
      }
      expect(
        () =>
            AppThemeDefinition.fromJson(mutated((j) => j['palettes'] = 'nope')),
        throwsFormatException,
      );
      expect(
        () => AppThemeDefinition.fromJson(
          mutated((j) => j['palettes'] = {'dark': base['palettes']}),
        ),
        throwsFormatException,
      );
      final dark = AppBuiltinThemes.pink.dark.toJson()..remove('text');
      expect(
        () => AppThemeDefinition.fromJson(
          mutated(
            (j) => j['palettes'] = {'dark': dark, 'light': base['palettes']},
          ),
        ),
        throwsFormatException,
      );
    });

    test('カスタム ID（英小文字・数字・記号）は受理される', () {
      final def = _withId(AppBuiltinThemes.pink, 'custom-sakura-1a2b3c');
      expect(AppThemeDefinition.fromJson(def.toJson()), def);
      expect(def.isBuiltin, isFalse);
    });

    test('テーマ名は書記素クラスタ単位で 1〜40 文字まで', () {
      const family = '👨‍👩‍👧‍👦';
      final base = AppBuiltinThemes.pink.toJson();
      final ok = {...base, 'name': family * 40};
      expect(AppThemeDefinition.fromJson(ok).name, family * 40);
      final tooLong = {...base, 'name': family * 41};
      expect(() => AppThemeDefinition.fromJson(tooLong), throwsFormatException);
    });
  });

  group('派生ヘルパー', () {
    test('accentGradient / meterGradient はパレットの色を使う', () {
      final p = AppBuiltinThemes.blue.dark;
      expect(p.accentGradient.colors, [p.accent, p.accentGradientEnd]);
      expect(p.meterGradient.colors, [
        p.accent,
        p.accentGradientEnd,
        p.warning,
        p.danger,
      ]);
      expect(p.meterGradient.stops, [0, 0.68, 0.86, 1]);
    });

    test('avatarColorFor は同じ種で安定し、固定 8 色から選ぶ', () {
      expect(AppPalette.avatarPalette, hasLength(8));
      for (final seed in ['@alice:example.org', '@bob:example.org', 'room']) {
        final c = AppPalette.avatarColorFor(seed);
        expect(AppPalette.avatarPalette, contains(c));
        expect(AppPalette.avatarColorFor(seed), c);
      }
    });

    test('readableForegroundOn は全アバター色で 4.5 以上のコントラストを確保する', () {
      for (final background in AppPalette.avatarPalette) {
        final foreground = readableForegroundOn(background);
        expect(
          contrastRatio(foreground, background),
          greaterThanOrEqualTo(4.5),
          reason: 'background: $background',
        );
      }
      expect(readableForegroundOn(Colors.white), isNot(Colors.white));
      expect(readableForegroundOn(Colors.black), Colors.white);
    });

    test('AppTypography は全スタイルが等しければ等価', () {
      final p = AppBuiltinThemes.green.dark;
      final a = AppTypography.fromPalette(p);
      final b = AppTypography.fromPalette(p);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a, isNot(AppTypography.fromPalette(AppBuiltinThemes.green.light)));
      final themeA = buildAppTheme(p).extension<AppThemeData>();
      final themeB = buildAppTheme(p).extension<AppThemeData>();
      expect(themeA, themeB);
      expect(themeA.hashCode, themeB.hashCode);
    });

    test('AppTypography はパレットの色を使う', () {
      final p = AppBuiltinThemes.pink.light;
      final t = AppTypography.fromPalette(p);
      expect(t.header.color, p.textStrong);
      expect(t.channel.color, p.textMuted);
      expect(t.message.color, p.text);
      expect(t.time.color, p.textDim);
      expect(t.handle.color, p.textDim);
      expect(t.code.color, p.accentCode);
      expect(t.handle.fontFamily, MvFonts.mono);
      expect(t.code.fontFamily, MvFonts.mono);
    });
  });

  group('コントラスト', () {
    test('contrastRatio は白黒で 21、同色で 1', () {
      expect(contrastRatio(Colors.black, Colors.white), closeTo(21, 0.01));
      expect(
        contrastRatio(const Color(0xFF86B300), const Color(0xFF86B300)),
        closeTo(1, 0.0001),
      );
    });

    test('組み込み 6 テーマ × ダーク/ライトが WCAG の基準を満たす', () {
      const surfaces = ['background', 'base', 'card', 'cardRaised'];
      for (final def in AppBuiltinThemes.all) {
        for (final p in [def.dark, def.light]) {
          final label = '${def.id} ${p.brightness.name}';
          Color surface(String name) => switch (name) {
            'background' => p.background,
            'base' => p.base,
            'card' => p.card,
            'cardRaised' => p.cardRaised,
            _ => throw StateError(name),
          };
          final texts = <String, Color>{
            'textStrong': p.textStrong,
            'text': p.text,
            'textSoft': p.textSoft,
            'textMuted': p.textMuted,
            'textDim': p.textDim,
          };
          for (final entry in texts.entries) {
            for (final s in surfaces) {
              expect(
                contrastRatio(entry.value, surface(s)),
                greaterThanOrEqualTo(4.5),
                reason: '$label: ${entry.key} on $s',
              );
            }
          }
          for (final s in [...surfaces, 'accentSurface']) {
            final bg = s == 'accentSurface' ? p.accentSurface : surface(s);
            expect(
              contrastRatio(p.accentText, bg),
              greaterThanOrEqualTo(4.5),
              reason: '$label: accentText on $s',
            );
          }
          for (final bg in [p.accentBright, p.accent, p.accentGradientEnd]) {
            expect(
              contrastRatio(p.onAccent, bg),
              greaterThanOrEqualTo(4.5),
              reason: '$label: onAccent on accent tokens',
            );
          }
          for (final s in ['input', 'hover', 'accentSurface']) {
            final bg = switch (s) {
              'input' => p.input,
              'hover' => p.hover,
              _ => p.accentSurface,
            };
            expect(
              contrastRatio(p.textDim, bg),
              greaterThanOrEqualTo(4.5),
              reason: '$label: textDim on $s',
            );
          }
          for (final status in [
            p.danger,
            p.warning,
            p.info,
            p.online,
            p.idle,
          ]) {
            for (final bg in [p.card, p.cardRaised]) {
              expect(
                contrastRatio(status, bg),
                greaterThanOrEqualTo(4.5),
                reason: '$label: status color as text',
              );
            }
          }
          final onError = buildAppTheme(p).colorScheme.onError;
          expect(
            contrastRatio(onError, p.danger),
            greaterThanOrEqualTo(4.5),
            reason: '$label: onError on danger',
          );
          expect(
            onError == Colors.white || onError == p.background,
            isTrue,
            reason: '$label: onError should be white or background',
          );
          for (final accent in [p.accent, p.accentBright]) {
            for (final s in surfaces) {
              expect(
                contrastRatio(accent, surface(s)),
                greaterThanOrEqualTo(3.0),
                reason: '$label: $accent on $s',
              );
            }
          }
        }
      }
    });

    test('グレーテーマもステータス色は有色のまま', () {
      for (final p in [
        AppBuiltinThemes.gray.dark,
        AppBuiltinThemes.gray.light,
      ]) {
        for (final c in [p.danger, p.warning, p.info, p.online]) {
          final channels = [
            (c.r * 255).round(),
            (c.g * 255).round(),
            (c.b * 255).round(),
          ];
          final spread =
              channels.reduce((a, b) => a > b ? a : b) -
              channels.reduce((a, b) => a < b ? a : b);
          expect(spread, greaterThan(40));
        }
      }
    });
  });

  group('AppPalette / buildAppTheme', () {
    test('グリーンダークは従来のパレットを基準に最小限の調整のみ', () {
      final p = AppBuiltinThemes.green.dark;
      expect(p.background, const Color(0xFF111215));
      expect(p.base, const Color(0xFF15161A));
      expect(p.card, const Color(0xFF1D1F24));
      expect(p.cardRaised, const Color(0xFF22252C));
      expect(p.input, const Color(0xFF24272F));
      expect(p.hover, const Color(0xFF262931));
      expect(p.border, const Color(0xFF2A2D35));
      expect(p.borderStrong, const Color(0xFF343844));
      expect(p.textStrong, const Color(0xFFF3F4F6));
      expect(p.text, const Color(0xFFE5E7EB));
      expect(p.textSoft, const Color(0xFFC4C9D4));
      expect(p.textMuted, const Color(0xFF9CA3AF));
      expect(p.textDim, const Color(0xFF8D93A1));
      expect(p.accent, const Color(0xFF86B300));
      expect(p.accentBright, const Color(0xFFA3D900));
      expect(p.accentGradientEnd, const Color(0xFFB0E010));
      expect(p.accentText, const Color(0xFFC5F028));
      expect(p.accentCode, const Color(0xFFBEE830));
      expect(p.accentSurface, const Color(0xFF263014));
      expect(p.accentSurfaceDeep, const Color(0xFF14180A));
      expect(p.onAccent, const Color(0xFF14180A));
      expect(p.danger, const Color(0xFFF54E6A));
      expect(p.dangerSurface, const Color(0xFF3B1D26));
      expect(p.warning, const Color(0xFFF59E0B));
      expect(p.info, const Color(0xFF38BDF8));
      expect(p.online, const Color(0xFF4ADE80));
      expect(p.idle, const Color(0xFFF59E0B));
      expect(p.shadow, const Color(0x52000000));
    });

    test('buildAppTheme は明暗に応じた ThemeData と拡張を返す', () {
      for (final p in [
        AppBuiltinThemes.green.dark,
        AppBuiltinThemes.green.light,
      ]) {
        final theme = buildAppTheme(p);
        expect(theme.brightness, p.brightness);
        expect(theme.scaffoldBackgroundColor, p.base);
        expect(theme.colorScheme.primary, p.accentBright);
        expect(theme.colorScheme.onPrimary, p.onAccent);
        expect(theme.colorScheme.surface, p.card);
        expect(theme.colorScheme.onSurface, p.text);
        expect(theme.colorScheme.error, p.danger);
        expect(
          theme.appBarTheme.systemOverlayStyle,
          p.brightness == Brightness.dark
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark,
        );
        expect(
          theme.textButtonTheme.style?.foregroundColor?.resolve({}),
          p.accentText,
        );
        expect(theme.sliderTheme.thumbColor, p.accentText);
        expect(theme.sliderTheme.thumbShape, isNotNull);
        final ext = theme.extension<AppThemeData>();
        expect(ext, isNotNull);
        expect(ext!.palette, p);
        expect(ext.text.header.color, p.textStrong);
        expect(ext.text.code.color, p.accentCode);
      }
    });

    test('AppThemeData.lerp はパレットと文字スタイルを補間する', () {
      final a = buildAppTheme(AppBuiltinThemes.green.dark)
          .extension<AppThemeData>()!;
      final b = buildAppTheme(AppBuiltinThemes.green.light)
          .extension<AppThemeData>()!;
      final mid = a.lerp(b, 0.5);
      expect(
        mid.palette.accent,
        Color.lerp(a.palette.accent, b.palette.accent, 0.5),
      );
      expect(mid.palette.brightness, Brightness.light);
      expect(a.lerp(b, 0.4).palette.brightness, Brightness.dark);
      final end = a.lerp(b, 1.0);
      expect(end.palette.brightness, Brightness.light);
      expect(end.palette.card, b.palette.card);
      expect(end.text.header.color, b.text.header.color);
      expect(a.copyWith(palette: b.palette).palette, b.palette);
    });
  });
}
