import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart'
    show GlassPageTransitionsBuilder, GlassQuality;

/// Light, dark, or following the system, as iOS's Appearance setting.
enum AppearanceMode {
  light,
  dark,
  automatic;

  ThemeMode get themeMode => switch (this) {
    AppearanceMode.light => ThemeMode.light,
    AppearanceMode.dark => ThemeMode.dark,
    AppearanceMode.automatic => ThemeMode.system,
  };
}

/// Three stops of iOS 27's Liquid Glass slider, as [Appearance.tint]: the clearest glass,
/// the glass as it comes (the default), and the most opaque.
const tintClear = 0.0, tintRegular = 0.5, tintTinted = 1.0;

/// A colour for a [tint] from 0 to 1: [clear] at 0, [regular] at 0.5, [tinted] at 1.
Color tintBetween(double tint, Color clear, Color regular, Color tinted) => tint <= tintRegular
    ? Color.lerp(clear, regular, tint * 2)!
    : Color.lerp(regular, tinted, (tint - tintRegular) * 2)!;

/// How much work the glass does, as liquid_glass_widgets' quality tiers. Best is its full
/// glass, which bends what is behind it as a lens and frosts it (premium); Balanced is its
/// lighter glass, a blur under one small shader (standard); Fast is a blur under a tint, with
/// no shader at all (minimal).
enum GlassLevel {
  best(GlassQuality.premium),
  balanced(GlassQuality.standard),
  fast(GlassQuality.minimal);

  const GlassLevel(this.quality);
  final GlassQuality quality;
}

/// The app's tint (selection, prominent buttons, switches), in the light appearance and in
/// the dark one.
@immutable
class Accent {
  const Accent(this.light, this.dark);
  final Color light, dark;

  /// iOS's blue (systemBlue): the app's own.
  static const blue = Accent(Color(0xFF007AFF), Color(0xFF0A84FF));

  /// Material You's for a colour ([seed], a wallpaper's main colour, say): the primary colour
  /// of the palette Material makes of it, as Android 12 does for its own.
  factory Accent.fromSeed(Color seed) => Accent(
    ColorScheme.fromSeed(seedColor: seed).primary,
    ColorScheme.fromSeed(seedColor: seed, brightness: Brightness.dark).primary,
  );

  Color of(Brightness brightness) => brightness == Brightness.dark ? dark : light;

  List<int> toJson() => [light.toARGB32(), dark.toARGB32()];

  static Accent? fromJson(Object? j) => j is List && j.length == 2 && j.every((v) => v is int)
      ? Accent(Color(j[0] as int), Color(j[1] as int))
      : null;

  @override
  bool operator ==(Object other) => other is Accent && other.light == light && other.dark == dark;

  @override
  int get hashCode => Object.hash(light, dark);
}

/// How the App page looks: Liquid Glass over a picture of the wallpaper, set up like iOS's
/// Display & Brightness and Wallpaper settings.
@immutable
class Appearance {
  const Appearance({
    this.mode = AppearanceMode.automatic,
    this.materialYou = true,
    this.tint = tintRegular,
    this.glassFolders = false,
    this.level = GlassLevel.best,
    this.wallpaper,
    this.blurredWallpaper,
    this.wallpaperId,
    this.dimInDark = true,
    this.blur = false,
    this.blurAmount = 50,
    this.askOnWallpaperChange = true,
  });

  final AppearanceMode mode;

  /// Tints the app with the phone's colours instead of iOS's blue: Android 12's palette,
  /// which it makes of the wallpaper, and before Android 12 one made of the wallpaper's main
  /// colour here (see `DrawerStore.accent`). On unless turned off.
  final bool materialYou;

  /// How opaque the glass is, as iOS 27's Liquid Glass slider: from 0, clear (more
  /// transparent), to 1, tinted (more opaque, adding contrast to content and controls).
  final double tint;

