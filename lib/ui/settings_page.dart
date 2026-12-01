import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../appearance.dart';
import '../categories.dart';
import '../native.dart';
import '../store.dart';
import 'glass.dart';
import 'sheets.dart';

/// Opens Settings: pages as iOS's Settings app.
Future<void> openSettings(BuildContext context, DrawerStore store) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => SettingsPage(store: store)));

/// A page of settings, as in iOS: a glass back button, a large title, and grouped lists on
/// the grouped background.
class SettingsScaffold extends StatelessWidget {
  const SettingsScaffold({super.key, required this.title, required this.children, this.action});
  final String title;
  final List<Widget> children;

  /// A button at the top right.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final media = MediaQuery.of(context);
    // iOS's grouped background.
    final background = palette.dark ? const Color(0xFF000000) : const Color(0xFFF2F2F7);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: palette.dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: background,
        body: Stack(
          children: [
            ListView(
              padding: EdgeInsets.fromLTRB(16, media.padding.top + 56, 16, media.padding.bottom + 32),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 8, 4, 16),
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                      color: palette.text,
                    ),
                  ),
                ),
                ...children,
              ],
            ),
            // As iOS's scroll edge: what scrolls up fades out under the buttons.
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: media.padding.top + 64,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        background,
                        background.withValues(alpha: 0.85),
                        background.withValues(alpha: 0),
                      ],
                      stops: const [0, 0.6, 1],
                    ),
                  ),
                ),
              ),
            ),
            // The buttons stay in place, floating over the page, as on iOS.
            Positioned(
              left: 16,
              right: 16,
              top: media.padding.top + 6,
              child: Row(
                children: [
                  PageButton(
                    semanticLabel: 'Back',
                    icon: CupertinoIcons.chevron_back,
                    onPressed: () => Navigator.maybePop(context),
                  ),
                  const Spacer(),
                  ?action,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A round button floating over a Settings page (Back, Add): solid, with a soft shadow, as
/// the page is solid; glass would have nothing behind it worth blurring.
class PageButton extends StatelessWidget {
  const PageButton({super.key, required this.icon, required this.onPressed, required this.semanticLabel});
  final IconData icon;
  final VoidCallback onPressed;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: palette.dark ? const Color(0xFF2C2C2E) : const Color(0xFFFFFFFF),
            boxShadow: const [BoxShadow(color: Color(0x1F000000), blurRadius: 10, offset: Offset(0, 3))],
          ),
          child: Icon(icon, size: 22, color: palette.text),
        ),
      ),
    );
  }
}

/// A setting's icon, as iOS's: a white symbol on a coloured rounded square.
Widget settingIcon(IconData icon, Color color) => Container(
  width: 30,
  height: 30,
  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
  child: Icon(icon, color: CupertinoColors.white, size: 19),
);

/// A row that opens another page.
Widget _link(Widget icon, String title, String? value, VoidCallback onTap) => Builder(
  builder: (context) => ListRow(
    leading: icon,
    title: Text(title),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (value != null)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 140),
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Palette.of(context).dim, fontSize: 16),
            ),
          ),
        const SizedBox(width: 6),
        ListRow.chevron,
      ],
    ),
    onTap: onTap,
  ),
);

/// A setting turned on and off with a switch; tapping the row flips it too.
Widget toggle(String title, bool value, ValueChanged<bool>? onChanged, {String? description, Widget? icon}) =>
    ListRow(
      leading: icon,
      title: Text(title),
      subtitle: description == null ? null : Text(description),
      trailing: CupertinoSwitch(value: value, onChanged: onChanged),
      onTap: onChanged == null ? null : () => onChanged(!value),
    );

