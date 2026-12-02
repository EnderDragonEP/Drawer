import 'dart:async';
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
/// screen ([bar], filling this lane at that edge). Nothing of the strip shows until the bar
/// is pulled toward the icons: the lens that the bar lifts under a finger then comes out of
/// the bar, parts from it as a drop from a drop, and draws out into the strip of letters.
/// Without lifting, the finger slides along it to a letter, whose apps show at once; letting
/// go keeps them, and the strip goes back into the bar. Letting go back over the bar is no
/// letter after all.
///
/// The lens is the package's, in its segmented control, which cannot let it leave the bar.
/// So it is handed over: once the touch is a pull, the bar is built anew, without the lens
/// (see [bar]), and a piece of glass of this widget's is put where the lens was ([lens]),
/// which is what comes out. A bar that cannot say where its lens is (the package's tab bar,
/// for more than six categories) keeps it, and a drop swells out where the finger is.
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
    required this.lens,
    required this.bar,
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

  /// Where the bar's lifted lens is in the lane right now: over the category that is open.
  /// Null from a bar whose lens cannot be taken over.
  final Rect? Function() lens;

  /// The bar, for the count of pulls so far: a bar with a new count is one built anew, which
  /// has no lens up, though the finger that lifted it is still down.
  final Widget Function(int pulls) bar;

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

  /// How many pulls there have been (see [IndexPull.bar]), and where the bar's lens was when
  /// the last began, if the bar could say.
  int _pulls = 0;
  Rect? _lens;

  /// The lane's size, and the strip's place in it for the pull that is on, or was last.
  Size _lane = Size.zero;
  _Strip get _strip => _Strip(
    lane: _lane,
    count: widget.letters.length,
    atLeft: widget.atLeft,
    track: widget.track,
    from: _lastFrom,
    // Lifted as the lens while the finger holds it; let go of, it goes back in as the pill
    // the lens rests as, inside the bar.
    lens: _from != null ? _lens : _lens?.deflate(8),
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
    // Where the lens is now: the page may put another category back at onPull.
    final lens = widget.lens();
    setState(() {
      _from = from;
      _lastFrom = from.dy;
      _lens = lens;
      _pulls++;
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
    final pulled = (at.dx - from.dx) * (widget.atLeft ? 1 : -1);
    if (!_parted) {
      if (pulled < _reach) {
        _out.value = (pulled / _reach).clamp(0.0, 1.0) * _held;
        return;
      }
      _parted = true;
      HapticFeedback.mediumImpact();
      _spring(1, velocity: 7);
      // The first letter's apps a moment later: building their page takes the frames the
      // strip needs to draw out in.
      _picking = WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations;
      _pick?.cancel();
      if (!_picking) {
        _pick = Timer(const Duration(milliseconds: 160), () {
          if (!mounted || !_parted) return;
          setState(() => _picking = true);
          _pickLetter();
        });
      }
    }
    _back = pulled < _reach * 0.3;
    setState(() => _touch = at.dy);
    if (_picking) _pickLetter();
  }

  /// Whether the letter under the finger opens its apps yet, and the wait for that.
  bool _picking = false;
  Timer? _pick;

  /// Opens the apps of the letter under the finger, unless the finger is back over the bar.
  void _pickLetter() {
    final at = _touch;
    if (at == null || _back) return;
    final strip = _strip;
    final letters = widget.letters;
    final i = ((at - strip.lettersTop) / strip.cell).floor().clamp(0, letters.length - 1);
    if (letters[i] != widget.current) {
      HapticFeedback.selectionClick();
      widget.onLetter(letters[i]);
    }
  }

  void _end() {
    if (_from == null) return;
    final cancelled = _parted && _back;
    // Let go of before the first letter opened: it opens now.
    _pick?.cancel();
    if (_parted && !_picking) _pickLetter();
    _from = null;
    _parted = false;
    _picking = false;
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
    _pick?.cancel();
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
              child: widget.bar(_pulls),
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
                              // In the lens's place from the moment the pull begins.
                              if (out > 0.02 || (_from != null && _lens != null))
                                Positioned.fromRect(
                                  rect: at.shift(shift),
                                  child: GlassContainer(
                                    // With round ends, as a drop: a superellipse's are squarer.
                                    shape: LiquidRoundedRectangle(borderRadius: at.shortestSide / 2),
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
                    if (touch != null && !_back && _picking && widget.current != null)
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
    required this.lens,
  });
  final Size lane;
  final int count;
  final bool atLeft;
  final Rect? track;

  /// What comes out of the bar, as it is in it: the bar's lens. Null for a drop that swells
  /// out where the pull began.
  final Rect? lens;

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
  /// a little past either). It leaves the bar as the lens, where the lens is, or as a small
  /// drop on the bar's middle line where the finger is; parted from the bar, it draws out to
  /// its whole height.
  Rect at(double out) {
    final track = this.track;
    final lens = this.lens;
    if (lens != null) {
      const held = IndexPullState._held;
      final grown = Curves.easeOutCubic.transform(((out - held) / (1 - held)).clamp(0.0, 1.0));
      final away =
          ((track?.width ?? lens.width) / 2 + IndexPullState._gap + IndexPullState._width / 2) *
          (atLeft ? 1 : -1);
      // Coming out, the lens draws in to a drop: smaller, and rounder.
      final drawn = (out / held).clamp(0.0, 1.0);
      final width = lens.width + (IndexPullState._drop + 8 - lens.width) * drawn;
      final height = lens.height + (IndexPullState._drop + 16 - lens.height) * drawn;
      return Rect.fromCenter(
        center: Offset(lens.center.dx + away * out, lens.center.dy + (_restY - lens.center.dy) * grown),
        width: width + (IndexPullState._width - width) * grown,
        height: height + (this.height - height) * grown,
      );
    }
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
