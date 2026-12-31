import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app_motion.dart';

enum AppThemePreset {
  biliPink('biliPink', '哔哩粉', Color(0xFFD6336C), Color(0xFFFF87AD)),
  oceanBlue('oceanBlue', '海蓝', Color(0xFF007AE6), Color(0xFF52A8FF)),
  emerald('emerald', '森绿', Color(0xFF12966A), Color(0xFF43CE9B)),
  violet('violet', '藤紫', Color(0xFF6F42D2), Color(0xFFAE89FF)),
  amber('amber', '琥珀', Color(0xFFD86C00), Color(0xFFFFAE42)),
  crimson('crimson', '绯红', Color(0xFFCB242C), Color(0xFFFF6B72)),
  teal('teal', '青黛', Color(0xFF008691), Color(0xFF47C9D1)),
  graphite('graphite', '石板', Color(0xFF4A586A), Color(0xFFAAB9CC));

  const AppThemePreset(this.rawValue, this.title, this.lightColor, this.darkColor);

  final String rawValue;
  final String title;
  final Color lightColor;
  final Color darkColor;

  Color colorFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkColor : lightColor;

  static AppThemePreset fromRaw(String? raw) {
    for (final preset in AppThemePreset.values) {
      if (preset.rawValue == raw) return preset;
    }
    return AppThemePreset.biliPink;
  }
}

enum AppThemeMode {
  system('system', '跟随系统'),
  light('light', '浅色'),
  dark('dark', '深色');

  const AppThemeMode(this.rawValue, this.title);
  final String rawValue;
  final String title;

  ThemeMode get themeMode {
    switch (this) {
      case AppThemeMode.light:
        return ThemeMode.light;
      case AppThemeMode.dark:
        return ThemeMode.dark;
      case AppThemeMode.system:
        return ThemeMode.system;
    }
  }

  static AppThemeMode fromRaw(String? raw) {
    for (final m in AppThemeMode.values) {
      if (m.rawValue == raw) return m;
    }
    return AppThemeMode.dark;
  }
}

class ThemeStore extends ChangeNotifier {
  static const String _themeKey = 'appTheme';
  static const String _modeKey = 'appThemeMode';

  AppThemePreset _selected = AppThemePreset.biliPink;
  AppThemeMode _mode = AppThemeMode.dark;

  AppThemePreset get selected => _selected;
  AppThemeMode get mode => _mode;

  Color accentOf(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return _selected.colorFor(brightness);
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _selected = AppThemePreset.fromRaw(prefs.getString(_themeKey));
    _mode = AppThemeMode.fromRaw(prefs.getString(_modeKey));
    notifyListeners();
  }

  Future<void> setPreset(AppThemePreset preset) async {
    if (_selected == preset) return;
    _selected = preset;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, preset.rawValue);
  }

  Future<void> setMode(AppThemeMode mode) async {
    if (_mode == mode) return;
    _mode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_modeKey, mode.rawValue);
  }

  ThemeData buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final accent = _selected.colorFor(brightness);
    final scaffoldBg = isDark ? const Color(0xFF000000) : const Color(0xFFF2F2F7);
    final surface = isDark ? const Color(0xFF1C1C1E) : const Color(0xFFFFFFFF);
    final secondarySurface =
        isDark ? const Color(0xFF2C2C2E) : const Color(0xFFF5F5FA);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      pageTransitionsTheme: TerebiPageTransitions.theme,
      scaffoldBackgroundColor: scaffoldBg,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: accent,
        onPrimary: isDark ? Colors.black : Colors.white,
        secondary: accent,
        onSecondary: isDark ? Colors.black : Colors.white,
        error: const Color(0xFFFF453A),
        onError: Colors.white,
        surface: surface,
        onSurface: isDark ? Colors.white : const Color(0xFF111114),
        surfaceContainerHighest: secondarySurface,
      ),
      dividerColor:
          isDark ? Colors.white.withValues(alpha: 0.12) : Colors.black.withValues(alpha: 0.08),
      splashFactory: NoSplash.splashFactory,
    );
  }
}
