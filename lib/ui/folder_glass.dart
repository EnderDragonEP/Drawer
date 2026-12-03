import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

// The glass of a folder's icon on the App page, drawn by the app in the look of the
// package's glass.
//
// The package's glass reads the screen back for every surface. A folder's icon as a surface
// of its own cost two render passes and three or four layers each: on a phone, a category of
// 40 folders drew a third of the frames it does without (measured on a Galaxy S10, 1440 x
// 3040: 31 to 36 frames of 140 with Best, 95 passes a frame). Behind a folder's icon there is
// only ever the wallpaper, though, which the app has a picture of. So its glass does not
// read anything back: it draws the part of that picture that is behind it, in the colours
// the glass would give it, with the glass's tint over it and its rim around it. That costs
// no pass at all, however many folders there are.
//
// What it leaves out is the bending of the picture along the rim, which at the size of an
// icon is a point or two.

/// A small copy of the picture of the wallpaper, for [FolderGlass] to draw from.
class BackdropPicture extends ChangeNotifier {
  /// The picture's file, and the copy of it once it is loaded; null without one.
  String? _path;
  ui.Image? image;
  ImageStream? _stream;
  late final ImageStreamListener _listener = ImageStreamListener(_loaded, onError: (_, _) {});

  /// How wide the copy is, in pixels: as many as a phone's screen has points. The glass
  /// softens what is behind it a little, which a copy of this size does by itself.
  static const _width = 420;

  /// Makes this the copy of the picture at [path] (null: of none).
  void show(String? path) {
    if (path == _path) return;
    _path = path;
    _stream?.removeListener(_listener);
    _stream = null;
    if (path == null) {
      image = null;
      notifyListeners();
      return;
    }
    _stream = ResizeImage(FileImage(File(path)), width: _width).resolve(ImageConfiguration.empty)
      ..addListener(_listener);
  }

  void _loaded(ImageInfo info, bool _) {
    image = info.image;
    notifyListeners();
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }
}

/// Tells the folder icons below what is behind them on the App page: the picture of the
/// wallpaper ([picture], with [dim] over it), the box it fills ([backdrop]), and what moves
/// them over it other than scrolling ([motion]: the page opening, a pull on the drawer).
class FolderGlassScope extends InheritedWidget {
  const FolderGlassScope({
    super.key,
    required this.picture,
    required this.dim,
    required this.backdrop,
    required this.motion,
    required super.child,
  });

  final BackdropPicture picture;

  /// How much the picture is darkened where it is drawn (Dark Appearance Dims Wallpaper):
  /// 0 not at all.
  final double dim;
  final GlobalKey backdrop;
  final Listenable motion;

  static FolderGlassScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FolderGlassScope>();

  @override
  bool updateShouldNotify(FolderGlassScope oldWidget) =>
      picture != oldWidget.picture ||
      dim != oldWidget.dim ||
      backdrop != oldWidget.backdrop ||
      motion != oldWidget.motion;
}

/// A rounded square of glass with [child] on it, for a folder's icon: see the top of this
/// file. [settings] are the package's for the glass it stands in for, and [dark] whether
/// that is the dark glass.
class FolderGlass extends StatelessWidget {
  const FolderGlass({
    super.key,
    required this.scope,
    required this.radius,
    required this.settings,
    required this.dark,
    required this.child,
  });

  final FolderGlassScope scope;
  final double radius;
  final LiquidGlassSettings settings;
  final bool dark;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // What moves the icon over the wallpaper: the list it is in, the pages that is in, and
    // the page as a whole. The picture is drawn anew then, where the icon now is: by
    // itself, without the icons around it (a layer of its own).
    final list = Scrollable.maybeOf(context);
    final pages = list == null ? null : Scrollable.maybeOf(list.context);
    return RepaintBoundary(
      child: _FolderGlass(
        picture: scope.picture,
        dim: scope.dim,
        backdrop: scope.backdrop,
        moved: Listenable.merge([scope.picture, scope.motion, list?.position, pages?.position]),
        shape: LiquidRoundedSuperellipse(borderRadius: radius),
        settings: settings,
        dark: dark,
        child: child,
      ),
    );
  }
}

class _FolderGlass extends SingleChildRenderObjectWidget {
  const _FolderGlass({
    required this.picture,
    required this.dim,
    required this.backdrop,
    required this.moved,
    required this.shape,
    required this.settings,
    required this.dark,
    required super.child,
  });

  final BackdropPicture picture;
  final double dim;
  final GlobalKey backdrop;
  final Listenable moved;
  final ShapeBorder shape;
  final LiquidGlassSettings settings;
  final bool dark;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFolderGlass(picture, dim, backdrop, moved, shape, settings, dark);