  /// Whether a folder's icon on the App page is on Liquid Glass. Off, it is on a plain tinted
  /// square, which costs the GPU nothing. Off unless turned on: each glass folder is a glass
  /// surface of its own, and a page of them scrolls slowly on older phones. (Saved settings
  /// keep what they had.)
  final bool glassFolders;
  final GlassLevel level;

  /// A picture of the wallpaper (a file). Android draws the wallpaper outside Flutter, where
  /// glass cannot see it, so the App page draws this picture behind its glass instead.
  final String? wallpaper;

  /// [wallpaper], blurred by [blurAmount], shown instead of it with [blur].
  final String? blurredWallpaper;

  /// Android's id of the wallpaper the picture is of, to notice when it changes.
  final int? wallpaperId;

  /// Dims the wallpaper in dark appearance, as iOS's "Dark Appearance Dims Wallpaper".
  final bool dimInDark;
  final bool blur;

  /// How strongly [blurredWallpaper] is blurred, 0 to 100.
  final int blurAmount;

  /// Asks to take a new picture when the wallpaper changes.
  final bool askOnWallpaperChange;

  /// The picture to draw behind the App page, if any.
  String? get background => blur && blurredWallpaper != null ? blurredWallpaper : wallpaper;

  /// What Android draws behind the App page. Without a picture: the real wallpaper, toned
  /// down so text on it stays readable. With one, nothing: the picture covers the wallpaper,
  /// and a tone under it would only darken the page while it fades in or out (twice over
  /// while Android shows its snapshot of the drawer over the drawer itself, as it comes back).
  int windowColor(Brightness brightness) => background != null
      ? 0x00000000
      : brightness == Brightness.dark
      ? 0x80000000
      : 0x80F2F2F7;

  /// Over the picture: a dim in dark appearance (when asked for), else nothing.
  Color pictureOverlay(Brightness brightness) =>
      brightness == Brightness.dark && dimInDark ? const Color(0x59000000) : const Color(0x00000000);

  Appearance copyWith({
    AppearanceMode? mode,
    bool? materialYou,
    double? tint,
    bool? glassFolders,
    GlassLevel? level,
    String? wallpaper,
    String? blurredWallpaper,
    int? wallpaperId,
    bool? dimInDark,
    bool? blur,
    int? blurAmount,
    bool? askOnWallpaperChange,
  }) => Appearance(
    mode: mode ?? this.mode,
    materialYou: materialYou ?? this.materialYou,
    tint: tint ?? this.tint,
    glassFolders: glassFolders ?? this.glassFolders,
    level: level ?? this.level,
    wallpaper: wallpaper ?? this.wallpaper,
    blurredWallpaper: blurredWallpaper ?? this.blurredWallpaper,
    wallpaperId: wallpaperId ?? this.wallpaperId,
    dimInDark: dimInDark ?? this.dimInDark,
    blur: blur ?? this.blur,
    blurAmount: blurAmount ?? this.blurAmount,
    askOnWallpaperChange: askOnWallpaperChange ?? this.askOnWallpaperChange,
  );

  /// This appearance with a new picture of the wallpaper, of the wallpaper with Android's id
  /// [id].
  Appearance withWallpaper(String wallpaper, String? blurred, int? id) => Appearance(
    mode: mode,
    materialYou: materialYou,
    tint: tint,
    glassFolders: glassFolders,
    level: level,
    wallpaper: wallpaper,
    blurredWallpaper: blurred,
    wallpaperId: id,
    dimInDark: dimInDark,
    blur: blur,
    blurAmount: blurAmount,
    askOnWallpaperChange: askOnWallpaperChange,
  );

  /// This appearance without a picture of the wallpaper: the real one shows instead.
  Appearance withoutWallpaper() => Appearance(
    mode: mode,
    materialYou: materialYou,
    tint: tint,
    glassFolders: glassFolders,
    level: level,
    dimInDark: dimInDark,
    blurAmount: blurAmount,
    askOnWallpaperChange: askOnWallpaperChange,
  );

