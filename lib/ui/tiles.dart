import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' show GlassBackdropGroup, SpringBuilder;

import '../native.dart';
import '../appearance.dart';
import '../store.dart';
import 'folder_view.dart';
import 'glass.dart';
import 'moving.dart';
import 'popup.dart';
import 'sheets.dart';

const iconSize = 52.0;

/// Icon labels: in the text colour for the wallpaper under them, with a hard shadow under light text (Impeller,
/// Flutter's renderer, has no raster cache, so a blurred one is blurred again for every
/// label on every frame, which made scrolling lag).
TextStyle _labelStyle(Palette palette) => TextStyle(
  color: palette.text,
  fontSize: 12,
  height: 1.2,
  shadows: palette.dark ? const [Shadow(offset: Offset(0, 1), color: Color(0x99000000))] : null,
);

/// An app's icon, loaded from Android the first time it is shown.
/// Grey and faded: for apps in a paused work profile.
const _paused = ColorFilter.matrix(<double>[
  0.2126, 0.7152, 0.0722, 0, 0, //
  0.2126, 0.7152, 0.0722, 0, 0,
  0.2126, 0.7152, 0.0722, 0, 0,
  0, 0, 0, 0.6, 0,
]);

class AppIcon extends StatefulWidget {
  const AppIcon(this.component, {super.key, this.size = iconSize, this.paused = false});
  final String component;
  final double size;

  /// Drawn grey, as its profile is paused.
  final bool paused;

  @override
  State<AppIcon> createState() => _AppIconState();
}

class _AppIconState extends State<AppIcon> {
  Uint8List? _png;

  /// The icon pack [_png] came from, to reload when it changes.
  String? _pack;

  @override
  void initState() {
    super.initState();
    _get();
  }

  @override
  void didUpdateWidget(AppIcon old) {
    super.didUpdateWidget(old);
    // Another pack for the same app: its icon from the last one stays until the new one is
    // there, rather than a gap for a moment.
    if (old.component != widget.component || _pack != IconCache.instance.pack) {
      _get(keep: old.component == widget.component);
    }
  }

  void _get({bool keep = false}) {
    _pack = IconCache.instance.pack;
    final cached = IconCache.instance.peek(widget.component);
    if (cached != null || !keep) _png = cached;
    if (cached != null) return;
    final wanted = widget.component;
    final pack = _pack;
    IconCache.instance.load(wanted).then((png) {
      if (mounted && png != null && widget.component == wanted && _pack == pack) setState(() => _png = png);
    });
  }

  @override
  Widget build(BuildContext context) {
    final png = _png;
    if (png == null) return SizedBox.square(dimension: widget.size);
    final image = Image.memory(
      png,
      width: widget.size,
      height: widget.size,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
    );
    return widget.paused ? ColorFiltered(colorFilter: _paused, child: image) : image;
  }
}

/// A folder's icon: a rounded square of Liquid Glass showing its first four apps.
class FolderIcon extends StatelessWidget {
  const FolderIcon(this.apps, {super.key, this.size = iconSize, this.glass = true});
  final List<AppInfo> apps;
  final double size;

  /// On glass of its own. Off where the icon is on a glass panel already (a sheet, a menu):
  /// glass on glass bends what is behind twice, so it is a plain tinted square there. And
  /// off on the App page when Glass folders is turned off in Appearance.
  final bool glass;

  @override
  Widget build(BuildContext context) {
    final mini = (size - 14) / 2;
    final shown = apps.take(4).toList();
    Widget cell(int i) => i < shown.length
        ? AppIcon(shown[i].component, size: mini, paused: shown[i].paused)
        : SizedBox.square(dimension: mini);
    final grid = Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [cell(0), cell(1)]),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [cell(2), cell(3)]),
      ],
    );
    const padding = EdgeInsets.all(5);
    if (glass) {
      return Glass(radius: size * 0.3, width: size, height: size, padding: padding, child: grid);
    }
    return Container(
      width: size,
      height: size,
      padding: padding,
      decoration: BoxDecoration(
        color: Palette.onWallpaper(context).text.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      child: grid,
    );
  }
}

