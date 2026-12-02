import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../appearance.dart';
import '../native.dart';
import 'glass.dart';

/// The index strip as something pulled out of the category bar, which is at a side of the
/// screen ([child], filling this lane at that edge). Nothing of the strip shows until the bar
/// is pulled toward the icons: it then swells out of the bar where the finger is, parts from
/// it as a drop from a drop, and grows into the strip of letters. Without lifting, the finger
/// slides along it to a letter, whose apps show at once; letting go keeps them, and the strip
/// goes back into the bar. Letting go back over the bar is no letter after all.
///
/// The two are one piece of glass while they touch: the package blends the shapes in one
/// layer (its full glass only; with the lighter ones the strip slides out as a shape of its
/// own). For that the bar's own strip of glass is drawn here, at [track], not by the bar.
class IndexPull extends StatefulWidget {
  const IndexPull({
    super.key,
    required this.atLeft,
    required this.letters,
    required this.current,
    required this.onLetter,
    required this.onCancel,
    required this.onTouch,
    required this.onPull,
    required this.track,
    required this.child,
  });

  /// Whether the bar is at the left of the screen: the strip then comes out to its right.
  final bool atLeft;
  final List<String> letters;

  /// The letter whose apps are shown.
  final String? current;
  final ValueChanged<String> onLetter;
  final VoidCallback onCancel;

  /// A finger is down on the lane, and then it has begun to pull. The bar opens the category
  /// under a finger that rests on it, before a pull is known for one: the page puts the
  /// category of [onTouch] back at [onPull].
  final VoidCallback onTouch, onPull;

  /// Where the bar's strip of glass is in the lane, to draw it here; null when the bar draws
  /// its own glass, which the strip then cannot be one with.
  final Rect? track;
  final Widget child;

  @override
  State<IndexPull> createState() => IndexPullState();
}

class IndexPullState extends State<IndexPull> with SingleTickerProviderStateMixin {
  /// The strip: its width, the room it keeps from the bar once out, and at its ends.
  static const _width = 26.0, _gap = 16.0, _ends = 8.0;

  /// How big the drop is that swells out of the bar, before it draws out into the strip.
  static const _drop = 36.0;

  /// How near two shapes of glass are (logical pixels) when they begin to run together.
  static const _blend = 14.0;

  /// How far the finger pulls before the strip parts from the bar, and how far out the strip
  /// is by then (of its way), the rest being its own.
  static const _reach = 52.0, _held = 0.78;

  /// How far the glass may be drawn past the lane, toward the icons.
  static const _past = 96.0;

  /// How far out the strip is: 0 in the bar, 1 beside it. A spring takes it the last of the
  /// way out, a little too far and back, and all the way in.
  late final AnimationController _out = AnimationController.unbounded(vsync: this);

  /// Where the pull began, in the lane; null when there is none.
  Offset? _from;

  /// Where the finger last came down in the lane.
  Offset? _down;

  /// The lane's size, and the strip's place in it for the pull that is on, or was last.
  Size _lane = Size.zero;
  _Strip get _strip => _Strip(
    lane: _lane,
    count: widget.letters.length,
    atLeft: widget.atLeft,
    track: widget.track,
    from: _lastFrom,
  );

  /// Whether the strip has parted from the bar: the finger then picks letters.
  bool _parted = false;

  /// Whether the finger is back over the bar.
  bool _back = false;

  /// Where the finger is along the strip, while it picks.
  double? _touch;

  @visibleForTesting
  double get out => _out.value;

  void _spring(double to, {double velocity = 0}) {
    if (WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations) {
      _out.value = to;
      return;
    }
    const spring = SpringDescription(mass: 1, stiffness: 380, damping: 24);
    _out.animateWith(SpringSimulation(spring, _out.value, to, velocity));
  }

