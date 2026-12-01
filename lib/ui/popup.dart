import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../appearance.dart';

/// A small menu card next to a rectangle on screen (the icon that was long pressed), as Smart
/// Launcher's icon popup: above the icon when there is room, else below, centred on it and
/// kept on screen. It grows out of the icon.
///
/// [children] gets the popup's context: pop it to close the popup. With [hold], the popup
/// opens while the finger is still down (see [MenuHold]).
Future<void> showPopup(
  BuildContext context, {
  required Rect anchor,
  required List<Widget> Function(BuildContext popup) children,
  MenuHold? hold,
}) {
  final navigator = Navigator.of(context);
  final themes = InheritedTheme.capture(from: context, to: navigator.context);
  final barrier = Palette.of(context).dimBehindGlass(regular: _barrier);
  Widget card(BuildContext popup) => _PopupCard(children: children(popup));
  if (hold == null) {
    return navigator.push(_PopupRoute(anchor: anchor, themes: themes, barrier: barrier, builder: card));
  }

  // Pushing a route cancels every pointer that is down, which would end the drag: until the
  // finger lifts, the popup is drawn straight on the overlay, and ignores touches.
  final preview = GlobalKey<_HeldPopupState>();
  final entry = OverlayEntry(
    builder: (_) => _HeldPopup(
      key: preview,
      anchor: anchor,
      barrier: barrier,
      child: Builder(builder: card),
    ),
  );
  navigator.overlay!.insert(entry);
  hold._cancel = () {
    final state = preview.currentState;
    state == null ? entry.remove() : state.close().whenComplete(entry.remove);
  };
  hold._release = () {
    // The real popup takes over, already open, in the same frame.
    navigator.push(
      _PopupRoute(anchor: anchor, themes: themes, barrier: barrier, builder: card, instant: true),
    );
    entry.remove();
  };
  return Future.value();
}

/// A menu item, as on iOS: the label, then its icon at the end; red when [destructive]. It
/// closes the popup ([popup] is its context), then runs [action].
Widget popupItem(
  BuildContext popup,
  IconData icon,
  String label,
  VoidCallback action, {
  bool destructive = false,
}) {
  final color = destructive ? CupertinoColors.systemRed : null;
  return InkWell(
    onTap: () {
      Navigator.pop(popup);
      action();
    },
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: TextStyle(fontSize: 16, color: color)),
          ),
          const SizedBox(width: 12),
          Icon(icon, size: 20, color: color),
        ],
      ),
    ),
  );
}

/// Between groups of rows in a popup: a band rather than a line, as in iOS's menus.
Widget popupGap(BuildContext context) =>
    Container(height: 8, color: Palette.of(context).text.withValues(alpha: 0.07));

/// A long press menu opened with the finger still down. It shows at once; [cancel] closes it
/// when the finger moves on to drag the item, and [release] keeps it open when the finger
/// lifts without moving.
class MenuHold {
  VoidCallback? _cancel;
  VoidCallback? _release;
  bool _done = false;

  void cancel() {
    if (_done) return;
    _done = true;
    _cancel?.call();
  }

  void release() {
    if (_done) return;
    _done = true;
    _release?.call();
  }
}

/// The dim behind a popup, as the glass is in the middle of the slider (see
/// [Palette.dimBehindGlass]).
const _barrier = Color(0x33000000);

/// The popup's width (narrower on a screen that cannot fit it).
const popupWidth = 264.0;

/// The scale/fade origin: the anchor's centre, as an alignment of the whole screen.
Alignment _origin(Rect anchor, Size screen) => Alignment(
  (anchor.center.dx / screen.width * 2 - 1).clamp(-1.0, 1.0),
  (anchor.center.dy / screen.height * 2 - 1).clamp(-1.0, 1.0),
);

class _PopupRoute extends PopupRoute<void> {
  _PopupRoute({
    required this.anchor,
    required this.themes,
    required this.barrier,
    required this.builder,
    this.instant = false,
  });
  final Rect anchor;
  final Color barrier;
  final CapturedThemes themes;
  final WidgetBuilder builder;

  /// Shown at once (taking over from the popup drawn while the finger was down).
  final bool instant;

  @override
  Color? get barrierColor => barrier;
  @override
  bool get barrierDismissible => true;
  @override
  String? get barrierLabel => 'Close menu';
  @override
  Duration get transitionDuration => instant ? Duration.zero : const Duration(milliseconds: 160);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 120);

  @override
  Widget buildPage(BuildContext context, Animation<double> animation, Animation<double> secondary) =>
      themes.wrap(
        _PopupPlacement(
          anchor: anchor,
          child: Builder(builder: builder),
        ),
      );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondary,
    Widget child,
  ) => growGlass(animation, alignment: _origin(anchor, MediaQuery.sizeOf(context)), from: 0.85, child: child);
}

