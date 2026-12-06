import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
// The package's glass as a render object, which it keeps out of its public API: for
// [repaintGlassUnder]. Pinned by pubspec.lock; a version without it fails to compile here.
// ignore: implementation_imports
import 'package:liquid_glass_widgets/src/engine/rendering/liquid_glass_render_object.dart'
    show LiquidGlassRenderObject;

import '../appearance.dart';

// Drawer's Liquid Glass is liquid_glass_widgets'. This file is where the app's own settings
// meet the package: the Liquid Glass slider and the appearance become its glass settings
// ([GlassLook.settings]), the glass quality its quality tier ([GlassLook.quality]), and
// [Glass] is its GlassContainer set up that way, for the surfaces the package has no widget
// of its own for (the index strip, the popup and folder panels).
//
// The package's glass reads the screen back to blur and bend what is behind it. On Impeller
// each read ends the GPU's render pass and copies the screen, so the App page puts its glass
// in one GlassBackdropGroup, which shares one read among all of it.

/// Has every piece of the package's glass under [root] paint again in this frame, for glass
/// that is moving there without being painted again: under a page sliding back in from the
/// side, in a page swiped across, in a grid scrolled.
///
/// The glass places itself by where it is on the screen, when it paints. Glass in a group
/// with a shared layer for its blur (GlassBackdropGroup.hoisted, as the App page's is) cannot
/// follow a move of what it is in until it paints again, which it asks for for the next frame:
/// on every frame of a move it is drawn where it was a frame ago, behind its icons and edges.
/// Painted in the frame itself, it is where they are.
///
/// Called before the frame paints (an animation's tick, a scroll), so that it takes effect in
/// that frame.
void repaintGlassUnder(RenderObject root) {
  glassRepaints++;
  void visit(RenderObject node) {
    if (node is LiquidGlassRenderObject) node.markNeedsPaint();
    node.visitChildren(visit);
  }

  root.visitChildren(visit);
}

/// How many times [repaintGlassUnder] has run, for tests: there the glass is not built (it
/// needs Impeller), so there is none to see painted again.
@visibleForTesting
int glassRepaints = 0;

/// How long Drawer has been starting (see [LoadingSpinner]): running from main() until the
/// App page has first opened, or been left before that. Once for the whole app: a page built
/// anew later (in another language) is not starting. Not started in tests, and by other entry
/// points (the performance test, the tools).
final starting = Stopwatch();

/// iOS's loading spinner, its large style (37 pt), for a wait: shown only once the wait has
/// lasted [delay], fading in over [fade], as iOS apps do, so that a short wait shows nothing
/// rather than a flash. [waited] is how long the wait has lasted already, when this takes
/// over from another spinner (as the App page does from the one main() shows first): past
/// [delay] it is there at once.
class LoadingSpinner extends StatefulWidget {
  const LoadingSpinner({super.key, required this.color, this.waited = Duration.zero});

  /// White over a dark wallpaper or dim, dark over a light one.
  final Color color;
  final Duration waited;

  static const delay = Duration(milliseconds: 300);
  static const fade = Duration(milliseconds: 200);

  @override
  State<LoadingSpinner> createState() => _LoadingSpinnerState();
}

