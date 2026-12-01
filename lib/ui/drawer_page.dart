import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../categories.dart';
import '../native.dart';
import '../appearance.dart';
import '../store.dart';
import 'glass.dart';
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

class _DrawerPageState extends State<DrawerPage> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  DrawerStore get store => widget.store;

  PageController? _pages;

  /// The open category. Changing it rebuilds only what shows it (the category bar, a title
  /// bar at the top), not the pages: a swipe changes it half way, and rebuilding both pages'
  /// grids then made the swipe stutter.
  final _open = ValueNotifier<String?>(null);
  String? get _current => _open.value;
  set _current(String? id) => _open.value = id;

  /// While a finger swipes between pages, where they are (in pages: 1.5 is half way from the
  /// second to the third), for the category bar's pill to follow; else null.
  final _swipe = ValueNotifier<double?>(null);
  bool _swiping = false;
  bool _searching = false;

  /// The index letter whose apps are shown, while searching by index.
  String? _letter;
  final _query = TextEditingController();
  StreamSubscription<String?>? _changes;
  Timer? _reload;

  // ---- Gesture support: pull the drawer down to close it ----

  /// The wallpaper's picture as the page's glass draws it (see glass.dart).
  final _glass = GlassBackdrop();

  /// How far the drawer is pulled down, in logical pixels; it follows the finger.
  late final _pull = ValueNotifier<double>(0)..addListener(_glass.moved.call);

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
      _animatePull(MediaQuery.sizeOf(context).height).then((_) => SystemNavigator.pop());
    } else {
      _animatePull(0);
    }
  }

  TickerFuture _animatePull(double to) {
    _settleFrom = _pull.value;
    _settleTo = to;
    return _settle.forward(from: 0);
  }

  /// Overscrolling a grid at its top pulls the drawer; scrolling back up undoes it.
  bool _onScroll(ScrollNotification n) {
    if (n.metrics.axis == Axis.horizontal) {
      _followSwipe(n);
      return false;
    }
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

  /// A swipe between pages, from the finger going down to the pages coming to rest: the
  /// category bar's pill follows it (a tap on the bar moves the pages too, but the pill makes
  /// its own way there).
  void _followSwipe(ScrollNotification n) {
    if (n is ScrollStartNotification && n.dragDetails != null) _swiping = true;
    if (!_swiping) return;
    if (n is ScrollEndNotification) {
      _swiping = false;
      _swipe.value = null;
    } else if (n.metrics.hasContentDimensions && n.metrics.viewportDimension > 0) {
      _swipe.value = n.metrics.pixels / n.metrics.viewportDimension;
    }
  }

  // Once the drawer is in the background, put it back in place for next time.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden || state == AppLifecycleState.paused) {
      _settle.stop();
      _pull.value = 0;
    } else if (state == AppLifecycleState.resumed) {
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
    // Apps from last time are already in the store: show them now, refresh behind.
    _sync();
    _loadApps();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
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
    _settle.dispose();
    _pull.dispose();
    _glass.dispose();
    _open.dispose();
    _swipe.dispose();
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

  void _openCategory(String id) {
    _closeLetter();
    final pages = _pages;
    if (pages == null || !pages.hasClients) return;
    final to = _indexOf(id);
    final from = pages.page?.round() ?? to;
    if ((to - from).abs() == 1) {
      pages.animateToPage(to, duration: const Duration(milliseconds: 250), curve: Curves.easeOutCubic);
    } else {
      pages.jumpToPage(to);
    }
    _setCurrent(id);
  }

  void _setCurrent(String id) {
    if (_current == id) return;
    _current = id;
    store.setLastCategory(id);
  }

  void _openLetter(String letter) => setState(() => _letter = letter);

  void _closeLetter() {
    if (_letter != null) setState(() => _letter = null);
  }

  void _closeSearch() {
    FocusScope.of(context).unfocus();
    setState(() {
      _searching = false;
      _query.clear();
    });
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
    final a = store.appearance;
    _glass.use(
      path: a.background,
      overlay: a.pictureOverlay(brightness),
      blur: GlassMaterial.of(a.tint, dark: brightness == Brightness.dark, thick: false).blur,
      size: media.size,
    );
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
        canPop: !_searching && letter == null,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          _searching ? _closeSearch() : _closeLetter();
        },
        // Pulled down, the whole page fades, the picture with it: the home screen's wallpaper
        // shows through as the drawer goes.
        child: ValueListenableBuilder<double>(
          valueListenable: _pull,
          builder: (context, pull, page) => Opacity(opacity: (1 - pull / 400).clamp(0.2, 1.0), child: page),
          // The glass bends the picture of the wallpaper drawn behind the page (Android draws
          // the real wallpaper outside Flutter, where nothing can blur it): each glass surface
          // draws a blurred copy of the picture where it is (see glass.dart).
          child: GlassBackdropScope(
            backdrop: _glass,
            child: Stack(
              key: _glass.frame,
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
    );
  }

  /// [context] is under the [WallpaperTone], for the text colours.
  Widget _scaffold(BuildContext context) {
    final letter = store.searchByIndex ? _letter : null;
    // What is on the bar's and the strip's glass is coloured for the wallpaper behind them.
    final bar = WallpaperRegion(
      store: store,
      child: ValueListenableBuilder(
        valueListenable: _open,
        builder: (context, current, _) =>
            _CategoryBar(store: store, current: current, swipe: _swipe, onOpen: _openCategory),
      ),
    );
    final grid = Row(
      children: [
        Expanded(child: letter != null ? _letterResults(letter) : _pager()),
        if (store.searchByIndex)
          WallpaperRegion(
            store: store,
            child: _IndexStrip(letters: store.indexLetters, current: letter, onLetter: _openLetter),
          ),
      ],
    );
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
                  // Shows the open category's name.
                  child: ValueListenableBuilder(valueListenable: _open, builder: (_, _, _) => _titleBar()),
                ),
              Expanded(
                child: !store.loaded || _pages == null
                    ? const Center(child: CupertinoActivityIndicator(radius: 14))
                    : _searching
                    ? _searchResults()
                    : switch (store.barPosition) {
                        BarPosition.left => Row(
                          children: [
                            bar,
                            Expanded(child: grid),
                          ],
                        ),
                        BarPosition.right => Row(
                          children: [
                            Expanded(child: grid),
                            bar,
                          ],
                        ),
                        BarPosition.bottom => Column(
                          children: [
                            Expanded(child: grid),
                            bar,
                          ],
                        ),
                      },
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
    final picture = a.background;
    if (picture == null) return null;
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.file(
          File(picture),
          fit: BoxFit.cover,
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
        ),
        ColoredBox(color: a.pictureOverlay(brightness)),
      ],
    );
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
        child: Builder(
          builder: (context) {
            final ink = Palette.onGlass(context);
            return Row(
              children: [
                Expanded(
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
                  ),
                ),
                const SizedBox(width: 8),
                RoundGlassButton(
                  semanticLabel: 'Cancel',
                  icon: Icon(CupertinoIcons.xmark, color: ink.text),
                  onPressed: _closeSearch,
                ),
              ],
            );
          },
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
              onPressed: () => letter != null ? _closeLetter() : setState(() => _searching = true),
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
      onPageChanged: (i) => _setCurrent(cats[i].id),
      childrenDelegate: SliverChildBuilderDelegate(
        (context, i) => _CategoryGrid(
          store: store,
          categoryId: cats[i].id,
          title: store.titleAboveList ? _titleBar(cats[i].id) : null,
        ),
        childCount: cats.length,
        // A page sliding is painted again where it is, so the glass on it (its title bar's
        // buttons) bends the picture under where it is now; its grid of icons has a layer of
        // its own and is only moved. With a layer per page, its glass was moved too, showing
        // the picture from where the page had been, and every glass surface on the screen
        // had to be told to paint again, the bar's too, on every frame of a swipe.
        addRepaintBoundaries: false,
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
  const _IndexStrip({required this.letters, required this.current, required this.onLetter});
  final List<String> letters;
  final String? current;
  final ValueChanged<String> onLetter;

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
          final cell = min(20.0, (box.maxHeight - 16) / letters.length);
          final height = cell * letters.length;
          final touch = _touch;
          return Center(
            // On a slim glass capsule.
            child: Glass(
              radius: 13,
              clip: false, // the letter's bubble is drawn beside the strip
              padding: const EdgeInsets.symmetric(vertical: 8),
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
                            right: 32,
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
                                    color: CupertinoColors.white,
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
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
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

/// The bar of category icons, along the bottom or a side. Its categories share its length
/// evenly, however many there are, so it never scrolls: their icons shrink when the slots get
/// narrow, and their names (with Categories label) go when there is no room left for them.
///
/// The open category sits on a pill. Opening another lifts the pill off the bar as a lens of
/// glass, carries it there on a spring (stretched as it speeds up, squashed as it brakes) and
/// sets it down again; dragging along the bar picks it up and carries it under the finger.
/// Tap a category to open it, long press it to edit it, drop an icon on it to move it there.
class _CategoryBar extends StatefulWidget {
  const _CategoryBar({required this.store, required this.current, required this.swipe, required this.onOpen});
  final DrawerStore store;
  final String? current;

  /// Where the pages are while a finger swipes between them: the pill follows them there,
  /// flat, rather than lifting off to the next category once half way.
  final ValueListenable<double?> swipe;
  final void Function(String id) onOpen;

  /// How thick the bar is, with or without names: the grid does not move when they are
  /// turned on.
  static const thickness = 56.0;

  @override
  State<_CategoryBar> createState() => _CategoryBarState();
}

class _CategoryBarState extends State<_CategoryBar> with SingleTickerProviderStateMixin {
  static const _thickness = _CategoryBar.thickness;

  /// The least a slot keeps for a finger while the bar leaves room at its ends.
  static const _finger = 48.0;

  late final _pill = _PillMotion(this, max(0, _open));

  int get _open => widget.store.categories.indexWhere((c) => c.id == widget.current);

  /// A drag along the bar: where it started (in slots), how far it has gone (in pixels), and
  /// the slot under the finger last, for a tick as it crosses into the next.
  double _dragFrom = 0, _dragged = 0;
  int _dragSlot = 0;

  @override
  void initState() {
    super.initState();
    widget.swipe.addListener(_onSwipe);
  }

  @override
  void didUpdateWidget(_CategoryBar old) {
    super.didUpdateWidget(old);
    if (old.swipe != widget.swipe) {
      old.swipe.removeListener(_onSwipe);
      widget.swipe.addListener(_onSwipe);
    }
    final open = _open;
    if (open >= 0 && open != _pill.index && !_pill.following) _pill.moveTo(open);
  }

  void _onSwipe() {
    final at = widget.swipe.value;
    final last = widget.store.categories.length - 1;
    if (at != null) {
      _pill.follow(at.clamp(0.0, max(0, last).toDouble()));
    } else if (_pill.following) {
      final open = _open;
      _pill.stopFollowing(open >= 0 ? open : _pill.index);
    }
  }

  @override
  void dispose() {
    widget.swipe.removeListener(_onSwipe);
    _pill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final categories = store.categories;
    if (categories.isEmpty) return const SizedBox.shrink();
    _pill.reduceMotion = MediaQuery.disableAnimationsOf(context);
    final position = store.barPosition;
    final horizontal = position == BarPosition.bottom;
    return Padding(
      padding: horizontal
          ? const EdgeInsets.fromLTRB(12, 4, 12, 10)
          : const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
      child: SizedBox(
        width: horizontal ? double.infinity : _thickness,
        height: horizontal ? _thickness : double.infinity,
        child: LayoutBuilder(
          builder: (context, box) {
            final length = horizontal ? box.maxWidth : box.maxHeight;
            final n = categories.length;
            // Room at the ends, clear of the capsule's rounded ends, while every slot keeps
            // room for a finger; past that the slots take it, a little kept off the ends.
            final end = (length - 28) / n >= _finger ? 14.0 : 6.0;
            final slot = (length - 2 * end) / n;
            Rect slotAt(int i) => horizontal
                ? Rect.fromLTWH(end + i * slot, 0, slot, _thickness)
                : Rect.fromLTWH(0, end + i * slot, _thickness, slot);
            final look = _SlotLook(
              icon: (slot - 8).clamp(10.0, 24.0),
              width: horizontal ? slot : _thickness,
              // A name needs a slot wide enough to show some of it, and (at a side) tall
              // enough for it under the icon; it gets smaller as the slots do.
              labels: store.categoryLabels && (horizontal ? slot >= 26 : slot >= 44),
              labelSize: !horizontal || slot >= 44
                  ? 10
                  : slot >= 34
                  ? 9
                  : 8,
            );
            final open = _open;
            final bar = Stack(
              clipBehavior: Clip.none,
              children: [
                // A glass capsule, as iOS's tab bar. The pill and the icons are drawn over it
                // rather than in it, so the pill can stand past its edges when it is lifted.
                Positioned.fill(
                  child: Glass(radius: _thickness / 2, child: const SizedBox.expand()),
                ),
                if (open >= 0)
                  Positioned.fill(
                    child: _Pill(motion: _pill, slot: slot, end: end, horizontal: horizontal),
                  ),
                for (final (i, c) in categories.indexed)
                  Positioned.fromRect(
                    rect: slotAt(i),
                    child: _CategorySlot(
                      store: store,
                      category: c,
                      selected: i == open,
                      pill: open >= 0 ? _pill : null,
                      index: i,
                      look: look,
                      onOpen: widget.onOpen,
                    ),
                  ),
              ],
            );
            if (open < 0) return bar;
            // Dragging along the bar carries the pill; letting go opens the category under it.
            void start() {
              _dragFrom = _pill.position;
              _dragged = 0;
              _dragSlot = open;
              _pill.pickUp();
            }

            void update(double delta) {
              _dragged += delta;
              var at = _dragFrom + _dragged / slot;
              // It resists past the first and last.
              if (at < 0) at *= 0.3;
              if (at > n - 1) at = n - 1 + (at - (n - 1)) * 0.3;
              _pill.carryTo(at);
              final under = at.round().clamp(0, n - 1);
              if (under != _dragSlot) {
                _dragSlot = under;
                HapticFeedback.selectionClick();
              }
            }

            void finish() {
              final to = (_dragFrom + _dragged / slot).round().clamp(0, n - 1);
              _pill.setDown(to);
              if (to != open) widget.onOpen(categories[to].id);
            }

            return horizontal
                ? GestureDetector(
                    // From where the finger went down, so the pill keeps under it.
                    dragStartBehavior: DragStartBehavior.down,
                    onHorizontalDragStart: (_) => start(),
                    onHorizontalDragUpdate: (d) => update(d.delta.dx),
                    onHorizontalDragEnd: (_) => finish(),
                    onHorizontalDragCancel: finish,
                    child: bar,
                  )
                : GestureDetector(
                    // From where the finger went down, so the pill keeps under it.
                    dragStartBehavior: DragStartBehavior.down,
                    onVerticalDragStart: (_) => start(),
                    onVerticalDragUpdate: (d) => update(d.delta.dy),
                    onVerticalDragEnd: (_) => finish(),
                    onVerticalDragCancel: finish,
                    child: bar,
                  );
          },
        ),
      ),
    );
  }
}

/// How the pill under the open category moves, in slots (0 is the first category). It is
/// lifted at once when it sets off: it swells past the bar on a bouncy spring and turns to
/// glass on a quick one. It travels on a spring of its own, and is set down when it is
/// nearly there, where it dips under its resting size and comes back, and turns flat again.
/// Its acceleration stretches it along its way as it sets off and squashes it as it brakes.
class _PillMotion extends ChangeNotifier {
  _PillMotion(TickerProvider vsync, int index)
    : _at = index.toDouble(),
      _to = index.toDouble(),
      index = index {
    _ticker = vsync.createTicker(_tick);
  }

  late final Ticker _ticker;

  /// The category the pill is going to, or is at.
  int index;

  /// Lands at once, without lifting ("Remove animations").
  bool reduceMotion = false;

  /// Where the pill is, in slots.
  double get position => _at;
  double _at, _speed = 0, _to, _from = 0;

  /// How far it is lifted: 0 at rest, 1 lifted; past both while it bounces.
  double get lift => _lift;
  double _lift = 0, _liftSpeed = 0;
  bool _lifted = false;

  /// How long it has been up, in seconds: it stays up a moment even on a short way, long
  /// enough to swell to its full size.
  double _up = 0;
  static const _upAtLeast = 0.24;

  /// How much of it is glass rather than a flat fill, 0 to 1.
  double get glass => _glass;
  double _glass = 0, _glassSpeed = 0;

  /// How much it is stretched along its way (more than 0) or squashed (less).
  double get stretch => _stretch;
  double _stretch = 0;

  bool _carried = false;
  double _carryTo = 0;

  /// Following a swipe between pages: flat, where the pages are.
  bool get following => _following;
  bool _following = false;
  double _lastSpeed = 0;
  Duration? _last;

  void moveTo(int next) {
    index = next;
    if (reduceMotion) return _land(next);
    _from = _at;
    _to = next.toDouble();
    if (!_lifted) _up = 0;
    _lifted = true;
    _run();
  }

  void pickUp() {
    if (reduceMotion) return;
    _carried = true;
    _carryTo = _at;
    if (!_lifted) _up = 0;
    _lifted = true;
    _run();
  }

  void carryTo(double at) {
    if (reduceMotion) return _land(at.round());
    _carryTo = at;
  }

  void setDown(int at) {
    _carried = false;
    index = at;
    if (reduceMotion) return _land(at);
    _from = _at;
    _to = at.toDouble();
    _run();
  }

  /// Under the pages while they are swiped: flat, at [at] (in slots), no spring. A lift
  /// still under way settles meanwhile.
  void follow(double at) {
    _following = true;
    _carried = false;
    _lifted = false;
    _at = _to = at;
    _speed = 0;
    index = at.round();
    if (_lift.abs() > 1e-3 || _glass > 1e-3) {
      _run();
    } else {
      _stretch = 0;
      notifyListeners();
    }
  }

  /// The swipe is over: the pill stays at [at], the page it came to rest on.
  void stopFollowing(int at) {
    _following = false;
    index = at;
    _from = _at;
    _to = at.toDouble();
    if ((_at - _to).abs() > 1e-3 || _lift.abs() > 1e-3 || _glass > 1e-3) {
      _run();
    } else {
      _land(at);
    }
  }

  void _land(int at) {
    _ticker.stop();
    _last = null;
    _at = _to = at.toDouble();
    _speed = _lift = _liftSpeed = _glass = _glassSpeed = _stretch = 0;
    _lifted = _carried = false;
    notifyListeners();
  }

  void _run() {
    if (!_ticker.isActive) {
      _last = null;
      _ticker.start();
    }
  }

  /// One step of a damped spring from [x] (moving at [v]) towards [target].
  static (double, double) _spring(
    double x,
    double v,
    double target,
    double dt,
    double stiffness,
    double damping,
  ) {
    final a = -stiffness * (x - target) - damping * v;
    final nv = v + a * dt;
    return (x + nv * dt, nv);
  }

  void _tick(Duration now) {
    final last = _last ?? now;
    _last = now;
    var dt = (now - last).inMicroseconds / 1e6;
    if (dt <= 0) return notifyListeners();
    dt = min(dt, 1 / 30);
    const step = 1 / 240;
    final steps = max(1, (dt / step).ceil());
    final h = dt / steps;
    final before = _at;
    for (var i = 0; i < steps; i++) {
      if (_following) {
        // Where the pages are: set from outside.
        _speed = 0;
      } else if (_carried) {
        // Under the finger, a moment behind it.
        final next = _at + (_carryTo - _at) * (1 - exp(-h / 0.035));
        _speed = (next - _at) / h;
        _at = next;
      } else {
        final (atNext, speedNext) = _spring(_at, _speed, _to, h, 320, 30);
        _at = atNext;
        _speed = speedNext;
      }
      if (_lifted) _up += h;
      // Set down once nearly there, and up long enough.
      if (!_carried && _lifted && _up >= _upAtLeast) {
        final span = (_to - _from).abs();
        final left = (_to - _at).abs();
        if (left < 0.12 || (span > 0 && left / span < 0.15)) _lifted = false;
      }
      final (liftNext, liftSpeedNext) = _spring(_lift, _liftSpeed, _lifted ? 1 : 0, h, 520, 16);
      _lift = liftNext;
      _liftSpeed = liftSpeedNext;
      final (glassNext, glassSpeedNext) = _spring(_glass, _glassSpeed, _lifted ? 1 : 0, h, 900, 60);
      _glass = glassNext;
      _glassSpeed = glassSpeedNext;
    }
    // Stretch from acceleration along the way: speeding up stretches, braking squashes.
    final speed = (_at - before) / dt;
    final accel = (speed - _lastSpeed) / dt;
    _lastSpeed = speed;
    final along = speed.abs() > 1e-3 ? speed.sign : 0.0;
    final wanted = (accel * along * 0.0011).clamp(-0.2, 0.2);
    _stretch += (wanted - _stretch) * (1 - exp(-dt / 0.045));

    if (_following) {
      // Only a lift settling: stop once it has, the pill staying where the pages are.
      if (_lift.abs() < 1e-3 && _liftSpeed.abs() < 1e-3 && _glass < 1e-3) {
        _ticker.stop();
        _last = null;
        _lift = _liftSpeed = _glass = _glassSpeed = _stretch = _lastSpeed = 0;
      }
      return notifyListeners();
    }
    final still =
        !_carried &&
        (_at - _to).abs() < 1e-3 &&
        _speed.abs() < 1e-3 &&
        _lift.abs() < 1e-3 &&
        _liftSpeed.abs() < 1e-3 &&
        _glass < 1e-3;
    if (still) return _land(_to.round());
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}

/// The pill under the open category: a flat fill at rest, a lens of glass with a rim and a
/// shadow while it is lifted, standing past the bar.
class _Pill extends StatelessWidget {
  const _Pill({required this.motion, required this.slot, required this.end, required this.horizontal});
  final _PillMotion motion;
  final double slot;
  final double end;
  final bool horizontal;

  /// How much bigger than at rest the pill is when lifted: across the bar, and along it.
  static const _growAcross = 22.0, _growAlong = 28.0;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.onGlass(context);
    return AnimatedBuilder(
      animation: motion,
      builder: (context, _) {
        const thickness = _CategoryBar.thickness;
        final restAlong = max(8.0, slot - 6);
        const restAcross = thickness - 10;
        final lift = motion.lift;
        final stretch = motion.stretch;
        final along = max(4.0, (restAlong + _growAlong * lift) * (1 + stretch));
        final across = max(4.0, (restAcross + _growAcross * lift) * (1 - stretch * 0.6));
        final centre = end + (motion.position + 0.5) * slot;
        final rect = horizontal
            ? Rect.fromCenter(center: Offset(centre, thickness / 2), width: along, height: across)
            : Rect.fromCenter(center: Offset(thickness / 2, centre), width: across, height: along);
        final glass = motion.glass.clamp(0.0, 1.0);
        final radius = min(rect.width, rect.height) / 2;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fromRect(
              rect: rect,
              child: IgnorePointer(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (glass < 1)
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: palette.text.withValues(alpha: 0.16 * (1 - glass)),
                          borderRadius: BorderRadius.circular(radius),
                        ),
                      ),
                    // The lens draws the picture behind it, not the screen, so it can fade.
                    if (glass > 0)
                      Opacity(
                        opacity: glass,
                        // Brighter than the bar, and casting a shadow on it: lifted off it.
                        child: Glass(
                          radius: radius,
                          shadowInDark: true,
                          child: ColoredBox(color: Colors.white.withValues(alpha: palette.dark ? 0.2 : 0.3)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// How the slots of the bar draw their category, from the room each one has.
@immutable
class _SlotLook {
  const _SlotLook({required this.icon, required this.labels, required this.labelSize, required this.width});

  /// The icon's size.
  final double icon;

  /// How wide a slot is.
  final double width;

  /// Whether the names show under the icons, and how big.
  final bool labels;
  final double labelSize;
}

class _CategorySlot extends StatelessWidget {
  const _CategorySlot({
    required this.store,
    required this.category,
    required this.selected,
    required this.pill,
    required this.index,
    required this.look,
    required this.onOpen,
  });
  final DrawerStore store;
  final Category category;
  final bool selected;

  /// The pill under the open category, and which slot this is: the icon takes the accent as
  /// the pill comes under it, and loses it as the pill leaves, rather than all at once half
  /// way.
  final _PillMotion? pill;
  final int index;
  final _SlotLook look;
  final void Function(String id) onOpen;

  @override
  Widget build(BuildContext context) {
    final c = category;
    return DragTarget<DragPayload>(
      onWillAcceptWithDetails: (d) => d.data.folderId == null && store.categoryOfKey(d.data.key) != c.id,
      onAcceptWithDetails: (d) => store.moveToCategory(d.data.key, c.id),
      builder: (context, candidates, _) {
        final palette = Palette.onGlass(context);
        final hovering = candidates.isNotEmpty;
        Widget drawn(double under) {
          final lit = hovering ? 1.0 : under;
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Transform.scale(
                scale: 1 + 0.08 * under,
                child: AnimatedScale(
                  scale: hovering ? 1.12 : 1,
                  duration: const Duration(milliseconds: 150),
                  child: Icon(
                    categoryIcon(c.icon),
                    size: look.icon,
                    color: Color.lerp(palette.text, palette.accent, lit),
                  ),
                ),
              ),
              if (look.labels) ...[
                const SizedBox(height: 2),
                Text(
                  c.label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: look.labelSize,
                    height: 1.2,
                    fontWeight: FontWeight.w500,
                    color: Color.lerp(palette.dim, palette.accent, lit),
                  ),
                ),
              ],
            ],
          );
        }

        final pill = this.pill;
        final content = pill == null
            ? drawn(selected ? 1 : 0)
            : ListenableBuilder(
                listenable: pill,
                // How much of the pill is under it: all of it at rest under the open one.
                builder: (context, _) => drawn((1 - (pill.position - index).abs()).clamp(0.0, 1.0)),
              );
        final slot = InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => onOpen(c.id),
          onLongPress: () => showCategoryMenu(context, store, c.id),
          // An icon held over it lights the slot up.
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            margin: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: hovering ? palette.accent.withValues(alpha: 0.25) : null,
              borderRadius: BorderRadius.circular(14),
            ),
            alignment: Alignment.center,
            // However many categories there are, what is in a slot fits it.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: ConstrainedBox(
                // As wide as the slot for its name to be cut short, not to make it smaller.
                constraints: BoxConstraints(maxWidth: max(1.0, look.width - 8)),
                child: content,
              ),
            ),
          ),
        );
        return Semantics(
          button: true,
          selected: selected,
          label: c.label,
          excludeSemantics: true,
          // Its name on a long hover, when the name does not show.
          child: look.labels ? slot : Tooltip(message: c.label, excludeFromSemantics: true, child: slot),
        );
      },
    );
  }
}
