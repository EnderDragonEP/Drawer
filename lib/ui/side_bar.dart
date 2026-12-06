import 'dart:async';
import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
// The springs that give the package's own bars their jelly (see [SideBarState._jelly]).
import 'package:liquid_glass_widgets/utils/indicator_jelly.dart' show IndicatorJellyBuilder;

import '../l10n/labels.dart';
import '../appearance.dart';
import '../categories.dart';
import '../native.dart';
import '../store.dart';
import 'glass.dart';
import 'moving.dart';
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
/// held still opens that category's menu. An icon dropped on a category moves there, and one
/// held over it a moment opens it ([CategorySlot]).
///
/// The bar moves as the package's tab bar does, which is the bar along the bottom: it swells
/// a little under a finger and springs back when let go of, leans after a finger that drags
/// along it, and its lens stretches as it sets off, is squeezed as it lands, and enlarges the
/// icon under it. The package keeps that motion in its own bar, so what it does not hand out
/// is done here, to the same measures (see [SideBarState]).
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
    this.onHold,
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

  /// Told true when the index strip parts from the bar under the finger, and false when it
  /// joins the bar again or is let go of: while it is held, the letter shown is the finger's.
  final ValueChanged<bool>? onHold;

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

  /// How the lens follows the finger out of the bar, closely, and how it settles when let go
  /// of, with a little too far and back.
  static const _follow = SpringDescription(mass: 1, stiffness: 1200, damping: 64);
  static const _settle = SpringDescription(mass: 1, stiffness: 380, damping: 24);

  // What follows is the motion of the package's tab bar (the bar along the bottom), in its
  // own measures, which it took from iOS's: see its TabIndicator and TabDragGestureMixin.

  /// How the lens goes along the bar: after a finger that drags it, and to where it is sent
  /// (under a finger that comes down, to the category it is let go over).
  static final _carry = GlassSpring.interactive();
  static final _travel = GlassSpring.snappy(duration: const Duration(milliseconds: 350));

  /// How much bigger the bar is under a finger, and the springs it swells and lets go on:
  /// up at once, back with one swing past its size.
  static const _swell = 1.04;
  static final _pressing = GlassSpring.snappy(duration: const Duration(milliseconds: 320), extraBounce: 0.22);
  static final _letGo = GlassSpring.bouncy(duration: const Duration(milliseconds: 360), extraBounce: 0.10);

  /// How the bar leans after a finger: a little of how far the finger has dragged along it,
  /// more of how far it is past an end of the bar, and no more than [_leanMost].
  static final _leaning = GlassSpring.smooth(duration: const Duration(milliseconds: 150));
  static const _leanMost = 4.5;

  /// How much the lifted lens is bigger than the pill, across the bar and along it: across,
  /// it stands out past the bar's edges. More with the lighter glass, which does not bend
  /// the bar's edge into the lens.
  static const _acrossFull = 8.0, _acrossLight = 10.5, _along = 11.0;

  /// How much bigger the icon under the lifted lens is.
  static const _enlarged = 1.16;

  /// Where the lens is along the bar, in slots: 0 over the first category.
  late final _Sprung _pos = _Sprung(_openIndex.toDouble());

  /// How far the bar is swollen under a finger (0 not, 1 all the way), and how far it leans
  /// along itself, in logical pixels.
  final _Sprung _press = _Sprung(0), _lean = _Sprung(0);

  /// Counts the times the lens was put somewhere without going there: its jelly then starts
  /// afresh.
  int _jumps = 0;

  /// How far the lens is lifted off the bar: 0 the pill at rest, 1 the lens under a finger.
  late final AnimationController _lift = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
    reverseDuration: const Duration(milliseconds: 260),
  );

  /// How far out of the bar the lens is: 0 on it, 1 beside it, as the index strip.
  final _Sprung _out = _Sprung(0);

  /// Moves [_pos], [_out], [_press] and [_lean] on their springs, frame by frame, while any
  /// has somewhere to go, and tells what draws them ([_frame]). One clock for all, which a
  /// new place to go to does not start again: a finger says where it is many times a frame,
  /// and a spring begun anew each time would never get a frame's worth of going.
  late final Ticker _clock = createTicker(_tick);
  Duration _ticked = Duration.zero;
  final _frame = ValueNotifier<int>(0);

  void _tick(Duration elapsed) {
    final seconds = (elapsed - _ticked).inMicroseconds / Duration.microsecondsPerSecond;
    _ticked = elapsed;
    _pos.step(seconds);
    _out.step(seconds);
    _press.step(seconds);
    _lean.step(seconds);
    // The lens that was up for its way along the bar is there.
    if (_onItsWay && _pointer == null && !_far) {
      _onItsWay = false;
      _lift.reverse();
    }
    _frame.value++;
    if (_pos.resting && _out.resting && _press.resting && _lean.resting) _clock.stop();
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

  /// Whether another category was opened while the finger is on the bar, and not by it (a
  /// swipe between pages with another finger). As on the bar along the bottom, the lens
  /// stays under the finger for as long as it is down, and the finger opens nothing by
  /// staying where it is or by letting go: let go of, the lens springs to the category that
  /// is open. A finger that goes on to another category opens that one, as ever.
  bool _overtaken = false;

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

  /// How much bigger than itself the bar is drawn: 1 at rest.
  @visibleForTesting
  double get swell => _scale;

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

  /// Where along the bar, in slots, a finger at [y] in the lane is: on the bar as it is
  /// drawn, swollen and leaning.
  double _posAt(double y) {
    final last = max(0, _categories.length - 1).toDouble();
    final onBar = _track.center.dy + (y - _lean.value - _track.center.dy) / _scale;
    return ((onBar - _track.top - SideBar._inset) / _slotExtent - 0.5).clamp(0.0, last);
  }

  /// How much bigger than itself the bar is drawn.
  double get _scale => 1 + (_swell - 1) * _press.value;

  /// Where [rect] of the bar is in the lane, with the bar swollen and leaning.
  Rect _drawn(Rect rect) {
    final c = _track.center, s = _scale;
    Offset at(Offset p) => Offset(c.dx + (p.dx - c.dx) * s, c.dy + (p.dy - c.dy) * s + _lean.value);
    return Rect.fromPoints(at(rect.topLeft), at(rect.bottomRight));
  }

  /// The bar swells under a finger, or lets go.
  void _swellUp(bool up) {
    if (_still) return;
    _spring(_press, up ? 1 : 0, spring: up ? _pressing : _letGo);
    if (!up) _spring(_lean, 0, spring: _letGo);
  }

  /// The bar leans after a finger at [y] that drags the lens along it.
  void _leanAfter(double y) {
    if (_still) return;
    final dragged = y - _down.dy;
    final past = y < _track.top
        ? y - _track.top
        : y > _track.bottom
        ? y - _track.bottom
        : 0.0;
    final lean = dragged * 0.0108 / (1 + dragged.abs() * 0.0004) + past * 0.048 / (1 + past.abs() * 0.015);
    _spring(_lean, lean.clamp(-_leanMost, _leanMost), spring: _leaning);
  }

  /// Where [event]'s finger is in the lane. Not as the bar's own touch area tells it: that
  /// is drawn swollen, and tells where on the bar the finger is.
  Offset _inLane(PointerEvent event) =>
      (context.findRenderObject()! as RenderBox).globalToLocal(event.position);

  /// The index strip, drawn out of [lens]: the lens on the bar, where it is in the lane.
  _Strip _stripOf(Rect lens) => _Strip(
    lane: _lane,
    count: widget.letters.length,
    atLeft: widget.atLeft,
    track: _track,
    around: _stripY,
    lens: lens,
  );
  _Strip get _strip => _stripOf(_drawn(_onBar(_pos.value, _lift.value)));

  /// The lens on the bar: the pill, grown as it is lifted, by [across] to each side.
  Rect _onBar(double pos, double lift, {double across = _acrossFull}) {
    final last = max(0, _categories.length - 1).toDouble();
    final pill = Rect.fromLTWH(
      _track.left + SideBar._inset,
      _track.top + SideBar._inset + _slotExtent * pos.clamp(0.0, last),
      _track.width - 2 * SideBar._inset,
      _slotExtent,
    );
    // Along the bar it grows as far as the bar's end and no further, as the package's
    // does: over the first or the last category it stands out past the sides only.
    return Rect.fromLTRB(
      pill.left - across * lift,
      pill.top - min(_along, max(0.0, pill.top - _track.top)) * lift,
      pill.right + across * lift,
      pill.bottom + min(_along, max(0.0, _track.bottom - pill.bottom)) * lift,
    );
  }

  @override
  void didUpdateWidget(SideBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Another category is open (a swipe between pages): the pill goes there.
    if (_pointer == null && !_homeAfter && _resting != _openIndex) _rest(_openIndex);
    // With a finger on the bar that did not open it, the lens stays under the finger, and
    // goes there when the finger lets go ([_overtaken]). The finger is not held for a menu.
    if (_pointer != null &&
        !_parted &&
        !_menuShown &&
        widget.current != oldWidget.current &&
        widget.current != _shown) {
      _overtaken = true;
      _menu?.cancel();
    }
  }

  /// Where the lens was last sent to rest, and sending it there.
  late int _resting = _openIndex;
  void _rest(int index) {
    _resting = index;
    _spring(_pos, index.toDouble(), spring: _travel);
    _liftForTheWay();
  }

  /// Whether the lens is up because it has somewhere to go along the bar, with no finger
  /// on it, and whether it is still far from there (by the package's measure for its bar).
  bool _onItsWay = false;
  bool get _far => (_pos.value - _pos.target).abs() * 2 / max(1, _categories.length - 1) > 0.05;

  /// The lens is up for as long as it has somewhere to go along the bar, as the package's
  /// is: however another category was opened (let go over it, a swipe between pages, the
  /// menu), the pill lifts off as the lens, goes there, and comes down as the pill again.
  void _liftForTheWay() {
    if (_pointer != null || _homeAfter) return;
    _onItsWay = _far;
    _onItsWay ? _lift.forward() : _lift.reverse();
  }

  void _onDown(PointerDownEvent event) {
    if (_categories.isEmpty) return;
    // A finger whose end was never told is over.
    if (_pointer != null) _release(cancelled: true);
    _pointer = event.pointer;
    _down = _finger = _inLane(event);
    _moved = _menuShown = _parted = _picking = _sliding = _overtaken = false;
    _downOn = _over(_finger.dy);
    _shown = widget.letter == null ? widget.current : null;
    _onItsWay = false;
    _lift.forward();
    _swellUp(true);
    _spring(_pos, _posAt(_finger.dy), spring: _travel);
    _menu?.cancel();
    _menu = Timer(const Duration(milliseconds: 500), _showMenu);
    setState(() => _touch = null);
  }

  void _onMove(PointerMoveEvent event) {
    if (event.pointer != _pointer || _menuShown) return;
    final at = _finger = _inLane(event);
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
      // A finger that has not moved yet may still be on its way to under the lens.
      _spring(_pos, _posAt(at.dy), spring: _moved ? _carry : _travel);
      if (_moved) _leanAfter(at.dy);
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
    _overtaken = false;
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
    // The bar has let go of the lens.
    _swellUp(false);
    _spring(_out, 1, kick: 7);
    widget.onHold?.call(true);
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
    _swellUp(true);
    _spring(_out, max(0.0, pulled) / _reach * _held, spring: _follow);
    _spring(_pos, _posAt(at.dy), spring: _carry);
    widget.onHold?.call(false);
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
    _swellUp(false);
    if (_parted) {
      // On a letter: its apps stay (they open now, if they had not yet), and the lens goes
      // back into the bar, where it left it.
      if (!cancelled && !_picking) _pickLetter();
      widget.onHold?.call(false);
      _parted = false;
      _picking = false;
      _spring(_out, 0);
      _lift.animateBack(0, duration: const Duration(milliseconds: 420), curve: const Interval(0.5, 1));
      _homeAfter = true;
    } else {
      _spring(_out, 0);
      if (_menuShown || cancelled || _overtaken) {
        _rest(_openIndex);
      } else {
        // On the bar: the category the lens is over opens, if it has not yet (a tap), and
        // the lens rests there.
        final i = _moved ? _over(_finger.dy) : _downOn;
        _rest(i);
        _show(i);
      }
      // The lens comes down once it is where it rests ([_rest]).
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
    _jumps++;
    _frame.value++;
  }

  /// A finger held still on a category: its menu. The lens goes down, and the touch does
  /// nothing more.
  void _showMenu() {
    if (!mounted || _pointer == null || _moved || _parted) return;
    _menuShown = true;
    HapticFeedback.mediumImpact();
    final i = _downOn;
    _spring(_out, 0);
    _rest(_openIndex);
    _lift.reverse();
    _swellUp(false);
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
    if (_parted) widget.onHold?.call(false);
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
                    child: CategorySlot(
                      store: store,
                      category: c,
                      open: c.id == widget.current,
                      onOpen: () => widget.onOpen(c.id),
                      menu: false,
                    ),
                  ),
                ),
            ],
          ),
          builder: (context, slots) => IndicatorJellyBuilder(
            // The lens's jelly, from the package's own springs for it, which go along with
            // where the lens is and where it is going: it stretches as it sets off, is
            // squeezed as it lands, and gives as a finger speeds it up and slows it down.
            target: _aligned(_pos.target, count),
            lead: _aligned(_pos.value, count),
            itemCount: count,
            dragging: _pointer != null && _moved,
            teleportEpoch: _jumps,
            builder: (context, jelly, _) {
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
              // The jelly is the lens's on the bar: the package's is for a bar that lies
              // flat, so along the bar is its x. Off the bar, the lens has a shape of its own.
              final shape = IndicatorJelly(
                scaleX: 1 + (jelly.scaleY - 1) * (1 - gone),
                scaleY: 1 + (jelly.scaleX - 1) * (1 - gone),
              );
              final resting = _onBar(
                pos,
                lift,
                across: quality == GlassQuality.premium ? _acrossFull : _acrossLight,
              );
              final onBar = resting.shift(Offset(0, jelly.offsetX * (1 - gone) * resting.height));
              final strip = _stripOf(_drawn(onBar));
              final lens = out > 0.001 ? strip.at(out) : _drawn(onBar);
              final whole = strip.at(1);
              final touch = _touch;
              final iconSize = (slot - 10).clamp(10.0, labels ? 24.0 : 27.5);
              final scale = _scale;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  // Each with a key: they come and go around the one that follows the finger,
                  // which has to stay the same one for as long as the finger is down.
                  //
                  // The bar itself: its strip of glass, the pill and the icons, a little
                  // bigger under a finger, and leaning after one that drags along it.
                  Positioned.fill(
                    key: const ValueKey('bar'),
                    child: Transform(
                      transform: Matrix4.identity()
                        ..translateByDouble(track.center.dx, track.center.dy + _lean.value, 0, 1)
                        ..scaleByDouble(scale, scale, 1, 1)
                        ..translateByDouble(-track.center.dx, -track.center.dy, 0, 1),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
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
                              rect: onBar,
                              child: IgnorePointer(
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    AnimatedGlassIndicator(
                                      velocity: 0,
                                      jelly: shape,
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
                              onPointerDown: _onDown,
                              onPointerMove: _onMove,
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
                                                    // In the tint, and bigger, as far as the lens is
                                                    // over it.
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
                          // The faint light under a finger, as the bar along the bottom has:
                          // over the strip of glass and its icons, and kept to its shape.
                          Positioned.fromRect(
                            key: const ValueKey('glow'),
                            rect: track,
                            child: _Glow(dimmed: gone > 0),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // The lens, over the icons, which it bends: the package's own glass for it.
                  // On the bar while a finger holds it there (where the bar is drawn), and
                  // off it as the index strip.
                  if (lift > 0.01 || out > 0.02)
                    Positioned.fromRect(
                      key: const ValueKey('lens'),
                      rect: lens,
                      child: IgnorePointer(
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            AnimatedGlassIndicator(
                              velocity: 0,
                              jelly: shape,
                              itemCount: 1,
                              alignment: Alignment.center,
                              direction: Axis.vertical,
                              thickness: max(lift, gone),
                              quality: quality,
                              indicatorColor: const Color(0x00000000),
                              isBackgroundIndicator: false,
                              paintBackground: false,
                              // The lens as the package's tab bar has it, which pulls what is
                              // around it into its rim, in the colours of a prism (with the
                              // full glass only). As the index strip it is clear: no colours
                              // over the letters.
                              lensOptics: quality == GlassQuality.premium
                                  ? IndicatorLensOptics.native.copyWith(
                                      aberration: IndicatorLensOptics.native.aberration * (1 - gone),
                                    )
                                  : null,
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
          ),
        );
      },
    );
  }

  /// Where a place along the bar ([pos], in slots) is for the package: from -1 at the first
  /// of [count] to 1 at the last.
  static double _aligned(double pos, int count) =>
      count > 1 ? pos.clamp(0, count - 1) / (count - 1) * 2 - 1 : 0;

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
          size: size * (1 + (_enlarged - 1) * under * lifted),
        ),
        child: TabFace(
          category: category,
          width: width,
          label: label,
          labelSize: 9,
          fresh: widget.store.hasNew(category.id),
        ),
      ),
    );
  }
}

