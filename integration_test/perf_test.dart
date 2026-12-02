// Times the App page's frames on a phone or emulator, in profile mode:
//
//   flutter drive --profile --driver=test_driver/perf_driver.dart \
//     --target=integration_test/perf_test.dart
//
// Each scenario is run without a picture of the wallpaper (the real wallpaper shows through
// the window) and with one (the glass bends a picture drawn behind it). The driver writes
// Flutter's timeline summary for each to build/<scenario>.timeline_summary.json, and
// `dart run tool/perf_report.dart` prints them side by side.
//
// Add --dart-define=PERF_GLASS=balanced (or best, fast) to time that glass quality instead of
// the one in Settings.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drawer/appearance.dart';
import 'package:drawer/main.dart';
import 'package:drawer/native.dart';
import 'package:drawer/ui/sheets.dart';
import 'package:drawer/ui/tiles.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // Frames come when the engine asks for them, as in the app, rather than when the test pumps.
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('App page frame times', (tester) async {
    final store = await startUp();
    // A first start would ask for a picture of the wallpaper, over the page that is timed.
    store.wallpaperAsked();
    final saved = store.appearance;
    final level = GlassLevel.values.asNameMap()[const String.fromEnvironment('PERF_GLASS')];
    final timed = level == null ? saved : saved.copyWith(level: level);
    await tester.pumpWidget(drawerRoot(store));
    await _settle(tester);

    try {
      store.setAppearance(timed.withoutWallpaper());
      await _settle(tester);
      await _scenarios(binding, tester, 'no_picture');

      store.setAppearance(timed.withWallpaper(await _testWallpaper(), null, null));
      await _settle(tester);
      await _scenarios(binding, tester, 'picture');
    } finally {
      store.setAppearance(saved);
      await _settle(tester);
    }
  });
}

Future<void> _scenarios(
  IntegrationTestWidgetsFlutterBinding binding,
  WidgetTester tester,
  String look,
) async {
  final size = tester.view.physicalSize / tester.view.devicePixelRatio;
  final middle = Offset(size.width / 2, size.height / 2);
  // --dart-define=PERF_ONLY=sheet (say) times that one alone.
  const only = String.fromEnvironment('PERF_ONLY');
  Future<void> timed(String name, Future<void> Function() action) async {
    if (only.isEmpty || only == name) await binding.traceAction(action, reportKey: '${look}_$name');
  }

  // Swiping between categories: the pages slide, and the glass over them is drawn every frame.
  await timed('swipe', () async {
    for (var i = 0; i < 6; i++) {
      await tester.flingFrom(middle, Offset(i.isEven ? -300 : 300, 0), 1500);
      await _settle(tester);
    }
  });

  // The quick menu: glass that grows out of the title, then closes.
  await timed('menu', () async {
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byType(QuickMenu).hitTestable().first);
      await _settle(tester);
      await tester.tapAt(Offset(size.width / 2, 60));
      await _settle(tester);
    }
  });

  // The ⋯ menu: a glass sheet that comes up from the bottom, then is tapped away.
  await timed('sheet', () async {
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byIcon(CupertinoIcons.ellipsis).hitTestable().first);
      await _settle(tester);
      await tester.tapAt(Offset(size.width / 2, 60));
      await _settle(tester);
    }
  });

  // Pulling the drawer down, not far enough to close it: it follows the finger, then springs
  // back.
  await timed('pull', () async {
    for (var i = 0; i < 3; i++) {
      await tester.timedDragFrom(
        Offset(size.width / 2, 120),
        const Offset(0, 80),
        const Duration(milliseconds: 600),
      );
      await _settle(tester);
    }
  });

  // An icon's long press popup.
  await timed('popup', () async {
    for (var i = 0; i < 3; i++) {
      await tester.longPress(find.byType(AppIcon).hitTestable().first);
      await _settle(tester);
      await tester.tapAt(Offset(size.width / 2, 60));
      await _settle(tester);
    }
  });
}

/// Waits for animations to end. Some glass keeps a ticker, so pumpAndSettle may not return.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 50));
    if (!tester.binding.hasScheduledFrame) break;
  }
  await tester.pump(const Duration(milliseconds: 200));
}

/// A colourful picture as big as the screen, standing in for a captured wallpaper.
Future<String> _testWallpaper() async {
  final view = WidgetsBinding.instance.platformDispatcher.views.first;
  final w = view.physicalSize.width, h = view.physicalSize.height;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, w, h),
    Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(w, h),
        const [Color(0xFF1E3C72), Color(0xFF8E2DE2), Color(0xFFFF6A00)],
        const [0, 0.5, 1],
      ),
  );
  for (var i = 0; i < 12; i++) {
    canvas.drawCircle(
      Offset(w * ((i * 37) % 100) / 100, h * ((i * 53) % 100) / 100),
      w * 0.12,
      Paint()..color = Color.fromARGB(150, (i * 70) % 256, (i * 130) % 256, (i * 200) % 256),
    );
  }
  final image = await recorder.endRecording().toImage(w.round(), h.round());
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  final file = File('${await Native.dataDir()}/perf_wallpaper.png');
  await file.writeAsBytes(png!.buffer.asUint8List());
  return file.path;
}
