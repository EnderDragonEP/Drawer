// The screenshots in the README, played by the app itself. tool/make_screenshots.py builds
// this file as an app of its own, runs it on a phone or an emulator, and takes a picture of
// the screen each time a scene says it is ready.
//
// It is Drawer as main() runs it (startUp and drawerRoot), set up for the pictures: a
// wallpaper painted here, the clearest glass, a folder, some apps hidden. It then plays the
// scenes below with a finger of its own: pointer events put in where Flutter takes them from
// Android, at what it finds in the widget tree. So the pictures are of the real app doing
// what a user makes it do, glass and all, and are taken again by running one script when the
// app changes.
//
// What it tells the script is a line for each picture, `shots: <scene>`, after which it
// holds still for [_hold]. A page taken from top to bottom is told piece by piece, with how
// far it is scrolled, in the screen's pixels, and how much of the screen's bottom edge is
// Android's (`shots: settings at 960 inset 63`): the script joins the pieces by that. Then
// `shots: done`, or `shots: failed` and why. `shots: type <text>` is no picture: it asks the
// script to type the text on the device's keyboard.
//
// The apps are the device's own. make_screenshots.py installs the ones named here that a
// stock emulator lacks.

import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:drawer/appearance.dart';
import 'package:drawer/l10n/l10n.dart';
import 'package:drawer/main.dart';
import 'package:drawer/native.dart';
import 'package:drawer/store.dart';
import 'package:drawer/ui/settings_page.dart';
import 'package:drawer/ui/sheets.dart' show SearchField;
import 'package:drawer/ui/side_bar.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';

// ---- What the pictures show ----

/// Apps that are not in the pictures: Drawer itself (this is another app, so the one on the
/// device is listed), another launcher, the SIM's menu, and Chrome, which Brave stands in
/// for. They are hidden, as a user hides an app.
const hidden = {'dev.ender.drawer', 'ginlemon.flowerfree', 'com.android.stk', 'com.android.chrome'};

/// A folder, in [folderIn], of the apps of these packages.
const folderName = 'Google';
const folderIn = 'utility';
const folderOf = [
  'com.google.android.calendar',
  'com.google.android.apps.docs',
  'com.google.android.documentsui',
  'com.google.android.apps.maps',
];

/// The lens is dragged to this category, from the one before it in the bar. The folder and
/// the app with the popup are in it.
const lensTo = 'utility';

/// The app whose long-press popup is shown: one the user installed, so it has Uninstall.
const popupOf = 'org.fossify.notes';

/// What is typed into search: letters that find a few apps, at the start of a name, in its
/// middle and at the start of a second word.
const searchFor = 'ma';

/// The index letter the strip is held on, and the category at which the strip is pulled out
/// of the bar. The strip is around where the finger was then: from this high in the bar, the
/// letter's bubble is clear of the page's title and its buttons.
const letter = 'C';
const stripFrom = 'internet';

/// How long a scene holds still after it is told, for its picture to be taken.
const _hold = Duration(milliseconds: 2500);

Future<void> main() async {
  final store = await startUp();
  // A first start would ask for a picture of the wallpaper, over the page.
  store.wallpaperAsked();
  runApp(drawerRoot(store));
  try {
    await _Scenes(store).play();
    _say('done');
  } catch (e, stack) {
    debugPrintStack(stackTrace: stack);
    _say('failed ${'$e'.replaceAll('\n', ' ')}');
  }
}

// ignore: avoid_print
void _say(String what) => print('shots: $what');

class _Scenes {
  _Scenes(this.store);
  final DrawerStore store;

  ui.FlutterView get view => WidgetsBinding.instance.platformDispatcher.views.first;
  Size get screen => view.physicalSize / view.devicePixelRatio;

  /// Somewhere nothing is: touched, it closes what is open over the page.
  Offset get away => Offset(screen.width / 2, 90);

  Future<void> play() async {
    await setUp();
    await lens();
    await folder();
    await popup();
    await search();
    await index();
    await menu();
    await settings();
    await appearance();
  }

