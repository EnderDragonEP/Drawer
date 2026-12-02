import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../categories.dart';
import '../native.dart';
import '../appearance.dart';
import '../store.dart';
import 'glass.dart';
import 'index_pull.dart';
import 'settings_page.dart';
import 'sheets.dart';
import 'tiles.dart';

/// The App page: category title, search and menu on top; the current category's icons;
/// the category bar on the side. Swipe sideways to change category.
class DrawerPage extends StatefulWidget {
  const DrawerPage({super.key, required this.store});
  final DrawerStore store;

  @override
  State<DrawerPage> createState() => _DrawerPageState();
}

/// The picture of the wallpaper (blurred, with Blur), dimmed in dark appearance: behind the
/// App page, which the glass bends, and by itself while the drawer is away for an app it
/// opened. [appearance] has a picture.
class WallpaperBackdrop extends StatelessWidget {
  const WallpaperBackdrop({super.key, required this.appearance, required this.brightness});
  final Appearance appearance;
  final Brightness brightness;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Image.file(
        File(appearance.background!),
        fit: BoxFit.cover,
        gaplessPlayback: true,
        filterQuality: FilterQuality.medium,
      ),
      ColoredBox(color: appearance.pictureOverlay(brightness)),
    ],
  );
}

class _DrawerPageState extends State<DrawerPage> with TickerProviderStateMixin, WidgetsBindingObserver {
  DrawerStore get store => widget.store;

  PageController? _pages;

  /// The open category. Changing it rebuilds only what shows it (the category bar, a title
  /// bar at the top), not the pages: a swipe changes it half way, and rebuilding both pages'
  /// grids then made the swipe stutter.
  final _open = ValueNotifier<String?>(null);
  String? get _current => _open.value;
  set _current(String? id) => _open.value = id;

  bool _searching = false;

  /// The index letter whose apps are shown, while searching by index.
  String? _letter;
  final _query = TextEditingController();
  StreamSubscription<String?>? _changes;
  Timer? _reload;

  // ---- Opening ----

