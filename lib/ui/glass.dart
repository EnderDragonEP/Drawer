import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../appearance.dart';

// Drawer's own Liquid Glass. What is behind the glass is kept as a picture, and each glass
// surface draws that picture again through its effects (blur, a lens at its edge, its tint, a
// rim of light), instead of reading the screen back. Reading the screen back (Flutter's
// BackdropFilter) ends the GPU's render pass for every surface; drawing a picture costs one
// small textured rectangle. The lens follows Kyant0/backdrop's (see shaders/glass.frag).
//
// Behind the App page's glass there is only the wallpaper's picture, so that glass ([Glass]
// under a [GlassBackdropScope]) samples a blurred copy of it, made once. Glass over anything
// else (a popup or folder over the icons, the sample in Settings) blurs what is really behind
// it, with one BackdropFilter: there is one such surface at a time.

/// How a glass surface looks, from the Liquid Glass slider and the appearance.
@immutable
class GlassMaterial {
  const GlassMaterial({required this.tint, required this.blur, required this.rim});

  /// For [look] (0 clear to 1 tinted) in dark or light appearance. [thick] glass is a panel
  /// with text on it (a menu, a folder, a sheet): more of its own colour and more blur, so the
  /// text stays readable; thin glass is a bar or a button.
  factory GlassMaterial.of(double look, {required bool dark, required bool thick}) {
    final body = dark ? const Color(0xFF1C1C22) : const Color(0xFFFAFAFC);
    final alpha = thick ? _between(look, 0.38, 0.6, 0.88) : _between(look, 0.05, 0.22, 0.72);
    return GlassMaterial(
      tint: body.withValues(alpha: alpha),
      blur: thick ? _between(look, 12, 22, 30) : _between(look, 1.5, 5, 10),
      rim: dark ? 0.32 : 0.55,
    );
  }

  /// The glass's own colour over what is behind it.
  final Color tint;

  /// How much it blurs what is behind it (a Gaussian's sigma, in logical pixels).
  final double blur;

  /// How bright its rim of light is, 0 to 1.
  final double rim;

  static double _between(double look, double clear, double regular, double tinted) => look <= tintRegular
      ? clear + (regular - clear) * look * 2
      : regular + (tinted - regular) * (look - tintRegular) * 2;
}

/// The picture behind the App page, blurred once for the glass over it to sample, and where
/// it is on the screen.
class GlassBackdrop extends ChangeNotifier {
  /// On the widget that both the picture and the glass over it are in, and which the picture
  /// fills: the glass finds where it is over the picture from it.
  final frame = GlobalKey(debugLabel: 'glass backdrop');

  /// Tells the glass that it moved over the picture without being painted again (the drawer
  /// pulled down moves a layer already painted). Glass that slides with what it is on, a
  /// page between pages, is better painted again with it, with no layer of its own between.
  final moved = _Ping();

  /// The picture, blurred, at about one pixel per logical pixel; null without a picture, or
  /// until it is made.
  ui.Image? get image => _image;
  ui.Image? _image;

  /// Where the whole picture is in [frame], laid out to cover it.
  Rect get rect => _rect;
  Rect _rect = Rect.zero;

  Object? _made;