/// What is being dragged: an item's key, and the folder it is dragged in, if any.
class DragPayload {
  const DragPayload(this.key, {this.folderId});
  final String key;
  final String? folderId;
  bool get isFolder => key.startsWith('folder:');
}

/// Where the finger went down on a tile, to tell a finger held still (menu) from a drag.
Offset _downAt = Offset.zero;

/// The menu a long press opened while the finger is still down; null when none.
MenuHold? _held;

/// Whether the icon in hand has been moved (and its menu closed for it), and the overlay its
/// drag is drawn on.
bool _moved = false;
OverlayState? _overlay;

/// A tile in a grid: tap to open, long press for its menu, long press and drag to move.
class ItemTile extends StatelessWidget {
  const ItemTile({
    super.key,
    required this.store,
    required this.item,
    required this.width,
    this.categoryId,
    this.folderId,
    this.folderRoute,
    this.index,
    this.draggable = true,
    this.onOpened,
  });

  final DrawerStore store;
  final DrawerItem item;
  final double width;

  /// The category grid the tile is in; null in search results.
  final String? categoryId;

  /// The folder the tile is in, when it is shown inside an open folder.
  final String? folderId;

  /// The route of that open folder, which closes when the app is dragged out of it.
  final FolderRoute? folderRoute;

  /// Where the tile is in its grid: an icon dropped on it, in custom order, goes there.
  final int? index;
  final bool draggable;

  /// The grid the tile is in, as a [DropPreview] names it.
  String get _grid => folderId != null ? 'folder:$folderId' : 'category:$categoryId';