  void _start(DragStartDetails details) {
    if (widget.letters.isEmpty) return;
    _out.stop();
    // From where the finger came down, not from where the pull was known for one, which is
    // some way into it.
    final from = _down ?? details.localPosition;
    setState(() {
      _from = from;
      _lastFrom = from.dy;
      _parted = false;
      _back = false;
      _touch = null;
    });
    widget.onPull();
    // It is some way out by now.
    _move(details.localPosition);
  }

  /// The finger is at [at] in the lane.
  void _move(Offset at) {
    final from = _from;
    if (from == null) return;
    final strip = _strip;
    final pulled = (at.dx - from.dx) * (widget.atLeft ? 1 : -1);
    if (!_parted) {
      if (pulled < _reach) {
        _out.value = (pulled / _reach).clamp(0.0, 1.0) * _held;
        return;
      }
      _parted = true;
      HapticFeedback.mediumImpact();
      _spring(1, velocity: 7);
    }
    _back = pulled < _reach * 0.3;
    setState(() => _touch = at.dy);
    if (_back) return;
    final letters = widget.letters;
    final i = ((at.dy - strip.lettersTop) / strip.cell).floor().clamp(0, letters.length - 1);
    if (letters[i] != widget.current) {
      HapticFeedback.selectionClick();
      widget.onLetter(letters[i]);
    }
  }

  void _end() {
    if (_from == null) return;
    final cancelled = _parted && _back;
    _from = null;
    _parted = false;
    setState(() => _touch = null);
    _spring(0);
    if (cancelled) widget.onCancel();
  }

  /// The part of the lane told to Android as the app's own, in the screen's pixels.
  Rect? _excluded;

  /// Tells Android that a swipe in from the screen's edge over the bar is the app's: with
  /// gesture navigation it is Back otherwise, and the pull would never begin. Android takes
  /// 200 dp of an edge at most, and the bar is at the lane's bottom, so that is its bottom
  /// 200 dp.
  void _exclude(Duration _) {
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final lane = box.localToGlobal(Offset.zero) & box.size;
    final part = Rect.fromLTRB(lane.left, max(lane.top, lane.bottom - 200), lane.right, lane.bottom);
    final pixels = Rect.fromLTRB(
      part.left * ratio,
      part.top * ratio,
      part.right * ratio,
      part.bottom * ratio,
    );
    if (pixels == _excluded) return;
    _excluded = pixels;
    Native.excludeBackGesture([pixels]).catchError((Object e) => debugPrint('$e'));
  }