  Map<String, Object?> toJson() => {
    'mode': mode.name,
    'materialYou': materialYou,
    'tint': tint,
    'glassFolders': glassFolders,
    'level': level.name,
    'wallpaper': wallpaper,
    'blurredWallpaper': blurredWallpaper,
    'wallpaperId': wallpaperId,
    'dimInDark': dimInDark,
    'blur': blur,
    'blurAmount': blurAmount,
    'askOnWallpaperChange': askOnWallpaperChange,
  };

  factory Appearance.fromJson(Map<String, Object?> j) {
    const d = Appearance();
    return Appearance(
      mode: AppearanceMode.values.asNameMap()[j['mode']] ?? d.mode,
      materialYou: (j['materialYou'] as bool?) ?? d.materialYou,
      // Before the slider there were two choices: Clear, the glass as it comes, and Tinted.
      tint: ((j['tint'] as num?)?.toDouble() ?? (j['glass'] == 'tinted' ? tintTinted : d.tint)).clamp(
        0.0,
        1.0,
      ),
      glassFolders: (j['glassFolders'] as bool?) ?? d.glassFolders,
      level: GlassLevel.values.asNameMap()[j['level']] ?? d.level,
      wallpaper: j['wallpaper'] as String?,
      blurredWallpaper: j['blurredWallpaper'] as String?,
      wallpaperId: j['wallpaperId'] as int?,
      dimInDark: (j['dimInDark'] as bool?) ?? d.dimInDark,
      blur: (j['blur'] as bool?) ?? d.blur,
      blurAmount: (j['blurAmount'] as int?) ?? d.blurAmount,
      askOnWallpaperChange: (j['askOnWallpaperChange'] as bool?) ?? d.askOnWallpaperChange,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Appearance &&
      other.mode == mode &&
      other.materialYou == materialYou &&
      other.tint == tint &&
      other.glassFolders == glassFolders &&
      other.level == level &&
      other.wallpaper == wallpaper &&
      other.blurredWallpaper == blurredWallpaper &&
      other.wallpaperId == wallpaperId &&
      other.dimInDark == dimInDark &&
      other.blur == blur &&
      other.blurAmount == blurAmount &&
      other.askOnWallpaperChange == askOnWallpaperChange;

  @override
  int get hashCode => Object.hash(
    mode,
    materialYou,
    tint,
    glassFolders,
    level,
    wallpaper,
    blurredWallpaper,
    wallpaperId,
    dimInDark,
    blur,
    blurAmount,
    askOnWallpaperChange,
  );
}

/// The light or the dark theme, tinted with [accent]. Screens slide in as on iOS 26 and
/// later: as a card with the screen's round corners, over the one before, which moves aside
/// (liquid_glass_widgets' transition, [_ScreenCornersTransitions]; swiping from the left edge
/// goes back). Kept once made: a theme is asked for at every build of what is on glass
/// ([OnGlass]).
ThemeData themeFor(Brightness brightness, [Accent accent = Accent.blue]) {
  final tint = accent.of(brightness);
  if (_themes.length > 8) _themes.clear();
  return _themes[(brightness, tint)] ??= _theme(brightness, tint);
}

final _themes = <(Brightness, Color), ThemeData>{};

ThemeData _theme(Brightness brightness, Color tint) => ThemeData(
  brightness: brightness,
  colorSchemeSeed: tint,
  // Cupertino's controls and the package's (switches, sliders, prominent buttons) take their
  // tint from here.
  cupertinoOverrideTheme: CupertinoThemeData(brightness: brightness, primaryColor: tint),
  pageTransitionsTheme: const PageTransitionsTheme(
    builders: {TargetPlatform.android: _ScreenCornersTransitions()},
  ),
);

/// liquid_glass_widgets' transition, its pages rounded as much as the phone's screen is
/// ([screenCornerRadius]). The package works the radius out from an iPhone's screen size,
/// 55 dp on most Android phones, many of which have far squarer corners: the pages' corners
/// were then cut off at the screen's own as they slid.
class _ScreenCornersTransitions extends PageTransitionsBuilder {
  const _ScreenCornersTransitions();

  static const _glass = GlassPageTransitionsBuilder();

  @override
  Duration get transitionDuration => _glass.transitionDuration;

  @override
  Duration get reverseTransitionDuration => _glass.reverseTransitionDuration;

  @override
  DelegatedTransitionBuilder? get delegatedTransition => _glass.delegatedTransition;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) =>
      GlassPageTransitionsBuilder(transitionCornerRadius: screenCornerRadius(context))
          .buildTransitions(route, context, animation, secondaryAnimation, child);
}

/// How round the screen's corners are, in logical pixels: the least of the four, so that a
/// page rounded as much is never cut where the screen is not. Android says (12 and later); 0,
/// square, where it does not.
double screenCornerRadius(BuildContext context) {
  final r = MediaQuery.maybeDisplayCornerRadiiOf(context);
  if (r == null) return 0;
  return [r.topLeft.x, r.topRight.x, r.bottomLeft.x, r.bottomRight.x].reduce(min);
}

/// Gives the widgets below the app's tint ([accent]), how opaque the glass is
/// ([Appearance.tint]), how much work it does ([Appearance.level]), whether there is a picture of the wallpaper behind the App page
/// ([picture]; without one Android draws the real wallpaper there, outside Flutter), and
/// whether the wallpaper as a whole is dark ([wallpaperDark]; null when that is not known).
class GlassLookScope extends InheritedWidget {
  const GlassLookScope({
    super.key,
    required this.tint,
    this.accent = Accent.blue,
    this.level = GlassLevel.best,
    this.picture = false,
    this.wallpaperDark,
    required super.child,
  });
  final double tint;
  final Accent accent;
  final GlassLevel level;
  final bool picture;
  final bool? wallpaperDark;