  /// Called after the tile's app was launched.
  final VoidCallback? onOpened;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.onWallpaper(context);
    final glassFolder = store.appearance.glassFolders;
    final body = _TileBody(
      item: item,
      width: width,
      showLabel: store.showLabels,
      glassFolder: glassFolder,
      lands: true,
      fresh: switch (item) {
        AppItem(:final app) => store.newApps.contains(app.component),
        FolderItem(:final folder) => store.folderHasNew(folder),
      },
    );
    if (!draggable) {
      return Builder(
        builder: (ctx) => InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _open(ctx),
          onLongPress: () => _menu(ctx),
          child: body,
        ),
      );
    }
    return DragTarget<DragPayload>(
      onWillAcceptWithDetails: (d) {
        final ok = _accepts(d.data);
        if (ok) _over(d.data);
        return ok;
      },
      onMove: (d) {
        if (_accepts(d.data)) _over(d.data);
      },
      onLeave: (_) => IconMotion.leftFrom(item.key),
      onAcceptWithDetails: (d) => _drop(context, d.data),
      builder: (ctx, candidates, _) {
        final intoFolder = candidates.isNotEmpty && item is FolderItem && !candidates.first!.isFolder;
        // Lit up under an icon dropped on it to take its place; in custom order the others
        // make room for it instead, which shows where it goes. A folder lights up for an app.
        final hovering = candidates.isNotEmpty && (intoFolder || store.sort != SortMode.custom);
        return LongPressDraggable<DragPayload>(
          data: DragPayload(item.key, folderId: folderId),
          hapticFeedbackOnStart: true,
          maxSimultaneousDrags: 1,
          feedback: _Lifted(
            child: Material(
              type: MaterialType.transparency,
              child: _TileBody(item: item, width: width, showLabel: false, glassFolder: glassFolder),
            ),
          ),
          // The menu opens as soon as the long press is recognised, finger still down. It stays
          // open when the finger lifts; moving the finger closes it and drags the item.
          onDragStarted: () {
            _held = MenuHold();
            _moved = false;
            _overlay = Overlay.maybeOf(ctx);
            _menu(ctx, hold: _held);
            folderRoute?.dragStarted();
            IconMotion.dragging.value = item.key;
          },
          onDragUpdate: (d) {
            if (_held != null && (d.globalPosition - _downAt).distance > 20) {
              _held!.cancel();
              _held = null;
              _moved = true;
            }
            // Dragged out of its folder's panel, the app leaves the folder: it closes.
            if (_held == null) folderRoute?.dragged(d.globalPosition);
          },
          onDragEnd: (_) {
            _held?.release();
            _held = null;
          },
          // These two are called even if the tile is gone by then.
          onDragCompleted: _ended,
          onDraggableCanceled: (_, _) => _ended(),
          child: Listener(
            onPointerDown: (e) => _downAt = e.position,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => _open(ctx),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                decoration: BoxDecoration(
                  color: hovering ? palette.text.withValues(alpha: intoFolder ? 0.25 : 0.1) : null,
                  borderRadius: BorderRadius.circular(16),
                ),
                // A folder swells under an app held over it.
                child: SpringBuilder(
                  value: intoFolder ? 1.12 : 1,
                  spring: IconSprings.swell,
                  child: _Shown(itemKey: item.key, child: body),
                  builder: (context, scale, body) => Transform.scale(scale: scale, child: body),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// The icon in hand ([p]) is over this one. Held there in custom order, the others make room
  /// for it here. An app held over a folder goes into it instead.
  void _over(DragPayload p) {
    final into = folderId == null && item is FolderItem && !p.isFolder;
    final at = index;
    if (at != null && !into && store.sort == SortMode.custom) IconMotion.cameOver(p.key, _grid, item.key, at);
  }

  /// The drag has ended, and the icon was dropped where it went, or nowhere. Unless the finger
  /// never moved (its menu stays open instead), it then goes there from where it was let go
  /// of ([IconFlight]).
  void _ended() {
    folderRoute?.dragEnded();
    final from = _Lifted.icon();
    // What took the drop has filled the gap, if there was one; else the others go back.
    IconMotion.closeRoom();
    IconMotion.dragging.value = null;
    final overlay = _overlay;
    _overlay = null;
    if (!_moved || from == null || overlay == null || !overlay.mounted || stillIcons) {
      IconFlight.into = null;
      return;
    }
    IconFlight.start(overlay: overlay, key: item.key, icon: _icon(), size: iconSize, from: from);
  }

  /// The tile's icon, without its label.
  Widget _icon() => switch (item) {
    AppItem(:final app) => AppIcon(app.component, paused: app.paused),
    FolderItem(:final apps) => FolderIcon(apps, glass: store.appearance.glassFolders),
  };

  bool _accepts(DragPayload p) {
    if (p.key == item.key) return false;
    // In an open folder, only its own apps, to reorder them. On the page, anything: an app
    // dragged out of a folder too (the folder has closed by then).
    if (folderId != null) return p.folderId == folderId;
    return true;
  }

  Future<void> _drop(BuildContext context, DragPayload p) async {
    final folder = folderId;
    final it = item;
    final from = p.folderId;
    final category = categoryId;
    final at = index;
    if (folder == null && it is FolderItem && !p.isFolder) {
      // Back on its own folder, an app stays in it. Either way it goes into the folder's icon.
      IconFlight.into = _iconOn(context.findRenderObject());
      if (it.folder.id != from) store.addToFolder(it.folder.id, p.key);
      return;
    }
    if (at == null) return;
    // In custom order, where the others made room for it, if they did here: let go of
    // anywhere in the grid, it goes there. Else in this icon's place, as shown on screen.
    final room = IconMotion.room.value;
    final place = room != null && room.grid == _grid && room.key == p.key ? room.index : at;
    if (folder != null) {
      if (await confirmCustomOrder(context, store)) store.placeInFolder(folder, p.key, place);
    } else if (category != null) {
      if (store.sort == SortMode.custom) {
        store.placeAt(category, p.key, place);
      } else if (from != null || store.categoryOfKey(p.key) != category) {
        // From elsewhere: out of a folder, or from another category (held over this one in
        // the bar to open it). The sorting puts it where it goes, without asking first to
        // switch to custom order, as a move within the category does: most of the page is
        // icons, so the question would come with nearly every icon brought to it.
        store.categoryOfKey(p.key) == category
            ? store.removeFromFolder(p.key)
            : store.moveToCategory(p.key, category);
      } else if (await confirmCustomOrder(context, store)) {
        store.placeAt(category, p.key, at);
      }
    }
  }

  void _open(BuildContext ctx) {
    switch (item) {
      case AppItem(:final app):
        store.launch(app, bounds: _iconRect(ctx));
        // Coming back to the drawer should not find the folder still open.
        if (folderId != null) Navigator.of(ctx).maybePop();
        onOpened?.call();
      case FolderItem(:final folder):
        final box = ctx.findRenderObject() as RenderBox?;
        openFolder(
          ctx,
          store,
          folder.id,
          from: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
        );
    }
  }

  void _menu(BuildContext ctx, {MenuHold? hold}) {
    // The popup goes next to the tile.
    final box = ctx.findRenderObject() as RenderBox?;
    final anchor = box == null ? Rect.zero : box.localToGlobal(Offset.zero) & box.size;
    switch (item) {
      case AppItem(:final app):
        showAppMenu(ctx, store, app, anchor: anchor, hold: hold);
      case FolderItem(:final folder):
        showFolderMenu(ctx, store, folder.id, anchor: anchor, hold: hold);
    }
  }

  /// The icon's rectangle in physical pixels, for Android's opening animation.
  Rect? _iconRect(BuildContext ctx) {
    final box = ctx.findRenderObject() as RenderBox?;
    if (box == null) return null;
    final ratio = MediaQuery.devicePixelRatioOf(ctx);
    final topLeft = box.localToGlobal(Offset((box.size.width - iconSize) / 2, 8)) * ratio;
    return topLeft & Size.square(iconSize * ratio);
  }
}

/// Where the icon of a tile's body ([box], laid out as [_TileBody] is) is on the screen.
Rect? _iconOn(RenderObject? box) {
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  final w = box.size.width;
  return Rect.fromPoints(
    box.localToGlobal(Offset((w - iconSize) / 2, 8)),
    box.localToGlobal(Offset((w + iconSize) / 2, 8 + iconSize)),
  );
}

/// A tile's icon and label, faint while its item is in hand (wherever the tile is).
class _Shown extends StatelessWidget {
  const _Shown({required this.itemKey, required this.child});
  final String itemKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: IconMotion.dragging,
      child: child,
      builder: (context, dragging, child) => Opacity(opacity: dragging == itemKey ? 0.25 : 1, child: child),
    );
  }
}

/// A tile's icon, not drawn while it is on its way there after a drop: the tile tells where it
/// is ([IconFlight.claim]), and the icon flies onto its label, which waits in its place.
class _Landing extends StatelessWidget {
  const _Landing({required this.itemKey, required this.child});
  final String itemKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: IconMotion.landing,
      child: child,
      builder: (context, landing, child) {
        final here = landing == itemKey;
        if (here) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) IconFlight.claim(itemKey, () => _drawn(context.findRenderObject()));
          });
        }
        return Opacity(opacity: here ? 0 : 1, child: child);
      },
    );
  }
}