/// The light a finger makes on the bar: the package's (GlassGlow), with the figures the
/// package's tab bar gives it when it is left to its own (`resolveTabBarInteractionGlow`, in
/// its tab bar's layout): a wide, soft light, a little stronger on the light glass. Its
/// layer is the strip of glass, so that its size goes with the strip's width as the tab
/// bar's does with its height. It lets touches through to the bar under it, and goes out
/// ([dimmed]) while the lens is pulled out of the bar.
class _Glow extends StatelessWidget {
  const _Glow({required this.dimmed});
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final dark = GlassTheme.brightnessOf(context) == Brightness.dark;
    final theme = GlassThemeData.of(context).glowColorsFor(context);
    return GlassGlow(
      hitTestBehavior: HitTestBehavior.translucent,
      clipper: const _Capsule(),
      glowColor: dark ? const Color(0x1FFFFFFF) : const Color(0x26FFFFFF),
      glowRadius: 1.6,
      glowBlurRadius: 16,
      glowSpreadRadius: theme.glowSpreadRadius,
      glowOpacity: dimmed ? 0 : theme.glowOpacity,
      child: const SizedBox.expand(),
    );
  }
}

/// The strip of glass's shape: rounded at its ends as far as it is wide.
class _Capsule extends CustomClipper<Path> {
  const _Capsule();

