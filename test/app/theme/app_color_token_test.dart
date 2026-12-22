// AppColorToken / AppColorTokenGroup の定義とパレット操作のテスト。

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sardry/app/theme.dart';
import 'package:sardry/l10n/generated/app_localizations.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('ja'));

  test('28 トークンを持ち、jsonKey が一意で宣言順のキー一覧と一致する', () {
    expect(AppColorToken.values, hasLength(28));
    final keys = [for (final t in AppColorToken.values) t.jsonKey];
    expect(keys.toSet(), hasLength(28));
    expect(appPaletteTokenKeys, keys);
    for (final token in AppColorToken.values) {
      expect(AppColorToken.fromJsonKey(token.jsonKey), token);
    }
    expect(AppColorToken.fromJsonKey('unknown'), isNull);
  });

  test('グループごとのトークン数と表示名が定義されている', () {
    int count(AppColorTokenGroup group) =>
        AppColorToken.values.where((t) => t.group == group).length;
    expect(count(AppColorTokenGroup.surfaces), 8);
    expect(count(AppColorTokenGroup.text), 5);
    expect(count(AppColorTokenGroup.accent), 8);
    expect(count(AppColorTokenGroup.status), 6);
    expect(count(AppColorTokenGroup.effect), 1);
    for (final group in AppColorTokenGroup.values) {
      expect(group.label(l10n), isNotEmpty, reason: group.name);
    }
  });

  test('全トークンに日本語ラベルがある', () {
    final labels = <String>{};
    for (final token in AppColorToken.values) {
      final label = token.label(l10n);
      expect(label, isNotEmpty, reason: token.jsonKey);
      labels.add(label);
    }
    expect(labels, hasLength(28));
  });

  test('コントラスト基準がトークンに集約されている', () {
    const textTokens = [
      AppColorToken.textStrong,
      AppColorToken.text,
      AppColorToken.textSoft,
      AppColorToken.textMuted,
      AppColorToken.textDim,
    ];
    for (final token in textTokens) {
      final req = token.contrastRequirement!;
      expect(req.backgrounds, [AppColorToken.card, AppColorToken.background]);
      expect(req.minRatio, 4.5);
    }
    expect(AppColorToken.accentText.contrastRequirement!.backgrounds, [
      AppColorToken.card,
      AppColorToken.accentSurface,
    ]);
    expect(AppColorToken.onAccent.contrastRequirement!.backgrounds, [
      AppColorToken.accentBright,
    ]);
    for (final token in [AppColorToken.accent, AppColorToken.accentBright]) {
      final req = token.contrastRequirement!;
      expect(req.backgrounds, [AppColorToken.background, AppColorToken.card]);
      expect(req.minRatio, 3.0);
    }
    expect(AppColorToken.accentCode.contrastRequirement!.minRatio, 4.5);
    for (final token in [
      AppColorToken.danger,
      AppColorToken.warning,
      AppColorToken.info,
      AppColorToken.online,
      AppColorToken.idle,
    ]) {
      final req = token.contrastRequirement!;
      expect(req.backgrounds, [AppColorToken.card]);
      expect(req.minRatio, 3.0);
    }
    for (final token in [
      AppColorToken.background,
      AppColorToken.card,
      AppColorToken.border,
      AppColorToken.accentSurface,
      AppColorToken.dangerSurface,
      AppColorToken.shadow,
    ]) {
      expect(token.contrastRequirement, isNull, reason: token.jsonKey);
    }
  });

  test('colorOf / withColor が全トークンで往復する', () {
    final palette = AppBuiltinThemes.green.dark;
    for (final token in AppColorToken.values) {
      expect(
        palette.colorOf(token),
        parseAppColor(palette.toJson()[token.jsonKey]! as String),
      );
      final changed = palette.withColor(token, const Color(0xFF123456));
      expect(changed.colorOf(token), const Color(0xFF123456));
      for (final other in AppColorToken.values) {
        if (other == token) continue;
        expect(
          changed.colorOf(other),
          palette.colorOf(other),
          reason: '${token.jsonKey} の変更が ${other.jsonKey} に影響しない',
        );
      }
    }
  });

  test('contrastRatioForToken は基準の最悪値を返し、対象外は null', () {
    final palette = AppBuiltinThemes.green.dark;
    expect(
      contrastRatioForToken(palette, AppColorToken.shadow, palette.shadow),
      isNull,
    );
    expect(
      contrastRatioForToken(palette, AppColorToken.onAccent, palette.onAccent),
      closeTo(contrastRatio(palette.onAccent, palette.accentBright), 0.001),
    );
    final textRatio = contrastRatioForToken(
      palette,
      AppColorToken.text,
      palette.text,
    )!;
    expect(
      textRatio,
      closeTo(
        [
          contrastRatio(palette.text, palette.card),
          contrastRatio(palette.text, palette.background),
        ].reduce((a, b) => a < b ? a : b),
        0.001,
      ),
    );
  });
}
