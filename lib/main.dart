import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'appearance.dart';
import 'native.dart';
import 'store.dart';
import 'ui/drawer_page.dart';
import 'ui/glass.dart';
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
  // The glass's shader, before the first frame.
  await loadGlass();
  return store;
}

/// The app.
Widget drawerRoot(DrawerStore store) => DrawerApp(store: store);

class DrawerApp extends StatelessWidget {
  const DrawerApp({super.key, required this.store});
  final DrawerStore store;

  @override
  Widget build(BuildContext context) {
    // Rebuilt when the store changes.
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final a = store.appearance;
        return MaterialApp(
          title: 'Drawer',
          debugShowCheckedModeBanner: false,
          themeMode: a.mode.themeMode,
          theme: lightTheme,
          darkTheme: darkTheme,
          color: Colors.transparent,
          builder: (context, child) => GlassLookScope(
            tint: a.tint,
            level: a.level,
            // How dark the wallpaper is, for glass anywhere in the app (popups, sheets) to be
            // light or dark as it needs; the App page's own glass looks behind itself.
            wallpaperDark: store.darkWallpaper(Theme.of(context).brightness),
            // A Material over everything gives the text style to what is put straight on the
            // navigator's overlay, such as toasts, which otherwise has none (Flutter's
            // yellow-underlined fallback).
            child: Material(type: MaterialType.transparency, child: child),
          ),
          home: DrawerPage(store: store),
        );
      },
    );
  }
}