  @override
  Path getClip(Size size) =>
      Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.shortestSide / 2)));

  @override
  bool shouldReclip(_Capsule oldClipper) => false;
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
    this.fresh = false,
  });
  final Category category;
  final double width;
  final bool label;
  final double labelSize;

  /// Whether the category holds a new app: a dot at its icon's top right ([NewDot]).
  final bool fresh;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        fresh
            ? Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(categoryIcon(category.icon)),
                  const Positioned(top: -3, right: -4, child: NewDot(size: 10)),
                ],
              )
            : Icon(categoryIcon(category.icon)),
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
/// over it), one dragged out of a folder too. An icon held over it for [holdToOpen] opens
/// the category ([onOpen]), to be dropped where it goes on the category's page. With [menu],
/// it takes a long press too, which opens the category's menu (the side bar tells a finger
/// held still by itself). It draws nothing else and does not stop touches: taps and drags
/// reach the bar under it.
class CategorySlot extends StatefulWidget {
  const CategorySlot({
    super.key,
    required this.store,
    required this.category,
    required this.open,
    required this.onOpen,
    this.menu = true,
  });
  final DrawerStore store;
  final Category category;

  /// Whether its category is the one on screen.
  final bool open;

  /// Opens its category.
  final VoidCallback onOpen;
  final bool menu;