  Future<void> setUp() async {
    // Android's list of apps, which the App page asks for as it starts.
    await _until(() => store.apps.isNotEmpty, 'the apps');
    await _still(600);
    for (final app in store.apps.values.toList()) {
      if (hidden.contains(app.package)) store.hide(app.component);
    }
    final inFolder = [
      for (final package in folderOf)
        store.apps.values.where((a) => a.package == package).firstOrNull?.component,
    ].nonNulls.toList();
    if (inFolder.isNotEmpty && store.category(folderIn) != null) {
      store.createFolder(folderIn, name: folderName, apps: inFolder);
    }
    store.setBarPosition(BarPosition.bottom);
    // The clearest glass, which shows the most of what it bends, and glass folders (off unless
    // turned on), which the pictures show off.
    store.setAppearance(
      store.appearance
          .copyWith(tint: tintClear, glassFolders: true)
          .withWallpaper(await _wallpaper(view), null, null),
    );
    // Every icon, which the App page loads in the background.
    await _until(
      () => store.visibleApps.every((a) => IconCache.instance.peek(a.component) != null),
      'the icons',
      orGoOn: true,
    );
    await _still(1500);
  }

  /// A finger drags the bar's lens from one category toward the next, far enough that the
  /// next one has opened, and holds it there, lifted.
  Future<void> lens() async {
    final to = store.categories.indexWhere((c) => c.id == lensTo);
    if (to < 1) throw StateError('no category before $lensTo to drag the lens from');
    final from = store.categories[to - 1].id;
    await _tap(_slot(from).center);
    await _still();
    final start = _slot(from).center, end = _slot(lensTo).center;
    final finger = _Finger(start);
    await _wait(150);
    await finger.moveTo(Offset.lerp(start, end, 0.58)!, steps: 30);
    await _still(1500);
    await _shot('lens');
    await finger.moveTo(end, steps: 10);
    finger.up();
    await _still(1200);
  }

  Future<void> folder() async {
    await _tap(_rect(_text(folderName)).center);
    await _still(1000);
    await _shot('folder');
    await _tap(away);
    await _still(800);
  }

  /// A long press, let go of without moving: the popup stays.
  Future<void> popup() async {
    final app =
        store.apps.values.where((a) => a.package == popupOf).firstOrNull ??
        store.items(lensTo).whereType<AppItem>().first.app;
    final finger = _Finger(_rect(_text(app.label)).center);
    await _wait(800);
    finger.up();
    // Its version comes in a moment later.
    await _still(1400);
    await _shot('popup');
    await _tap(away);
    await _still(800);
  }

  /// Search, with [searchFor] typed: what it finds right above the field, and the field right
  /// above the keyboard.
  Future<void> search() async {
    await _tap(_rect(_icon(CupertinoIcons.search)).center);
    await _until(() => view.viewInsets.bottom > 0, 'the keyboard');
    await _still(800);
    // Typed on the keyboard, by the script (`shots: type`): the keyboard then shows what it
    // suggests for the word, as it does for a user, and not what was last copied.
    final field = _find((w) => w is SearchField, 'the search field');
    _say('type $searchFor');
    await _until(() => (field.widget as SearchField).controller.text == searchFor, 'the typing');
    await _still(1200);
    await _shot('search');
    // Out of search, as its Cancel button does, and the keyboard gone.
    (field.widget as SearchField).onCancel!();
    await _until(() => view.viewInsets.bottom == 0, 'the keyboard to go');
    await _still(1000);
  }

  /// With the bar at the right: a finger pulls the lens out of the bar toward the icons,
  /// where it draws out into the index strip, slides along that to [letter], and holds.
  Future<void> index() async {
    store.setBarPosition(BarPosition.right);
    await _still(1400);
    final from = store.category(stripFrom) == null ? lensTo : stripFrom;
    await _tap(_slot(from).center);
    await _still();
    final on = _slot(from).center;
    final finger = _Finger(on);
    await _wait(80);
    await finger.moveTo(on - const Offset(72, 0), steps: 12);
    await _still(700);
    final row = _rect(
      _find(
        (w) => w is Text && w.data == letter,
        'the letter $letter on the strip',
        where: (e) => _under(e, (w) => w.key == const ValueKey('letters')),
      ),
    );
    await finger.moveTo(Offset(finger.at.dx, row.center.dy), steps: 16);
    await _still(1500);
    await _shot('index');
    finger.up();
    await _still(1000);
    // Out of the letter's apps, the bar back along the bottom, and the page that was open.
    await _tap(_rect(_icon(CupertinoIcons.xmark)).center);
    await _still(800);
    store.setBarPosition(BarPosition.bottom);
    await _still(1200);
    await _tap(_slot(lensTo).center);
    await _still();
  }

