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

Future<void> main() async => runApp(drawerRoot(await startUp()));

/// Everything main() does before it runs the app: the system bars, the saved state and the
/// app list from last time, and the glass's shaders. The performance test starts the same way.
Future<DrawerStore> startUp() async {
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
  // Liquid Glass: load its shaders before the first frame.
  await LiquidGlassWidgets.initialize();
  return store;
}

/// The app, with Liquid Glass following its light or dark theme.
Widget drawerRoot(DrawerStore store) => LiquidGlassWidgets.wrap(
  brightnessResolver: Theme.maybeBrightnessOf,
  child: DrawerApp(store: store),
);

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

/// The Liquid Glass theme of the settings it was last made for: made again only when they
/// change, so nothing rebuilds because of it otherwise.
(double, GlassQuality?)? _glassThemeOf;
late GlassThemeData _glassTheme;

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
        if (_glassThemeOf != (a.tint, a.quality)) {
          _glassThemeOf = (a.tint, a.quality);
          _glassTheme = a.glassTheme;
        }
        final glass = _glassTheme;
        return MaterialApp(
          title: 'Drawer',
          debugShowCheckedModeBanner: false,
          themeMode: a.mode.themeMode,
          theme: _light,
          darkTheme: _dark,
          color: Colors.transparent,
          builder: (context, child) => GlassLookScope(
            tint: a.tint,
            // A Material over everything gives the text style to what the glass widgets put
            // on the navigator's overlay, such as toasts, which otherwise had none (Flutter's
            // yellow-underlined fallback).
            child: GlassTheme(
              data: glass,
              child: Material(type: MaterialType.transparency, child: child),
            ),
          ),
          home: DrawerPage(store: store),
        );
      },
    );
  }
}
