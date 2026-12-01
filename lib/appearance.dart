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

/// iOS's Liquid Glass setting: Clear is the see-through glass, Tinted is more opaque, for
/// legibility.
enum GlassLook {
  clear('Clear'),
  tinted('Tinted');

  const GlassLook(this.label);
  final String label;
}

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
    this.glass = GlassLook.clear,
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
  final GlassLook glass;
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

  /// The Liquid Glass theme: iOS 27 glass, see-through (Clear) or more opaque (Tinted).
  GlassThemeData get glassTheme {
    final tinted = glass == GlassLook.tinted;
    final light = tinted
        ? GlassThemeSettings.ios27Light.copyWith(glassColor: const Color(0xD9F8F8F8), frostOpacity: 0.85)
        : GlassThemeSettings.ios27Light;
    final dark = tinted
        ? GlassThemeSettings.ios27Dark.copyWith(glassColor: const Color(0x8C1C1C1E), frostOpacity: 0.85)
        : GlassThemeSettings.ios27Dark;
    return GlassThemeData(
      light: GlassThemeVariant.ios27Light.copyWith(settings: light, quality: quality),
      dark: GlassThemeVariant.ios27Dark.copyWith(settings: dark, quality: quality),
    );
  }

  Appearance copyWith({
    AppearanceMode? mode,
    GlassLook? glass,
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
    glass: glass ?? this.glass,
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
    glass: glass,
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
    glass: glass,
    level: level,
    dimInDark: dimInDark,
    blurAmount: blurAmount,
    askOnWallpaperChange: askOnWallpaperChange,
  );

  Map<String, Object?> toJson() => {
    'mode': mode.name,
    'glass': glass.name,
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
      glass: GlassLook.values.asNameMap()[j['glass']] ?? d.glass,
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
      other.glass == glass &&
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
    glass,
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

/// Gives the widgets below the Liquid Glass look (Clear or Tinted).
class GlassLookScope extends InheritedWidget {
  const GlassLookScope({super.key, required this.look, required super.child});
  final GlassLook look;

  @override
  bool updateShouldNotify(GlassLookScope oldWidget) => look != oldWidget.look;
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
  const Palette._(this.dark, this.tinted);
  final bool dark;
  final bool tinted;

  /// For text and icons straight on the wallpaper (the title, icon labels), not on glass:
  /// light on a dark wallpaper and dark on a light one, whatever the appearance, as iOS's
  /// Home Screen labels. As [of] where there is no [WallpaperTone] (in a folder, a popup).
  /// [tone] is the wallpaper's, for a context that is not under the [WallpaperTone].
  static Palette onWallpaper(BuildContext context, {bool? tone}) {
    final palette = of(context);
    final dark = tone ?? context.dependOnInheritedWidgetOfExactType<WallpaperTone>()?.dark;
    return dark == null || dark == palette.dark ? palette : Palette._(dark, palette.tinted);
  }

  static Palette of(BuildContext context) => Palette._(
    Theme.of(context).brightness == Brightness.dark,
    context.dependOnInheritedWidgetOfExactType<GlassLookScope>()?.look == GlassLook.tinted,
  );

  /// Text and icons (iOS label).
  Color get text => dark ? CupertinoColors.white : const Color(0xFF000000);

  /// Less important text (iOS secondaryLabel).
  Color get dim => dark ? const Color(0x99EBEBF5) : const Color(0x993C3C43);

  /// The tint: selection, prominent buttons, switches (iOS systemBlue).
  Color get accent => dark ? const Color(0xFF0A84FF) : const Color(0xFF007AFF);

  /// A light wash for highlights (a selected category, a drop target).
  Color get wash => text.withValues(alpha: 0.14);

  /// Over the glass of menus and folders, which have text on them: a thicker glass, as iOS's
  /// menus, thicker still when Tinted.
  Color get menu => dark ? Color(tinted ? 0xD91C1C1E : 0x8C1C1C1E) : Color(tinted ? 0xE6F8F8F8 : 0x99FFFFFF);
}