  /// How long an icon is held over a category before the category opens: long enough that
  /// passing over the bar, or dropping the icon straight on it, does not.
  static const holdToOpen = Duration(milliseconds: 500);

  @override
  State<CategorySlot> createState() => _CategorySlotState();
}

class _CategorySlotState extends State<CategorySlot> {
  /// Runs while an icon is held over the slot, to open its category.
  Timer? _hold;

  void _held() {
    _hold = null;
    if (widget.open) return;
    HapticFeedback.selectionClick();
    widget.onOpen();
  }

  void _letGo() {
    _hold?.cancel();
    _hold = null;
  }

  @override
  void dispose() {
    _letGo();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final c = widget.category;
    return DragTarget<DragPayload>(
      onWillAcceptWithDetails: (d) {
        // Over the bar, the others go back to their places.
        IconMotion.closeRoom();
        // Also over the icon's own category, which it may be carried back to, and which then
        // opens again, though the icon is not dropped there.
        _hold?.cancel();
        _hold = Timer(CategorySlot.holdToOpen, _held);
        // An app dragged out of a folder may come back to the folder's own category: it then
        // only leaves the folder.
        return d.data.folderId != null || store.categoryOfKey(d.data.key) != c.id;
      },
      onLeave: (_) => _letGo(),
      onAcceptWithDetails: (d) {
        _letGo();
        // The icon goes into the category.
        final box = context.findRenderObject();
        IconFlight.into = box is RenderBox && box.hasSize ? box.localToGlobal(Offset.zero) & box.size : null;
        store.categoryOfKey(d.data.key) == c.id
            ? store.removeFromFolder(d.data.key)
            : store.moveToCategory(d.data.key, c.id);
      },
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
        if (!widget.menu) return light;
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