  /// Makes the glass's copy of the picture at [path], under [overlay] (the dim of dark
  /// appearance), blurred by [blur], for a [frame] of [size]. Without a path, of [standIn]
  /// (a gradient from top left to bottom right) if there is one. Does nothing if that is what
  /// it has (or is making).
  Future<void> use({
    required String? path,
    required Color overlay,
    required double blur,
    required Size size,
    List<Color>? standIn,
  }) async {
    final wanted = (path, path == null ? standIn?.join() : null, overlay, (blur * 2).round(), size);
    if (wanted == _made) return;
    _made = wanted;
    if (size.isEmpty) return _set(null, Rect.zero, wanted);
    if (path == null) {
      if (standIn == null) return _set(null, Rect.zero, wanted);
      return _useGradient(standIn, overlay, blur, size, wanted);
    }
    try {
      final file = File(path);
      if (!file.existsSync()) return _set(null, Rect.zero, wanted);
      final buffer = await ui.ImmutableBuffer.fromUint8List(await file.readAsBytes());
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      // As the picture is drawn behind the page: covering it, centred.
      final scale = max(size.width / descriptor.width, size.height / descriptor.height);
      final covered = Size(descriptor.width * scale, descriptor.height * scale);
      final rect = Offset((size.width - covered.width) / 2, (size.height - covered.height) / 2) & covered;
      // A pixel per logical pixel is plenty under a blur.
      final width = min(descriptor.width, covered.width.round());
      final codec = await descriptor.instantiateCodec(targetWidth: width);
      final picture = (await codec.getNextFrame()).image;
      final perPixel = picture.width / covered.width;
      final bounds = Offset.zero & Size(picture.width.toDouble(), picture.height.toDouble());
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder, bounds);
      canvas.drawImage(
        picture,
        Offset.zero,
        Paint()
          // Glass deepens the colours behind it a little (iOS's vibrancy).
          ..colorFilter = const ColorFilter.matrix(_vibrant)
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: blur * perPixel,
            sigmaY: blur * perPixel,
            tileMode: TileMode.clamp,
          ),
      );
      if (overlay.a > 0) canvas.drawRect(bounds, Paint()..color = overlay);
      final drawn = await recorder.endRecording().toImage(picture.width, picture.height);
      // Kept as pixels, not as the GPU's own texture, so it outlives the GPU's context.
      final pixels = await drawn.toByteData();
      final kept = await _fromPixels(pixels!.buffer.asUint8List(), drawn.width, drawn.height);
      picture.dispose();
      drawn.dispose();
      codec.dispose();
      descriptor.dispose();
      buffer.dispose();
      if (_made != wanted) return kept.dispose(); // another was asked for meanwhile
      _set(kept, rect, wanted);
    } catch (e) {
      debugPrint('Could not prepare $path for the glass: $e');
      if (_made == wanted) _set(null, Rect.zero, wanted);
    }
  }

  Future<void> _useGradient(List<Color> colors, Color overlay, double blur, Size size, Object wanted) async {
    final bounds = Offset.zero & size;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, bounds);
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ).createShader(bounds),
    );
    if (overlay.a > 0) canvas.drawRect(bounds, Paint()..color = overlay);
    final drawn = await recorder.endRecording().toImage(size.width.ceil(), size.height.ceil());
    final pixels = await drawn.toByteData();
    final kept = await _fromPixels(pixels!.buffer.asUint8List(), drawn.width, drawn.height);
    drawn.dispose();
    if (_made != wanted) return kept.dispose();
    // A gradient needs no blur: it is as smooth already.
    _set(kept, bounds, wanted);
  }

  void _set(ui.Image? image, Rect rect, Object wanted) {
    if (_made != wanted) return;
    final old = _image;
    _image = image;
    _rect = rect;
    notifyListeners();
    // After the frame that stops using it.
    if (old != null) WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  static Future<ui.Image> _fromPixels(Uint8List pixels, int width, int height) {
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(pixels, width, height, ui.PixelFormat.rgba8888, done.complete);
    return done.future;
  }

  /// Saturation 1.5.
  static const _vibrant = <double>[
    1.3935, -0.3575, -0.036, 0, 0, //
    -0.1065, 1.1425, -0.036, 0, 0,
    -0.1065, -0.3575, 1.464, 0, 0,
    0, 0, 0, 1, 0,
  ];

  @override
  void dispose() {
    _image?.dispose();
    moved.dispose();
    super.dispose();
  }
}

class _Ping extends ChangeNotifier {
  void call() => notifyListeners();
}

/// Gives the glass below the picture it is over ([backdrop]).
class GlassBackdropScope extends InheritedWidget {
  const GlassBackdropScope({super.key, required this.backdrop, required super.child});
  final GlassBackdrop backdrop;

  static GlassBackdrop? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GlassBackdropScope>()?.backdrop;

  @override
  bool updateShouldNotify(GlassBackdropScope oldWidget) => backdrop != oldWidget.backdrop;
}

/// The glass's shader (shaders/glass.frag), loaded once when the app starts. Null in tests
/// and until then: glass is then its tint and rim alone.
ui.FragmentProgram? _program;

Future<void> loadGlass() async {
  try {
    _program ??= await ui.FragmentProgram.fromAsset('shaders/glass.frag');
  } catch (e) {
    debugPrint('Could not load the glass shader: $e');
  }
}

