import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:provider/provider.dart';
import 'app_theme.dart';
import 'root_shell.dart';

class TerebiApp extends StatelessWidget {
  const TerebiApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeStore = context.watch<ThemeStore>();
    return MaterialApp(
      title: 'Terebi',
      debugShowCheckedModeBanner: false,
      themeMode: themeStore.mode.themeMode,
      theme: themeStore.buildTheme(Brightness.light),
      darkTheme: themeStore.buildTheme(Brightness.dark),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [
        Locale('zh', 'CN'),
        Locale('en', 'US'),
      ],
      builder: (context, child) => GlassNavigationShell(
        child: Material(
          type: MaterialType.transparency,
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: const RootShell(),
    );
  }
}
