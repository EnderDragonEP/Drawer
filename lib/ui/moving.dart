import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' show GlassSpring;

/// How icons move: on springs, as iOS's Home Screen icons do. The springs are the package's
/// SwiftUI presets ([GlassSpring]).
abstract final class IconSprings {
  /// Icons sliding to their new places in a grid, and the grid's height following.
  static final slide = GlassSpring.smooth(duration: const Duration(milliseconds: 350));

  /// A dropped icon flying into its place.
  static final land = GlassSpring.snappy(duration: const Duration(milliseconds: 400));

  /// A picked-up icon growing.
  static final lift = GlassSpring.snappy(duration: const Duration(milliseconds: 250));

  /// A folder swelling under an app held over it.
  static final swell = GlassSpring.bouncy(duration: const Duration(milliseconds: 350));

  /// Runs [controller] from where it is to [to] on [spring].
  static TickerFuture run(AnimationController controller, SpringDescription spring, double to) =>
      controller.animateWith(SpringSimulation(spring, controller.value, to, 0, snapToEnd: true));
}

/// Whether Android is asked for no animations (Remove animations): icons are then where they
/// go at once.
bool get stillIcons => WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations;

/// Where a dragged icon ([key]) will land, shown before it is dropped: the gap the others have
/// made for it, at [index] of [grid] (`category:<id>` or `folder:<id>`).
@immutable
class DropPreview {
  const DropPreview(this.key, this.grid, this.index);
  final String key;
  final String grid;
  final int index;

  @override
  bool operator ==(Object other) =>
      other is DropPreview && other.key == key && other.grid == grid && other.index == index;

  @override
  int get hashCode => Object.hash(key, grid, index);
}

/// What the tiles and grids follow while an icon is moved.
abstract final class IconMotion {
  /// The key of the icon in hand. Its tile is drawn faintly wherever it is.
  static final dragging = ValueNotifier<String?>(null);

  /// The key of the icon on its way to its place after a drop ([IconFlight]). Its tile is not
  /// drawn until it is there.
  static final landing = ValueNotifier<String?>(null);

  /// The gap made for the icon in hand, if one is.
  static final room = ValueNotifier<DropPreview?>(null);

  /// How many grids are sliding their icons now.
  static final sliding = ValueNotifier<int>(0);
  static final _sliding = <Object>{};

  /// Says whether [grid] is sliding its icons now.
  static void slidingIn(Object grid, bool now) {
    now ? _sliding.add(grid) : _sliding.remove(grid);
    sliding.value = _sliding.length;
  }

  /// How long an icon is held over another before the others make room for it there.
  static const holdToMakeRoom = Duration(milliseconds: 250);

  static Timer? _making;
  static String? _over;
  static int? _overAt;

  /// The icon in hand ([key]) is over the icon [over], at [index] of [grid]: held there for
  /// [holdToMakeRoom], the others make room for it there. Told again as the finger moves on
  /// it, which goes on with the same wait; but the icon may have slid to another place since
  /// the finger came over it (making room), which starts another.
  static void cameOver(String key, String grid, String over, int index) {
    if (_over == over && _overAt == index) return;
    _making?.cancel();
    _over = over;
    _overAt = index;
    _making = Timer(holdToMakeRoom, () {
      _making = null;
      _over = null;
      _overAt = null;
      if (dragging.value == key) room.value = DropPreview(key, grid, index);
    });
  }

  /// The icon in hand has left the icon [over] before the others made room.
  static void leftFrom(String over) {
    if (_over != over) return;
    _making?.cancel();
    _making = null;
    _over = null;
    _overAt = null;
  }

  /// The others go back to their places, and an icon held over another no longer makes room.
  static void closeRoom() {
    _making?.cancel();
    _making = null;
    _over = null;
    _overAt = null;
    room.value = null;
  }

  /// [items] as [grid] shows them: with the icon in hand in the gap made for it, if one is
  /// made there. [item] gives that icon when it is not among [items] (it came from elsewhere).
  static List<T> arranged<T>(
    List<T> items,
    String grid,
    String Function(T) keyOf,
    T? Function(String key) item,
  ) {
    final r = room.value;
    if (r == null || r.grid != grid) return items;
    final moved = items.where((i) => keyOf(i) == r.key).firstOrNull ?? item(r.key);
    if (moved == null) return items;
    final rest = [
      for (final i in items)
        if (keyOf(i) != r.key) i,
    ];
    return rest..insert(r.index.clamp(0, rest.length), moved);
  }
}