  Future<void> menu() async {
    await _tap(_rect(_icon(CupertinoIcons.ellipsis)).center);
    await _still(1200);
    await _shot('menu');
  }

  /// From the menu, which is open.
  Future<void> settings() async {
    await _tap(_rect(_text(tr.settings)).center);
    await _still(1500);
    await _whole('settings');
  }

  /// From Settings, which is open.
  Future<void> appearance() async {
    await _tap(_rect(_text(tr.appearance)).center);
    await _still(1500);
    await _whole('appearance');
  }

  /// The Settings page on top, from top to bottom: told at each place it is scrolled to, a
  /// whole number of the screen's pixels each, so the pictures join without a seam.
  Future<void> _whole(String scene) async {
    final position = _scrolling();
    final ratio = view.devicePixelRatio;
    final inset = view.padding.bottom.round();
    final step = (view.physicalSize.height * 0.4).floor();
    // To its end first: how long a list is, is only known once it was laid out to there.
    for (var i = 0; i < 20; i++) {
      final end = position.maxScrollExtent;
      position.jumpTo(end);
      await _wait(120);
      if (position.maxScrollExtent == end) break;
    }
    final end = (position.maxScrollExtent * ratio).floor();
    position.jumpTo(0);
    await _still(700);
    for (var at = 0; ; at = min(at + step, end)) {
      position.jumpTo(at / ratio);
      await _still(600);
      await _shot('$scene at $at inset $inset');
      if (at >= end) break;
    }
    position.jumpTo(0);
    await _still(500);
  }

  /// The place over [category] in the bar (along the bottom or at a side).
  Rect _slot(String category) => _rect(
    _find((w) => w is CategorySlot && w.category.id == category, 'the category $category in the bar'),
  );

  /// What scrolls the Settings page that is on top.
  ScrollPosition _scrolling() {
    final page = _find((w) => w is SettingsScaffold, 'a Settings page');
    ScrollPosition? found;
    void visit(Element e) {
      if (found != null) return;
      if (e is StatefulElement && e.state is ScrollableState) {
        final position = (e.state as ScrollableState).position;
        if (position.axis == Axis.vertical) {
          found = position;
          return;
        }
      }
      e.visitChildren(visit);
    }

    page.visitChildren(visit);
    return found ?? (throw StateError('nothing scrolls the Settings page'));
  }
}

// ---- Finding things on screen ----

/// What is on screen that [test] is true of: the last of them, which is over the others (a
/// page or a sheet is built after what it covers).
Element _find(bool Function(Widget) test, String what, {bool Function(Element)? where}) {
  Element? found;
  void visit(Element e) {
    if (test(e.widget) && (where == null || where(e))) found = e;
    e.visitChildren(visit);
  }

  WidgetsBinding.instance.rootElement!.visitChildren(visit);
  return found ?? (throw StateError('$what is not on screen'));
}

Element _text(String text) => _find((w) => w is Text && w.data == text, '"$text"');
Element _icon(IconData icon) => _find((w) => w is Icon && w.icon == icon, 'the icon $icon');

bool _under(Element e, bool Function(Widget) test) {
  var under = false;
  e.visitAncestorElements((a) {
    under = test(a.widget);
    return !under;
  });
  return under;
}

Rect _rect(Element e) {
  final box = e.renderObject;
  if (box is! RenderBox || !box.hasSize) throw StateError('${e.widget} is not laid out');
  return box.localToGlobal(Offset.zero) & box.size;
}

// ---- Touching them ----

final _clock = Stopwatch()..start();
var _fingers = 0;

/// A finger on the screen, from when it comes down ([at]) to [up].
class _Finger {
  _Finger(this.at) : _id = ++_fingers {
    _send(PointerDownEvent(pointer: _id, position: at, timeStamp: _clock.elapsed));
  }

  final int _id;
  Offset at;

  static void _send(PointerEvent event) => GestureBinding.instance.handlePointerEvent(event);

  /// Slides to [to], a step a frame.
  Future<void> moveTo(Offset to, {required int steps}) async {
    final from = at;
    for (var i = 1; i <= steps; i++) {
      final next = Offset.lerp(from, to, i / steps)!;
      _send(PointerMoveEvent(pointer: _id, position: next, delta: next - at, timeStamp: _clock.elapsed));
      at = next;
      await _wait(16);
    }
  }

  void up() => _send(PointerUpEvent(pointer: _id, position: at, timeStamp: _clock.elapsed));
}