/// Fades glass below it in and out with [visible] (0 to 1), as [GlassAppear] does: its blur
/// and tint grow with it, and what is on it fades. A fading layer around glass that blurs
/// what is behind it would hide that from it.
class _GlassVisibility extends InheritedWidget {
  const _GlassVisibility({required this.visible, required super.child});
  final Animation<double> visible;

  @override
  bool updateShouldNotify(_GlassVisibility oldWidget) => visible != oldWidget.visible;
}

/// Grows glass ([child]) in from [from] of its size at [alignment], and out again, fading it
/// with [animation].
class GlassAppear extends StatelessWidget {
  const GlassAppear({
    super.key,
    required this.animation,
    required this.alignment,
    required this.from,
    required this.child,
  });
  final Animation<double> animation;
  final Alignment alignment;
  final double from;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final curve = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
    return ScaleTransition(
      alignment: alignment,
      scale: Tween(begin: from, end: 1.0).animate(curve),
      child: _GlassVisibility(visible: curve, child: child),
    );
  }
}

/// Gives what goes on see-through glass ([child], with the glass in it) the light or dark
/// colours that the wallpaper behind it needs, whatever the appearance: light text on dark
/// glass over a dark wallpaper, even in Light appearance (see [Palette.onGlass]). Text straight
/// on such glass would otherwise be dark on a dark wallpaper.
class OnGlass extends StatelessWidget {
  const OnGlass({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final dark = Palette.onGlass(context).dark;
    if (dark == (Theme.of(context).brightness == Brightness.dark)) return child;
    return Theme(data: dark ? darkTheme : lightTheme, child: child);
  }
}

/// A Liquid Glass surface with rounded corners of [radius], and [child] on it.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.radius,
    this.thick = false,
    this.shadow = true,
    this.shadowInDark = false,
    this.clip = true,
    this.padding,
    this.width,
    this.height,
    this.child,
  });

  final double radius;

  /// A panel with text on it (a menu, a folder), rather than a bar or a button: see
  /// [GlassMaterial.of].
  final bool thick;

  /// A soft shadow under it; in dark appearance too, with [shadowInDark] (lifted glass).
  final bool shadow;
  final bool shadowInDark;

  /// Keeps what is on it to its shape.
  final bool clip;
  final EdgeInsetsGeometry? padding;
  final double? width;
  final double? height;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final look = context.dependOnInheritedWidgetOfExactType<GlassLookScope>();
    final dark = Palette.onGlass(context).dark;
    final level = look?.level ?? GlassLevel.best;
    final material = GlassMaterial.of(look?.tint ?? tintRegular, dark: dark, thick: thick);
    Widget? content = child;
    if (padding != null) content = Padding(padding: padding!, child: content);
    if (width != null || height != null) content = SizedBox(width: width, height: height, child: content);

    final backdrop = GlassBackdropScope.maybeOf(context);
    if (backdrop != null) {
      return _PictureGlass(
        radius: radius,
        material: material,
        backdrop: backdrop,
        lens: level == GlassLevel.best,
        shadow: shadow && (!dark || shadowInDark),
        clip: clip,
        pixel: 1 / MediaQuery.devicePixelRatioOf(context),
        child: content,
      );
    }
    final visible = context.dependOnInheritedWidgetOfExactType<_GlassVisibility>()?.visible;
    return _BackdropGlass(
      radius: radius,
      material: material,
      blurs: level != GlassLevel.fast,
      shadow: shadow,
      clip: clip,
      visible: visible ?? kAlwaysCompleteAnimation,
      child: content,
    );
  }
}

/// Glass over the picture in a [GlassBackdrop]: drawn by the shader from the picture's
/// blurred copy. Without one (no picture of the wallpaper, so the real one shows through the
/// window, which nothing in Flutter can blur), its tint and rim alone.
class _PictureGlass extends SingleChildRenderObjectWidget {
  const _PictureGlass({
    required this.radius,
    required this.material,
    required this.backdrop,
    required this.lens,
    required this.shadow,
    required this.clip,
    required this.pixel,
    super.child,
  });
  final double radius;
  final GlassMaterial material;
  final GlassBackdrop backdrop;
  final bool lens;
  final bool shadow;
  final bool clip;
  final double pixel;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderPictureGlass(this);

