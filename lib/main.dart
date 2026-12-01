import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import 'appearance.dart';
import 'native.dart';
import 'store.dart';
import 'ui/drawer_page.dart';
import 'ui/tiles.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  IconCache.instance.size = iconSize;

  final store = DrawerStore(file: File('${await Native.dataDir()}/drawer.json'));
  await store.load();
  await store.loadCachedApps();
  // Liquid Glass: load its shaders before the first frame, and let glass follow the app's
  // light or dark theme.
  await LiquidGlassWidgets.initialize();
  runApp(
    LiquidGlassWidgets.wrap(
      brightnessResolver: Theme.maybeBrightnessOf,
      child: DrawerApp(store: store),
    ),
  );
}

/// Light and dark, tinted with iOS's blue; screens slide in as on iOS.
final _light = _theme(Brightness.light, const Color(0xFF007AFF));
final _dark = _theme(Brightness.dark, const Color(0xFF0A84FF));

ThemeData _theme(Brightness brightness, Color tint) => ThemeData(
  brightness: brightness,
  colorSchemeSeed: tint,
  // The glass widgets take their tint from the Cupertino theme: iOS's blue.
  cupertinoOverrideTheme: CupertinoThemeData(brightness: brightness, primaryColor: tint),
  pageTransitionsTheme: const PageTransitionsTheme(
    builders: {TargetPlatform.android: GlassPageTransitionsBuilder()},
  ),
);

/// One Liquid Glass theme per combination of settings, made once.
final _glassThemes = <(GlassLook, GlassLevel), GlassThemeData>{};

class DrawerApp extends StatelessWidget {
  const DrawerApp({super.key, required this.store});
  final DrawerStore store;

  @override
  Widget build(BuildContext context) {
    // Rebuilt when the store changes; the themes are the same objects unless the appearance
    // changed, so nothing else rebuilds because of them.
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final a = store.appearance;
        final glass = _glassThemes[(a.glass, a.level)] ??= a.glassTheme;
        return MaterialApp(
          title: 'Drawer',
          debugShowCheckedModeBanner: false,
          themeMode: a.mode.themeMode,
          theme: _light,
          darkTheme: _dark,
          color: Colors.transparent,
          builder: (context, child) => GlassLookScope(
            look: a.glass,
            child: GlassTheme(data: glass, child: child!),
          ),
          home: DrawerPage(store: store),
        );
      },
    );
  }
}
