import 'dart:async';
import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../l10n/labels.dart';
import '../appearance.dart';
import '../categories.dart';
import '../native.dart';
import '../store.dart';
import 'glass.dart';
import 'sheets.dart';
import 'tiles.dart';

/// The bar of category icons at a side of the screen: a strip of glass with an icon for each
/// category, filling this lane at that edge, at its bottom, near the thumb. Its categories
/// share its length, however many there are, so it never scrolls: their slots get shorter and
/// their icons smaller.
///
/// The open category sits on a pill, a wash of the tint. A finger on the bar lifts the pill
/// off as a lens of clear glass, which goes under the finger and follows it along the bar.
/// Dragged along the bar, the lens opens each category it comes over, at once; a finger that
/// only comes down and lets go (a tap) opens the category it is on as it lets go. A finger
/// held still opens that category's menu, and an icon dropped on a category moves there
/// ([CategorySlot]).
///
/// The lens is an element of its own here, not a part of a control of the package's that
/// would keep it in the bar: it is the package's lens itself ([AnimatedGlassIndicator], which
/// its tab bar and segmented control are built with), put where this widget wants it. So it
/// can leave the bar. With [letters], pulling it toward the icons, from wherever it is along
/// the bar, takes it out of the bar, and it draws out into the index strip; without lifting,
/// the finger slides along that to a letter, whose apps show at once ([onLetter]). Pulled
/// back to the bar, still held, the strip is the lens again, on the bar under the finger,
/// and the letter's apps are left ([onLeave]). Let go of on a letter, its apps stay, and the
/// lens goes back into the bar.
class SideBar extends StatefulWidget {
  const SideBar({
    super.key,
    required this.store,
    required this.current,
    required this.onOpen,
    required this.atLeft,
    this.letters = const [],
    this.letter,
    this.onLetter,
    this.onLeave,
  });

  final DrawerStore store;

  /// The open category.
  final String? current;
  final void Function(String id) onOpen;

  /// Whether the bar is at the left of the screen: the index strip then comes out to its
  /// right.
  final bool atLeft;

  /// The index letters, for a bar that the index strip is pulled out of; none for one that
  /// it is not.
  final List<String> letters;

  /// The letter whose apps show instead of a category's. No category is then marked as the
  /// open one.
  final String? letter;
  final ValueChanged<String>? onLetter;
  final VoidCallback? onLeave;

  /// The strip of glass: how wide it is, how long a category's slot in it is while there is
  /// room for all of them, and the room it keeps between its edge and its pill.
  static const _width = 56.0, _slot = 60.0, _inset = 4.0;

  /// The room the bar keeps beside itself, and above and below.
  static const _beside = 12.0, _ends = 12.0;

  /// How wide the bar's lane is.
  static const laneWidth = _width + 2 * _beside;

  /// How much height a bar of [count] categories takes, with the room around it, while there
  /// is that much: in less, its categories share what there is.
  static double extent(int count) => 2 * _ends + 2 * _inset + count * _slot;

  /// Where the strip of glass of a bar of [count] categories is in its [lane].
  static Rect track(int count, Size lane) {
    final slot = min(_slot, (lane.height - 2 * _ends - 2 * _inset) / max(1, count));
    final height = slot * count + 2 * _inset;
    return Rect.fromLTWH((lane.width - _width) / 2, lane.height - _ends - height, _width, height);
  }

  @override
  State<SideBar> createState() => SideBarState();
}

class SideBarState extends State<SideBar> with TickerProviderStateMixin {
  /// The index strip: its width, the room it keeps from the bar once out, and at its ends.
  static const _stripWidth = 26.0, _gap = 16.0, _stripEnds = 8.0;

  /// How big the drop is that the lens draws in to as it leaves the bar.
  static const _drop = Size(44, 52);

  /// How far the finger pulls before the lens parts from the bar, how far out the lens is by
  /// then (of its way), the rest being its own, and how near the bar the finger comes back
  /// before the strip is the lens again.
  static const _reach = 52.0, _held = 0.78, _backAt = 20.0;