  @override
  void updateRenderObject(BuildContext context, _RenderPictureGlass renderObject) =>
      renderObject.widget = this;
}

class _RenderPictureGlass extends RenderProxyBox {
  _RenderPictureGlass(this._widget);

  _PictureGlass get widget => _widget;
  _PictureGlass _widget;
  set widget(_PictureGlass value) {
    final old = _widget;
    _widget = value;
    if (attached && old.backdrop != value.backdrop) {
      _unlisten(old.backdrop);
      _listen(value.backdrop);
    }
    markNeedsPaint();
  }

  ui.FragmentShader? _shader;

  void _listen(GlassBackdrop backdrop) {
    backdrop.addListener(markNeedsPaint);
    backdrop.moved.addListener(markNeedsPaint);
  }

  void _unlisten(GlassBackdrop backdrop) {
    backdrop.removeListener(markNeedsPaint);
    backdrop.moved.removeListener(markNeedsPaint);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _listen(widget.backdrop);
  }

  @override
  void detach() {
    _unlisten(widget.backdrop);
    super.detach();
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  /// Where the picture is, in this surface's own coordinates; null if it cannot be told.
  Rect? _pictureRect() {
    final frame = widget.backdrop.frame.currentContext?.findRenderObject();
    if (frame == null || !frame.attached) return null;
    // Only from inside the frame (always so, but for a moment while a route is torn down).
    for (RenderObject? at = parent; at != frame; at = at.parent) {
      if (at == null) return null;
    }
    final toFrame = getTransformTo(frame);
    final origin = MatrixUtils.transformPoint(toFrame, Offset.zero);
    final scale = toFrame.getMaxScaleOnAxis();
    if (scale <= 0) return null;
    final rect = widget.backdrop.rect.shift(-origin);
    return Rect.fromLTWH(rect.left / scale, rect.top / scale, rect.width / scale, rect.height / scale);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final material = widget.material;
    final radius = min(widget.radius, size.shortestSide / 2);
    final shape = RRect.fromRectAndRadius(offset & size, Radius.circular(radius));
    final canvas = context.canvas;
    if (widget.shadow) _paintShadow(canvas, shape);

    final program = _program;
    final image = widget.backdrop.image;
    final picture = image == null || program == null ? null : _pictureRect();
    if (picture == null) {
      // Nothing to bend: the glass's own colour, see-through, and its rim.
      canvas.drawRRect(shape, Paint()..color = material.tint);
      _paintRim(canvas, shape, material.rim);
    } else {
      final depth = widget.lens ? min(size.shortestSide * 0.4, 18.0) : 0.0;
      final shader = (_shader ??= program!.fragmentShader())
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, radius)
        ..setFloat(3, picture.left)
        ..setFloat(4, picture.top)
        ..setFloat(5, picture.width)
        ..setFloat(6, picture.height)
        ..setFloat(7, depth)
        ..setFloat(8, depth * 1.4)
        ..setFloat(9, material.tint.r)
        ..setFloat(10, material.tint.g)
        ..setFloat(11, material.tint.b)
        ..setFloat(12, material.tint.a)
        ..setFloat(13, material.rim)
        ..setFloat(14, widget.pixel)
        ..setFloat(15, 1)
        ..setImageSampler(0, image!, filterQuality: FilterQuality.low);
      // The shader works in the surface's own coordinates.
      canvas
        ..save()
        ..translate(offset.dx, offset.dy)
        ..drawRect(Offset.zero & size, Paint()..shader = shader)
        ..restore();
    }
    if (child == null) return;
    if (widget.clip) {
      context.pushClipRRect(needsCompositing, offset, Offset.zero & size, shape.shift(-offset), super.paint);
    } else {
      super.paint(context, offset);
    }
  }
}

/// A soft shadow under [shape], only outside it: under see-through glass it would show.
void _paintShadow(Canvas canvas, RRect shape, [double strength = 1]) {
  if (strength <= 0) return;
  canvas
    ..save()
    ..clipPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(shape.outerRect.inflate(40)),
        Path()..addRRect(shape),
      ),
    )
    ..drawRRect(
      shape.shift(const Offset(0, 5)),
      Paint()
        ..color = Color.fromRGBO(0, 0, 0, 0.14 * strength)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    )
    ..restore();
}