/// Where [box] is drawn on the screen.
Rect? _drawn(RenderObject? box) {
  if (box is! RenderBox || !box.attached || !box.hasSize) return null;
  return Rect.fromPoints(
    box.localToGlobal(Offset.zero),
    box.localToGlobal(box.size.bottomRight(Offset.zero)),
  );
}

/// The icon in hand. It grows as it is picked up ([IconSprings.lift]), and tells where it is
/// when it is let go of.
class _Lifted extends StatefulWidget {
  const _Lifted({required this.child});
  final Widget child;

  static _LiftedState? _shown;

  /// Where the icon in hand is on the screen.
  static Rect? icon() => _iconOn(_shown?._body.currentContext?.findRenderObject());

  @override
  State<_Lifted> createState() => _LiftedState();
}

class _LiftedState extends State<_Lifted> with SingleTickerProviderStateMixin {
  static const _up = 1.1;
  final _body = GlobalKey();
  late final _scale = AnimationController.unbounded(vsync: this, value: stillIcons ? _up : 1);

  @override
  void initState() {
    super.initState();
    _Lifted._shown = this;
    if (!stillIcons) IconSprings.run(_scale, IconSprings.lift, _up);
  }

  @override
  void dispose() {
    if (_Lifted._shown == this) _Lifted._shown = null;
    _scale.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _scale,
    child: KeyedSubtree(key: _body, child: widget.child),
    builder: (context, body) => Transform.scale(scale: _scale.value, child: body),
  );
}

