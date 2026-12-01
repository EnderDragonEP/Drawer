import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../categories.dart';
import '../native.dart';
import '../look.dart';
import '../store.dart';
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
  String? _current;
  bool _searching = false;

  /// The index letter whose apps are shown, while searching by index.
  String? _letter;
  final _query = TextEditingController();
  StreamSubscription<String?>? _changes;
  Timer? _reload;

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
    if (!_gestures || n.metrics.axis != Axis.vertical) return false;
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

  // Once the drawer is in the background, put it back in place for next time.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden || state == AppLifecycleState.paused) {
      _settle.stop();
      _pull.value = 0;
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
    _sendLook();
    _loadApps();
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
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Done! Your apps are now sorted into categories.')));
    }
  }

  int _indexOf(String? id) {
    final i = store.categories.indexWhere((c) => c.id == id);
    return i < 0 ? 0 : i;
  }

  void _onStore() {
    setState(_sync);
    _sendLook();
  }

  /// Android draws the background and blur behind the App page: tell it when they change.
  Look? _sentLook;
  void _sendLook() {
    final look = store.look;
    if (look == _sentLook) return;
    _sentLook = look;
    Native.setWindowLook(look.background).catchError((Object e) => debugPrint('$e'));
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
    setState(() => _current = id);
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
    final bar = _CategoryBar(store: store, current: _current, onOpen: _openCategory);
    final letter = store.searchByIndex ? _letter : null;
    final grid = Row(
      children: [
        Expanded(child: letter != null ? _letterResults(letter) : _pager()),
        if (store.searchByIndex)
          _IndexStrip(letters: store.indexLetters, current: letter, onLetter: _openLetter),
      ],
    );
    return PopScope(
      canPop: !_searching && letter == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _searching ? _closeSearch() : _closeLetter();
      },
      child: Scaffold(
        // The dim over the wallpaper is the window's own background (styles.xml), so it is
        // there before Flutter draws.
        backgroundColor: Colors.transparent,
        resizeToAvoidBottomInset: true,
        body: _behind(
          SafeArea(
            child: _pullToClose(
              Column(
                children: [
                  // Category pages have their own title bar, just above their icons.
                  // Category pages and index results have their title bar just above their icons,
                  // unless it is set to stay at the top.
                  if (_searching || !store.titleAboveList) _titleBar(),
                  Expanded(
                    child: !store.loaded || _pages == null
                        ? const Center(child: CircularProgressIndicator())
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
        ),
      ),
    );
  }

  /// What is behind the App page: the window's own colour over the wallpaper, or, with Blur,
  /// a blurred picture of the wallpaper with the theme's colour over it. The same widgets are
  /// built either way, so turning it on or off keeps scroll positions.
  Widget _behind(Widget page) {
    final look = Look.of(context);
    final picture = look.backgroundPicture;
    return Stack(
      children: [
        Positioned.fill(
          child: picture == null
              ? const SizedBox.shrink()
              : Image.file(
                  File(picture),
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  filterQuality: FilterQuality.medium,
                ),
        ),
        Positioned.fill(
          child: picture == null ? const SizedBox.shrink() : ColoredBox(color: look.backgroundColor),
        ),
        Positioned.fill(child: page),
      ],
    );
  }

  /// Pulling down closes the drawer: overscrolling a grid at its top, or dragging anywhere
  /// that does not scroll (the top bar, empty space, the category bar). The same widgets are
  /// built whether it is on or not, so turning it off keeps scroll positions.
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
            builder: (context, pull, child) => Transform.translate(
              offset: Offset(0, pull),
              child: Opacity(opacity: (1 - pull / 400).clamp(0.2, 1.0), child: child),
            ),
          ),
        ),
      ),
    );
  }

  /// A category page's title bar ([categoryId]), or, while searching, the bar above the
  /// results: the name (tap for the quick menu), search, and the ⋮ menu.
  Widget _titleBar([String? categoryId]) {
    final look = Look.of(context);
    final letter = store.searchByIndex ? _letter : null;
    final page = categoryId ?? _current;
    final title = letter ?? store.category(page ?? '')?.label ?? '';
    return SizedBox(
      height: 56,
      child: Row(
        children: [
          const SizedBox(width: 20),
          Expanded(
            child: _searching
                ? TextField(
                    controller: _query,
                    autofocus: true,
                    style: TextStyle(color: look.text, fontSize: 18),
                    cursorColor: look.text,
                    textInputAction: TextInputAction.go,
                    decoration: InputDecoration(
                      hintText: 'Search apps',
                      hintStyle: TextStyle(color: look.dim),
                      border: InputBorder.none,
                    ),
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (q) {
                      final hits = store.search(q);
                      if (hits.isNotEmpty) {
                        store.launch(hits.first);
                        _closeSearch();
                      }
                    },
                  )
                : QuickMenu(
                    store: store,
                    currentCategory: page,
                    openCategory: _openCategory,
                    // Tap: the quick menu; long press: the category's own menu.
                    builder: (open) => GestureDetector(
                      onTap: letter != null ? null : open,
                      onLongPress: page == null ? null : () => showCategoryMenu(context, store, page),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 150),
                        layoutBuilder: (current, previous) =>
                            Stack(alignment: Alignment.centerLeft, children: [...previous, ?current]),
                        child: Text(
                          title,
                          key: ValueKey(title),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: look.text, fontSize: 24, fontWeight: FontWeight.w500),
                        ),
                      ),
                    ),
                  ),
          ),
          IconButton(
            color: look.text,
            tooltip: _searching || letter != null ? 'Close search' : 'Search',
            icon: Icon(_searching || letter != null ? Icons.close : Icons.search),
            onPressed: () {
              if (_searching) {
                _closeSearch();
              } else if (letter != null) {
                _closeLetter();
              } else {
                setState(() => _searching = true);
              }
            },
          ),
          IconButton(
            color: look.text,
            tooltip: 'Menu',
            icon: const Icon(Icons.more_vert),
            onPressed: () =>
                showDrawerMenu(context, store, currentCategory: page, openCategory: _openCategory),
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }

  /// The apps under an index letter, from every category.
  /// As a category page: the letter's title bar right above its apps, as one block.
  Widget _letterResults(String letter) {
    final look = Look.of(context);
    final apps = store.appsUnder(letter);
    return Column(
      mainAxisAlignment: store.moveIconsDown ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: [
        if (store.titleAboveList) _titleBar(),
        if (apps.isEmpty)
          Padding(
            padding: const EdgeInsets.all(32),
            child: Text('No apps', style: TextStyle(color: look.dim)),
          )
        else
          Flexible(
            child: ItemGrid(
              columns: store.columns,
              count: apps.length,
              fill: false,
              stackFromBottom: store.stackFromBottom,
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
              tileBuilder: (context, i, width) => ItemTile(
                store: store,
                item: AppItem(apps[i]),
                width: width,
                draggable: false,
                onOpened: _closeLetter,
              ),
            ),
          ),
      ],
    );
  }

  Widget _pager() {
    final cats = store.categories;
    return PageView.builder(
      controller: _pages,
      itemCount: cats.length,
      onPageChanged: (i) => _setCurrent(cats[i].id),
      itemBuilder: (context, i) => _CategoryGrid(
        store: store,
        categoryId: cats[i].id,
        title: store.titleAboveList ? _titleBar(cats[i].id) : null,
      ),
    );
  }

  Widget _searchResults() {
    final look = Look.of(context);
    final hits = store.search(_query.text);
    if (_query.text.trim().isEmpty) return const SizedBox.expand();
    if (hits.isEmpty) {
      return Center(
        child: Text('No apps found', style: TextStyle(color: look.dim)),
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
    final look = Look.of(context);
    final letters = widget.letters;
    if (letters.isEmpty) return const SizedBox(width: 24);
    return SizedBox(
      width: 24,
      child: LayoutBuilder(
        builder: (context, box) {
          final cell = min(20.0, box.maxHeight / letters.length);
          final height = cell * letters.length;
          final touch = _touch;
          return Center(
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
                                    color: l == widget.current ? look.text : look.dim,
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
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.primary,
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                widget.current!,
                                style: TextStyle(
                                  fontSize: 28,
                                  fontWeight: FontWeight.bold,
                                  color: Theme.of(context).colorScheme.onPrimary,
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
          );
        },
      ),
    );
  }
}

/// A category's page: its title bar right above its icons, as one block, as in Smart Launcher.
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
    final look = Look.of(context);
    final items = store.items(categoryId);
    return Column(
      mainAxisAlignment: store.moveIconsDown ? MainAxisAlignment.end : MainAxisAlignment.start,
      children: [
        ?title,
        if (items.isEmpty)
          Padding(
            padding: EdgeInsets.fromLTRB(32, 16, 32, 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('This category is empty', style: TextStyle(color: look.text, fontSize: 18)),
                SizedBox(height: 8),
                Text(
                  "Drag icons from other categories onto this category's icon to fill it. "
                  "If you don't need it anymore, you can safely remove it.",
                  textAlign: TextAlign.center,
                  style: TextStyle(color: look.dim),
                ),
              ],
            ),
          )
        else
          Flexible(
            child: ItemGrid(
              columns: store.columns,
              count: items.length,
              fill: false,
              stackFromBottom: store.stackFromBottom,
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
              tileBuilder: (context, i, width) =>
                  ItemTile(store: store, item: items[i], width: width, categoryId: categoryId),
            ),
          ),
      ],
    );
  }
}