/// The rim of light just inside [shape]'s edge, brightest at the top left and bottom right.
void _paintRim(Canvas canvas, RRect shape, double strength) {
  final rect = shape.outerRect;
  canvas.drawRRect(
    shape.deflate(0.5),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: strength),
          Colors.white.withValues(alpha: strength * 0.25),
          Colors.white.withValues(alpha: strength * 0.8),
        ],
      ).createShader(rect),
  );
}

/// Glass over whatever is behind it (icons, a page): blurred by a BackdropFilter, under the
/// glass's tint and rim.
class _BackdropGlass extends StatelessWidget {
  const _BackdropGlass({
    required this.radius,
    required this.material,
    required this.blurs,
    required this.shadow,
    required this.clip,
    required this.visible,
    this.child,
  });
  final double radius;
  final GlassMaterial material;
  final bool clip;

  /// False for the Fast glass quality: the tint alone, more opaque.
  final bool blurs;
  final bool shadow;
  final Animation<double> visible;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final corners = BorderRadius.circular(radius);
    return AnimatedBuilder(
      animation: visible,
      child: child,
      builder: (context, child) {
        final v = visible.value.clamp(0.0, 1.0);
        final tint = blurs
            ? material.tint
            : material.tint.withValues(alpha: min(1, material.tint.a + (1 - material.tint.a) * 0.6));
        final painter = _TintAndRim(
          radius: radius,
          tint: tint.withValues(alpha: tint.a * v),
          rim: material.rim * v,
        );
        final content = v >= 1 ? child : Opacity(opacity: v, child: child);
        // The blur keeps to the shape; what is on the glass does too, unless asked not to.
        final blurred = ClipRRect(
          borderRadius: corners,
          child: blurs && v > 0
              ? BackdropFilter(
                  filter: ui.ImageFilter.blur(
                    sigmaX: material.blur * v,
                    sigmaY: material.blur * v,
                    tileMode: TileMode.clamp,
                  ),
                  child: CustomPaint(painter: painter, child: clip ? content : const SizedBox.expand()),
                )
              : CustomPaint(painter: painter, child: clip ? content : const SizedBox.expand()),
        );
        return CustomPaint(
          painter: shadow ? _Shadow(radius: radius, strength: v) : null,
          child: clip
              ? blurred
              : Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(child: blurred),
                    ?content,
                  ],
                ),
        );
      },
    );
  }
}

class _TintAndRim extends CustomPainter {
  const _TintAndRim({required this.radius, required this.tint, required this.rim});
  final double radius;
  final Color tint;
  final double rim;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(min(radius, size.shortestSide / 2)),
    );
    canvas.drawRRect(shape, Paint()..color = tint);
    _paintRim(canvas, shape, rim);
  }

  @override
  bool shouldRepaint(_TintAndRim old) => radius != old.radius || tint != old.tint || rim != old.rim;
}

class _Shadow extends CustomPainter {
  const _Shadow({required this.radius, required this.strength});
  final double radius;
  final double strength;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(min(radius, size.shortestSide / 2)),
    );
    _paintShadow(canvas, shape, strength);
  }

  @override
  bool shouldRepaint(_Shadow old) => radius != old.radius || strength != old.strength;
}

/// A round glass button with an icon, as iOS's toolbar buttons. It shrinks a little while it
/// is pressed.
class RoundGlassButton extends StatefulWidget {
  const RoundGlassButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.semanticLabel,
  });
  final Widget icon;
  final VoidCallback onPressed;
  final String semanticLabel;

  @override
  State<RoundGlassButton> createState() => _RoundGlassButtonState();
}

class _RoundGlassButtonState extends State<RoundGlassButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapUp: (_) => setState(() => _down = false),
        onTapCancel: () => setState(() => _down = false),
        onTap: widget.onPressed,
        child: AnimatedScale(
          scale: _down ? 0.92 : 1,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
          child: Glass(radius: 22, width: 44, height: 44, child: Center(child: widget.icon)),
        ),
      ),
    );
  }
}