  @override
  void updateRenderObject(BuildContext context, _RenderFolderGlass renderObject) {
    renderObject
      ..picture = picture
      ..dim = dim
      ..backdrop = backdrop
      ..moved = moved
      ..shape = shape
      ..settings = settings
      ..dark = dark;
  }
}

class _RenderFolderGlass extends RenderProxyBox {
  _RenderFolderGlass(
    this._picture,
    this._dim,
    this._backdrop,
    this._moved,
    this._shape,
    this._settings,
    this._dark,
  );

  BackdropPicture _picture;
  set picture(BackdropPicture v) {
    if (v == _picture) return;
    _picture = v;
    markNeedsPaint();
  }

  double _dim;
  set dim(double v) {
    if (v == _dim) return;
    _dim = v;
    markNeedsPaint();
  }

  GlobalKey _backdrop;
  set backdrop(GlobalKey v) {
    if (v == _backdrop) return;
    _backdrop = v;
    markNeedsPaint();
  }

  Listenable _moved;
  set moved(Listenable v) {
    if (v == _moved) return;
    if (attached) _moved.removeListener(markNeedsPaint);
    _moved = v;
    if (attached) _moved.addListener(markNeedsPaint);
  }

  ShapeBorder _shape;
  set shape(ShapeBorder v) {
    if (v == _shape) return;
    _shape = v;
    markNeedsPaint();
  }

  LiquidGlassSettings _settings;
  set settings(LiquidGlassSettings v) {
    if (v == _settings) return;
    _settings = v;
    markNeedsPaint();
  }

  bool _dark;
  set dark(bool v) {
    if (v == _dark) return;
    _dark = v;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _moved.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _moved.removeListener(markNeedsPaint);
    super.detach();
  }

  /// The colours the glass gives what is behind it, fitted to the package's own glass over
  /// the same picture: more of their colour (most of what its saturation says, as it mixes
  /// the picture in sharp too), a little lighter where the glass is the dark one, and
  /// darker where the picture is dimmed.
  ColorFilter get _colours {
    final s = 1 + (_settings.saturation - 1) * 0.7;
    final k = (_dark ? 1.13 : 1.0) * (1 - _dim);
    const r = 0.2126, g = 0.7152, b = 0.0722;
    return ColorFilter.matrix(<double>[
      k * (r + (1 - r) * s), k * (g - g * s), k * (b - b * s), 0, 0, //
      k * (r - r * s), k * (g + (1 - g) * s), k * (b - b * s), 0, 0,
      k * (r - r * s), k * (g - g * s), k * (b + (1 - b) * s), 0, 0,
      0, 0, 0, 1, 0,
    ]);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas;
    final rect = offset & size;
    final path = _shape.getOuterPath(rect);
    canvas
      ..save()
      ..clipPath(path);
    final image = _picture.image;
    final backdrop = _backdrop.currentContext?.findRenderObject();
    // Glass that blurs nothing (clear, or with no picture behind it) shows what is there.
    final frosted = _settings.blur > 0 || _settings.frost > 0;
    if (frosted && image != null && backdrop is RenderBox && backdrop.hasSize) {
      // Where this icon is on the picture, which fills its box as BoxFit.cover does.
      final onBackdrop = MatrixUtils.transformRect(getTransformTo(backdrop), Offset.zero & size);
      final scale = max(backdrop.size.width / image.width, backdrop.size.height / image.height);
      final left = (backdrop.size.width - image.width * scale) / 2;
      final top = (backdrop.size.height - image.height * scale) / 2;
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(
          (onBackdrop.left - left) / scale,
          (onBackdrop.top - top) / scale,
          onBackdrop.width / scale,
          onBackdrop.height / scale,
        ),
        rect,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..colorFilter = _colours,
      );
    }
    // The glass's own colour, over it.
    canvas
      ..drawRect(rect, Paint()..color = _settings.glassColor)
      ..restore();
    // Its rim, lit from below on the dark glass and from above on the light one, as the
    // package's: a hairline that is in shade at one end and catches the light at the other.
    final Color start, middle, end;
    if (_dark) {
      start = const Color.fromRGBO(0, 0, 0, 0.5);
      middle = const Color.fromRGBO(0, 0, 0, 0.32);
      end = const Color.fromRGBO(255, 255, 255, 0.22);
    } else {
      start = const Color.fromRGBO(255, 255, 255, 0.35);
      middle = const Color.fromRGBO(255, 255, 255, 0.12);
      end = const Color.fromRGBO(0, 0, 0, 0.12);
    }
    canvas.drawPath(
      _shape.getOuterPath(rect.deflate(0.5)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = ui.Gradient.linear(
          rect.topCenter,
          rect.bottomCenter,
          [start, middle, end],
          const [0, 0.6, 1],
        ),
    );
    super.paint(context, offset);
  }
}