  @override
  void dispose() {
    if (_excluded != null) Native.excludeBackGesture(const []).catchError((Object e) => debugPrint('$e'));
    _out.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = Palette.onGlass(context);
    final look = GlassLook.of(context);
    final letters = widget.letters;
    return LayoutBuilder(
      builder: (context, box) {
        final lane = _lane = box.biggest;
        // Where the lane is may have changed whenever this is built.
        WidgetsBinding.instance.addPostFrameCallback(_exclude);
        return Listener(
          onPointerDown: (event) {
            _down = event.localPosition;
            widget.onTouch();
          },
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onHorizontalDragStart: _start,
            onHorizontalDragUpdate: (details) => _move(details.localPosition),
            onHorizontalDragEnd: (_) => _end(),
            onHorizontalDragCancel: _end,
            child: AnimatedBuilder(
              animation: _out,
              child: widget.child,
              builder: (context, bar) {
                final out = _out.value;
                final strip = _strip;
                final at = strip.at(out);
                final whole = strip.at(1);
                // The glass may reach past the lane, over the icons' edge.
                final shift = Offset(widget.atLeft ? 0 : _past, 0);
                final touch = _touch;
                final track = widget.track;
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      top: 0,
                      bottom: 0,
                      left: widget.atLeft ? 0 : -_past,
                      width: lane.width + _past,
                      child: IgnorePointer(
                        child: AdaptiveLiquidGlassLayer(
                          settings: look.settings(),
                          quality: look.quality,
                          blendAmount: _blend,
                          child: Stack(
                            children: [
                              if (track != null)
                                Positioned.fromRect(
                                  rect: track.shift(shift),
                                  child: GlassContainer(
                                    shape: LiquidRoundedSuperellipse(borderRadius: track.width / 2),
                                  ),
                                ),
                              if (out > 0.02)
                                Positioned.fromRect(
                                  rect: at.shift(shift),
                                  child: GlassContainer(
                                    shape: LiquidRoundedSuperellipse(borderRadius: at.width / 2),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(child: bar!),
                    // The letters come in once the strip is nearly whole. They are text alone,
                    // so they may fade.
                    if (out > _held && letters.isNotEmpty)
                      Positioned.fromRect(
                        rect: Rect.fromCenter(center: at.center, width: _width, height: whole.height),
                        child: IgnorePointer(
                          child: Opacity(
                            opacity: ((out - 0.86) / 0.12).clamp(0.0, 1.0),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: _ends),
                              child: Column(
                                children: [
                                  for (final l in letters)
                                    SizedBox(
                                      height: strip.cell,
                                      child: Center(
                                        child: Text(
                                          l,
                                          style: TextStyle(
                                            fontSize: min(11, strip.cell * 0.75),
                                            height: 1,
                                            fontWeight: l == widget.current && _parted
                                                ? FontWeight.bold
                                                : FontWeight.w500,
                                            color: l == widget.current && _parted
                                                ? palette.text
                                                : palette.dim,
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
                    // The letter under the finger, beside the strip, over the icons.
                    if (touch != null && !_back && widget.current != null)
                      Positioned(
                        left: widget.atLeft ? whole.right + 6 : null,
                        right: widget.atLeft ? null : lane.width - whole.left + 6,
                        top: touch.clamp(whole.top, whole.bottom) - 28,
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
                );
              },
            ),
          ),
        );
      },
    );
  }

  /// Where the last pull began: the strip goes back into the bar there.
  double _lastFrom = 0;
}

/// Where the strip is in the lane, for how far out it is.
class _Strip {
  _Strip({
    required this.lane,
    required this.count,
    required this.atLeft,
    required this.track,
    required this.from,
  });
  final Size lane;
  final int count;
  final bool atLeft;
  final Rect? track;

  /// Where along the lane the pull began.
  final double from;

  /// A letter's height, and the strip's when it is whole.
  late final double cell = count == 0 ? 20 : min(20.0, (lane.height - 2 * IndexPullState._ends) / count);
  late final double height = cell * count + 2 * IndexPullState._ends;

  /// The strip when it is whole: around where the pull began, as far as the lane lets it.
  late final double _restY = height >= lane.height
      ? lane.height / 2
      : from.clamp(height / 2, lane.height - height / 2);
  double get lettersTop => _restY - height / 2 + IndexPullState._ends;

  /// The strip, [out] of its way out of the bar (0 in it, 1 beside it; a spring may take it
  /// a little past either). It leaves the bar's middle line where the finger is, small, and
  /// grows to its whole height as it goes.
  Rect at(double out) {
    final track = this.track;
    final home = track?.center.dx ?? lane.width / 2;
    final halfBar = (track?.width ?? 50) / 2;
    final away = (halfBar + IndexPullState._gap + IndexPullState._width / 2) * (atLeft ? 1 : -1);
    // A round drop while the finger holds it to the bar; let go of, it draws out into the
    // strip.
    const held = IndexPullState._held;
    final grown = Curves.easeOutCubic.transform(((out - held) / (1 - held)).clamp(0.0, 1.0));
    final small = min(height, IndexPullState._drop);
    final startY = track == null || track.height <= small
        ? from
        : from.clamp(track.top + small / 2, track.bottom - small / 2);
    return Rect.fromCenter(
      center: Offset(home + away * out, startY + (_restY - startY) * grown),
      width: IndexPullState._drop + (IndexPullState._width - IndexPullState._drop) * grown,
      height: small + (height - small) * grown,
    );
  }
}