/// A setting with a few choices, as a segmented control under its title.
Widget _choice<T extends Enum>(
  String title,
  List<T> values,
  String Function(T) label,
  T selected,
  ValueChanged<T> onSelected, {
  Widget? icon,
}) => Builder(
  builder: (context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (icon != null) ...[icon, const SizedBox(width: 16)],
            Text(title, style: TextStyle(fontSize: 17, color: Palette.of(context).text)),
          ],
        ),
        const SizedBox(height: 10),
        _Segments(
          labels: [for (final v in values) label(v)],
          selected: values.indexOf(selected),
          onSelected: (i) => onSelected(values[i]),
        ),
      ],
    ),
  ),
);

// ---- Settings ------------------------------------------------------------------------------

/// ⋯ › Settings: how the App page looks and behaves.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.store});
  final DrawerStore store;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => SettingsScaffold(
        title: 'Settings',
        children: [
          section([
            _link(
              settingIcon(CupertinoIcons.circle_lefthalf_fill, CupertinoColors.systemBlue),
              'Appearance',
              store.appearance.mode.label,
              () =>
                  Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: (_) => AppearancePage(store: store))),
            ),
            _link(
              settingIcon(CupertinoIcons.square_grid_2x2_fill, CupertinoColors.systemPurple),
              'Icon pack',
              store.iconPack == null ? 'System icons' : store.iconPackLabel ?? store.iconPack!,
              () =>
                  Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: (_) => IconPackPage(store: store))),
            ),
          ]),
          section(header: 'Layout', [
            ListRow(
              leading: settingIcon(CupertinoIcons.square_grid_3x2_fill, CupertinoColors.systemIndigo),
              title: const Text('Columns'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${store.columns}', style: TextStyle(fontSize: 17, color: Palette.of(context).dim)),
                  const SizedBox(width: 12),
                  _Stepper(value: store.columns, min: 3, max: 7, onChanged: store.setColumns),
                ],
              ),
            ),
            _choice(
              'Category bar position',
              BarPosition.values,
              (p) => p.label,
              store.barPosition,
              store.setBarPosition,
              icon: settingIcon(CupertinoIcons.sidebar_left, CupertinoColors.systemTeal),
            ),
            toggle(
              'Stack apps from bottom',
              store.stackFromBottom,
              store.setStackFromBottom,
              description: 'The first apps are in the bottom row, and the rows fill upwards',
              icon: settingIcon(CupertinoIcons.arrow_down_to_line, CupertinoColors.systemGreen),
            ),
            toggle(
              'Move icons down',
              store.moveIconsDown,
              store.setMoveIconsDown,
              description: 'Brings the icons closer to your thumb to reach them more easily',
              icon: settingIcon(CupertinoIcons.arrow_down_circle_fill, CupertinoColors.systemOrange),
            ),
            toggle(
              'Title bar above the app list',
              store.titleAboveList,
              store.setTitleAboveList,
              description: 'The title moves with the list; off, it stays at the top of the screen',
              icon: settingIcon(CupertinoIcons.textformat, CupertinoColors.systemPink),
            ),
            toggle(
              'Icon labels',
              store.showLabels,
              store.setShowLabels,
              description: "Show each app's name under its icon",
              icon: settingIcon(CupertinoIcons.tag_fill, CupertinoColors.systemRed),
            ),
            toggle(
              'Categories label',
              store.categoryLabels,
              store.setCategoryLabels,
              description: "Show the category's name under its icon",
              icon: settingIcon(CupertinoIcons.text_badge_checkmark, CupertinoColors.systemYellow),
            ),
            toggle(
              'Center folders',
              store.centerFolders,
              store.setCenterFolders,
              description: 'Folders open in the middle of the screen instead of next to their icon',
              icon: settingIcon(CupertinoIcons.folder_fill, CupertinoColors.systemBlue),
            ),
          ]),
          section(header: 'Gestures', [
            toggle(
              'Search apps by index',
              store.searchByIndex,
              store.setSearchByIndex,
              description: 'Slide along the A to Z strip to find apps by their first letter',
              icon: settingIcon(CupertinoIcons.textformat_abc, CupertinoColors.systemGrey),
            ),
            toggle(
              'Gesture support',
              store.gestures,
              store.setGestures,
              description: 'Pull the drawer down to close it',
              icon: settingIcon(CupertinoIcons.hand_draw_fill, CupertinoColors.systemGreen),
            ),
          ]),
          section(header: 'Smart Launcher', [
            _link(
              settingIcon(CupertinoIcons.arrow_down_doc_fill, CupertinoColors.systemOrange),
              'Import from Smart Launcher',
              null,
              () => importFromSmartLauncher(Navigator.of(context).context, store),
            ),
          ]),
        ],
      ),
    );
  }
}

