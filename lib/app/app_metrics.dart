import 'package:flutter/widgets.dart';

class AppMetrics {
  AppMetrics._();

  static const double panelRadius = 20;
  static const double cardRadius = 14;
  static const double mediaRadius = 12;
  static const double controlRadius = 12;
  static const double compactRadius = 10;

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
    final isDark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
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