Future<void> _tap(Offset at) async {
  final finger = _Finger(at);
  await _wait(60);
  finger.up();
}

// ---- Waiting ----

Future<void> _wait(int milliseconds) => Future<void>.delayed(Duration(milliseconds: milliseconds));

/// Waits [milliseconds], and then for what moves to come to rest (not for ever: some glass
/// keeps drawing).
Future<void> _still([int milliseconds = 900]) async {
  await _wait(milliseconds);
  for (var i = 0; i < 20 && SchedulerBinding.instance.hasScheduledFrame; i++) {
    await _wait(100);
  }
  await SchedulerBinding.instance.endOfFrame;
}

/// Tells the script that [scene] is on screen, and holds still while it takes the picture.
Future<void> _shot(String scene) async {
  _say(scene);
  await Future<void>.delayed(_hold);
}

Future<void> _until(bool Function() there, String what, {bool orGoOn = false}) async {
  for (var i = 0; i < 150; i++) {
    if (there()) return;
    await _wait(100);
  }
  if (!orGoOn) throw StateError('$what did not come');
}

// ---- The wallpaper ----

/// Paints the wallpaper of the pictures, as big as the screen, and returns the file it is in:
/// soft fields of colour, teal at the top left, purple at the right, red at the left and warm
/// at the bottom, with out-of-focus lights over them for the glass to bend. It is given to
/// Drawer as the picture of the wallpaper (Appearance › Wallpaper), so the real one does not
/// show. It is brighter here than in the pictures: Drawer dims the wallpaper in the dark
/// appearance.
Future<String> _wallpaper(ui.FlutterView view) async {
  final size = view.physicalSize;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  // Drawn for a screen of 1080 x 2400.
  canvas.save();
  canvas.scale(size.width / 1080, size.height / 2400);
  const page = Rect.fromLTWH(0, 0, 1080, 2400);
  canvas.drawRect(
    page,
    Paint()
      ..shader = ui.Gradient.linear(page.topCenter, page.bottomCenter, const [
        Color(0xFF101D43),
        Color(0xFF763D5B),
      ]),
  );
  // Fields: the middle, how far they reach across and down, the colour, and how strong.
  const fields = [
    (Offset(160, 380), 700.0, 640.0, Color(0xFF29C7BF), 0.82),
    (Offset(990, 900), 800.0, 710.0, Color(0xFF6B3BD8), 0.93),
    (Offset(570, 1300), 445.0, 450.0, Color(0xFF486AEC), 0.64),
    (Offset(185, 1700), 610.0, 700.0, Color(0xFFFF6258), 0.77),
    (Offset(785, 2480), 820.0, 910.0, Color(0xFFFFB938), 1.00),
    (Offset(-230, 2470), 1370.0, 530.0, Color(0xFF3B1E50), 1.00),
  ];
  // Strongest in the middle, fading out to the edge: (1 - r²)^1.6.
  const stops = [0.0, 0.2, 0.4, 0.6, 0.8, 0.9, 1.0];
  for (final (middle, across, down, colour, strength) in fields) {
    canvas.save();
    canvas.translate(middle.dx, middle.dy);
    canvas.scale(across, down);
    canvas.drawCircle(
      Offset.zero,
      1,
      Paint()
        ..shader = ui.Gradient.radial(Offset.zero, 1, [
          for (final r in stops) colour.withValues(alpha: strength * pow(1 - r * r, 1.6)),
        ], stops),
    );
    canvas.restore();
  }
  // Lights: the middle, the radius, the colour, and how strong.
  const lights = [
    (Offset(758, 520), 148.0, Color(0xFFD97A7B), 0.95),
    (Offset(303, 1083), 120.0, Color(0xFF59BCB9), 0.93),
    (Offset(843, 1598), 165.0, Color(0xFF9B62D6), 0.93),
    (Offset(423, 2043), 144.0, Color(0xFFEAB167), 0.93),
  ];
  for (final (middle, radius, colour, strength) in lights) {
    canvas.drawCircle(
      middle,
      radius,
      Paint()
        ..color = colour.withValues(alpha: strength)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16),
    );
  }
  canvas.restore();
  final image = await recorder.endRecording().toImage(size.width.round(), size.height.round());
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  final file = File('${await Native.dataDir()}/screenshots_wallpaper.png');
  await file.writeAsBytes(png!.buffer.asUint8List());
  return file.path;
}
