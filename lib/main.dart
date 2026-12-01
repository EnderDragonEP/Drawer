import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'look.dart';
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
  runApp(DrawerApp(store: store));
}

final _themes = <int, ThemeData>{};

/// One theme per accent colour, made once.
ThemeData _theme(int accent) => _themes[accent] ??= ThemeData(
  brightness: Brightness.dark,
  colorSchemeSeed: Color(accent),
  bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Color(0xFF1E1F22)),
);

class DrawerApp extends StatelessWidget {
  const DrawerApp({super.key, required this.store});
  final DrawerStore store;

  @override
  Widget build(BuildContext context) {
    // Rebuilt when the look changes (the theme is equal otherwise, so nothing else changes).
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => LookScope(
        look: store.look,
        child: MaterialApp(
          title: 'Drawer',
          debugShowCheckedModeBanner: false,
          theme: _theme(store.look.accent),
          color: Colors.transparent,
          home: DrawerPage(store: store),
        ),
      ),
    );
  }
}