/// The row (at the bottom) or column (at a side) of category icons. Tap to open, long press
/// to edit, drop an icon on it to move that icon to the category.
class _CategoryBar extends StatelessWidget {
  const _CategoryBar({required this.store, required this.current, required this.onOpen});
  final DrawerStore store;
  final String? current;
  final void Function(String id) onOpen;

  @override
  Widget build(BuildContext context) {
    final horizontal = store.barPosition == BarPosition.bottom;
    final axis = horizontal ? Axis.horizontal : Axis.vertical;
    const gap = 8.0;
    return SizedBox(
      width: horizontal ? null : (store.categoryLabels ? 72 : 60),
      height: horizontal ? (store.categoryLabels ? 76 : 60) : null,
      child: LayoutBuilder(
        // Centred when the icons fit, scrolling when they do not.
        builder: (context, box) => SingleChildScrollView(
          scrollDirection: axis,
          padding: horizontal
              ? const EdgeInsets.symmetric(horizontal: gap)
              : const EdgeInsets.symmetric(vertical: gap),
          child: ConstrainedBox(
            constraints: horizontal
                ? BoxConstraints(minWidth: box.maxWidth - 2 * gap)
                : BoxConstraints(minHeight: box.maxHeight - 2 * gap),
            child: Flex(
              direction: axis,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [for (final c in store.categories) _button(context, c)],
            ),
          ),
        ),
      ),
    );
  }