  @override
  bool updateShouldNotify(GlassLookScope oldWidget) =>
      tint != oldWidget.tint ||
      accent != oldWidget.accent ||
      level != oldWidget.level ||
      picture != oldWidget.picture ||
      wallpaperDark != oldWidget.wallpaperDark;
}

/// Marks a solid page (Settings): what is on it, glass controls too, follows the appearance,
/// not the wallpaper, which is not behind it. With [solid] false, undoes that for a part of
/// such a page that does show the wallpaper (the sample of glass in Appearance).
class SolidPage extends InheritedWidget {
  const SolidPage({super.key, this.solid = true, required super.child});
  final bool solid;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SolidPage>()?.solid ?? false;

  @override
  bool updateShouldNotify(SolidPage oldWidget) => solid != oldWidget.solid;
}

/// Whether liquid_glass_widgets' glass at [context] is the dark or the light one: as
/// [Palette.onGlass], so see-through glass is light or dark as the wallpaper behind it needs,
/// and its controls on a [SolidPage] follow the appearance. Given to the package as its
/// brightness resolver (see `drawerRoot`).
Brightness glassBrightness(BuildContext context) {
  if (SolidPage.of(context)) return Theme.of(context).brightness;
  return Palette.onGlass(context).dark ? Brightness.dark : Brightness.light;
}

/// Tells the widgets below, which sit straight on the wallpaper, whether it is dark there
/// ([dark]; null when that is not known, and the appearance decides).
class WallpaperTone extends InheritedWidget {
  const WallpaperTone({super.key, required this.dark, required super.child});
  final bool? dark;

  @override
  bool updateShouldNotify(WallpaperTone oldWidget) => dark != oldWidget.dark;
}

/// The colours text and icons take, from the light or dark appearance (iOS's label colours).
@immutable
class Palette {
  const Palette._(this.dark, this.tint, this._accent);
  final bool dark;
  final Accent _accent;

  /// How opaque the glass is ([Appearance.tint]).
  final double tint;