  /// The drawer opening, from 0 to 1: the page fades in over the wallpaper, its icons come up
  /// into place, growing a little, and the category bar slides in from its edge. Android (or
  /// the launcher) animates the window itself; this is what is in it, which the window,
  /// see-through over the wallpaper, leaves to the app.
  ///
  /// It opens so when it starts, and when it is back after it left by itself: for an app it
  /// opened, or closed by a pull or with Back. Not when it is back from elsewhere (after
  /// Home, say):
  /// Android keeps a snapshot of an app left behind, and shows that first when the app is
  /// back, until the app has drawn. That snapshot has the drawer open in it, and opening
  /// under it would show the drawer open, gone, then opening. When it leaves by itself the
  /// drawer first takes itself off screen ([_leave]), so the snapshot is without it; and it
  /// opens once its own first frame is on screen ([_onShown]), not under the snapshot.
  late final AnimationController _enter =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 520))
        ..addStatusListener((status) {
          if (status != AnimationStatus.completed || !mounted) return;
          // The page has its own picture of the wallpaper again.
          store.backdrop.value = false;
          // What looks where it is on the wallpaper (WallpaperRegion) looked while it was still
          // on its way: build it again, so that it looks from where it has come to rest.
          setState(() {});
        });

  /// The start: opens once the picture of the wallpaper is there to fade in with the rest,
  /// or after a moment without it.
  void _openWhenReady() {
    final picture = store.appearance.background;
    if (picture == null) return _play(_enter);
    void open() {
      if (_ready == null || !mounted) return;
      _ready?.cancel();
      _ready = null;
      _play(_enter);
    }

    _ready = Timer(const Duration(milliseconds: 300), open);
    precacheImage(FileImage(File(picture)), context, onError: (_, _) {}).then((_) => open());
  }

  Timer? _ready;

  /// Takes the drawer off screen before it opens an app or closes, and waits for the frame
  /// without it. If nothing then covers the drawer (the app opened beside it, in a split
  /// screen), the drawer comes back by itself.
  ///
  /// For an app the picture of the wallpaper stays ([picture]), as if the drawer had left
  /// the wallpaper behind: Android's snapshot is then that picture, and the drawer opens
  /// again over it ([_comeBack]), with no change of what is behind. Closed by a pull, the
  /// picture has faded away with the rest already.
  Future<void> _leave({bool picture = true}) async {
    store.away.value = true;
    store.backdrop.value = picture;
    _covered = false;
    _enter.value = 0;
    _stay?.cancel();
    _stay = Timer(const Duration(milliseconds: 800), _comeBack);
    await WidgetsBinding.instance.endOfFrame;
  }

  /// Flutter's first frame on a new surface is on screen (see [Native.onShown]): back from
  /// where it left for, the drawer opens.
  void _onShown() {
    if (store.away.value && _covered) _comeBack();
  }

  /// Back from where it left for (or the app did not open): the drawer opens again.
  void _comeBack() {
    _stay?.cancel();
    _stay = null;
    if (!store.away.value) return;
    store.away.value = false;
    // In place again, should it be back without having been in the background.
    _settle.stop();
    _pull.value = 0;
    _closing = false;
    // Over the picture of the wallpaper, there from the first frame: as Android swaps its
    // snapshot for the drawer, the real wallpaper is gone for a few frames, and what is
    // see-through then shows black.
    store.backdrop.value = true;
    _play(_enter);
  }

  /// Whether the drawer is closing: the page then fades away altogether.
  bool _closing = false;

  /// Brings the drawer back when the app it opened does not cover it.
  Timer? _stay;

  /// Whether the drawer has been out of sight since it left for an app.
  bool _covered = false;

  /// A screen of the App page opening, from 0 to 1: search, the apps under an index letter,
  /// and the categories again after either. It comes up into place.
  late final AnimationController _swap = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 260),
    value: 1,
  );

  /// Plays [animation] from its start, or skips to its end when Android is set to remove
  /// animations.
  void _play(AnimationController animation) {
    if (WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations) {
      animation.value = 1;
    } else {
      animation.forward(from: 0);
    }
  }

  /// [child], [from] away and scaled by [scale] at the start of [animation], and in its place
  /// at the end; it sets off [after] that much of the animation (0 to 1). Glass may be in
  /// [child], so it is moved, not faded: faded by itself, glass loses sight of what is behind
  /// it.
  Widget _arriving(
    Animation<double> animation,
    Widget child, {
    required Offset from,
    double scale = 1,
    double after = 0,
  }) {
    final curve = Interval(after, 1, curve: Curves.easeOutCubic);
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final left = 1 - curve.transform(animation.value);
        return Transform.translate(
          offset: from * left,
          child: Transform.scale(scale: 1 - (1 - scale) * left, child: child),
        );
      },
    );
  }

  // ---- Gesture support: pull the drawer down to close it ----

  /// How far the drawer is pulled down, in logical pixels; it follows the finger.
  final _pull = ValueNotifier<double>(0);

  /// Animates [_pull] back up, or down and out, when the finger lifts.
  late final AnimationController _settle =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 200))..addListener(
        () => _pull.value =
            _settleFrom + (_settleTo - _settleFrom) * Curves.easeOutCubic.transform(_settle.value),
      );
  double _settleFrom = 0, _settleTo = 0;

  /// Past this, letting go closes the drawer.
  static const _closeAt = 100.0;

  bool get _gestures => store.gestures && !_searching;

  void _drag(double dy) {
    if (!_gestures) return;
    if (_settle.isAnimating) _settle.stop();
    final was = _pull.value;
    _pull.value = max(0, was + dy);
    if (was < _closeAt && _pull.value >= _closeAt) HapticFeedback.lightImpact();
  }

  void _release(double velocity) {
    final pull = _pull.value;
    if (pull <= 0) return;
    if (pull >= _closeAt || (velocity > 800 && pull > 16)) {
      _close();
    } else {
      _animatePull(0);
    }
  }

  /// Closes the drawer, after a pull or with Back: it goes down and fades away, and once it
  /// is gone from the screen Android puts it in the background (see `popSystemNavigator` in
  /// MainActivity.kt), from where it opens again.
  void _close() {
    if (_closing) return;
    _closing = true;
    _animatePull(MediaQuery.sizeOf(context).height).then((_) async {
      await _leave(picture: false);
      SystemNavigator.pop();
    });
  }

  TickerFuture _animatePull(double to) {
    _settleFrom = _pull.value;
    _settleTo = to;
    return _settle.forward(from: 0);
  }

  /// Overscrolling a grid at its top pulls the drawer; scrolling back up undoes it.
  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis == Axis.horizontal) return false;
    if (!_gestures) return false;
    if (n is OverscrollNotification && n.dragDetails != null) {
      if (n.overscroll < 0 || _pull.value > 0) _drag(-n.overscroll);
    } else if (n is ScrollUpdateNotification && n.dragDetails != null && _pull.value > 0) {
      final delta = n.scrollDelta ?? 0;
      if (delta > 0) _drag(-delta);
    } else if (n is ScrollEndNotification) {
      _release(n.dragDetails?.primaryVelocity ?? 0);
    }
    return false;
  }

  // Once the drawer is in the background, put it back in place for next time. Having left by
  // itself, it opens again once its first frame is back on screen ([_onShown]; or a moment
  // after it is back, should that never be told), or when it is back in front without
  // having been covered at all.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final away = store.away.value;
    if (state == AppLifecycleState.hidden || state == AppLifecycleState.paused) {
      _settle.stop();
      _pull.value = 0;
      _closing = false;
      if (away) {
        _covered = true;
        _stay?.cancel();
      }
    } else if (state == AppLifecycleState.inactive) {
      if (away && _covered) {
        _stay?.cancel();
        _stay = Timer(const Duration(milliseconds: 700), _comeBack);
      } else if (away) {
        // The app is opening over the drawer: give it longer to cover it.
        _stay?.cancel();
        _stay = Timer(const Duration(milliseconds: 2500), _comeBack);
      }
    } else if (state == AppLifecycleState.resumed) {
      // The app never covered the drawer (one that does not fill the screen).
      if (away && !_covered) _comeBack();
      store.refreshAccent();
      _checkWallpaper();
    }
  }

  /// The wallpaper already asked about, so each change is asked about once.
  int? _askedWallpaper;
  bool _checkingWallpaper = false;

  /// When the wallpaper changed since its picture was taken, offers to capture the new one.
  Future<void> _checkWallpaper() async {
    final a = store.appearance;
    if (_checkingWallpaper || capturingWallpaper || !a.askOnWallpaperChange) return;
    if (a.wallpaper == null || a.wallpaperId == null) return;
    _checkingWallpaper = true;
    try {
      final id = await Native.wallpaperId().catchError((Object _) => null);
      if (id == null || id == store.appearance.wallpaperId || id == _askedWallpaper) return;
      if (!mounted || capturingWallpaper) return;
      _askedWallpaper = id;
      await offerWallpaperCapture(context, store);
    } finally {
      _checkingWallpaper = false;
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    store.addListener(_onStore);
    IconCache.instance.onColor = store.iconColor;
    Native.onShown = _onShown;
    store.beforeLaunch = _leave;
    store.launchFailed = _comeBack;
    // Apps from last time are already in the store: show them now, refresh behind.
    _sync();
    _loadApps();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _openWhenReady();
      // A crash since last time: show what happened, to copy and send on.
      final crash = await Native.lastCrash().catchError((Object _) => null);
      if (crash != null && mounted) await showLastCrash(context, crash);
      _checkWallpaper();
    });
    _changes = Native.packageChanges.listen((package) {
      if (package != null) {
        IconCache.instance.forget(package);
        forgetAppVersions(package);
      }
      // Installing sends several broadcasts in a row; reload once.
      _reload?.cancel();
      _reload = Timer(const Duration(milliseconds: 500), _loadApps);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ready?.cancel();
    _stay?.cancel();
    Native.onShown = null;
    if (store.beforeLaunch == _leave) store.beforeLaunch = null;
    if (store.launchFailed == _comeBack) store.launchFailed = null;
    store.away.value = false;
    store.backdrop.value = false;
    _settle.dispose();
    _enter.dispose();
    _swap.dispose();
    _pull.dispose();
    _open.dispose();
    store.removeListener(_onStore);
    _changes?.cancel();
    _reload?.cancel();
    _pages?.dispose();
    _query.dispose();
    super.dispose();
  }

  Future<void> _loadApps() async {
    try {
      final apps = await Native.getApps();
      store.setApps(apps);
      store.cacheApps(apps);
      // Every icon, in the background (Android keeps them on disk): categories then open
      // with their icons, and colour sorting knows every colour.
      for (final a in apps) {
        IconCache.instance.load(a.component);
      }
    } catch (e) {
      debugPrint('Could not list apps: $e');
    }
    if (store.justSorted && mounted) {
      store.justSorted = false;
      toast(context, 'Done! Your apps are now sorted into categories.');
    }
  }

  int _indexOf(String? id) {
    final i = store.categories.indexWhere((c) => c.id == id);
    return i < 0 ? 0 : i;
  }

  void _onStore() => setState(_sync);

  /// Without a picture of the wallpaper, Android draws the real one behind the App page,
  /// toned down for light or dark: tell it when that changes.
  int? _sentWindowColor;
  void _sendWindowColor(Brightness brightness) {
    final color = store.appearance.windowColor(brightness);
    if (color == _sentWindowColor) return;
    _sentWindowColor = color;
    Native.setWindowLook(color).catchError((Object e) => debugPrint('$e'));
  }

  /// Keeps the same category on screen when categories are added, removed or reordered.
  void _sync() {
    final cats = store.categories;
    if (cats.isEmpty) return;
    if (store.category(_current ?? '') == null) {
      _current = store.category(store.lastCategory ?? '') != null ? store.lastCategory : cats.first.id;
    }
    final pages = _pages;
    if (pages == null) {
      _pages = PageController(initialPage: _indexOf(_current));
    } else if (pages.hasClients) {
      final want = _indexOf(_current);
      if (pages.page?.round() != want) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (pages.hasClients) pages.jumpToPage(want);
        });
      }
    }
  }

  /// Whether the pager is being put next to the category to open (see [_openCategory]).
  bool _nearing = false;

  void _openCategory(String id) {
    _closeLetter();
    final pages = _pages;
    if (pages == null || !pages.hasClients) return;
    final to = _indexOf(id);
    final from = pages.page?.round() ?? to;
    // Its page slides in, from the side it is on. From further away than the next page, the
    // slide starts at the page before it: sliding past all those between would build each.
    if ((to - from).abs() > 1) {
      _nearing = true;
      pages.jumpToPage(to > from ? to - 1 : to + 1);
      _nearing = false;
    }
    if (to != from) {
      pages.animateToPage(to, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);
    }
    _setCurrent(id);
  }

  void _setCurrent(String id) {
    if (_current == id) return;
    _current = id;
    store.setLastCategory(id);
  }

  /// The category open when a finger came down on the lane of the bar (see [IndexPull]).
  String? _touched;

  /// Shows a category at once, with no slide.
  void _showCategory(String id) {
    final pages = _pages;
    if (pages != null && pages.hasClients) {
      _nearing = true;
      pages.jumpToPage(_indexOf(id));
      _nearing = false;
    }
    _setCurrent(id);
  }

  void _openLetter(String letter) {
    if (_letter == letter) return;
    setState(() => _letter = letter);
    _play(_swap);
  }

  void _closeLetter() {
    if (_letter == null) return;
    setState(() => _letter = null);
    _play(_swap);
  }

  void _openSearch() {
    setState(() => _searching = true);
    _play(_swap);
  }

  void _closeSearch() {
    FocusScope.of(context).unfocus();
    setState(() {
      _searching = false;
      _query.clear();
    });
    _play(_swap);
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    _sendWindowColor(brightness);
    final letter = store.searchByIndex ? _letter : null;
    // What is straight on the wallpaper (the status bar's icons, the title, icon labels) is
    // light or dark as the wallpaper behind it needs, when a picture of it tells; else as the
    // appearance. Here for the wallpaper as a whole; each WallpaperRegion below looks behind
    // itself.
    final tone = store.darkWallpaper(brightness);
    final media = MediaQuery.of(context);
    final dark =
        store.darkWallpaper(brightness, to: media.padding.top / media.size.height) ??
        brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Status bar icons that read on the light or dark appearance.
      value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
      child: PopScope(
        // Back closes search, then the apps under a letter, then the drawer: as a pull does,
        // not at once, so that it is gone from the screen before Android takes it away, and
        // opens again when it is back.
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (_searching) {
            _closeSearch();
          } else if (letter != null) {
            _closeLetter();
          } else {
            _close();
          }
        },
        // Pulled down, the whole page fades, the picture with it: the home screen's wallpaper
        // shows through as the drawer goes. Opening, it fades in the same way.
        child: ListenableBuilder(
          listenable: Listenable.merge([_pull, _enter]),
          builder: (context, page) => Opacity(
            opacity:
                (1 - _pull.value / 400).clamp(_closing ? 0.0 : 0.2, 1.0) *
                const Interval(0, 0.6, curve: Curves.easeOut).transform(_enter.value),
            child: page,
          ),
          // The glass bends the picture of the wallpaper drawn behind the page (Android draws
          // the real wallpaper outside Flutter, where nothing can blur it). All of the page's
          // glass reads what is behind it together, once: each read on its own would end the
          // GPU's render pass and copy the screen (see glass.dart). The group is inside the
          // fade above, which would keep glass under it out of a group around both.
          child: GlassBackdropGroup(
            child: OverWallpaper(
              picture: store.appearance.background != null,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ?_background(brightness),
                  WallpaperTone(
                    dark: tone,
                    child: Builder(builder: _scaffold),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// [context] is under the [WallpaperTone], for the text colours.
  Widget _scaffold(BuildContext context) {
    final letter = store.searchByIndex ? _letter : null;
    // What is on the bar's and the strip's glass is coloured for the wallpaper behind them.
    // Opening, the bar comes in from the edge it is at, a moment after the icons set off.
    final barFrom = switch (store.barPosition) {
      BarPosition.left => const Offset(-80, 0),
      BarPosition.right => const Offset(80, 0),
      BarPosition.bottom => const Offset(0, 80),
    };
    Widget barOf({int pulls = 0, bool quiet = false}) => ValueListenableBuilder(
      valueListenable: _open,
      builder: (context, current, _) =>
          _CategoryBar(store: store, current: current, onOpen: _openCategory, pulls: pulls, quiet: quiet),
    );
    final bar = WallpaperRegion(
      store: store,
      child: _arriving(_enter, from: barFrom, after: 0.12, barOf()),
    );
    final besideGrid = store.barPosition == BarPosition.bottom;
    final barAtLeft = store.barPosition == BarPosition.left;
    final letters = store.indexLetters;

    /// The index strip, at the left or the right of the page ([atLeft]). By itself (not in
    /// the grid's row, which comes in with the icons) it comes in from its edge when the
    /// drawer opens, as the bar does ([arriving]).
    Widget strip({required bool atLeft, bool arriving = false, Alignment alignment = Alignment.center}) {
      final strip = _IndexStrip(
        letters: letters,
        current: letter,
        onLetter: _openLetter,
        atLeft: atLeft,
        alignment: alignment,
      );
      return WallpaperRegion(
        key: const ValueKey('index strip'),
        store: store,
        child: arriving ? _arriving(_enter, from: Offset(atLeft ? -80 : 80, 0), after: 0.12, strip) : strip,
      );
    }

    // The icons come up into place, growing a little; the apps under a letter, and the
    // categories after them, come up too. With the bar along the bottom the index strip is
    // at their right.
    final grid = _arriving(
      _enter,
      from: const Offset(0, 36),
      scale: 0.95,
      Row(
        children: [
          Expanded(
            child: _arriving(
              _swap,
              from: const Offset(0, 20),
              letter != null ? _swipeBack(_letterResults(letter)) : _pager(),
            ),
          ),
          if (store.searchByIndex && besideGrid) strip(atLeft: false),
        ],
      ),
    );

    /// The bar at a side, with the index strip in it, to pull out ([IndexPull]). The bar's
    /// lane is over the icons' page, not beside it, as the strip comes out over their edge.
    Widget pulledOut(BoxConstraints box) {
      final count = store.categories.length;
      final width = _CategoryBar.sideWidth(count);
      final track = _CategoryBar.sideTrack(count, Size(width, box.maxHeight));
      return Stack(
        children: [
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.only(left: barAtLeft ? width : 0, right: barAtLeft ? 0 : width),
              child: KeyedSubtree(key: const ValueKey('grid'), child: grid),
            ),
          ),
          Positioned(
            top: 0,
            bottom: 0,
            left: barAtLeft ? 0 : null,
            right: barAtLeft ? null : 0,
            width: width,
            child: WallpaperRegion(
              store: store,
              child: _arriving(
                _enter,
                from: barFrom,
                after: 0.12,
                IndexPull(
                  atLeft: barAtLeft,
                  letters: letters,
                  current: letter,
                  onLetter: _openLetter,
                  onCancel: _closeLetter,
                  onTouch: () => _touched = _current,
                  onPull: () {
                    final was = _touched;
                    if (was != null && was != _current) _showCategory(was);
                  },
                  track: track,
                  lens: () => _CategoryBar.sideLens(
                    count,
                    store.categories.indexWhere((c) => c.id == _current),
                    Size(width, box.maxHeight),
                  ),
                  // With the lens out of the bar, and while it is a letter's apps that show,
                  // no category is the open one.
                  bar: (pulls, {required pulling}) => barOf(pulls: pulls, quiet: pulling || letter != null),
                ),
              ),
            ),
          ),
        ],
      );
    }

    /// The bar at a side, with the index strip. They share one lane at that edge of the
    /// screen: the bar at the bottom, as long as its categories need, and the strip right
    /// above it, in the room the bar leaves, so the icons get all the width beside one lane,
    /// and both are where the thumb is. With so many categories that the letters would get
    /// too small to read above the bar, the strip goes to the other side of the icons, and
    /// the bar has the whole height.
    Widget atSide(BuildContext context, BoxConstraints box) {
      if (store.searchByIndex && store.pullIndex) return pulledOut(box);
      final barExtent = _CategoryBar.sideExtent(store.categories.length);
      final stacked =
          store.searchByIndex && box.maxHeight - barExtent >= _IndexStrip.leastExtent(letters.length) + 8;
      final children = [
        if (stacked)
          Column(
            key: const ValueKey('lane'),
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: strip(atLeft: barAtLeft, arriving: true, alignment: Alignment.bottomCenter),
                ),
              ),
              SizedBox(height: barExtent, child: bar),
            ],
          )
        else
          KeyedSubtree(key: const ValueKey('lane'), child: bar),
        Expanded(key: const ValueKey('grid'), child: grid),
        if (store.searchByIndex && !stacked) strip(atLeft: !barAtLeft, arriving: true),
      ];
      return Row(children: barAtLeft ? children : children.reversed.toList());
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: _pullToClose(
          Column(
            children: [
              // Category pages have their own title bar, just above their icons.
              // Category pages and index results have their title bar just above their icons,
              // unless it is set to stay at the top.
              if (_searching || !store.titleAboveList)
                WallpaperRegion(
                  store: store,
                  // Shows the open category's name. The search field comes down into place.
                  child: _arriving(
                    _swap,
                    from: Offset(0, _searching ? -16 : 0),
                    ValueListenableBuilder(valueListenable: _open, builder: (_, _, _) => _titleBar()),
                  ),
                ),
              Expanded(
                child: !store.loaded || _pages == null
                    ? const Center(child: CupertinoActivityIndicator(radius: 14))
                    : _searching
                    ? _arriving(_swap, from: const Offset(0, 20), _searchResults())
                    : besideGrid
                    ? Column(
                        children: [
                          Expanded(child: grid),
                          bar,
                        ],
                      )
                    : LayoutBuilder(builder: atSide),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The picture of the wallpaper (blurred, with Blur), dimmed in dark appearance; null
  /// without one, when the real wallpaper shows through the window.
  Widget? _background(Brightness brightness) {
    final a = store.appearance;
    if (a.background == null) return null;
    return WallpaperBackdrop(appearance: a, brightness: brightness);
  }

  /// Pulling down closes the drawer: overscrolling a grid at its top, or dragging anywhere
  /// that does not scroll (the top bar, empty space, the category bar). The content follows
  /// the finger (the page fades in [build]). The same widgets are built whether it is on or
  /// not, so turning it off keeps scroll positions.
  Widget _pullToClose(Widget child) {
    final on = _gestures;
    return GestureDetector(
      onVerticalDragUpdate: on ? (d) => _drag(d.delta.dy) : null,
      onVerticalDragEnd: on ? (d) => _release(d.primaryVelocity ?? 0) : null,
      onVerticalDragCancel: on ? () => _release(0) : null,
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: ScrollConfiguration(
          // The drawer itself moves at the top edge, instead of the content stretching.
          behavior: ScrollConfiguration.of(context).copyWith(overscroll: !on),
          child: ValueListenableBuilder<double>(
            valueListenable: _pull,
            child: child,
            builder: (context, pull, child) => Transform.translate(offset: Offset(0, pull), child: child),
          ),
        ),
      ),
    );
  }

  /// The colours of what is straight on the wallpaper (see [Palette.onWallpaper]).
  Palette get _onWallpaper =>
      Palette.onWallpaper(context, tone: store.darkWallpaper(Theme.of(context).brightness));

  /// A category page's title bar ([categoryId]), or, while searching, the bar above the
  /// results. As on iOS: a large title (tap it for the quick menu, a glass pull-down; long
  /// press it for the category's own menu) and round glass buttons for search and the ⋮ menu.
  Widget _titleBar([String? categoryId]) {
    final letter = store.searchByIndex ? _letter : null;
    final page = categoryId ?? _current;
    final title = letter ?? store.category(page ?? '')?.label ?? '';
    if (_searching) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
        child: SearchField(
          controller: _query,
          autofocus: true,
          onChanged: (_) => setState(() {}),
          onSubmitted: (q) {
            final hits = store.search(q);
            if (hits.isNotEmpty) {
              store.launch(hits.first);
              _closeSearch();
            }
          },
          onCancel: _closeSearch,
        ),
      );
    }
    // The title is straight on the wallpaper: coloured for the wallpaper behind it.
    final heading = Builder(
      builder: (context) => Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: Palette.onWallpaper(context).text,
          fontSize: 30,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
        ),
      ),
    );
    return SizedBox(
      height: 64,
      child: Row(
        children: [
          const SizedBox(width: 18),
          // The title takes the room the buttons leave, and is cut short only past it.
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: letter != null || page == null
                  ? heading
                  : GestureDetector(
                      onLongPress: () => showCategoryMenu(context, store, page),
                      child: QuickMenu(
                        store: store,
                        currentCategory: page,
                        openCategory: _openCategory,
                        trigger: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(child: heading),
                            const SizedBox(width: 6),
                            Builder(
                              builder: (context) => Icon(
                                CupertinoIcons.chevron_down,
                                size: 16,
                                color: Palette.onWallpaper(context).dim,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(width: 8),
          Builder(
            builder: (context) => RoundGlassButton(
              semanticLabel: letter != null ? 'Close search' : 'Search',
              icon: Icon(
                letter != null ? CupertinoIcons.xmark : CupertinoIcons.search,
                color: Palette.onGlass(context).text,
              ),
              onPressed: () => letter != null ? _closeLetter() : _openSearch(),
            ),
          ),
          const SizedBox(width: 8),
          Builder(
            builder: (context) => RoundGlassButton(
              semanticLabel: 'Menu',
              icon: Icon(CupertinoIcons.ellipsis, color: Palette.onGlass(context).text),
              onPressed: () =>
                  showDrawerMenu(this.context, store, currentCategory: page, openCategory: _openCategory),
            ),
          ),
          const SizedBox(width: 14),
        ],
      ),
    );
  }

  /// The apps under an index letter, from every category.
  /// As a category page: the letter's title bar right above its apps, as one block.
  /// The apps under a letter ([child]), which a swipe sideways leaves, either way, as
  /// Android's Back gesture does from either edge: far enough, or fast enough.
  Widget _swipeBack(Widget child) => GestureDetector(
    behavior: HitTestBehavior.translucent,
    onHorizontalDragStart: (_) => _swiped = 0,
    onHorizontalDragUpdate: (d) => _swiped += d.primaryDelta ?? 0,
    onHorizontalDragEnd: (d) {
      if (_swiped.abs() > 64 || (d.primaryVelocity ?? 0).abs() > 400) _closeLetter();
    },
    child: child,
  );
  double _swiped = 0;

  Widget _letterResults(String letter) {
    final apps = store.appsUnder(letter);
    return _Block(
      store: store,
      title: store.titleAboveList ? _titleBar() : null,
      empty: (context) => Padding(
        padding: const EdgeInsets.all(32),
        child: Text('No apps', style: TextStyle(color: Palette.onWallpaper(context).dim)),
      ),
      count: apps.length,
      tileBuilder: (context, i, width) => ItemTile(
        store: store,
        item: AppItem(apps[i]),
        width: width,
        draggable: false,
        onOpened: _closeLetter,
      ),
    );
  }

  Widget _pager() {
    final cats = store.categories;
    return PageView.custom(
      controller: _pages,
      onPageChanged: (i) {
        if (!_nearing) _setCurrent(cats[i].id);
      },
      childrenDelegate: SliverChildBuilderDelegate(
        (context, i) => _CategoryGrid(
          store: store,
          categoryId: cats[i].id,
          title: store.titleAboveList ? _titleBar(cats[i].id) : null,
        ),
        childCount: cats.length,
      ),
    );
  }

  Widget _searchResults() {
    final palette = _onWallpaper;
    final hits = store.search(_query.text);
    if (_query.text.trim().isEmpty) return const SizedBox.expand();
    if (hits.isEmpty) {
      return Center(
        child: Text('No apps found', style: TextStyle(color: palette.dim)),
      );
    }
    return ItemGrid(
      columns: store.columns + 1,
      count: hits.length,
      tileBuilder: (context, i, width) => ItemTile(
        store: store,
        item: AppItem(hits[i]),
        width: width,
        draggable: false,
        onOpened: _closeSearch,
      ),
    );
  }
}

/// "Search apps by index": the strip of index letters beside the grid. Touching or sliding
/// along it picks a letter; a bubble shows it under the finger.
class _IndexStrip extends StatefulWidget {
  const _IndexStrip({
    required this.letters,
    required this.current,
    required this.onLetter,
    this.atLeft = false,
    this.alignment = Alignment.center,
  });
  final List<String> letters;
  final String? current;
  final ValueChanged<String> onLetter;

  /// Whether the strip is at the left of the page: the bubble with the letter under the
  /// finger is then at its right, over the page.
  final bool atLeft;

  /// Where the strip is in the height it is given, when it needs less.
  final Alignment alignment;

  /// The room the strip keeps above its first letter and below its last.
  static const _ends = 8.0;

  /// The least height a strip of [count] letters is still read at: a letter then has 12.
  static double leastExtent(int count) => 12.0 * count + 2 * _ends;

  @override
  State<_IndexStrip> createState() => _IndexStripState();
}

class _IndexStripState extends State<_IndexStrip> {
  /// Where the finger is on the strip, while it is down.
  double? _touch;

  void _at(double y, double height) {
    final n = widget.letters.length;
    final letter = widget.letters[(y / height * n).floor().clamp(0, n - 1)];
    setState(() => _touch = y.clamp(0, height));
    if (letter != widget.current) {
      HapticFeedback.selectionClick();
      widget.onLetter(letter);
    }
  }

  void _lift() => setState(() => _touch = null);

  @override
  Widget build(BuildContext context) {
    final palette = Palette.onGlass(context);
    final letters = widget.letters;
    if (letters.isEmpty) return const SizedBox(width: 24);
    return SizedBox(
      width: 26,
      child: LayoutBuilder(
        builder: (context, box) {
          final cell = min(20.0, (box.maxHeight - 2 * _IndexStrip._ends) / letters.length);
          final height = cell * letters.length;
          final touch = _touch;
          return Align(
            alignment: widget.alignment,
            // On a slim glass capsule: behind the letters, not around them, as the letter's
            // bubble is drawn beside the strip, and glass keeps what is on it to its bounds.
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                const Positioned.fill(child: Glass(radius: 13)),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: _IndexStrip._ends),
                  child: SizedBox(
                    height: height,
                    // Claims vertical drags, so sliding along the strip does not pull the drawer.
                    child: GestureDetector(
                      onVerticalDragStart: (_) {},
                      child: Listener(
                        behavior: HitTestBehavior.opaque,
                        onPointerDown: (e) => _at(e.localPosition.dy, height),
                        onPointerMove: (e) => _at(e.localPosition.dy, height),
                        onPointerUp: (_) => _lift(),
                        onPointerCancel: (_) => _lift(),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Column(
                              children: [
                                for (final l in letters)
                                  SizedBox(
                                    height: cell,
                                    child: Center(
                                      child: Text(
                                        l,
                                        style: TextStyle(
                                          fontSize: min(11, cell * 0.75),
                                          height: 1,
                                          fontWeight: l == widget.current ? FontWeight.bold : FontWeight.w500,
                                          color: l == widget.current ? palette.text : palette.dim,
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            if (touch != null && widget.current != null)
                              Positioned(
                                left: widget.atLeft ? 32 : null,
                                right: widget.atLeft ? null : 32,
                                top: touch - 28,
                                child: IgnorePointer(
                                  child: Container(
                                    width: 56,
                                    height: 56,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(color: palette.accent, shape: BoxShape.circle),
                                    child: Text(
                                      widget.current!,
                                      style: TextStyle(
                                        fontSize: 28,
                                        fontWeight: FontWeight.bold,
                                        color: palette.onAccent,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// A category's page: its title bar right above its icons, as one block.
/// The block sits at the bottom of the page (Move icons down) or at the top, so the title
/// follows the list as it grows or shrinks; a list taller than the page scrolls under the
/// title, which then stays at the top.
class _CategoryGrid extends StatelessWidget {
  const _CategoryGrid({required this.store, required this.categoryId, required this.title});
  final DrawerStore store;
  final String categoryId;

  /// Null when the title bar is at the top of the screen instead.
  final Widget? title;

  @override
  Widget build(BuildContext context) {
    final items = store.items(categoryId);
    return _Block(
      store: store,
      title: title,
      empty: (context) {
        final palette = Palette.onWallpaper(context);
        return Padding(
          padding: const EdgeInsets.fromLTRB(32, 16, 32, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('This category is empty', style: TextStyle(color: palette.text, fontSize: 18)),
              const SizedBox(height: 8),
              Text(
                "Drag icons from other categories onto this category's icon to fill it. "
                "If you don't need it anymore, you can safely remove it.",
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.dim),
              ),
            ],
          ),
        );
      },
      count: items.length,
      tileBuilder: (context, i, width) =>
          ItemTile(store: store, item: items[i], width: width, categoryId: categoryId),
    );
  }
}

/// A title bar right above a grid of tiles (or [empty], when there are none), as one block at
/// the bottom of the page (Move icons down) or at the top. Its text is coloured for the
/// wallpaper behind the block.
class _Block extends StatelessWidget {
  const _Block({
    required this.store,
    required this.title,
    required this.empty,
    required this.count,
    required this.tileBuilder,
  });
  final DrawerStore store;
  final Widget? title;
  final WidgetBuilder empty;
  final int count;
  final Widget Function(BuildContext, int index, double width) tileBuilder;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: store.moveIconsDown ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: [
        Flexible(
          child: WallpaperRegion(
            store: store,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ?title,
                if (count == 0)
                  Builder(builder: empty)
                else
                  Flexible(
                    child: ItemGrid(
                      columns: store.columns,
                      count: count,
                      fill: false,
                      stackFromBottom: store.stackFromBottom,
                      // The bottom bar keeps a margin of its own above itself.
                      padding: EdgeInsets.fromLTRB(8, 0, 8, store.barPosition == BarPosition.bottom ? 6 : 12),
                      tileBuilder: tileBuilder,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The bar of category icons, the package's: along the bottom its tab bar (GlassTabBar); at a
/// side its segmented control, which can stand upright, over a strip of glass, for up to six
/// categories (all that control takes), and its vertical tab bar for more. The open category
/// sits on the bar's pill, which lifts off as a lens of glass when another is opened, and is
/// carried under the finger by a drag along the bar. Its categories share its length,
/// however many there are, so it never scrolls: their slots get narrower and what is in them
/// smaller, and the vertical tab bar, whose slots are of one size, is drawn smaller as a
/// whole.
///
/// Tap a category to open it, long press it to edit it, drop an icon on it to move it there.
/// The bar knows taps and drags only, so the last two are the app's, on a slot laid over each
/// category ([_CategorySlot]) that lets every other touch through to the bar.
class _CategoryBar extends StatelessWidget {
  const _CategoryBar({
    required this.store,
    required this.current,
    required this.onOpen,
    this.pulls = 0,
    this.quiet = false,
  });
  final DrawerStore store;
  final String? current;
  final void Function(String id) onOpen;

  /// How many times the index strip has been pulled out of this bar. The segmented control is
  /// built anew for each: its lens, lifted while a finger is down on it, is then down, as the
  /// pull takes the lens out of the bar (see [IndexPull]).
  final int pulls;

  /// Whether no category is marked as the open one: no pill, and its icon as the others'.
  /// While the lens is out of the bar as the index strip, and while a letter's apps show.
  final bool quiet;

  /// The margins the bottom bar keeps around itself. They are given to the bar, not put
  /// around it, as its lens is drawn in them when it lifts off the bar.
  static const _beside = 12.0, _aboveAndBelow = 10.0;

  /// How tall the bottom bar is, as the package makes it.
  static const _height = 62.0;

  /// A side bar: how wide it is, and how long a category's slot in it is while there is
  /// room for all of them.
  static const _sideWidth = 56.0, _sideSlot = 60.0;

  /// The room a side bar keeps between its edge and its pill.
  static const _sideInset = 4.0;

  /// How many categories the package's segmented control takes.
  static const _mostSegments = 6;

  /// The vertical tab bar's own measures: each category's extent along it, its width, and
  /// the room it keeps at each end.
  static const _stripSlot = GlassVerticalBarMetrics.itemExtent;
  static const _stripWidth = GlassVerticalBarMetrics.controlExtent;
  static const _stripEnd = 6.0;

  /// The room a side bar keeps above and below itself.
  static const _sideEnds = 12.0;

  /// How much height a side bar of [count] categories takes, with the room around it, while
  /// there is that much: in less, its categories share what there is.
  static double sideExtent(int count) =>
      2 * _sideEnds +
      (count > _mostSegments ? 2 * _stripEnd + count * _stripSlot : 2 * _sideInset + count * _sideSlot);

  /// How wide the lane of a side bar of [count] categories is, with the room beside it.
  static double sideWidth(int count) => count > _mostSegments ? _stripWidth + 28 : _sideWidth + 24;

  /// Where the strip of glass of a side bar of [count] categories is in its [lane]; null for
  /// a bar that has glass of its own (more categories than the segmented control takes).
  static Rect? sideTrack(int count, Size lane) {
    if (count == 0 || count > _mostSegments) return null;
    final slot = min(_sideSlot, (lane.height - 2 * _sideEnds - 2 * _sideInset) / count);
    final height = slot * count + 2 * _sideInset;
    return Rect.fromLTWH((lane.width - _sideWidth) / 2, lane.height - _sideEnds - height, _sideWidth, height);
  }

  /// Where the lifted lens of such a bar is in its [lane], over category [index]: the pill,
  /// grown as the package grows it while a finger is down. Null as [sideTrack].
  static Rect? sideLens(int count, int index, Size lane) {
    final track = sideTrack(count, lane);
    if (track == null || index < 0) return null;
    final slot = (track.height - 2 * _sideInset) / count;
    final pill = Rect.fromLTWH(
      track.left + _sideInset,
      track.top + _sideInset + slot * index,
      track.width - 2 * _sideInset,
      slot,
    );
    return Rect.fromLTRB(pill.left - 6, pill.top - 10, pill.right + 6, pill.bottom + 10);
  }

  @override
  Widget build(BuildContext context) {
    final categories = store.categories;
    if (categories.isEmpty) return const SizedBox.shrink();
    final n = categories.length;
    final open = max(0, categories.indexWhere((c) => c.id == current));
    final palette = Palette.onGlass(context);
    final look = GlassLook.of(context);

    GlassTabBar bar(List<GlassTab> tabs, {double? iconSize}) => GlassTabBar.bottom(
      tabs: tabs,
      selectedIndex: open,
      onTabSelected: (i) => onOpen(categories[i].id),
      horizontalPadding: _beside,
      verticalPadding: _aboveAndBelow,
      barHeight: _height,
      iconSize: iconSize,
      selectedIconColor: quiet ? palette.text : palette.accent,
      unselectedIconColor: palette.text,
      indicatorColor: quiet ? const Color(0x00000000) : null,
      settings: look.barSettings,
      quality: look.quality,
    );

    if (store.barPosition == BarPosition.bottom) {
      return LayoutBuilder(
        builder: (context, box) {
          final slot = (box.maxWidth - 2 * _beside) / n;
          // A name needs a slot wide enough to show some of it; it gets smaller as the
          // slots do.
          final labels = store.categoryLabels && slot >= 26;
          final labelSize = slot >= 44
              ? 10.0
              : slot >= 34
              ? 9.0
              : 8.0;
          return Stack(
            children: [
              bar(
                [
                  for (final c in categories)
                    GlassTab(
                      icon: _TabFace(category: c, width: slot - 8, label: labels, labelSize: labelSize),
                      semanticLabel: c.label,
                    ),
                ],
                // As big as the bar's own icons while there is room, smaller as the slots
                // get narrow.
                iconSize: (slot - 10).clamp(10.0, labels ? 24.0 : 27.5),
              ),
              // Over the bar itself, inside its margins.
              Positioned(
                left: _beside,
                right: _beside,
                top: _aboveAndBelow,
                height: _height,
                child: Row(
                  children: [
                    for (final c in categories)
                      Expanded(
                        child: _CategorySlot(store: store, category: c),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      );
    }

    // At a side, with more categories than the segmented control takes: the tab bar as the
    // vertical bar the package draws in iPhone Duo's strip (it only does that by itself on
    // iOS; GlassVerticalBar asks for it). An icon for each category, their names beside
    // them while it is pressed, and a lens that is nearly square and bends nothing. It is as
    // long as its categories need, and drawn smaller when that is more than there is room
    // for.
    if (n > _mostSegments) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: _sideEnds),
        child: SizedBox(
          width: _stripWidth,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                width: _stripWidth,
                height: 2 * _stripEnd + n * _stripSlot,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    GlassVerticalBar(
                      data: GlassVerticalBarData(
                        edge: store.barPosition == BarPosition.left
                            ? GlassVerticalBarEdge.leading
                            : GlassVerticalBarEdge.trailing,
                        // The bar's width and the inset it keeps from the edge: none here.
                        width: _stripWidth + GlassVerticalBarMetrics.inset,
                        top: 0,
                        bottom: 0,
                      ),
                      child: bar([
                        for (final c in categories)
                          GlassTab(icon: Icon(categoryIcon(c.icon)), label: c.label),
                      ]),
                    ),
                    Positioned.fill(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: _stripEnd),
                        child: Column(
                          children: [
                            for (final c in categories)
                              Expanded(
                                child: _CategorySlot(store: store, category: c),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    // At a side, as the bottom bar looks. The tab bar itself only lies flat (turned a
    // quarter, its glass comes out bent out of shape), so here it is the package's segmented
    // control, which stands upright with the same pill and lens. That control's track is a
    // flat fill, so the strip of glass behind it is the app's ([Glass]): behind the control,
    // not around it, as glass keeps what is on it to its bounds, and the lens stands past
    // them.
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: _sideEnds),
      child: LayoutBuilder(
        builder: (context, box) {
          // Near the thumb, at the bottom, and as long as its categories need; they share
          // what room there is when that is less.
          final slot = min(_sideSlot, (box.maxHeight - 2 * _sideInset) / n);
          final labels = store.categoryLabels && slot >= 44;
          return Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: _sideWidth,
              height: slot * n + 2 * _sideInset,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Positioned.fill(child: Glass(radius: _sideWidth / 2)),
                  GlassSegmentedControl(
                    key: ValueKey(pulls),
                    direction: Axis.vertical,
                    height: _sideWidth,
                    segmentExtent: slot,
                    padding: const EdgeInsets.all(_sideInset),
                    segments: [
                      for (final c in categories)
                        GlassSegment(
                          icon: _TabFace(
                            category: c,
                            width: _sideWidth - 2 * _sideInset - 4,
                            label: labels,
                            labelSize: 9,
                          ),
                          semanticLabel: c.label,
                        ),
                    ],
                    selectedIndex: open,
                    onSegmentSelected: (i) => onOpen(categories[i].id),
                    iconSize: (slot - 10).clamp(10.0, labels ? 24.0 : 27.5),
                    selectedIconColor: quiet ? palette.text : palette.accent,
                    unselectedIconColor: palette.text,
                    // The strip of glass behind it is the track; the pill as the tab bar's.
                    backgroundColor: const Color(0x00000000),
                    indicatorColor: quiet ? const Color(0x00000000) : palette.text.withValues(alpha: 0.1),
                    useOwnLayer: true,
                    quality: look.quality,
                  ),
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.all(_sideInset),
                      child: Column(
                        children: [
                          for (final c in categories)
                            Expanded(
                              child: _CategorySlot(store: store, category: c),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// What a category shows in the bar: its icon, and under it (with Categories label) its
/// name, cut short when it is longer than the slot ([width]). The bar gives both their size
/// and colour (the accent on the open one), and makes the whole smaller when the slot is.
/// The bar's own label would not be cut short: it makes a tab with a long name smaller than
/// the others instead.
class _TabFace extends StatelessWidget {
  const _TabFace({required this.category, required this.width, required this.label, required this.labelSize});
  final Category category;
  final double width;
  final bool label;
  final double labelSize;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(categoryIcon(category.icon)),
        if (label) ...[
          const SizedBox(height: 2),
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: max(1.0, width)),
            child: Text(
              category.label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              // In the icon's colour: the tab bar gives text that too, the segmented control
              // only the icon.
              style: TextStyle(
                fontSize: labelSize,
                height: 1.2,
                fontWeight: FontWeight.w500,
                color: IconTheme.of(context).color,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Over a category in the bar: takes an icon dropped on it (lighting up while one is held
/// over it), and a long press, which opens the category's menu. It draws nothing else and
/// does not stop touches: taps and drags reach the bar under it.
class _CategorySlot extends StatelessWidget {
  const _CategorySlot({required this.store, required this.category});
  final DrawerStore store;
  final Category category;

  @override
  Widget build(BuildContext context) {
    final c = category;
    return DragTarget<DragPayload>(
      onWillAcceptWithDetails: (d) => d.data.folderId == null && store.categoryOfKey(d.data.key) != c.id,
      onAcceptWithDetails: (d) => store.moveToCategory(d.data.key, c.id),
      builder: (context, candidates, _) => GestureDetector(
        behavior: HitTestBehavior.translucent,
        // The bar says what each category is; the same menu is in Edit categories.
        excludeFromSemantics: true,
        onLongPress: () => showCategoryMenu(context, store, c.id),
        child: IgnorePointer(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            margin: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: candidates.isEmpty
                  ? const Color(0x00000000)
                  : Palette.onGlass(context).accent.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ),
    );
  }
}