  Widget _button(BuildContext context, Category c) {
    final look = Look.of(context);
    final selected = c.id == current;
    return DragTarget<DragPayload>(
      onWillAcceptWithDetails: (d) => d.data.folderId == null && store.categoryOfKey(d.data.key) != c.id,
      onAcceptWithDetails: (d) => store.moveToCategory(d.data.key, c.id),
      builder: (context, candidates, _) {
        final hovering = candidates.isNotEmpty;
        final lit = selected || hovering;
        final circle = AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          margin: const EdgeInsets.all(3),
          width: hovering ? 52 : 44,
          height: hovering ? 52 : 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: hovering
                ? look.accentColor.withValues(alpha: 0.55)
                : selected
                ? look.accentColor.withValues(alpha: 0.32)
                : Colors.transparent,
          ),
          child: Icon(categoryIcon(c.icon), size: 24, color: lit ? look.text : look.dim),
        );
        final labelled = store.categoryLabels;
        return Tooltip(
          message: c.label,
          child: InkWell(
            customBorder: labelled
                ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))
                : const CircleBorder(),
            onTap: () => onOpen(c.id),
            onLongPress: () => showCategoryMenu(context, store, c.id),
            child: !labelled
                ? circle
                : SizedBox(
                    width: 68,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        circle,
                        Text(
                          c.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 10, color: lit ? look.text : look.dim),
                        ),
                      ],
                    ),
                  ),
          ),
        );
      },
    );
  }
}