class _TileBody extends StatelessWidget {
  const _TileBody({
    required this.item,
    required this.width,
    required this.showLabel,
    required this.glassFolder,
    this.lands = false,
    this.fresh = false,
  });
  final DrawerItem item;
  final double width;
  final bool showLabel;

  /// Whether a folder's icon is on Liquid Glass (Appearance › Glass folders).
  final bool glassFolder;

  /// A tile's, whose icon a dropped one flies into ([_Landing]); not the icon in hand.
  final bool lands;

  /// A new app, or a folder holding one: a dot at its icon's top right ([NewDot]).
  final bool fresh;

  @override
  Widget build(BuildContext context) {
    final it = item;
    final icon = switch (it) {
      AppItem(:final app) => AppIcon(app.component, paused: app.paused),
      FolderItem(:final apps) => FolderIcon(apps, glass: glassFolder),
    };
    return SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _withDot(lands ? _Landing(itemKey: it.key, child: icon) : icon, fresh),
            if (showLabel) ...[
              const SizedBox(height: 6),
              Text(
                it.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: _labelStyle(Palette.onWallpaper(context)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// [icon] with the dot of something new at its top right, when [fresh].
Widget _withDot(Widget icon, bool fresh) => fresh
    ? Stack(
        clipBehavior: Clip.none,
        children: [
          icon,
          const Positioned(top: -1, right: -1, child: NewDot()),
        ],
      )
    : icon;

/// The dot on something new: an app installed since Drawer last listed its apps, a folder
/// holding one, and their category in the bar ([DrawerStore.newApps]). In the app's tint,
/// with a white rim, so that it shows on any icon and on the glass: the light appearance's
/// tint in the dark one too, as a switch's ([Palette.sliderOn]), since the dark one's is pale.
class NewDot extends StatelessWidget {
  const NewDot({super.key, this.size = 12});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: Palette.of(context).sliderOn,
      border: Border.all(color: Colors.white, width: 1.5),
      boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 2, offset: Offset(0, 0.5))],
    ),
  );
}

/// Lays tiles out in rows of [columns]. With [fill], the grid takes the whole height and
/// scrolls; [moveDown] then puts a grid that does not fill it at the bottom, near the thumb
/// (else at the top). Without, it is only as tall as its rows, up to the height there is.
/// [stackFromBottom] mirrors the rows: the first row is the bottom one, and a long grid starts
/// scrolled to it. Without [scrolls] it is as tall as its rows whatever the height there is,
/// for a list that scrolls it along with what is above it.
///
/// With [keys], the keys of its items in their order, the icons slide to their new places
/// when the order changes, and new ones grow in; the grid's height follows, on the same
/// spring, when it gains or loses a row ([IconSprings.slide]).
class ItemGrid extends StatefulWidget {
  const ItemGrid({
    super.key,
    required this.columns,
    required this.tileBuilder,
    required this.count,
    this.keys,
    this.fill = true,
    this.stackFromBottom = false,
    this.moveDown = false,
    this.scrolls = true,
    this.padding = const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
  }) : assert(keys == null || keys.length == count);

  final int columns;
  final int count;
  final List<String>? keys;
  final Widget Function(BuildContext, int index, double width) tileBuilder;
  final bool fill;
  final bool stackFromBottom;
  final bool moveDown;
  final bool scrolls;
  final EdgeInsets padding;

  @override
  State<ItemGrid> createState() => _ItemGridState();
}

class _ItemGridState extends State<ItemGrid> with SingleTickerProviderStateMixin {
  /// How far the last change has gone: 0 when it came, 1 once every icon is in its place.
  late final _slide = AnimationController.unbounded(vsync: this, value: 1);

  /// Where each icon that moved was drawn when the order changed, from its new place, in
  /// cells (a column across, a row down).
  Map<String, Offset> _from = const {};

