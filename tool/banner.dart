// The banner at the top of the README, as a page of its own: Drawer's name and what it is,
// beside a slice of its App page over an abstract wallpaper. tool/make_banner.py builds this
// file as an app, runs it on a phone or an emulator, and takes its picture.
//
// It is drawn on a device because its glass is the app's own, liquid_glass_widgets': the
// chips, the round buttons, and the category bar with its lens lifted. It is the clear glass,
// which bends the wallpaper's lights under it. That glass is a shader that runs on Impeller,
// on the device's GPU.
//
// Sizes are in dp, and the page is 1280 x 480 of them. make_banner.py turns the screen on
// its side and sets it to 1.5 pixels a dp while it runs, so the picture is 1920 x 720, pixel
// for pixel.
//
// Drawer's own icon is not here: make_banner.py draws it (with make_icon.py) into the room
// kept for it beside the name.

import 'dart:async';
import 'dart:ui' as ui;

import 'package:drawer/appearance.dart';
import 'package:drawer/ui/glass.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

const pageSize = Size(1280, 480);

// What it says.
const name = 'Drawer';
const tagline = 'Your apps, sorted for you,\nin Liquid Glass.';
const about = 'An app drawer for Android that works with any launcher.';
const chips = [
  (Icons.category_outlined, 'Auto sorting'),
  (Icons.folder, 'Folders'),
  (Icons.lock_outline, 'No internet access'),
];

// The open category and its apps: a name, an icon and a colour each, the colours of Drawer's
// own icon (the drawer, sorted by colour: TILES in make_icon.py).
const category = 'Media';
const apps = [
  ('Podcasts', Icons.podcasts, Color(0xFFFF5A5F)),
  ('Camera', Icons.photo_camera, Color(0xFFFF9F43)),
  ('Gallery', Icons.landscape, Color(0xFFFFD43B)),
  ('Music', Icons.music_note, Color(0xFF51CF66)),
  ('Videos', Icons.movie, Color(0xFF20C997)),
  ('Recorder', Icons.graphic_eq, Color(0xFF339AF0)),
  ('Books', Icons.menu_book, Color(0xFF5C7CFA)),
  ('Radio', Icons.headphones, Color(0xFF9775FA)),
];

// The category bar, and which of its categories is open (Media).
const bar = [
  Icons.phone,
  Icons.public,
  Icons.play_circle_outline,
  Icons.build_outlined,
  Icons.settings_outlined,
];
const open = 2;

/// How far the lens is carried from the open category toward the next, in categories.
const _carried = 0.3;

/// Where Appearance's Liquid Glass slider is: clear glass, which bends what is behind it and
/// leaves it sharp. (In the middle, where the app begins, the glass is frosted, and over a
/// wallpaper as soft as this one its bending cannot be seen.)
const _slider = tintClear;

// Where things are on the page.
const _left = Offset(76, 92);
const _iconRoom = 108.0; // for Drawer's icon, which make_banner.py draws
const _appPage = Rect.fromLTWH(704, 58, 508, 374);
const _barHeight = 64.0;
// Room above and below the bar, for its lens, which is taller than the bar.
const _barMargin = 12.0;

/// Around the page: a colour that is nowhere on it, for make_banner.py to find its edges by.
const _surround = Color(0xFFFF00FF);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await LiquidGlassWidgets.initialize(enablePerformanceMonitor: false);
  runApp(
    // The app's own scopes for its glass (see main.dart): iOS 27's, at Best, over a picture
    // of a dark wallpaper, with the Liquid Glass slider at [_slider].
    LiquidGlassWidgets.wrap(
      brightnessResolver: glassBrightness,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: themeFor(Brightness.dark),
        builder: (context, child) => GlassLookScope(
          tint: _slider,
          level: GlassLevel.best,
          picture: true,
          wallpaperDark: true,
          child: GlassTheme(
            data: glassTheme(GlassLevel.best, picture: true),
            child: Material(type: MaterialType.transparency, child: child),
          ),
        ),
        home: const _Screen(),
      ),
    ),
  );
}

/// The page on the screen, at whole pixels, with [_surround] around it.
class _Screen extends StatelessWidget {
  const _Screen();

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    // Even numbers of dp are whole pixels at 1.5 pixels a dp, so its edges are sharp.
    double even(double v) => (v / 2).floorToDouble() * 2;
    final at = Offset(even((screen.width - pageSize.width) / 2), even((screen.height - pageSize.height) / 2));
    return ColoredBox(
      color: _surround,
      child: MediaQuery(
        // The page's own sizes, whatever the device's font size is set to.
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
        child: Stack(
          children: [
            Positioned(
              left: at.dx,
              top: at.dy,
              width: pageSize.width,
              height: pageSize.height,
              child: _Page(origin: at),
            ),
          ],
        ),
      ),
    );
  }
}

class _Page extends StatefulWidget {
  const _Page({required this.origin});

  /// Where the page is on the screen.
  final Offset origin;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  Timer? _settling;
  bool _down = false;

  @override
  void initState() {
    super.initState();
    _pressSoon();
  }

