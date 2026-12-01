import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

/// Light, dark, or following the system, as iOS's Appearance setting.
enum AppearanceMode {
  light('Light'),
  dark('Dark'),
  automatic('Automatic');

  const AppearanceMode(this.label);
  final String label;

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

double _between(double tint, double clear, double regular, double tinted) => tint <= tintRegular
    ? clear + (regular - clear) * tint * 2
    : regular + (tinted - regular) * (tint - tintRegular) * 2;

/// How much work the glass does: Best is the full Liquid Glass (refraction, highlights),
/// Balanced a lighter single-pass glass, Fast a plain blur.
enum GlassLevel {
  best('Best', null),
  balanced('Balanced', GlassQuality.standard),
  fast('Fast', GlassQuality.minimal);

  const GlassLevel(this.label, this.quality);
  final String label;

  /// Null keeps each glass widget's own default (premium for bars, menus and sheets).
  final GlassQuality? quality;
}

/// How the App page looks: Liquid Glass over a picture of the wallpaper, set up like iOS's
/// Display & Brightness and Wallpaper settings.
@immutable
class Appearance {
  const Appearance({
    this.mode = AppearanceMode.automatic,
    this.tint = tintRegular,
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

  /// How opaque the glass is, as iOS 27's Liquid Glass slider: from 0, clear (more
  /// transparent), to 1, tinted (more opaque, adding contrast to content and controls).
  final double tint;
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

  /// Asks to take a new picture when the wallpaper changes, as Smart Launcher does.
  final bool askOnWallpaperChange;

  /// The picture to draw behind the App page, if any.
  String? get background => blur && blurredWallpaper != null ? blurredWallpaper : wallpaper;

  /// What Android draws behind the App page when there is no picture: the real wallpaper,
  /// toned down so text on it stays readable.
  int windowColor(Brightness brightness) => brightness == Brightness.dark ? 0x80000000 : 0x80F2F2F7;

  /// Over the picture: a dim in dark appearance (when asked for), else nothing.
  Color pictureOverlay(Brightness brightness) =>
      brightness == Brightness.dark && dimInDark ? const Color(0x59000000) : const Color(0x00000000);

  /// How much work the glass does: [level], except that Best needs a picture of the
  /// wallpaper. Best's glass (menus, sheets, dialogs, toasts) bends what is behind it and
  /// draws its body opaque; without a picture there is nothing behind it in Flutter (Android
  /// draws the real wallpaper outside), so it came out a grey slab, with white smears where it
  /// caught the edges of other glass. Balanced's glass is see-through over nothing, so the
  /// real wallpaper shows through it.
  GlassQuality? get quality =>
      level == GlassLevel.best && wallpaper == null ? GlassLevel.balanced.quality : level.quality;

  /// The Liquid Glass theme: iOS 27 glass, as see-through or as opaque as [tint] says. The
  /// middle is the glass as it comes; clearer glass has less of its colour and frost over
  /// what is behind it, tinted glass more.
  GlassThemeData get glassTheme {
    final light = GlassThemeSettings.ios27Light.copyWith(
      glassColor: tintBetween(
        tint,
        const Color(0x1FF8F8F8),
        GlassThemeSettings.ios27Light.glassColor!,
        const Color(0xD9F8F8F8),
      ),
      frostOpacity: _between(tint, 0.1, GlassThemeSettings.ios27Light.frostOpacity!, 0.85),
    );
    final dark = GlassThemeSettings.ios27Dark.copyWith(
      glassColor: tintBetween(
        tint,
        const Color(0x08FFFFFF),
        GlassThemeSettings.ios27Dark.glassColor!,
        const Color(0x8C1C1C1E),
      ),
      frostOpacity: _between(tint, 0.15, GlassThemeSettings.ios27Dark.frostOpacity!, 0.85),
    );
    return GlassThemeData(
      light: GlassThemeVariant.ios27Light.copyWith(settings: light, quality: quality),
      dark: GlassThemeVariant.ios27Dark.copyWith(settings: dark, quality: quality),
    );
  }

  Appearance copyWith({
    AppearanceMode? mode,
    double? tint,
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
    tint: tint ?? this.tint,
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
    tint: tint,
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
    tint: tint,
    level: level,
    dimInDark: dimInDark,
    blurAmount: blurAmount,
    askOnWallpaperChange: askOnWallpaperChange,
  );

  Map<String, Object?> toJson() => {
    'mode': mode.name,
    'tint': tint,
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
      // Before the slider there were two choices: Clear, the glass as it comes, and Tinted.
      tint: ((j['tint'] as num?)?.toDouble() ?? (j['glass'] == 'tinted' ? tintTinted : d.tint)).clamp(
        0.0,
        1.0,
      ),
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
      other.tint == tint &&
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
    tint,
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

/// Light and dark, tinted with iOS's blue; screens slide in as on iOS.
final lightTheme = _theme(Brightness.light, const Color(0xFF007AFF));
final darkTheme = _theme(Brightness.dark, const Color(0xFF0A84FF));

ThemeData _theme(Brightness brightness, Color tint) => ThemeData(
  brightness: brightness,
  colorSchemeSeed: tint,
  // The glass widgets take their tint from the Cupertino theme: iOS's blue.
  cupertinoOverrideTheme: CupertinoThemeData(brightness: brightness, primaryColor: tint),
  pageTransitionsTheme: const PageTransitionsTheme(
    builders: {TargetPlatform.android: GlassPageTransitionsBuilder()},
  ),
);

/// Gives the widgets below how opaque the glass is ([Appearance.tint]), how much work it
/// does ([Appearance.level]), and whether the wallpaper as a whole is dark ([wallpaperDark];
/// null when that is not known).
class GlassLookScope extends InheritedWidget {
  const GlassLookScope({
    super.key,
    required this.tint,
    this.level = GlassLevel.best,
    this.wallpaperDark,
    required super.child,
  });
  final double tint;
  final GlassLevel level;
  final bool? wallpaperDark;

  @override
  bool updateShouldNotify(GlassLookScope oldWidget) =>
      tint != oldWidget.tint || level != oldWidget.level || wallpaperDark != oldWidget.wallpaperDark;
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
  const Palette._(this.dark, this.tint);
  final bool dark;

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
    return dark == null || dark == palette.dark ? palette : Palette._(dark, palette.tint);
  }

  /// For glass and what is on it: while the glass is see-through it is in effect the
  /// wallpaper behind it that shows, so the glass and its text are light or dark as that needs
  /// ([onWallpaper]); tinted glass has a colour of its own, and follows the appearance ([of]).
  /// iOS's glass turns light or dark by what is behind it the same way.
  static Palette onGlass(BuildContext context) {
    final palette = of(context);
    return palette.tint < 0.7 ? onWallpaper(context) : palette;
  }

  static Palette of(BuildContext context) => Palette._(
    Theme.of(context).brightness == Brightness.dark,
    context.dependOnInheritedWidgetOfExactType<GlassLookScope>()?.tint ?? tintRegular,
  );

  /// Text and icons (iOS label).
  Color get text => dark ? CupertinoColors.white : const Color(0xFF000000);

  /// Less important text (iOS secondaryLabel).
  Color get dim => dark ? const Color(0x99EBEBF5) : const Color(0x993C3C43);

  /// The tint: selection, prominent buttons, switches (iOS systemBlue).
  Color get accent => dark ? const Color(0xFF0A84FF) : const Color(0xFF007AFF);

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