  /// The icons that came in with the change, which grow in.
  Set<String> _grown = const {};

  /// How many rows were drawn when the order changed, and how many there are.
  double _rowsFrom = 0;
  int _rows = 0;

  /// Counts the slides, to tell the last one's end from an earlier one's.
  int _slides = 0;

  @override
  void initState() {
    super.initState();
    _rows = _rowsOf(widget.count);
    _rowsFrom = _rows.toDouble();
  }

  int _rowsOf(int count) => (count / widget.columns).ceil();

  @override
  void didUpdateWidget(ItemGrid old) {
    super.didUpdateWidget(old);
    final before = old.keys, after = widget.keys;
    final rows = _rowsOf(widget.count);
    if (before == null || after == null || listEquals(before, after)) {
      if (rows != _rows) _rest(rows);
      return;
    }
    final was = {for (final (i, k) in before.indexed) k: i};
    final kept = after.where(was.containsKey).length;
    // Another grid's icons (another category in this page's place), another number of
    // columns, or no motion asked for: in place at once.
    if (old.columns != widget.columns || kept * 2 < before.length || stillIcons) {
      _rest(rows);
      return;
    }
    final t = _slide.value;
    final columns = widget.columns;
    Offset cell(int i) => Offset((i % columns).toDouble(), (i ~/ columns).toDouble());
    // The icon on its way to its place after a drop goes there at once: it is not drawn
    // until it is there.
    final landing = IconMotion.landing.value;
    final from = <String, Offset>{};
    for (final (i, k) in after.indexed) {
      final j = was[k];
      if (j == null || k == landing) continue;
      // From where it is drawn now: its old place, and what was left of a slide under way.
      final at = cell(j) - cell(i) + (_from[k] ?? Offset.zero) * (1 - t);
      if (at != Offset.zero) from[k] = at;
    }
    final grown = {
      for (final k in after)
        if (!was.containsKey(k) && k != landing) k,
    };
    if (from.isEmpty && grown.isEmpty && rows == _rows) return;
    _rowsFrom = _rowsFrom + (_rows - _rowsFrom) * t;
    _rows = rows;
    _from = from;
    _grown = grown;
    _slide.value = 0;
    final slide = ++_slides;
    IconMotion.slidingIn(this, true);
    IconSprings.run(_slide, IconSprings.slide, 1).whenCompleteOrCancel(() {
      if (slide == _slides) IconMotion.slidingIn(this, false);
    });
  }

  /// Puts every icon in its place at once.
  void _rest(int rows) {
    _slides++;
    IconMotion.slidingIn(this, false);
    _slide.stop();
    _slide.value = 1;
    _from = const {};
    _grown = const {};
    _rows = rows;
    _rowsFrom = rows.toDouble();
  }

  @override
  void dispose() {
    _slides++;
    IconMotion.slidingIn(this, false);
    _slide.dispose();
    super.dispose();
  }