/// Grows glass ([child]) in from [from] of its size at [alignment], and out again, fading it
/// with [animation]. Liquid Glass's own fade (materialize), not a fading layer: glass in a
/// fading layer sees only what is in that layer, not the wallpaper behind it, so it came in
/// flat grey and turned to glass only once the fade was over.
Widget growGlass(
  Animation<double> animation, {
  required Alignment alignment,
  required double from,
  required Widget child,
}) => GlassMaterializeTransition(
  animation: animation,
  alignment: alignment,
  scaleFrom: from,
  contentSigma: 0, // no blur over the content as it comes in: one layer less a frame
  child: child,
);

/// The popup while the finger is down: looks like the route that replaces it.
class _HeldPopup extends StatefulWidget {
  const _HeldPopup({super.key, required this.anchor, required this.barrier, required this.child});
  final Rect anchor;
  final Color barrier;
  final Widget child;

  @override
  State<_HeldPopup> createState() => _HeldPopupState();
}

class _HeldPopupState extends State<_HeldPopup> with SingleTickerProviderStateMixin {
  late final _shown = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 160),
    reverseDuration: const Duration(milliseconds: 120),
  )..forward();

  TickerFuture close() => _shown.reverse();

  @override
  void dispose() {
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curve = CurvedAnimation(parent: _shown, curve: Curves.easeOutCubic);
    return IgnorePointer(
      child: Stack(
        children: [
          Positioned.fill(
            child: FadeTransition(
              opacity: curve,
              child: ColoredBox(color: widget.barrier),
            ),
          ),
          Positioned.fill(
            child: growGlass(
              _shown,
              alignment: _origin(widget.anchor, MediaQuery.sizeOf(context)),
              from: 0.85,
              child: _PopupPlacement(anchor: widget.anchor, child: widget.child),
            ),
          ),
        ],
      ),
    );
  }
}

/// Lays the card out next to the anchor.
class _PopupPlacement extends StatelessWidget {
  const _PopupPlacement({required this.anchor, required this.child});
  final Rect anchor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomSingleChildLayout(
      delegate: _PopupLayout(anchor, MediaQuery.paddingOf(context)),
      child: child,
    );
  }
}

class _PopupLayout extends SingleChildLayoutDelegate {
  _PopupLayout(this.anchor, this.insets);
  final Rect anchor;
  final EdgeInsets insets;

  static const _gap = 8.0;
  static const _margin = 8.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => BoxConstraints.loose(
    Size(
      min(popupWidth, constraints.maxWidth - 2 * _margin),
      max(0.0, constraints.maxHeight - insets.vertical - 2 * _margin),
    ),
  );

  @override
  Offset getPositionForChild(Size size, Size child) {
    final x = (anchor.center.dx - child.width / 2).clamp(
      _margin,
      max(_margin, size.width - child.width - _margin),
    );
    final top = insets.top + _margin;
    final bottom = size.height - insets.bottom - _margin;
    var y = anchor.top - _gap - child.height; // above the icon
    if (y < top) y = anchor.bottom + _gap; // else below it
    return Offset(x.toDouble(), y.clamp(top, max(top, bottom - child.height)).toDouble());
  }

  @override
  bool shouldRelayout(_PopupLayout old) => anchor != old.anchor || insets != old.insets;
}

class _PopupCard extends StatelessWidget {
  const _PopupCard({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    // A Liquid Glass platter, as iOS's context menus; its rows are plain (no glass in glass).
    return MenuGlass(
      radius: 26,
      child: Material(
        type: MaterialType.transparency,
        // A fixed width: sizing it to its content made it resize as the content came in.
        child: SizedBox(
          width: popupWidth,
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
            ),
          ),
        ),
      ),
    );
  }
}

/// The glass of a menu or folder: Liquid Glass with a thicker tint over it, so the text on it
/// stays readable over a busy wallpaper, as iOS's menus.
class MenuGlass extends StatelessWidget {
  const MenuGlass({super.key, required this.radius, required this.child});
  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GlassContainer(
      shape: LiquidRoundedSuperellipse(borderRadius: radius),
      child: ClipRSuperellipse(
        borderRadius: BorderRadius.circular(radius),
        child: ColoredBox(color: Palette.of(context).menu, child: child),
      ),
    );
  }
}