/// A dropped icon on its way to where it went. It flies from where it was let go of into its
/// place in a grid, whose tile is drawn once it is there ([claim]); else it shrinks into the
/// folder or the category that took it ([into]), or, when it went where nothing shows it, where
/// it was let go of.
abstract final class IconFlight {
  static _FlightState? _flying;
  static String? _key;
  static Rect? Function()? _place;

  /// Where the icon was dropped into, told by what took it: a folder's icon, a category in the
  /// bar.
  static Rect? into;

  /// Flies [icon] (the icon of [key], [size] across) from [from], a rectangle on the screen.
  static void start({
    required OverlayState overlay,
    required String key,
    required Widget icon,
    required double size,
    required Rect from,
  }) {
    _flying?._end();
    final to = into;
    into = null;
    _key = key;
    _place = null;
    IconMotion.landing.value = key;
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _Flight(
        overlay: overlay.context.findRenderObject() as RenderBox?,
        icon: icon,
        size: size,
        from: from,
        into: to,
        onDone: () {
          entry.remove();
          entry.dispose();
          if (_key == key) {
            _key = null;
            _place = null;
            if (IconMotion.landing.value == key) IconMotion.landing.value = null;
          }
        },
      ),
    );
    overlay.insert(entry);
  }

  /// The tile of [key], not drawn while its icon is on its way, tells where its icon is.
  static void claim(String key, Rect? Function() icon) {
    if (key == _key) _place = icon;
  }
}

class _Flight extends StatefulWidget {
  const _Flight({
    required this.overlay,
    required this.icon,
    required this.size,
    required this.from,
    required this.into,
    required this.onDone,
  });

  /// The overlay it is drawn on, whose place on the screen the icon's is measured from.
  final RenderBox? overlay;
  final Widget icon;
  final double size;
  final Rect from;
  final Rect? into;
  final VoidCallback onDone;

  @override
  State<_Flight> createState() => _FlightState();
}

class _FlightState extends State<_Flight> with SingleTickerProviderStateMixin {
  late final _progress = AnimationController.unbounded(vsync: this);
  Rect? Function()? _place;
  Rect? _last;
  bool _done = false;
  int _waited = 0;

  @override
  void initState() {
    super.initState();
    IconFlight._flying = this;
    _wait(Duration.zero);
  }

  /// Gives the grid two frames to build the icon's tile in its place, and the tile to say
  /// where that is.
  void _wait(Duration _) {
    if (!mounted || _done) return;
    final place = IconFlight._place;
    if (place == null && _waited++ < 2) {
      WidgetsBinding.instance.addPostFrameCallback(_wait);
      WidgetsBinding.instance.scheduleFrame();
      return;
    }
    _place = place;
    IconSprings.run(_progress, IconSprings.land, 1).whenCompleteOrCancel(_end);
  }

  void _end() {
    if (_done) return;
    _done = true;
    if (IconFlight._flying == this) IconFlight._flying = null;
    widget.onDone();
  }

  @override
  void dispose() {
    if (IconFlight._flying == this) IconFlight._flying = null;
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final overlay = widget.overlay;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _progress,
        builder: (context, _) {
          final t = _progress.value;
          final from = widget.from;
          final place = _place?.call();
          if (place != null) _last = place;
          // Into its place, at its size; else shrinking away, into what took it or where it is.
          final to = _last ?? widget.into ?? from;
          final toSize = _last != null ? to.width : 0.0;
          final center = Offset.lerp(from.center, to.center, t)!;
          final size = from.width + (toSize - from.width) * t;
          final at = overlay != null && overlay.attached ? overlay.globalToLocal(center) : center;
          return Stack(
            children: [
              Positioned(
                left: at.dx - widget.size / 2,
                top: at.dy - widget.size / 2,
                width: widget.size,
                height: widget.size,
                child: Transform.scale(scale: max(0.0, size / widget.size), child: widget.icon),
              ),
            ],
          );
        },
      ),
    );
  }
}
