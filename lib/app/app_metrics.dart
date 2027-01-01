import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

class AppMetrics {
  AppMetrics._();

  static const double panelRadius = 20;
  static const double cardRadius = 14;
  static const double mediaRadius = 12;
  static const double controlRadius = 12;
  static const double compactRadius = 10;

  /// Canonical stadium capsule shape for wide/pill GlassButton.custom controls.
  static const LiquidShape capsuleShape =
      LiquidRoundedSuperellipse(borderRadius: 1000);

  /// Translucent clear liquid glass settings that avoid the heavy milky frost
  /// and glaring bevel rim produced by ios27Dark on flat dark backgrounds.
  static LiquidGlassSettings clearGlassSettings(bool isDark) =>
      LiquidGlassSettings(
        glassColor: isDark
            ? const Color(0x14FFFFFF)
            : const Color(0x88FFFFFF),
        blur: 12.0,
        frost: 1.2,
        frostOpacity: isDark ? 0.14 : 0.28,
        frostClamp: 0.0,
        thickness: 22.0,
        refractiveIndex: 1.22,
        saturation: 1.35,
        lightIntensity: 0.0,
        ambientStrength: 0.0,
        fresnelStrength: 0.0,
        chromaticAberration: 0.0,
        edgeAbsorption: 0.02,
        rimShade: isDark ? 0.22 : 0.10,
        rimShadeEnds: 0.0,
        rimLight: isDark ? 0.42 : 0.52,
        bodyShade: isDark ? 0.04 : 0.0,
        shadowElevation: 0.0,
        sizeAdaptive: true,
      );

  /// Translucent accent-tinted liquid glass settings for primary pill actions.
  static LiquidGlassSettings tintedGlassSettings(Color accent, bool isDark) =>
      LiquidGlassSettings(
        glassColor: accent.withValues(alpha: isDark ? 0.28 : 0.42),
        blur: 12.0,
        frost: 1.4,
        frostOpacity: isDark ? 0.16 : 0.26,
        frostClamp: 0.0,
        thickness: 24.0,
        refractiveIndex: 1.22,
        saturation: 1.45,
        lightIntensity: 0.0,
        ambientStrength: 0.0,
        fresnelStrength: 0.0,
        chromaticAberration: 0.0,
        edgeAbsorption: 0.02,
        rimShade: isDark ? 0.22 : 0.10,
        rimShadeEnds: 0.0,
        rimLight: isDark ? 0.52 : 0.58,
        bodyShade: isDark ? 0.04 : 0.0,
        shadowElevation: 0.0,
        sizeAdaptive: true,
      );

  static const double pageMargin = 16;
  static const double regularPageMargin = 24;
  static const double itemSpacing = 12;
  static const double regularItemSpacing = 18;
  static const double compactSpacing = 8;
  static const double minTouchTarget = 44;
  static const double hairline = 0.5;

  static const double readableContentWidth = 760;
  static const double wideHeaderMaxWidth = 960;
  static const double playerSplitMinWidth = 900;
  static const double masterDetailMinWidth = 760;

  static bool isRegular(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= 600;

  static bool isWide(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= playerSplitMinWidth;

  static double horizontalPadding(BuildContext context) =>
      isRegular(context) ? regularPageMargin : pageMargin;

  static double gridSpacing(BuildContext context) =>
      isRegular(context) ? regularItemSpacing : itemSpacing;

  static int videoColumns(double width) {
    if (width >= 1180) return 5;
    if (width >= 900) return 4;
    if (width >= 600) return 3;
    return 2;
  }

  static int posterColumns(double width) {
    if (width >= 1100) return 6;
    if (width >= 820) return 5;
    if (width >= 600) return 4;
    return 3;
  }

  static Widget buildBackground(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isDark) {
      return const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF0A0A0E),
              Color(0xFF000000),
              Color(0xFF0D0812),
            ],
          ),
        ),
      );
    }
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFF6F7FC),
            Color(0xFFEDEFF7),
            Color(0xFFF7F0F5),
          ],
        ),
      ),
    );
  }
}
