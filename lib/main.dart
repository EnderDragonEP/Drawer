import 'dart:io';
import 'dart:ui';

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
  // Icons are rendered by Android at the size they are shown, in physical pixels.
  final ratio = PlatformDispatcher.instance.views.first.devicePixelRatio;
  IconCache.instance.size = (iconSize * ratio).round();

  final store = DrawerStore(file: File('${await Native.dataDir()}/drawer.json'));
  await store.load();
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