class _LoadingSpinnerState extends State<LoadingSpinner> {
  /// Whether it shows yet, and whether it did from the start (a wait already past [delay]).
  late bool _shown;
  late final bool _already;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _shown = _already = widget.waited >= LoadingSpinner.delay;
    if (!_shown) {
      _timer = Timer(LoadingSpinner.delay - widget.waited, () {
        if (mounted) setState(() => _shown = true);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  // Not built until it is to show: it turns on every frame, and a frame drawn for nothing
  // takes its time from what is being waited for.
  @override
  Widget build(BuildContext context) => _shown
      ? TweenAnimationBuilder<double>(
          tween: Tween(begin: _already ? 1 : 0, end: 1),
          duration: LoadingSpinner.fade,
          builder: (context, opacity, spinner) => Opacity(opacity: opacity, child: spinner),
          child: CupertinoActivityIndicator(radius: 18.5, color: widget.color),
        )
      : const SizedBox.square(dimension: 37);
}

/// Marks glass that lies straight over the wallpaper (the App page's, the sample in
/// Appearance), and says whether a [picture] of it is drawn there. Without one the real
/// wallpaper shows through the window, where nothing in Flutter can blur or bend it: glass
/// there is its tint and rim alone, and reads nothing back.
class OverWallpaper extends InheritedWidget {
  const OverWallpaper({super.key, required this.picture, required super.child});
  final bool picture;

  static OverWallpaper? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<OverWallpaper>();

  @override
  bool updateShouldNotify(OverWallpaper oldWidget) => picture != oldWidget.picture;
}

/// How the glass at a place in the app looks, in the package's terms: from the Liquid Glass
/// slider, the glass quality, the appearance, and what is behind the glass there.
@immutable
class GlassLook {
  const GlassLook._({required this.tint, required this.dark, required this.quality, required this.bare});

  factory GlassLook.of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<GlassLookScope>();
    final level = scope?.level ?? GlassLevel.best;
    final solid = SolidPage.of(context);
    // The package's full glass samples a copy of what is behind it, and where that is the
    // window's own transparency (no picture: the real wallpaper, outside Flutter) it has
    // nothing to sample. Its lighter glass draws over whatever is there instead.
    final over = OverWallpaper.maybeOf(context)?.picture;
    final sees = solid || (over ?? scope?.picture ?? true);
    return GlassLook._(
      tint: scope?.tint ?? tintRegular,
      dark: glassBrightness(context) == Brightness.dark,
      quality: level == GlassLevel.best && sees ? GlassQuality.premium : null,
      bare: over == false,
    );
  }

  /// How opaque the glass is ([Appearance.tint]).
  final double tint;

  /// Whether the glass is the dark one (see [glassBrightness]).
  final bool dark;

  /// The quality to ask of a glass surface; null leaves it to the app's GlassTheme (see
  /// [glassTheme]), which holds the Balanced and Fast qualities.
  final GlassQuality? quality;

  /// Straight over the real wallpaper, with nothing in Flutter behind the glass to blur.
  final bool bare;

  /// The glass's settings. [thick] glass is a panel with text on it (a menu, a folder, a
  /// sheet): fully frosted, and with more of its own colour, so the text stays readable over
  /// a busy page; thin glass is a bar or a button.
  LiquidGlassSettings settings({bool thick = false}) {
    final settings = settingsFor(tint, dark: dark, thick: thick);
    // Nothing to blur: no blur, so nothing is read back either.
    return bare ? settings.copyWith(blur: 0, frost: 0) : settings;
  }

  /// For the package's own bars (its tab bar): null leaves the bar the glass the package
  /// tuned for it, which it is while the slider is in the middle and there is something
  /// behind the bar to blur.
  LiquidGlassSettings? get barSettings => tint == tintRegular && !bare ? null : settings();

  /// For the package's own panels (its dialogs, sheets, menus and toasts): null while the
  /// slider is in the middle, which leaves them the settings the package tuned for each.
  LiquidGlassSettings? get panelSettings => tint == tintRegular ? null : settings(thick: true);

  /// The glass for [tint] (0 clear to 1 tinted), as iOS 27's Liquid Glass slider: the
  /// package's clear glass at the left, its regular glass in the middle (the glass as it
  /// comes), and the regular glass under more and more of its own colour to the right.
  static LiquidGlassSettings settingsFor(double tint, {required bool dark, bool thick = false}) {
    final body = dark ? const Color(0xFF1C1C22) : const Color(0xFFFAFAFC);
    var regular = dark ? LiquidGlassSettings.ios27Dark : LiquidGlassSettings.ios27Light;
    var clear = LiquidGlassSettings.ios27Clear;
    if (thick) {
      // As the package's own panels: the whole frost, so what is behind does not show
      // through sharp under the text.
      regular = regular.copyWith(frostOpacity: 1);
      clear = clear.copyWith(blur: 10, glassColor: body.withValues(alpha: 0.3));
    }
    // In the middle, the package's own glass, exactly.
    if (tint == tintRegular) return regular;
    final tinted = regular.copyWith(glassColor: body.withValues(alpha: thick ? 0.9 : 0.78));
    return tint <= tintRegular
        ? LiquidGlassSettings.lerp(clear, regular, tint * 2)
        : LiquidGlassSettings.lerp(regular, tinted, (tint - tintRegular) * 2);
  }
}

/// The app's GlassTheme: iOS 27's glass, at the quality chosen in Appearance. Best leaves
/// each of the package's widgets the quality it was made for (its full glass for bars,
/// panels and lifted lenses); Balanced and Fast set one for all of them. Without a
/// [picture] of the wallpaper the full glass has nothing to sample behind the App page (see
/// [GlassLook.of]), so Best is the lighter glass there.
GlassThemeData glassTheme(GlassLevel level, {required bool picture}) {
  final quality = switch (level) {
    GlassLevel.best => picture ? null : GlassQuality.standard,
    GlassLevel.balanced || GlassLevel.fast => level.quality,
  };
  return GlassThemeData(
    light: GlassThemeVariant.ios27Light.copyWith(quality: quality),
    dark: GlassThemeVariant.ios27Dark.copyWith(quality: quality),
  );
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
    return Theme(
      data: Palette.themeOf(context, dark: dark),
      child: child,
    );
  }
}

/// A Liquid Glass surface with rounded corners of [radius], and [child] on it: the package's
/// GlassContainer, looking as the app's settings say ([GlassLook]).
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.radius,
    this.thick = false,
    this.padding,
    this.width,
    this.height,
    this.child,
  });

  final double radius;

  /// A panel with text on it (a menu, a folder), rather than a bar or a button: see
  /// [GlassLook.settings].
  final bool thick;

  final EdgeInsetsGeometry? padding;
  final double? width;
  final double? height;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final look = GlassLook.of(context);
    return GlassContainer(
      // Its own glass, with these settings, wherever it is.
      useOwnLayer: true,
      shape: LiquidRoundedSuperellipse(borderRadius: radius),
      settings: look.settings(thick: thick),
      quality: look.quality,
      // What is on it keeps to its shape.
      clipBehavior: Clip.antiAlias,
      padding: padding,
      width: width,
      height: height,
      child: child,
    );
  }
}

/// Grows glass ([child]) in from [from] of its size at [alignment], and out again, fading it
/// with [animation]: the package's materialize transition, which fades the glass itself. A
/// fading layer around glass (Opacity, FadeTransition) hides from it what is behind it, so it
/// would come in flat and turn to glass only once the fade was over.
Widget growGlass(
  Animation<double> animation, {
  required Alignment alignment,
  required double from,
  required Widget child,
}) => GlassMaterializeTransition(
  animation: animation,
  alignment: alignment,
  scaleFrom: from,
  contentSigma: 4,
  child: child,
);

/// A round glass button with an icon, as iOS's toolbar buttons: the package's
/// GlassIconButton, in the app's glass.
class RoundGlassButton extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final look = GlassLook.of(context);
    return GlassIconButton(
      icon: icon,
      onPressed: onPressed,
      semanticLabel: semanticLabel,
      size: 44,
      useOwnLayer: true,
      settings: look.settings(),
      quality: look.quality,
    );
  }
}