  /// [tile] sliding from where the order change found it, or growing in.
  Widget _sliding(String key, Widget tile, {required bool up, required bool rtl}) {
    final from = _from[key];
    final grows = _grown.contains(key);
    return AnimatedBuilder(
      key: ValueKey(key),
      animation: _slide,
      child: tile,
      builder: (context, tile) {
        final left = 1 - _slide.value;
        final at = from == null ? Offset.zero : from * left;
        return FractionalTranslation(
          // In cells, which are as big as the tiles: across as the text goes, down unless the
          // rows go up.
          translation: Offset(rtl ? -at.dx : at.dx, up ? -at.dy : at.dy),
          child: Transform.scale(scale: grows ? (1 - left).clamp(0.0, 1.0) : 1, child: tile),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final columns = widget.columns;
    final count = widget.count;
    final keys = widget.keys;
    final padding = widget.padding;
    final up = widget.stackFromBottom;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return LayoutBuilder(
      builder: (context, box) {
        final width = ((box.maxWidth - padding.horizontal) / columns).floorToDouble();
        // One run of tiles in rows, each tile under its item's key, so that a tile (and a drag
        // it holds) stays with its item when the order changes. With Stack apps from bottom,
        // the first row is the bottom one.
        final wrap = SizedBox(
          width: width * columns,
          child: Wrap(
            verticalDirection: up ? VerticalDirection.up : VerticalDirection.down,
            children: [
              for (var i = 0; i < count; i++)
                keys == null
                    ? widget.tileBuilder(context, i, width)
                    : _sliding(keys[i], widget.tileBuilder(context, i, width), up: up, rtl: rtl),
            ],
          ),
        );
        // As tall as the rows it had when the order changed, and on to those it has: what is
        // above or below it goes along.
        final rows = AnimatedBuilder(
          animation: _slide,
          child: wrap,
          builder: (context, wrap) {
            final drawn = _rowsFrom + (_rows - _rowsFrom) * _slide.value;
            return Align(
              alignment: up ? Alignment.bottomCenter : Alignment.topCenter,
              widthFactor: 1,
              heightFactor: _rows == 0 ? null : max(0.0, drawn / _rows),
              child: wrap,
            );
          },
        );
        // Its own layer: scrolling then moves the painted grid instead of painting every tile
        // again on every frame (a SingleChildScrollView does not do this on its own).
        //
        // The folders' glass is a group of the grid's own, with the package's hoisting
        // (GlassBackdropGroup.hoisted): their blur is drawn together and their bending shares
        // one copy of the screen, where each folder copied it for itself. That blur is drawn
        // where the group begins, which is here, inside what cuts the grid off where it
        // scrolls: begun further up, a folder scrolled out of sight would leave its blur
        // behind on the page.
        final grid = RepaintBoundary(
          child: GlassBackdropGroup.hoisted(backdrop: const SizedBox.shrink(), overlay: rows),
        );
        if (!widget.scrolls) return Padding(padding: padding, child: grid);
        // Sized to the grid, up to the height there is (a list taller than that scrolls).
        if (!widget.fill) return SingleChildScrollView(reverse: up, padding: padding, child: grid);
        return SingleChildScrollView(
          // Reversed, a long grid starts at its end: the bottom, where the first row is.
          reverse: up,
          padding: padding,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight - padding.vertical),
            child: Column(
              mainAxisAlignment: widget.moveDown ? MainAxisAlignment.end : MainAxisAlignment.start,
              children: [grid],
            ),
          ),
        );
      },
    );
  }
}

/// Tells its [child] how dark the wallpaper is behind it, for the colour of text straight on
/// the wallpaper (see [Palette.onWallpaper]): behind where the child is on the screen, as a
/// wallpaper can be light at the top and dark at the bottom. Until it has been laid out, and
/// while there is no picture, as the wallpaper as a whole.
class WallpaperRegion extends StatefulWidget {
  const WallpaperRegion({super.key, required this.store, required this.child, this.below = 0});
  final DrawerStore store;
  final Widget child;

  /// How much of the child's bottom is room kept free, with no text in it (the end of a
  /// list, for the bars that lie over it): the wallpaper behind that is not looked at. A
  /// light band along the bottom of a dark picture would else turn the text above it dark.
  final double below;

  @override
  State<WallpaperRegion> createState() => _WallpaperRegionState();
}

class _WallpaperRegionState extends State<WallpaperRegion> {
  bool _measured = false;
  bool? _dark;

  /// Looks where the child is now, after the frame that laid it out.
  void _measure(Duration _) {
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final screen = MediaQuery.sizeOf(context).height;
    final top = box.localToGlobal(Offset.zero).dy;
    final dark = widget.store.darkWallpaper(
      Theme.of(context).brightness,
      from: top / screen,
      to: (top + max(0.0, box.size.height - widget.below)) / screen,
    );
    if (_measured && dark == _dark) return;
    setState(() {
      _measured = true;
      _dark = dark;
    });
  }

  @override
  Widget build(BuildContext context) {
    // The child may have moved or grown, or the picture changed, whenever this is built.
    WidgetsBinding.instance.addPostFrameCallback(_measure);
    return WallpaperTone(
      dark: _measured ? _dark : widget.store.darkWallpaper(Theme.of(context).brightness),
      child: widget.child,
    );
  }
}