  /// How the lens follows the finger, closely, and how it settles when let go of, with a
  /// little too far and back.
  static const _follow = SpringDescription(mass: 1, stiffness: 1200, damping: 64);
  static const _settle = SpringDescription(mass: 1, stiffness: 380, damping: 24);

  /// Where the lens is along the bar, in slots: 0 over the first category.
  late final _Sprung _pos = _Sprung(_openIndex.toDouble());

  /// How far the lens is lifted off the bar: 0 the pill at rest, 1 the lens under a finger.
  late final AnimationController _lift = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
    reverseDuration: const Duration(milliseconds: 260),
  );

  /// How far out of the bar the lens is: 0 on it, 1 beside it, as the index strip.
  final _Sprung _out = _Sprung(0);

  /// Moves [_pos] and [_out] on their springs, frame by frame, while either has somewhere to
  /// go, and tells what draws them ([_frame]). One clock for both, which a new place to go
  /// to does not start again: a finger says where it is many times a frame, and a spring
  /// begun anew each time would never get a frame's worth of going.
  late final Ticker _clock = createTicker(_tick);
  Duration _ticked = Duration.zero;
  final _frame = ValueNotifier<int>(0);

  void _tick(Duration elapsed) {
    final seconds = (elapsed - _ticked).inMicroseconds / Duration.microsecondsPerSecond;
    _ticked = elapsed;
    _pos.step(seconds);
    _out.step(seconds);
    _frame.value++;
    if (_pos.resting && _out.resting) _clock.stop();
  }

  List<Category> get _categories => widget.store.categories;
  int get _openIndex => max(0, _categories.indexWhere((c) => c.id == widget.current));
  bool get _pulls => widget.letters.isNotEmpty && widget.onLetter != null;

  /// The finger on the bar, if one is: which, where it came down and where it is, in the
  /// lane.
  int? _pointer;
  Offset _down = Offset.zero, _finger = Offset.zero;

  /// Whether the finger has moved, and the wait for a finger that has not: its category's
  /// menu, after which the touch does nothing more.
  bool _moved = false, _menuShown = false;
  Timer? _menu;

  /// Whether the finger drags the lens along the bar, which opens the categories it comes
  /// over as it does: from when it has moved along the bar more than across it (across is a
  /// pull for the index strip, which opens no category on its way), or is over another
  /// category than it came down on ([_downOn]).
  bool _sliding = false;
  int _downOn = 0;

  /// The category that shows for this touch: the open one when it came down (none while a
  /// letter's apps showed), then the last it opened.
  String? _shown;

  /// Whether the lens has parted from the bar and is the index strip, and where along the
  /// lane the finger was when it did: the strip is around there.
  bool _parted = false;
  double _stripY = 0;

  /// Where the finger is along the strip, while it picks.
  double? _touch;

  /// Whether the letter under the finger opens its apps yet, and the wait for that.
  bool _picking = false;
  Timer? _pick;

  /// The lane, and the bar's strip of glass and a slot's length in it, as last laid out.
  Size _lane = Size.zero;
  Rect _track = Rect.zero;
  double _slotExtent = SideBar._slot;

  @visibleForTesting
  double get out => _out.value;

  @visibleForTesting
  double get lift => _lift.value;

  @visibleForTesting
  double get position => _pos.value;

  bool get _still => WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations;

  /// Sends [value] to [to] on [spring], with a [kick] of speed on top of what it has.
  void _spring(_Sprung value, double to, {SpringDescription spring = _settle, double kick = 0}) {
    value
      ..spring = spring
      ..target = to
      ..velocity += kick;
    if (_still) {
      value.jump(to);
      _frame.value++;
    } else if (!_clock.isActive) {
      _ticked = Duration.zero;
      _clock.start();
    }
  }

  /// Where along the bar, in slots, a finger at [y] in the lane is.
  double _posAt(double y) {
    final last = max(0, _categories.length - 1).toDouble();
    return ((y - _track.top - SideBar._inset) / _slotExtent - 0.5).clamp(0.0, last);
  }

  _Strip get _strip => _Strip(
    lane: _lane,
    count: widget.letters.length,
    atLeft: widget.atLeft,
    track: _track,
    around: _stripY,
    lens: _onBar(_pos.value, _lift.value),
  );

  /// The lens on the bar: the pill, grown as it is lifted.
  Rect _onBar(double pos, double lift) {
    final last = max(0, _categories.length - 1).toDouble();
    final pill = Rect.fromLTWH(
      _track.left + SideBar._inset,
      _track.top + SideBar._inset + _slotExtent * pos.clamp(0.0, last),
      _track.width - 2 * SideBar._inset,
      _slotExtent,
    );
    return Rect.fromLTRB(
      pill.left - 6 * lift,
      pill.top - 10 * lift,
      pill.right + 6 * lift,
      pill.bottom + 10 * lift,
    );
  }

  @override
  void didUpdateWidget(SideBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Another category is open (a swipe between pages): the pill goes there.
    if (_pointer == null && !_homeAfter && _resting != _openIndex) _rest(_openIndex);
  }

  /// Where the lens was last sent to rest, and sending it there.
  late int _resting = _openIndex;
  void _rest(int index) {
    _resting = index;
    _spring(_pos, index.toDouble());
  }

  void _onDown(PointerDownEvent event, Offset origin) {
    if (_categories.isEmpty) return;
    // A finger whose end was never told is over.
    if (_pointer != null) _release(cancelled: true);
    _pointer = event.pointer;
    _down = _finger = event.localPosition + origin;
    _moved = _menuShown = _parted = _picking = _sliding = false;
    _downOn = _over(_finger.dy);
    _shown = widget.letter == null ? widget.current : null;
    _lift.forward();
    _spring(_pos, _posAt(_finger.dy), spring: _follow);
    _menu?.cancel();
    _menu = Timer(const Duration(milliseconds: 500), _showMenu);
    setState(() => _touch = null);
  }

  void _onMove(PointerMoveEvent event, Offset origin) {
    if (event.pointer != _pointer || _menuShown) return;
    final at = _finger = event.localPosition + origin;
    if (!_moved && (at - _down).distance > 12) {
      _moved = true;
      _menu?.cancel();
    }
    final pulled = (at.dx - _down.dx) * (widget.atLeft ? 1 : -1);
    if (_pulls) {
      if (!_parted) {
        if (pulled >= _reach) {
          _part(at);
        } else {
          _spring(_out, max(0.0, pulled) / _reach * _held, spring: _follow);
        }
      } else if (pulled <= _backAt) {
        _join(at, pulled);
      }
    }
    if (_parted) {
      setState(() => _touch = at.dy);
      if (_picking) _pickLetter();
    } else {
      _spring(_pos, _posAt(at.dy), spring: _follow);
      // Not while the lens is on its way out of the bar.
      if (pulled <= _backAt) _slide(at);
    }
  }

  /// Which category a finger at [y] in the lane is over.
  int _over(double y) => _posAt(y).round().clamp(0, _categories.length - 1);

  /// The lens is dragged along the bar: the category it is over opens, at once.
  void _slide(Offset at) {
    final i = _over(at.dy);
    if (!_sliding) {
      final along = (at.dy - _down.dy).abs(), across = (at.dx - _down.dx).abs();
      if (i == _downOn && !(_moved && along > across)) return;
      _sliding = true;
    }
    _show(i);
  }

  /// Opens the category at [index], unless it is the one that shows.
  void _show(int index) {
    final id = _categories[index].id;
    if (id == _shown) return;
    _shown = id;
    HapticFeedback.selectionClick();
    widget.onOpen(id);
  }

  /// The lens parts from the bar, and draws out into the index strip around the finger.
  void _part(Offset at) {
    _menu?.cancel();
    HapticFeedback.mediumImpact();
    setState(() {
      _parted = true;
      _stripY = at.dy;
      _touch = at.dy;
      // The first letter's apps a moment later: building their page takes the frames the
      // strip needs to draw out in.
      _picking = _still;
    });
    _spring(_out, 1, kick: 7);
    _pick?.cancel();
    if (_picking) {
      _pickLetter();
    } else {
      _pick = Timer(const Duration(milliseconds: 160), () {
        if (!mounted || !_parted) return;
        setState(() => _picking = true);
        _pickLetter();
      });
    }
  }

  /// The finger is back at the bar, still down: the strip is the lens again, on the bar
  /// under the finger, and the letter's apps are left.
  void _join(Offset at, double pulled) {
    _pick?.cancel();
    HapticFeedback.lightImpact();
    setState(() {
      _parted = false;
      _picking = false;
      _touch = null;
    });
    _spring(_out, max(0.0, pulled) / _reach * _held, spring: _follow);
    _spring(_pos, _posAt(at.dy), spring: _follow);
    widget.onLeave?.call();
    // The open category shows again.
    _shown ??= widget.current;
  }

  /// Opens the apps of the letter under the finger.
  void _pickLetter() {
    final at = _touch;
    if (at == null) return;
    final strip = _strip;
    final letters = widget.letters;
    final i = ((at - strip.lettersTop) / strip.cell).floor().clamp(0, letters.length - 1);
    if (letters[i] != widget.letter) {
      HapticFeedback.selectionClick();
      widget.onLetter?.call(letters[i]);
    }
  }

  void _onUp(PointerEvent event, {bool cancelled = false}) {
    if (event.pointer == _pointer) _release(cancelled: cancelled);
  }

  void _release({required bool cancelled}) {
    _pointer = null;
    _menu?.cancel();
    _pick?.cancel();
    if (_parted) {
      // On a letter: its apps stay (they open now, if they had not yet), and the lens goes
      // back into the bar, where it left it.
      if (!cancelled && !_picking) _pickLetter();
      _parted = false;
      _picking = false;
      _spring(_out, 0);
      _lift.animateBack(0, duration: const Duration(milliseconds: 420), curve: const Interval(0.5, 1));
      _homeAfter = true;
    } else {
      _spring(_out, 0);
      if (_menuShown || cancelled) {
        _rest(_openIndex);
      } else {
        // On the bar: the category the lens is over opens, if it has not yet (a tap), and
        // the lens rests there.
        final i = _over(_finger.dy);
        _rest(i);
        _show(i);
      }
      _lift.reverse();
    }
    setState(() => _touch = null);
  }

  /// Whether the lens goes to the open category once it is down, unseen: after it was the
  /// index strip, it is back where it left the bar, which need not be there.
  bool _homeAfter = false;

  void _onLift(AnimationStatus status) {
    if (status != AnimationStatus.dismissed || !_homeAfter || _pointer != null) return;
    _homeAfter = false;
    _resting = _openIndex;
    _pos.jump(_openIndex.toDouble());
    _frame.value++;
  }

  /// A finger held still on a category: its menu. The lens goes down, and the touch does
  /// nothing more.
  void _showMenu() {
    if (!mounted || _pointer == null || _moved || _parted) return;
    _menuShown = true;
    HapticFeedback.mediumImpact();
    final i = _over(_finger.dy);
    _spring(_out, 0);
    _rest(_openIndex);
    _lift.reverse();
    showCategoryMenu(context, widget.store, _categories[i].id);
  }

  /// The part of the lane told to Android as the app's own, in the screen's pixels; null
  /// when none is.
  Rect? _excluded;

  /// Tells Android that a swipe in from the screen's edge over the bar is the app's: with
  /// gesture navigation it is Back otherwise, and a pull would never begin. Android takes
  /// 200 dp of an edge at most, and the bar is at the lane's bottom, so that is its bottom
  /// 200 dp. Only for a bar that the index strip is pulled out of.
  ///
  /// Not while a letter's apps are shown: a swipe in from the edge is then Back, which leaves
  /// them (a pull for another letter begins further in, on the bar's icons).
  void _exclude(Duration _) {
    if (!mounted) return;
    if (!_pulls || (widget.letter != null && _pointer == null)) {
      if (_excluded == null) return;
      _excluded = null;
      Native.excludeBackGesture(const []).catchError((Object e) => debugPrint('$e'));
      return;
    }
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
  void initState() {
    super.initState();
    _lift.addStatusListener(_onLift);
  }

  @override
  void dispose() {
    if (_excluded != null) Native.excludeBackGesture(const []).catchError((Object e) => debugPrint('$e'));
    _menu?.cancel();
    _pick?.cancel();
    _clock.dispose();
    _frame.dispose();
    _lift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final categories = _categories;
    if (categories.isEmpty) return const SizedBox.shrink();
    final count = categories.length;
    final letters = widget.letters;
    return LayoutBuilder(
      builder: (context, box) {
        final lane = _lane = box.biggest;
        final track = _track = SideBar.track(count, lane);
        final slot = _slotExtent = (track.height - 2 * SideBar._inset) / count;
        final labels = store.categoryLabels && slot >= 44;
        // Where the lane is may have changed whenever this is built.
        WidgetsBinding.instance.addPostFrameCallback(_exclude);
        // Touches are the bar's over its strip of glass, to the lane's sides.
        final hit = Rect.fromLTRB(0, track.top - 6, lane.width, min(lane.height, track.bottom + 6));
        final column = track.deflate(SideBar._inset).shift(-hit.topLeft);
        return AnimatedBuilder(
          animation: Listenable.merge([_frame, _lift]),
          // The slots that take a dropped icon, and say what each category is: the same
          // whatever the lens does.
          child: Column(
            children: [
              for (final c in categories)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: c.id == widget.current && widget.letter == null,
                    label: c.name,
                    onTap: () => widget.onOpen(c.id),
                    child: CategorySlot(store: store, category: c, menu: false),
                  ),
                ),
            ],
          ),
          builder: (context, slots) {
            final palette = Palette.onGlass(context);
            final quality =
                GlassLook.of(context).quality ??
                GlassTheme.maybeOf(context)?.data.qualityFor(context) ??
                GlassQuality.standard;
            final pos = _pos.value.clamp(0.0, count - 1.0);
            final lift = _lift.value;
            final out = _out.value;
            // How much the lens is off the bar: none of it marks a category then.
            final gone = (out / _held).clamp(0.0, 1.0);
            // No category is the open one while a letter's apps show: only a lens that a
            // finger holds over one marks it.
            final mark = (widget.letter != null ? lift : 1.0) * (1 - gone);
            final strip = _strip;
            final lens = out > 0.001 ? strip.at(out) : _onBar(pos, lift);
            final whole = strip.at(1);
            final touch = _touch;
            // The lens stretches with its speed along the bar, as the package's does.
            final speed = _pos.velocity * 2 / max(1, count - 1);
            final iconSize = (slot - 10).clamp(10.0, labels ? 24.0 : 27.5);
            return Stack(
              clipBehavior: Clip.none,
              children: [
                // Each with a key: they come and go around the one that follows the finger,
                // which has to stay the same one for as long as the finger is down.
                Positioned.fromRect(
                  key: const ValueKey('track'),
                  rect: track,
                  child: const Glass(radius: SideBar._width / 2),
                ),
                // The pill the lens rests as, under the icons: the package's own, in the tint,
                // which fades as the lens lifts.
                if (mark > 0)
                  Positioned.fromRect(
                    key: const ValueKey('pill'),
                    rect: _onBar(pos, lift),
                    child: IgnorePointer(
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          AnimatedGlassIndicator(
                            velocity: 0,
                            itemCount: 1,
                            alignment: Alignment.center,
                            direction: Axis.vertical,
                            thickness: max(lift, gone),
                            quality: quality,
                            indicatorColor: palette.pill,
                            isBackgroundIndicator: false,
                            paintGlass: false,
                            expansion: EdgeInsets.zero,
                          ),
                        ],
                      ),
                    ),
                  ),
                Positioned.fromRect(
                  key: const ValueKey('touch'),
                  rect: hit,
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: (e) => _onDown(e, hit.topLeft),
                    onPointerMove: (e) => _onMove(e, hit.topLeft),
                    onPointerUp: _onUp,
                    onPointerCancel: (e) => _onUp(e, cancelled: true),
                    // Claims drags, so that one along or across the bar does not pull the
                    // drawer down: the touches themselves are followed above, as they come.
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      excludeFromSemantics: true,
                      onVerticalDragStart: (_) {},
                      onHorizontalDragStart: (_) {},
                      child: Stack(
                        children: [
                          Positioned.fromRect(rect: column, child: slots!),
                          // The icons are only looked at: a touch on one is on its slot.
                          Positioned.fromRect(
                            rect: column,
                            child: IgnorePointer(
                              child: ExcludeSemantics(
                                child: Column(
                                  children: [
                                    for (final (i, c) in categories.indexed)
                                      Expanded(
                                        child: _face(
                                          c,
                                          // In the tint, and a little bigger, as far as the
                                          // lens is over it.
                                          under: (1 - (pos - i).abs()).clamp(0.0, 1.0) * mark,
                                          lifted: lift * (1 - gone),
                                          palette: palette,
                                          size: iconSize,
                                          width: column.width - 4,
                                          label: labels,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                // The lens, over the icons, which it bends: the package's own glass for it.
                // On the bar while a finger holds it there, and off it as the index strip.
                if (lift > 0.01 || out > 0.02)
                  Positioned.fromRect(
                    key: const ValueKey('lens'),
                    rect: lens,
                    child: IgnorePointer(
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          AnimatedGlassIndicator(
                            velocity: speed,
                            itemCount: 1,
                            alignment: Alignment.center,
                            direction: Axis.vertical,
                            thickness: max(lift, gone),
                            quality: quality,
                            indicatorColor: const Color(0x00000000),
                            isBackgroundIndicator: false,
                            paintBackground: false,
                            expansion: EdgeInsets.zero,
                          ),
                        ],
                      ),
                    ),
                  ),
                // The letters come in once the strip is nearly whole. They are text alone,
                // so they may fade.
                if (out > _held && letters.isNotEmpty)
                  Positioned.fromRect(
                    key: const ValueKey('letters'),
                    rect: Rect.fromCenter(center: lens.center, width: _stripWidth, height: whole.height),
                    child: IgnorePointer(
                      child: Opacity(
                        opacity: ((out - 0.86) / 0.12).clamp(0.0, 1.0),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: _stripEnds),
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
                                        fontWeight: l == widget.letter && _picking
                                            ? FontWeight.bold
                                            : FontWeight.w500,
                                        color: l == widget.letter && _picking ? palette.text : palette.dim,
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
                if (touch != null && _picking && widget.letter != null)
                  Positioned(
                    key: const ValueKey('bubble'),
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
                          widget.letter!,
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
        );
      },
    );
  }

  /// A category's icon (and name) in its slot.
  Widget _face(
    Category category, {
    required double under,
    required double lifted,
    required Palette palette,
    required double size,
    required double width,
    required bool label,
  }) {
    return Center(
      child: IconTheme(
        data: IconThemeData(
          color: Color.lerp(palette.text, palette.accent, under),
          size: size * (1 + 0.12 * under * lifted),
        ),
        child: TabFace(category: category, width: width, label: label, labelSize: 9),
      ),
    );
  }
}

/// A value on a spring: it goes to its [target], a step at a time.
class _Sprung {
  _Sprung(this.value) : target = value;
  double value, target;
  double velocity = 0;
  SpringDescription spring = SideBarState._settle;

  bool get resting => (value - target).abs() < 0.0005 && velocity.abs() < 0.005;

  void jump(double to) {
    value = target = to;
    velocity = 0;
  }

  /// Moves on by [seconds], in steps small enough for a stiff spring.
  void step(double seconds) {
    var left = min(seconds, 2.0);
    while (left > 0 && !resting) {
      final dt = min(left, 0.004);
      final force = -spring.stiffness * (value - target) - spring.damping * velocity;
      velocity += force / spring.mass * dt;
      value += velocity * dt;
      left -= dt;
    }
    if (resting) jump(target);
  }
}

/// Where the lens is in the lane once it is off the bar, for how far out it is.
class _Strip {
  _Strip({
    required this.lane,
    required this.count,
    required this.atLeft,
    required this.track,
    required this.around,
    required this.lens,
  });
  final Size lane;

  /// How many letters the strip has.
  final int count;
  final bool atLeft;
  final Rect track;

  /// Where along the lane the finger was when the lens parted from the bar.
  final double around;

  /// The lens as it is on the bar.
  final Rect lens;

  /// A letter's height, and the strip's when it is whole.
  late final double cell = count == 0 ? 20 : min(20.0, (lane.height - 2 * SideBarState._stripEnds) / count);
  late final double height = cell * count + 2 * SideBarState._stripEnds;

  /// The strip when it is whole: around where the finger was, as far as the lane lets it.
  late final double _restY = height >= lane.height
      ? lane.height / 2
      : around.clamp(height / 2, lane.height - height / 2);
  double get lettersTop => _restY - height / 2 + SideBarState._stripEnds;

  /// The lens, [out] of its way out of the bar (0 on it, 1 beside it; a spring may take it a
  /// little past either). Held to the bar by the finger, it draws in to a drop, smaller and
  /// rounder; parted from the bar, it draws out into the strip.
  Rect at(double out) {
    const held = SideBarState._held;
    final grown = Curves.easeOutCubic.transform(((out - held) / (1 - held)).clamp(0.0, 1.0));
    final away = (track.width / 2 + SideBarState._gap + SideBarState._stripWidth / 2) * (atLeft ? 1 : -1);
    final drawn = (out / held).clamp(0.0, 1.0);
    final width = lens.width + (SideBarState._drop.width - lens.width) * drawn;
    final height = lens.height + (SideBarState._drop.height - lens.height) * drawn;
    return Rect.fromCenter(
      center: Offset(track.center.dx + away * out, lens.center.dy + (_restY - lens.center.dy) * grown),
      width: width + (SideBarState._stripWidth - width) * grown,
      height: height + (this.height - height) * grown,
    );
  }
}

/// What a category shows in the bar: its icon, and under it (with Categories label) its
/// name, cut short when it is longer than the slot ([width]). The bar gives both their size
/// and colour (the accent on the open one), and makes the whole smaller when the slot is.
/// The package's own label would not be cut short: it makes a tab with a long name smaller
/// than the others instead.
class TabFace extends StatelessWidget {
  const TabFace({
    super.key,
    required this.category,
    required this.width,
    required this.label,
    required this.labelSize,
  });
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
              category.name,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              // In the icon's colour.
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
/// over it), and, with [menu], a long press, which opens the category's menu (the side bar
/// tells a finger held still by itself). It draws nothing else and does not stop touches:
/// taps and drags reach the bar under it.
class CategorySlot extends StatelessWidget {
  const CategorySlot({super.key, required this.store, required this.category, this.menu = true});
  final DrawerStore store;
  final Category category;
  final bool menu;

  @override
  Widget build(BuildContext context) {
    final c = category;
    return DragTarget<DragPayload>(
      onWillAcceptWithDetails: (d) => d.data.folderId == null && store.categoryOfKey(d.data.key) != c.id,
      onAcceptWithDetails: (d) => store.moveToCategory(d.data.key, c.id),
      builder: (context, candidates, _) {
        final light = IgnorePointer(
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
        );
        if (!menu) return light;
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          // The bar says what each category is; the same menu is in Edit categories.
          excludeFromSemantics: true,
          onLongPress: () => showCategoryMenu(context, store, c.id),
          child: light,
        );
      },
    );
  }
}