// ---- Appearance ----------------------------------------------------------------------------

/// Settings › Appearance, as iOS's Display & Brightness: light or dark, the Liquid Glass
/// look, the picture of the wallpaper behind the glass, and how much work the glass does.
class AppearancePage extends StatelessWidget {
  const AppearancePage({super.key, required this.store});
  final DrawerStore store;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final a = store.appearance;
        void set(Appearance v) => store.setAppearance(v);
        final system = MediaQuery.platformBrightnessOf(context);
        final shown = switch (a.mode) {
          AppearanceMode.light => Brightness.light,
          AppearanceMode.dark => Brightness.dark,
          AppearanceMode.automatic => system,
        };
        return SettingsScaffold(
          title: 'Appearance',
          children: [
            section(header: 'Appearance', [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _Preview(
                      label: 'Light',
                      brightness: Brightness.light,
                      appearance: a,
                      selected: shown == Brightness.light,
                      onTap: () => set(a.copyWith(mode: AppearanceMode.light)),
                    ),
                    _Preview(
                      label: 'Dark',
                      brightness: Brightness.dark,
                      appearance: a,
                      selected: shown == Brightness.dark,
                      onTap: () => set(a.copyWith(mode: AppearanceMode.dark)),
                    ),
                  ],
                ),
              ),
              toggle(
                'Automatic',
                a.mode == AppearanceMode.automatic,
                (on) => set(
                  a.copyWith(
                    mode: on
                        ? AppearanceMode.automatic
                        : system == Brightness.dark
                        ? AppearanceMode.dark
                        : AppearanceMode.light,
                  ),
                ),
                description: 'Light or dark as the rest of your phone',
              ),
            ]),
            section(
              header: 'Liquid Glass',
              footer:
                  'Clear is more transparent and tinted increases opacity, adding contrast to '
                  'content and controls.',
              [
                _GlassSample(appearance: a, brightness: shown),
                _GlassTint(
                  tint: a.tint,
                  onChanged: (v) => set(a.copyWith(tint: v)),
                ),
              ],
            ),
            section(
              header: 'Wallpaper',
              footer:
                  'The glass bends and blurs a picture of your wallpaper: Android does not let '
                  'apps see the wallpaper itself. To capture it, as Smart Launcher does, Drawer '
                  'hides everything, Android asks to capture the screen, and one picture of the '
                  'bare wallpaper is kept.',
              [
                _WallpaperRow(store: store),
                ListRow(
                  title: Text(
                    'Choose a picture instead',
                    style: TextStyle(color: Palette.of(context).accent),
                  ),
                  subtitle: const Text('A screenshot of your home screen, or your wallpaper image'),
                  onTap: () => _choosePicture(context, store),
                ),
                toggle(
                  'Blur',
                  a.blur && a.blurredWallpaper != null,
                  a.wallpaper == null ? null : (v) => set(a.copyWith(blur: v)),
                  description: 'A blurred picture of your wallpaper behind the drawer',
                ),
                if (a.wallpaper != null && a.blur) _BlurStrength(store: store),
                toggle('Dark Appearance Dims Wallpaper', a.dimInDark, (v) => set(a.copyWith(dimInDark: v))),
                toggle(
                  'Ask when the wallpaper changes',
                  a.askOnWallpaperChange,
                  (v) => set(a.copyWith(askOnWallpaperChange: v)),
                  description: 'Offer to capture the new wallpaper whenever a change is detected',
                ),
              ],
            ),
            section(
              header: 'Glass quality',
              footer:
                  'Best bends the wallpaper at the edges of the glass, as a lens. Balanced does '
                  'not. Fast also leaves what is behind menus and sheets unblurred, for slower '
                  'phones.',
              [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: _Segments(
                    labels: [for (final l in GlassLevel.values) l.label],
                    selected: a.level.index,
                    onSelected: (i) => set(a.copyWith(level: GlassLevel.values[i])),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// A small picture of the App page in one appearance, with its name and a tick circle under
/// it, as iOS's Light and Dark choices.
class _Preview extends StatelessWidget {
  const _Preview({
    required this.label,
    required this.brightness,
    required this.appearance,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Brightness brightness;
  final Appearance appearance;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final dark = brightness == Brightness.dark;
    final glass = dark
        ? tintBetween(
            appearance.tint,
            const Color(0x1F1C1C1E),
            const Color(0x4D1C1C1E),
            const Color(0xD91C1C1E),
          )
        : tintBetween(
            appearance.tint,
            const Color(0x1FFFFFFF),
            const Color(0x59FFFFFF),
            const Color(0xE6F8F8F8),
          );
    final ink = dark ? CupertinoColors.white : const Color(0xFF000000);
    final picture = appearance.background;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            Container(
              width: 84,
              height: 168,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.text.withValues(alpha: 0.15)),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (picture != null)
                    Image.file(File(picture), fit: BoxFit.cover, cacheWidth: 200)
                  else
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: dark
                              ? const [Color(0xFF1B2A6B), Color(0xFF5B2A86), Color(0xFF0E0E1A)]
                              : const [Color(0xFF8EC5FC), Color(0xFFE0C3FC), Color(0xFFFDE2C8)],
                        ),
                      ),
                    ),
                  ColoredBox(color: appearance.pictureOverlay(brightness)),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 14, 8, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(width: 34, height: 6, color: ink.withValues(alpha: 0.85)),
                        const SizedBox(height: 10),
                        Expanded(
                          child: GridView.count(
                            crossAxisCount: 4,
                            mainAxisSpacing: 5,
                            crossAxisSpacing: 5,
                            physics: const NeverScrollableScrollPhysics(),
                            children: [
                              for (var i = 0; i < 16; i++)
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: ink.withValues(alpha: 0.55),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        // The category bar, as glass.
                        Container(
                          height: 18,
                          decoration: BoxDecoration(
                            color: glass,
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                              color: CupertinoColors.white.withValues(alpha: 0.35),
                              width: 0.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(label, style: TextStyle(fontSize: 15, color: palette.text)),
            const SizedBox(height: 6),
            Icon(
              selected ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle,
              color: selected ? palette.accent : palette.dim,
              size: 24,
            ),
          ],
        ),
      ),
    );
  }
}

/// The picture of the wallpaper: a thumbnail, and a button to capture it (again).
class _WallpaperRow extends StatelessWidget {
  const _WallpaperRow({required this.store});
  final DrawerStore store;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final a = store.appearance;
    final path = a.wallpaper;
    return ListRow(
      leading: Container(
        width: 30,
        height: 52,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: palette.wash, borderRadius: BorderRadius.circular(6)),
        child: path == null
            ? Icon(CupertinoIcons.photo, size: 18, color: palette.dim)
            : Image.file(File(path), fit: BoxFit.cover, cacheWidth: 90),
      ),
      title: const Text('Wallpaper picture'),
      subtitle: Text(
        path == null
            ? 'Capture your wallpaper, so the glass can show it'
            : 'Capture it again when you change your wallpaper',
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (path != null)
            IconButton(
              tooltip: 'Remove picture',
              color: CupertinoColors.systemRed,
              icon: const Icon(CupertinoIcons.trash, size: 20),
              onPressed: () => store.setAppearance(store.appearance.withoutWallpaper()),
            ),
          CupertinoButton(
            padding: EdgeInsets.zero,
            minimumSize: const Size(44, 32),
            onPressed: () => captureWallpaper(context, store),
            child: Text(
              'Capture',
              style: TextStyle(color: palette.accent, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// Whether a capture is under way (Drawer is then away, behind the capture screen).
bool capturingWallpaper = false;

/// Captures the wallpaper (see [Native.captureWallpaper]) and keeps it,
/// with a blurred copy and Android's id of the wallpaper.
Future<void> captureWallpaper(BuildContext context, DrawerStore store) async {
  if (capturingWallpaper) return;
  final root = Navigator.of(context).context;
  capturingWallpaper = true;
  try {
    final picture = await Native.captureWallpaper(store.appearance.blurAmount);
    if (picture == null) return; // the user said no
    final id = picture.id ?? await Native.wallpaperId().catchError((Object _) => null);
    store.setAppearance(store.appearance.withWallpaper(picture.wallpaper, picture.blurred, id));
    if (root.mounted) toast(root, 'Wallpaper captured', type: ToastType.success);
  } on PlatformException catch (e) {
    if (root.mounted) {
      toast(root, e.message ?? 'Couldn’t capture the wallpaper. Try again.', type: ToastType.error);
    }
  } finally {
    capturingWallpaper = false;
  }
}

/// Asks whether to capture the wallpaper again: it changed since
/// its picture was taken. "Don't ask again" turns off Ask when the wallpaper changes.
Future<void> offerWallpaperCapture(BuildContext context, DrawerStore store) async {
  final root = Navigator.of(context).context;
  final answer = await showGlassDialog<String>(
    root,
    title: 'Your wallpaper changed',
    message: 'Capture the new one, so the glass shows it?',
    actions: [
      DialogAction(label: "Don't ask again", onPressed: () => Navigator.pop(root, 'never')),
      DialogAction(label: 'Not now', onPressed: () => Navigator.pop(root)),
      DialogAction(label: 'Capture', primary: true, onPressed: () => Navigator.pop(root, 'capture')),
    ],
  );
  if (answer == 'never') {
    store.setAppearance(store.appearance.copyWith(askOnWallpaperChange: false));
  } else if (answer == 'capture' && root.mounted) {
    await captureWallpaper(root, store);
  }
}

/// Lets the user pick a picture of their wallpaper, and keeps it with a blurred copy.
Future<void> _choosePicture(BuildContext context, DrawerStore store) async {
  final root = Navigator.of(context).context;
  try {
    final picture = await Native.pickWallpaperPicture(store.appearance.blurAmount);
    if (picture == null) return;
    // Taken to be of the wallpaper as it is now, to notice when it changes.
    final id = await Native.wallpaperId().catchError((Object _) => null);
    store.setAppearance(store.appearance.withWallpaper(picture.wallpaper, picture.blurred, id));
  } on PlatformException catch (e) {
    if (root.mounted) toast(root, e.message ?? 'Could not use that picture.', type: ToastType.error);
  }
}

/// Real glass over the wallpaper's picture (or a stand-in for it), to see what the slider
/// under it does, as in iOS 27's Liquid Glass setting.
class _GlassSample extends StatefulWidget {
  const _GlassSample({required this.appearance, required this.brightness});
  final Appearance appearance;
  final Brightness brightness;

  @override
  State<_GlassSample> createState() => _GlassSampleState();
}

class _GlassSampleState extends State<_GlassSample> {
  /// The sample's own picture behind its glass, as the App page has: the same glass, lens
  /// and all, rather than the plain blur glass gets over anything else.
  final _backdrop = GlassBackdrop();

  @override
  void dispose() {
    _backdrop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appearance = widget.appearance;
    final brightness = widget.brightness;
    final dark = brightness == Brightness.dark;
    final picture = appearance.background;
    final standIn = dark
        ? const [Color(0xFF1B2A6B), Color(0xFF5B2A86), Color(0xFF0E0E1A)]
        : const [Color(0xFF8EC5FC), Color(0xFFE0C3FC), Color(0xFFFDE2C8)];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: SizedBox(
          height: 150,
          child: LayoutBuilder(
            builder: (context, box) {
              _backdrop.use(
                path: picture,
                standIn: standIn,
                overlay: appearance.pictureOverlay(brightness),
                blur: GlassMaterial.of(appearance.tint, dark: dark, thick: false).blur,
                size: box.biggest,
              );
              return GlassBackdropScope(
                backdrop: _backdrop,
                child: Stack(
                  key: _backdrop.frame,
                  fit: StackFit.expand,
                  children: [
                    if (picture != null)
                      Image.file(File(picture), fit: BoxFit.cover, cacheWidth: 800)
                    else
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: standIn,
                          ),
                        ),
                      ),
                    ColoredBox(color: appearance.pictureOverlay(brightness)),
                    OnGlass(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              Glass(
                                radius: 22,
                                width: 44,
                                height: 44,
                                child: Builder(
                                  builder: (context) => Icon(
                                    CupertinoIcons.line_horizontal_3_decrease,
                                    color: Palette.of(context).text,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Glass(
                                  radius: 22,
                                  height: 44,
                                  padding: const EdgeInsets.symmetric(horizontal: 14),
                                  child: Builder(
                                    builder: (context) {
                                      final ink = Palette.of(context);
                                      return Row(
                                        children: [
                                          Icon(CupertinoIcons.search, size: 20, color: ink.text),
                                          const SizedBox(width: 8),
                                          Text('Search', style: TextStyle(fontSize: 17, color: ink.dim)),
                                        ],
                                      );
                                    },
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// iOS 27's Liquid Glass slider: clear at the left, tinted at the right. The glass changes as
/// the thumb moves; near the middle, the glass as it comes, the thumb settles on it.
class _GlassTint extends StatelessWidget {
  const _GlassTint({required this.tint, required this.onChanged});
  final double tint;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        children: [
          Icon(CupertinoIcons.square_on_square, size: 20, color: palette.dim),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Semantics(
                label: 'Glass opacity, from clear to tinted',
                child: CupertinoSlider(
                  key: const ValueKey('glass tint'),
                  value: tint,
                  onChanged: (v) => onChanged((v - tintRegular).abs() < 0.04 ? tintRegular : v),
                ),
              ),
            ),
          ),
          Icon(CupertinoIcons.square_fill_on_square_fill, size: 20, color: palette.dim),
        ],
      ),
    );
  }
}

/// How strong the blur is, 0 to 100. The picture is blurred again (by Android, from the kept
/// copy) when the finger lifts.
class _BlurStrength extends StatefulWidget {
  const _BlurStrength({required this.store});
  final DrawerStore store;

  @override
  State<_BlurStrength> createState() => _BlurStrengthState();
}

class _BlurStrengthState extends State<_BlurStrength> {
  late double _value = widget.store.appearance.blurAmount.toDouble();

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Row(
        children: [
          Icon(CupertinoIcons.drop, size: 18, color: palette.dim),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: CupertinoSlider(
                value: _value,
                max: 100,
                onChanged: (v) => setState(() => _value = v),
                onChangeEnd: (v) async {
                  final store = widget.store;
                  final amount = v.round();
                  store.setAppearance(store.appearance.copyWith(blurAmount: amount));
                  final path = await Native.blurPicture(amount).catchError((Object _) => null);
                  if (path != null) store.setAppearance(store.appearance.copyWith(blurredWallpaper: path));
                },
              ),
            ),
          ),
          Icon(CupertinoIcons.drop_fill, size: 22, color: palette.dim),
        ],
      ),
    );
  }
}

// ---- Icon packs ----------------------------------------------------------------------------

/// Settings › Icon pack: the apps' own icons, or an installed icon pack.
class IconPackPage extends StatefulWidget {
  const IconPackPage({super.key, required this.store});
  final DrawerStore store;

  @override
  State<IconPackPage> createState() => _IconPackPageState();
}

class _IconPackPageState extends State<IconPackPage> {
  late final Future<List<IconPackInfo>> _packs = Native.iconPacks().catchError(
    (Object _) => <IconPackInfo>[],
  );

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => FutureBuilder<List<IconPackInfo>>(
        future: _packs,
        builder: (context, snap) {
          final palette = Palette.of(context);
          final packs = snap.data ?? const <IconPackInfo>[];
          Widget option(String? package, String label, String? subtitle) => ListRow(
            title: Text(label),
            subtitle: subtitle == null ? null : Text(subtitle),
            trailing: store.iconPack == package
                ? Icon(CupertinoIcons.checkmark, color: palette.accent, size: 20)
                : null,
            onTap: () => store.setIconPack(package, label: label),
          );
          return SettingsScaffold(
            title: 'Icon pack',
            children: [
              section(
                footer: snap.connectionState == ConnectionState.done && packs.isEmpty
                    ? 'No icon packs are installed. Icon packs from the Play Store work here.'
                    : null,
                [
                  option(null, 'System icons', null),
                  for (final p in packs)
                    option(p.package, p.label, p.generator ? 'Styles each icon (Icon Pack Studio)' : null),
                ],
              ),
              if (snap.connectionState != ConnectionState.done) const CupertinoActivityIndicator(),
            ],
          );
        },
      ),
    );
  }
}

// ---- Categories ----------------------------------------------------------------------------

/// ⋯ › Edit categories: drag them into order; tap one to rename it, change its icon or
/// remove it.
class EditCategoriesPage extends StatelessWidget {
  const EditCategoriesPage({super.key, required this.store});
  final DrawerStore store;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => SettingsScaffold(
        title: 'Edit categories',
        action: PageButton(
          semanticLabel: 'Add category',
          icon: CupertinoIcons.plus,
          onPressed: () => addCategory(context, store),
        ),
        children: [
          section([
            // In the card, as tall as its rows: the page scrolls, not this list.
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: store.categories.length,
              onReorderItem: store.reorderCategories,
              itemBuilder: (context, i) {
                final c = store.categories[i];
                return ListRow(
                  key: ValueKey(c.id),
                  leading: Icon(categoryIcon(c.icon)),
                  title: Text(c.label),
                  subtitle: Text('${store.countIn(c.id)} items'),
                  // The grabber, as iOS's lists in edit mode: drag a row by it.
                  trailing: ReorderableDragStartListener(
                    index: i,
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(CupertinoIcons.line_horizontal_3, size: 22),
                    ),
                  ),
                  onTap: () => showCategoryMenu(context, store, c.id),
                );
              },
            ),
          ]),
        ],
      ),
    );
  }
}

/// A few choices side by side, one of them picked, as iOS's segmented control, as wide as
/// there is room.
class _Segments extends StatelessWidget {
  const _Segments({required this.labels, required this.selected, required this.onSelected});
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return SizedBox(
      width: double.infinity,
      child: CupertinoSlidingSegmentedControl<int>(
        groupValue: selected,
        onValueChanged: (i) {
          if (i != null) onSelected(i);
        },
        children: {
          for (final (i, label) in labels.indexed)
            i: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Text(label, style: TextStyle(fontSize: 15, color: palette.text)),
            ),
        },
      ),
    );
  }
}

/// A number raised and lowered with − and +, from [min] to [max], as iOS's stepper.
class _Stepper extends StatelessWidget {
  const _Stepper({required this.value, required this.min, required this.max, required this.onChanged});
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    Widget button(IconData icon, String label, int to) {
      final on = to >= min && to <= max;
      return Semantics(
        button: true,
        enabled: on,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: on ? () => onChanged(to) : null,
          child: SizedBox(
            width: 46,
            height: 34,
            child: Icon(icon, size: 18, color: on ? palette.text : palette.dim.withValues(alpha: 0.3)),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: palette.text.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(17),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          button(CupertinoIcons.minus, 'Fewer', value - 1),
          Container(width: 1, height: 18, color: palette.text.withValues(alpha: 0.14)),
          button(CupertinoIcons.plus, 'More', value + 1),
        ],
      ),
    );
  }
}
