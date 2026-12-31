import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';
import 'app/app.dart';
import 'app/app_theme.dart';
import 'core/storage/blocklist_store.dart';
import 'core/storage/history_store.dart';
import 'core/storage/settings_store.dart';
import 'state/auth_store.dart';
import 'state/playback_queue.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();

  // Tune built-in image cache (matching SwiftUI ImageCacheStore)
  PaintingBinding.instance.imageCache.maximumSize = 250;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 80 * 1024 * 1024;

  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: Colors.transparent,
  ));

  final themeStore = ThemeStore();
  await Future.wait([
    themeStore.load(),
    SettingsStore.shared.load(),
    HistoryStore.shared.load(),
    BlocklistStore.shared.load(),
    LiquidGlassWidgets.initialize(),
  ]);

  // Restore login cookie asynchronously so startup is instant
  AuthStore.shared.restore();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: themeStore),
        ChangeNotifierProvider.value(value: AuthStore.shared),
        ChangeNotifierProvider.value(value: SettingsStore.shared),
        ChangeNotifierProvider.value(value: HistoryStore.shared),
        ChangeNotifierProvider.value(value: BlocklistStore.shared),
        ChangeNotifierProvider.value(value: PlaybackQueue.shared),
      ],
      child: LiquidGlassWidgets.wrap(
        adaptiveQuality: true,
        respectSystemAccessibility: true,
        brightnessResolver: Theme.maybeBrightnessOf,
        theme: const GlassThemeData.ios27(),
        child: const TerebiApp(),
      ),
    ),
  );
}
