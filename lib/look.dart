import 'package:flutter/material.dart';

/// How the App page looks: what is drawn over the wallpaper, whether the wallpaper is
/// blurred, the accent colour, the folder background, and light or dark text and icons.
/// Smart Launcher has the same settings, and its style presets are in [presets].
@immutable
class Look {
  const Look({
    this.background = 0x8C000000,
    this.blur = false,
    this.accent = 0xFF7FA7FF,
    this.folder = 0xF2202124,
    this.darkText = false,
    this.blurImage,
    this.blurAmount = 50,
  });

  /// ARGB over the wallpaper; its alpha is how much of the wallpaper shows through.
  final int background;

  /// Shows [blurImage], a blurred picture of the wallpaper, behind the App page.
  final bool blur;

  /// The blurred picture of the wallpaper (a file), made from a screenshot or the wallpaper
  /// image the user chose, as Smart Launcher does: apps may not read the wallpaper itself.
  final String? blurImage;

  /// How strongly [blurImage] is blurred, 0 to 100.
  final int blurAmount;
  final int accent;

  /// ARGB of an open folder's panel.
  final int folder;

  /// Dark text and icons, for a light background.
  final bool darkText;

  Color get text => darkText ? const Color(0xFF16181D) : Colors.white;
  Color get dim => text.withValues(alpha: 0.62);
  Color get accentColor => Color(accent);
  Color get folderColor => Color(folder);
  Color get backgroundColor => Color(background);

  /// The picture to show behind the App page, if any.
  String? get backgroundPicture => blur ? blurImage : null;

  /// Smart Launcher's App page styles, made with what Drawer has: a colour over the
  /// wallpaper, and a blurred picture of it or not.
  static const presets = <String, Look>{
    'Classic': Look(),
    'Frosted glass': Look(background: 0x47000000, blur: true, folder: 0x99202124),
    'Opaque glass': Look(background: 0xB3101216, blur: true, folder: 0xE6202124),
    'Acrylic': Look(background: 0x8C1F2A55, blur: true, folder: 0xCC1F2A55),
    'Material': Look(background: 0xFF121318, folder: 0xFF26272C),
  };

  /// This look with a preset's surfaces, keeping the accent and text colour.
  Look withPreset(Look preset) =>
      copyWith(background: preset.background, blur: preset.blur, folder: preset.folder);

  bool matches(Look preset) =>
      background == preset.background && blur == preset.blur && folder == preset.folder;

  Look copyWith({
    int? background,
    bool? blur,
    int? accent,
    int? folder,
    bool? darkText,
    String? blurImage,
    int? blurAmount,
  }) => Look(
    background: background ?? this.background,
    blur: blur ?? this.blur,
    accent: accent ?? this.accent,
    folder: folder ?? this.folder,
    darkText: darkText ?? this.darkText,
    blurImage: blurImage ?? this.blurImage,
    blurAmount: blurAmount ?? this.blurAmount,
  );

  Map<String, Object?> toJson() => {
    'background': background,
    'blur': blur,
    'accent': accent,
    'folder': folder,
    'darkText': darkText,
    'blurImage': blurImage,
    'blurAmount': blurAmount,
  };

  factory Look.fromJson(Map<String, Object?> j) {
    const d = Look();
    return Look(
      background: (j['background'] as int?) ?? d.background,
      blur: (j['blur'] as bool?) ?? d.blur,
      accent: (j['accent'] as int?) ?? d.accent,
      folder: (j['folder'] as int?) ?? d.folder,
      darkText: (j['darkText'] as bool?) ?? d.darkText,
      blurImage: j['blurImage'] as String?,
      blurAmount: (j['blurAmount'] as int?) ?? d.blurAmount,
    );
  }

  static Look of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LookScope>()?.look ?? const Look();

  @override
  bool operator ==(Object other) =>
      other is Look &&
      other.background == background &&
      other.blur == blur &&
      other.accent == accent &&
      other.folder == folder &&
      other.darkText == darkText &&
      other.blurImage == blurImage &&
      other.blurAmount == blurAmount;

  @override
  int get hashCode => Object.hash(background, blur, accent, folder, darkText, blurImage, blurAmount);
}

/// Gives the widgets below the current [Look].
class LookScope extends InheritedWidget {
  const LookScope({super.key, required this.look, required super.child});
  final Look look;

  @override
  bool updateShouldNotify(LookScope oldWidget) => look != oldWidget.look;
}
