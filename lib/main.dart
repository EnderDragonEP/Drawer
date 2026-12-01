import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

class DrawerApp extends StatelessWidget {
  const DrawerApp({super.key, required this.store});
  final DrawerStore store;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Drawer',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorSchemeSeed: const Color(0xFF7FA7FF),
        bottomSheetTheme: const BottomSheetThemeData(backgroundColor: Color(0xFF1E1F22)),
      ),
      color: Colors.transparent,
      home: DrawerPage(store: store),
    );
  }
}