  /// For text and icons straight on the wallpaper (the title, icon labels), not on glass:
  /// light on a dark wallpaper and dark on a light one, whatever the appearance, as iOS's
  /// Home Screen labels. As [of] where there is no [WallpaperTone] (in a folder, a popup).
  /// [tone] is the wallpaper's, for a context that is not under the [WallpaperTone].
  static Palette onWallpaper(BuildContext context, {bool? tone}) {
    final palette = of(context);
    final dark =
        tone ??
        context.dependOnInheritedWidgetOfExactType<WallpaperTone>()?.dark ??
        context.dependOnInheritedWidgetOfExactType<GlassLookScope>()?.wallpaperDark;
    return dark == null || dark == palette.dark ? palette : Palette._(dark, palette.tint, palette._accent);
  }

  /// For glass and what is on it: while the glass is see-through it is in effect the
  /// wallpaper behind it that shows, so the glass and its text are light or dark as that needs
  /// ([onWallpaper]); tinted glass has a colour of its own, and follows the appearance ([of]).
  /// iOS's glass turns light or dark by what is behind it the same way.
  static Palette onGlass(BuildContext context) {
    final palette = of(context);
    return palette.tint < 0.7 ? onWallpaper(context) : palette;
  }

  static Palette of(BuildContext context) {
    final look = context.dependOnInheritedWidgetOfExactType<GlassLookScope>();
    return Palette._(
      Theme.of(context).brightness == Brightness.dark,
      look?.tint ?? tintRegular,
      look?.accent ?? Accent.blue,
    );
  }

  /// The theme for what is on a light or dark surface here, whatever the appearance: with
  /// the app's tint.
  static ThemeData themeOf(BuildContext context, {required bool dark}) => themeFor(
    dark ? Brightness.dark : Brightness.light,
    context.dependOnInheritedWidgetOfExactType<GlassLookScope>()?.accent ?? Accent.blue,
  );

  /// Text and icons (iOS label).
  Color get text => dark ? CupertinoColors.white : const Color(0xFF000000);

  /// Less important text (iOS secondaryLabel).
  Color get dim => dark ? const Color(0x99EBEBF5) : const Color(0x993C3C43);

  /// The tint: selection, prominent buttons, switches. iOS's blue, or the phone's colour
  /// with Material You ([Appearance.materialYou]).
  Color get accent => dark ? _accent.dark : _accent.light;

  /// What the open category's pill in the bar is filled with: a wash of the tint, through
  /// which the bar's glass still shows. Its icon, on it, is in the tint itself.
  Color get pill => accent.withValues(alpha: dark ? 0.3 : 0.24);

  /// Text on [accent]: white, or black on a light one (Material You's, in dark appearance).
  Color get onAccent => accent.computeLuminance() > 0.45 ? const Color(0xFF000000) : CupertinoColors.white;

  /// What a switch that is on is filled with: the tint with Material You, and else null, for
  /// iOS's green, which its switches keep whatever an app's tint. The tint of the light
  /// appearance in the dark one too: the thumb is white, and is lost on the dark one's, which
  /// is pale.
  Color? get switchOn => _accent == Accent.blue ? null : _accent.light;

  /// What a slider is filled with up to its thumb: the tint (the package's own is iOS's blue
  /// whatever the theme), and as [switchOn] with Material You, its thumb being white too.
  Color get sliderOn => switchOn ?? accent;

  /// Behind a glass sheet, popup or folder, over the page: a dim, as iOS's, which grows as the
  /// glass gets clear. Apple's advice for clear glass, which lets the page through so much
  /// that rows and text on it are hard to read, is a dark layer behind it of about 35%; none
  /// is needed when the glass is no clearer than as it comes (the middle of the slider), and
  /// the dim is then [regular], the one the glass has always had there.
  Color dimBehindGlass({required Color regular}) {
    final clear = ((tintRegular - tint) / tintRegular).clamp(0.0, 1.0);
    final most = Color(dark ? 0x80000000 : 0x59000000);
    return clear == 0 || regular.a >= most.a ? regular : Color.lerp(regular, most, clear)!;
  }

  /// A light wash for highlights (a selected category, a drop target).
  Color get wash => text.withValues(alpha: 0.14);
}
