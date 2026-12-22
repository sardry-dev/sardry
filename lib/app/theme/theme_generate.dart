// ダーク / ライトの片方のパレットから、もう一方を決定的に生成する。

import 'package:material_ui/material_ui.dart';

import 'app_palette.dart';

Color _invertHsl(
  Color color, {
  required bool targetDark,
  required double darkMin,
  required double darkMax,
  required double lightMin,
  required double lightMax,
  double? maxSaturation,
}) {
  final hsl = HSLColor.fromColor(color);
  final inverted = (1.0 - hsl.lightness).clamp(0.0, 1.0);
  final minL = targetDark ? darkMin : lightMin;
  final maxL = targetDark ? darkMax : lightMax;
  final lightness = inverted.clamp(minL, maxL);
  final saturation = maxSaturation == null
      ? hsl.saturation
      : hsl.saturation.clamp(0.0, maxSaturation);
  return hsl.withLightness(lightness).withSaturation(saturation).toColor();
}

/// [source] の明暗を反転したパレットを生成する。
///
/// 面・テキストは HSL の明度反転と範囲クランプ、アクセントは明度を
/// モードごとの範囲へ寄せ、`onAccent` は `accentBright` とのコントラストが
/// 取れるよう自動選択・調整する。同じ入力からは常に同じ結果を返す。
AppPalette deriveOtherPalette(AppPalette source) {
  final targetDark = source.brightness == Brightness.light;
  final targetBrightness = targetDark ? Brightness.dark : Brightness.light;

  Color surface(Color c, double dMin, double dMax, double lMin, double lMax) =>
      _invertHsl(
        c,
        targetDark: targetDark,
        darkMin: dMin,
        darkMax: dMax,
        lightMin: lMin,
        lightMax: lMax,
        maxSaturation: 0.25,
      );

  Color text(Color c, double dMin, double dMax, double lMin, double lMax) =>
      _invertHsl(
        c,
        targetDark: targetDark,
        darkMin: dMin,
        darkMax: dMax,
        lightMin: lMin,
        lightMax: lMax,
        maxSaturation: 0.30,
      );

  Color accent(
    Color c,
    double dMin,
    double dMax,
    double lMin,
    double lMax, {
    double? maxSaturation,
  }) => _invertHsl(
    c,
    targetDark: targetDark,
    darkMin: dMin,
    darkMax: dMax,
    lightMin: lMin,
    lightMax: lMax,
    maxSaturation: maxSaturation,
  );

  final background = surface(source.background, 0.055, 0.085, 0.92, 0.95);
  final base = surface(source.base, 0.07, 0.11, 0.94, 0.97);
  final card = surface(source.card, 0.10, 0.15, 0.98, 1.0);
  final cardRaised = surface(source.cardRaised, 0.12, 0.17, 0.93, 0.96);
  final input = surface(source.input, 0.14, 0.19, 0.89, 0.93);
  final hover = surface(source.hover, 0.15, 0.20, 0.87, 0.91);
  final border = surface(source.border, 0.18, 0.23, 0.80, 0.86);
  final borderStrong = surface(source.borderStrong, 0.24, 0.32, 0.68, 0.78);

  final textStrong = text(source.textStrong, 0.92, 0.96, 0.06, 0.12);
  final textColor = text(source.text, 0.85, 0.92, 0.14, 0.22);
  final textSoft = text(source.textSoft, 0.72, 0.85, 0.22, 0.32);
  final textMuted = text(source.textMuted, 0.60, 0.72, 0.32, 0.45);
  final textDim = text(source.textDim, 0.52, 0.65, 0.38, 0.50);

  final accentColor = accent(source.accent, 0.42, 0.58, 0.30, 0.42);
  var accentBright = accent(source.accentBright, 0.52, 0.68, 0.34, 0.46);
  final accentGradientEnd = accent(
    source.accentGradientEnd,
    0.58,
    0.75,
    0.38,
    0.52,
  );
  final accentText = accent(source.accentText, 0.72, 0.86, 0.20, 0.34);
  final accentCode = accent(source.accentCode, 0.72, 0.86, 0.24, 0.38);
  final accentSurface = accent(
    source.accentSurface,
    0.13,
    0.18,
    0.86,
    0.92,
    maxSaturation: 0.45,
  );
  final accentSurfaceDeep = accent(
    source.accentSurfaceDeep,
    0.06,
    0.10,
    0.80,
    0.86,
    maxSaturation: 0.40,
  );

  // accentBright 上の文字は、ダーク／ライトどちらでも 4.5:1 を満たすよう選ぶ。
  var adjustedBright = HSLColor.fromColor(accentBright);
  final darkOnAccent = HSLColor.fromAHSL(
    1,
    adjustedBright.hue,
    0.25,
    0.07,
  ).toColor();
  final lightOnAccent = HSLColor.fromAHSL(
    1,
    adjustedBright.hue,
    0.15,
    0.98,
  ).toColor();
  final useDarkOnAccent =
      contrastRatio(darkOnAccent, accentBright) >=
      contrastRatio(lightOnAccent, accentBright);
  final onAccent = useDarkOnAccent ? darkOnAccent : lightOnAccent;
  for (var i = 0; i < 30; i++) {
    if (contrastRatio(onAccent, adjustedBright.toColor()) >= 4.5) break;
    final nextL = useDarkOnAccent
        ? (adjustedBright.lightness + 0.02).clamp(0.0, 1.0)
        : (adjustedBright.lightness - 0.02).clamp(0.0, 1.0);
    if (nextL == adjustedBright.lightness) break;
    adjustedBright = adjustedBright.withLightness(nextL);
  }
  accentBright = adjustedBright.toColor();

  final danger = accent(source.danger, 0.50, 0.65, 0.40, 0.52);
  final dangerSurface = accent(
    source.dangerSurface,
    0.13,
    0.20,
    0.88,
    0.94,
    maxSaturation: 0.50,
  );
  final warning = accent(source.warning, 0.50, 0.68, 0.38, 0.50);
  final info = accent(source.info, 0.50, 0.68, 0.36, 0.48);
  final online = accent(source.online, 0.55, 0.68, 0.35, 0.48);
  final idle = accent(source.idle, 0.50, 0.68, 0.38, 0.50);

  return AppPalette(
    brightness: targetBrightness,
    background: background,
    base: base,
    card: card,
    cardRaised: cardRaised,
    input: input,
    hover: hover,
    border: border,
    borderStrong: borderStrong,
    textStrong: textStrong,
    text: textColor,
    textSoft: textSoft,
    textMuted: textMuted,
    textDim: textDim,
    accent: accentColor,
    accentBright: accentBright,
    accentGradientEnd: accentGradientEnd,
    accentText: accentText,
    accentCode: accentCode,
    accentSurface: accentSurface,
    accentSurfaceDeep: accentSurfaceDeep,
    onAccent: onAccent,
    danger: danger,
    dangerSurface: dangerSurface,
    warning: warning,
    info: info,
    online: online,
    idle: idle,
    shadow: targetDark ? const Color(0x52000000) : const Color(0x24000000),
  );
}