  @override
  void didUpdateWidget(_Page oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The screen was still turning, or changing its size: begin again where the page is now.
    if (widget.origin != oldWidget.origin) _pressSoon();
  }

  @override
  void dispose() {
    _settling?.cancel();
    super.dispose();
  }

  /// A finger comes down on the open category, drags the lens [_carried] of the way to the
  /// next one, and stays: the bar lifts its pill off as the lens, as it does in the app,
  /// and the icons at the lens's rim are bent by it. Once that has settled, make_banner.py
  /// is told (it reads the log) that the picture can be taken. All of it once the page has
  /// been where it is for a while.
  void _pressSoon() {
    _settling?.cancel();
    if (_down) {
      GestureBinding.instance.handlePointerEvent(const PointerCancelEvent(pointer: 1));
      _down = false;
    }
    _settling = Timer(const Duration(milliseconds: 1500), () {
      final slot = _appPage.width / bar.length;
      final from =
          widget.origin + Offset(_appPage.left + slot * (open + 0.5), _appPage.bottom - _barHeight / 2);
      final to = from + Offset(slot * _carried, 0);
      GestureBinding.instance.handlePointerEvent(PointerDownEvent(pointer: 1, position: from));
      _down = true;
      const steps = 30;
      var step = 0;
      _settling = Timer.periodic(const Duration(milliseconds: 16), (timer) {
        step++;
        final at = Offset.lerp(from, to, step / steps)!;
        GestureBinding.instance.handlePointerEvent(
          PointerMoveEvent(pointer: 1, position: at, delta: (to - from) / steps.toDouble()),
        );
        if (step < steps) return;
        timer.cancel();
        _settling = Timer(const Duration(milliseconds: 2500), () {
          // ignore: avoid_print
          print('banner: ready');
        });
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.onGlass(context);
    final look = GlassLook.of(context);
    return OverWallpaper(
      picture: true,
      child: Stack(
        children: [
          const Positioned.fill(
            child: ClipRect(
              child: RepaintBoundary(child: CustomPaint(painter: _Wallpaper())),
            ),
          ),
          // The glass on the page reads what is behind it together; the bar reads for
          // itself, as it does in the app.
          Positioned.fill(
            child: GlassBackdropGroup(
              child: Stack(
                children: [
                  Positioned(left: _left.dx, top: _left.dy, child: const _Words()),
                  Positioned(
                    left: _appPage.left,
                    top: _appPage.top,
                    width: _appPage.width,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Title(look: look),
                        const SizedBox(height: 22),
                        const _Grid(),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: _appPage.left,
            top: _appPage.bottom - _barHeight - _barMargin,
            width: _appPage.width,
            child: GlassBackdropGroup(
              child: GlassTabBar.bottom(
                tabs: [for (final icon in bar) GlassTab(icon: Icon(icon))],
                selectedIndex: open,
                onTabSelected: (_) {},
                horizontalPadding: 0,
                verticalPadding: _barMargin,
                barHeight: _barHeight,
                iconSize: 27.5,
                // As the app's bar (drawer_page.dart).
                selectedIconColor: palette.accent,
                unselectedIconColor: palette.text,
                indicatorColor: palette.pill,
                settings: look.barSettings,
                quality: look.quality,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The name, beside the room for the icon, and what Drawer is.
class _Words extends StatelessWidget {
  const _Words();

  @override
  Widget build(BuildContext context) {
    const white = Colors.white;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: _iconRoom,
          child: Row(
            children: [
              const SizedBox(width: _iconRoom + 26),
              Text(
                name,
                style: TextStyle(
                  color: white,
                  fontSize: 100,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -2,
                  height: 1,
                  shadows: [
                    Shadow(
                      color: Colors.black.withValues(alpha: 0.25),
                      offset: const Offset(0, 4),
                      blurRadius: 24,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 30),
        const Text(
          tagline,
          style: TextStyle(color: white, fontSize: 30, fontWeight: FontWeight.w500, height: 1.3),
        ),
        const SizedBox(height: 10),
        Text(about, style: TextStyle(color: white.withValues(alpha: 0.72), fontSize: 20, height: 1.4)),
        const SizedBox(height: 30),
        Row(
          children: [
            for (final (i, (icon, label)) in chips.indexed) ...[
              if (i > 0) const SizedBox(width: 12),
              Glass(
                radius: 21,
                height: 42,
                padding: const EdgeInsets.only(left: 14, right: 18),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 21, color: white.withValues(alpha: 0.9)),
                    const SizedBox(width: 8),
                    Text(
                      label,
                      style: const TextStyle(color: white, fontSize: 17, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// The category's title bar: its name, and the search and ⋯ buttons.
class _Title extends StatelessWidget {
  const _Title({required this.look});
  final GlassLook look;

  @override
  Widget build(BuildContext context) {
    Widget button(IconData icon) => GlassIconButton(
      icon: Icon(icon, size: 26, color: Colors.white),
      onPressed: () {},
      size: 58,
      // As the app's title bar buttons (RoundGlassButton), which are smaller.
      useOwnLayer: true,
      settings: look.settings(),
      quality: look.quality,
    );
    return SizedBox(
      height: 60,
      child: Row(
        children: [
          const Text(
            category,
            style: TextStyle(
              color: Colors.white,
              fontSize: 44,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 8),
            child: Icon(CupertinoIcons.chevron_down, size: 22, color: Colors.white.withValues(alpha: 0.7)),
          ),
          const Spacer(),
          button(CupertinoIcons.search),
          const SizedBox(width: 14),
          button(CupertinoIcons.ellipsis),
        ],
      ),
    );
  }
}

/// The category's apps, four to a row.
class _Grid extends StatelessWidget {
  const _Grid();

  @override
  Widget build(BuildContext context) {
    Widget app((String, IconData, Color) app) {
      final (label, icon, colour) = app;
      return Expanded(
        child: Column(
          children: [
            Container(
              width: 66,
              height: 66,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  center: const Alignment(-0.4, -0.6),
                  radius: 1.2,
                  colors: [
                    Color.lerp(colour, Colors.white, 0.22)!,
                    colour,
                    Color.lerp(colour, Colors.black, 0.18)!,
                  ],
                  stops: const [0, 0.55, 1],
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.28),
                    offset: const Offset(0, 6),
                    blurRadius: 16,
                  ),
                ],
              ),
              child: Icon(icon, size: 34, color: Colors.white),
            ),
            const SizedBox(height: 9),
            Text(
              label,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.95),
                fontSize: 16,
                height: 1.2,
                shadows: [
                  Shadow(
                    color: Colors.black.withValues(alpha: 0.4),
                    offset: const Offset(0, 1),
                    blurRadius: 6,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        for (var row = 0; row < apps.length; row += 4) ...[
          if (row > 0) const SizedBox(height: 14),
          Row(children: [for (final a in apps.skip(row).take(4)) app(a)]),
        ],
      ],
    );
  }
}

/// The wallpaper: soft fields of colour on deep blue, and out-of-focus lights over them.
/// The lights have sharp edges, as a lens draws them, and they lie where the glass is: an
/// edge that runs under glass is what shows the glass bending it.
class _Wallpaper extends CustomPainter {
  const _Wallpaper();

  // Fields: where on the page (as parts of its size), how wide and tall, and the colour,
  // which fades out by 70% of the way. The last is drawn first.
  static const _fields = [
    (0.06, 0.00, 0.55, 0.75, Color(0xFF1F7A74)),
    (0.52, 0.18, 0.45, 0.70, Color(0xFF4B2B9C)),
    (0.96, 1.05, 0.50, 0.75, Color(0xFFC26A35)),
    (0.26, 1.08, 0.45, 0.60, Color(0xFF8F3A44)),
  ];

  // Lights: the middle, how wide, the colour, and how strong.
  static const _lights = [
    // Behind the app page, and under its title bar's buttons.
    (Offset(755, 55), 230.0, Color(0xFF7A4FD6), 0.40),
    (Offset(1052, 100), 150.0, Color(0xFFD0704F), 0.50),
    (Offset(1240, 58), 124.0, Color(0xFFE0A03F), 0.46),
    // Under the category bar.
    (Offset(770, 356), 150.0, Color(0xFF2F9E8C), 0.50),
    (Offset(940, 432), 140.0, Color(0xFF9D4FD0), 0.50),
    (Offset(1190, 424), 190.0, Color(0xFFE0913F), 0.46),
    // Under the chips.
    (Offset(104, 440), 176.0, Color(0xFFB4544A), 0.46),
    (Offset(322, 424), 104.0, Color(0xFF7A4FD6), 0.48),
    (Offset(520, 452), 150.0, Color(0xFF2F9E8C), 0.40),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final page = Offset.zero & size;
    // From the top, leaning a little to the right (20° off straight down).
    const lean = Offset(0.3420, 0.9397);
    final reach = (size.width * lean.dx + size.height * lean.dy) / 2;
    canvas.drawRect(
      page,
      Paint()
        ..shader = ui.Gradient.linear(
          page.center - lean * reach,
          page.center + lean * reach,
          const [Color(0xFF10283A), Color(0xFF24145A), Color(0xFF3B1C4C)],
          const [0, 0.5, 1],
        ),
    );
    for (final (x, y, w, h, colour) in _fields.reversed) {
      canvas.save();
      canvas.translate(size.width * x, size.height * y);
      canvas.scale(size.width * w, size.height * h);
      canvas.drawCircle(
        Offset.zero,
        1,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset.zero,
            1,
            [colour, colour.withValues(alpha: 0)],
            const [0, 0.7],
          ),
      );
      canvas.restore();
    }
    for (final (middle, width, colour, strength) in _lights) {
      // A disc of light, a little stronger toward its edge.
      canvas.drawCircle(
        middle,
        width / 2,
        Paint()
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.8)
          ..shader = ui.Gradient.radial(
            middle,
            width / 2,
            [colour.withValues(alpha: strength * 0.75), colour.withValues(alpha: strength)],
            const [0.55, 1],
          ),
      );
    }
  }

  @override
  bool shouldRepaint(_Wallpaper oldDelegate) => false;
}
