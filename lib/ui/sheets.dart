import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../l10n/labels.dart';
import '../appearance.dart';
import '../categories.dart';
import '../native.dart';
import '../smart_launcher.dart';
import '../store.dart';
import 'folder_view.dart';
import 'glass.dart';
import 'popup.dart';
import 'settings_page.dart';
import 'tiles.dart';

/// A context that outlives the tile, popup or sheet a flow started from.
BuildContext _stable(BuildContext context) => Navigator.of(context).context;

/// The toast on screen, if any: a new one takes its place.
OverlayEntry? _toast;

/// A short message on a glass capsule, the package's GlassToast. It shows at the top, clear of
/// the category bar, the sheets and the thumb, over whatever is open, and goes by itself.
void toast(BuildContext context, String message, {GlassToastType type = GlassToastType.neutral}) {
  final overlay = Navigator.maybeOf(context)?.overlay;
  if (overlay == null || !overlay.mounted) return;
  if (_toast?.mounted ?? false) _toast!.remove();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _Toast(
      message: message,
      type: type,
      onDone: () {
        if (entry.mounted) entry.remove();
        if (_toast == entry) _toast = null;
      },
    ),
  );
  _toast = entry;
  overlay.insert(entry);
}

/// The package's GlassToast, on the overlay as the app shows it: one at a time, at the top,
/// not in the way of touches (the package's own GlassToast.show stacks them, and each takes
/// swipes).
class _Toast extends StatefulWidget {
  const _Toast({required this.message, required this.type, required this.onDone});
  final String message;
  final GlassToastType type;
  final VoidCallback onDone;

  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> with SingleTickerProviderStateMixin {
  /// It comes in, stays (a timer: nothing is drawn again meanwhile), and goes.
  late final _shown = AnimationController(vsync: this, duration: const Duration(milliseconds: 250))
    ..forward();
  late final _stay = Timer(
    const Duration(milliseconds: 2900),
    () => _shown.reverse().whenComplete(widget.onDone),
  );

  @override
  void initState() {
    super.initState();
    _stay; // starts it
  }

  @override
  void dispose() {
    _stay.cancel();
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            // Its text is coloured for its glass.
            child: OnGlass(
              child: growGlass(
                _shown,
                alignment: Alignment.topCenter,
                from: 0.9,
                child: Builder(
                  builder: (context) {
                    final look = GlassLook.of(context);
                    return GlassToast(
                      message: widget.message,
                      type: widget.type,
                      icon: widget.type == GlassToastType.neutral
                          ? const Icon(CupertinoIcons.info_circle_fill)
                          : null,
                      position: GlassToastPosition.top,
                      dismissible: false,
                      settings: look.panelSettings,
                      quality: look.quality,
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The dim behind a glass sheet: the sheet's own (lighter in light appearance), deeper as the
/// glass gets clear (see [Palette.dimBehindGlass]).
Color sheetBarrier(BuildContext context) {
  final palette = Palette.of(context);
  return palette.dimBehindGlass(regular: Color(palette.dark ? 0x6D000000 : 0x2B000000));
}

/// Opens a glass sheet from the bottom, as tall as what is in it. Its rows sit straight on its
/// glass ([sheetSection]), and its buttons are plain wells, not glass of their own (no glass
/// on glass), as in iOS's sheets.
Future<T?> _sheet<T>(
  BuildContext context,
  List<Widget> Function(BuildContext sheet) children, {
  String? title,
}) => showGlassSheet<T>(context, (sheet) => SheetBody(title: title, children: children(sheet)));

/// Opens a glass sheet from the bottom, the package's GlassModalSheet: a floating panel of
/// glass, with a grabber, that slides up over the page and is dragged or tapped away. [tall]
/// sheets take most of the screen (a list to pick from), and are solid there, as iOS's large
/// sheets; others are as tall as what [builder] makes.
Future<T?> showGlassSheet<T>(BuildContext context, WidgetBuilder builder, {bool tall = false}) {
  final root = _stable(context);
  final look = GlassLook.of(root);
  return GlassModalSheet.show<T>(
    context: root,
    detents: tall ? const {GlassSheetDetent.large} : const {GlassSheetDetent.fitted},
    barrierColor: sheetBarrier(context),
    settings: look.panelSettings,
    quality: look.quality,
    builder: (_) => OnGlass(
      // What is on the sheet (fields, buttons) is a plain well, not glass of its own.
      child: InheritedGlassSurfaceStyle(
        surfaceStyle: GlassSurfaceStyle.solid,
        child: Builder(builder: builder),
      ),
    ),
  );
}

/// What is in a sheet: an optional title, then [children], scrolling when they do not fit.
class SheetBody extends StatelessWidget {
  const SheetBody({super.key, this.title, required this.children});
  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // The sheet's own scrolling: a list at its top hands the drag over to the sheet.
    final scrolling = ScrollControllerProvider.of(context);
    return Material(
      type: MaterialType.transparency,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: media.size.height * 0.85),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Clear of the sheet's grabber.
            SizedBox(height: title == null ? 20 : 24),
            if (title != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                child: Text(
                  title!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: Palette.of(context).text,
                  ),
                ),
              ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                controller: scrolling?.controller,
                physics: scrolling?.physics,
                padding: EdgeInsets.fromLTRB(16, 0, 16, 4 + media.padding.bottom),
                children: children,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A group of rows (the package's GlassListTile) in a glass sheet: straight on the sheet's
/// glass, with hairlines between them, as iOS 26's sheets and menus, rather than on a solid
/// card ([section]), which hid the glass behind an opaque white or black panel.
Widget sheetSection(List<Widget> children, {String? header, String? footer}) =>
    _Section(header: header, footer: footer, children: children);

class _Section extends StatelessWidget {
  const _Section({required this.children, this.header, this.footer});
  final List<Widget> children;
  final String? header;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final note = TextStyle(fontSize: 13, color: palette.dim);
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      final row = children[i];
      rows.add(row);
      if (i < children.length - 1) {
        // Under the text, past the icon, as in iOS's lists.
        final indent = row is GlassListTile && row.leading != null ? 56.0 : 16.0;
        rows.add(
          Padding(
            padding: EdgeInsets.only(left: indent),
            child: Container(height: 0.5, color: palette.text.withValues(alpha: 0.14)),
          ),
        );
      }
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (header != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Text(header!.toUpperCase(), style: note),
            ),
          // The rows' press highlight keeps to the rounded corners.
          ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: rows,
            ),
          ),
          if (footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: Text(footer!, style: note),
            ),
        ],
      ),
    );
  }
}

/// A group of rows on a card, as iOS's inset grouped lists, for the solid Settings pages: the
/// package's GlassGroupedSection, solid, as iOS draws the cards of a list (glass is for what
/// floats over them).
Widget section(List<Widget> children, {String? header, String? footer}) => GlassGroupedSection(
  surfaceStyle: GlassSurfaceStyle.solid,
  margin: const EdgeInsets.only(bottom: 14),
  header: header == null ? null : Text(header.toUpperCase()),
  footer: footer == null ? null : Text(footer),
  children: children,
);

/// A row of a sheet's list that closes the sheet, then runs [action].
Widget _action(
  BuildContext sheet,
  IconData icon,
  String label,
  VoidCallback action, {
  bool destructive = false,
  Widget? trailing,
}) {
  final color = destructive ? CupertinoColors.systemRed : Palette.of(sheet).accent;
  return GlassListTile(
    leading: Icon(icon, color: color),
    title: Text(label, style: destructive ? const TextStyle(color: CupertinoColors.systemRed) : null),
    trailing: trailing,
    onTap: () {
      Navigator.pop(sheet);
      action();
    },
  );
}

// ---- Small dialogs -------------------------------------------------------------------------

/// Shows a glass dialog in the middle of the screen, the package's GlassDialog, as iOS's
/// alerts: a title, a message or [content], and capsule buttons (at most three). With
/// [dismissible], a tap outside closes it.
Future<T?> showGlassDialog<T>(
  BuildContext context, {
  required String title,
  String? message,
  Widget? content,
  required List<GlassDialogAction> actions,
  bool dismissible = false,
}) {
  final root = _stable(context);
  final look = GlassLook.of(root);
  return GlassDialog.show<T>(
    context: root,
    title: title,
    message: message,
    // What the app puts on the dialog is coloured for its glass, as the dialog's own text.
    content: content == null ? null : OnGlass(child: content),
    actions: actions,
    barrierDismissible: dismissible,
    barrierColor: sheetBarrier(context),
    settings: look.panelSettings,
    quality: look.quality,
  );
}

/// A search field, the package's GlassSearchBar: a magnifier, the text, and a button to clear
/// it. On the wallpaper it is a glass capsule ([glass]), with a round glass button beside it
/// to leave the search when there is an [onCancel]; on glass (a sheet), a plain well, as there
/// is no glass on glass.
class SearchField extends StatelessWidget {
  const SearchField({
    super.key,
    required this.controller,
    required this.onChanged,
    this.onSubmitted,
    this.onCancel,
    this.autofocus = false,
    this.glass = true,
  });
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onCancel;
  final bool autofocus;
  final bool glass;

  @override
  Widget build(BuildContext context) {
    final ink = glass ? Palette.onGlass(context) : Palette.of(context);
    final look = GlassLook.of(context);
    return GlassSearchBar(
      controller: controller,
      autofocus: autofocus,
      placeholder: tr.searchApps,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      onCancel: onCancel,
      showsCancelButton: onCancel != null,
      cancelButtonAlwaysVisible: true,
      cancelButtonSemanticLabel: tr.cancel,
      clearButtonSemanticLabel: tr.clear,
      height: glass ? 44 : 40,
      textStyle: TextStyle(fontSize: 17, color: ink.text),
      placeholderStyle: TextStyle(fontSize: 17, color: ink.dim),
      searchIconColor: ink.dim,
      clearIconColor: ink.dim,
      cancelButtonColor: ink.text,
      surfaceStyle: glass ? GlassSurfaceStyle.glass : GlassSurfaceStyle.solid,
      useOwnLayer: glass,
      settings: glass ? look.settings() : null,
      quality: glass ? look.quality : null,
    );
  }
}

/// How many dialogs are open that say or ask something only once, and are used up as they
/// are shown: the report of a crash (its file is deleted as it is read), the offers of a
/// picture of the wallpaper (marked as asked), what an import brought in. Leaving the drawer
/// leaves them open, and what is under them, for when the user is back (see
/// `_DrawerPageState._backToApps`).
var _onceOpen = 0;
bool get onceDialogOpen => _onceOpen > 0;

/// Counts [dialog] among those said only once ([onceDialogOpen]) until it is answered.
Future<T> once<T>(Future<T> dialog) {
  _onceOpen++;
  return dialog.whenComplete(() => _onceOpen--);
}

/// For tests: a test that ends with such a dialog open never sees it answered.
@visibleForTesting
void forgetOnceDialogs() => _onceOpen = 0;

/// Shows the report of Drawer's last crash (its stack trace), to copy and send on.
Future<void> showLastCrash(BuildContext context, String report) {
  final root = _stable(context);
  final lines = report.split('\n');
  final shown = lines.take(14).join('\n') + (lines.length > 14 ? '\n…' : '');
  return once(
    showGlassDialog<void>(
      root,
      title: tr.crashTitle,
      content: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(root).height * 0.45),
        child: SingleChildScrollView(
          child: Text(shown, style: const TextStyle(fontSize: 11, fontFamily: 'monospace')),
        ),
      ),
      actions: [
        GlassDialogAction(label: tr.ok, onPressed: () => Navigator.pop(root)),
        GlassDialogAction(
          label: tr.copy,
          isPrimary: true,
          onPressed: () {
            Clipboard.setData(ClipboardData(text: report));
            Navigator.pop(root);
            toast(root, tr.crashCopied, type: GlassToastType.success);
          },
        ),
      ],
    ),
  );
}

Future<String?> textPrompt(BuildContext context, {required String title, String initial = ''}) {
  final root = _stable(context);
  final controller = TextEditingController(text: initial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
  return showGlassDialog<String>(
    root,
    title: title,
    dismissible: true,
    content: Padding(
      padding: const EdgeInsets.only(top: 6),
      child: GlassTextField(
        controller: controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        textInputAction: TextInputAction.done,
        surfaceStyle: GlassSurfaceStyle.solid,
        onSubmitted: (v) => Navigator.pop(root, v),
      ),
    ),
    actions: [
      GlassDialogAction(label: tr.cancel, onPressed: () => Navigator.pop(root)),
      GlassDialogAction(label: tr.ok, isPrimary: true, onPressed: () => Navigator.pop(root, controller.text)),
    ],
  );
}

Future<bool> confirm(
  BuildContext context,
  String title, {
  String? body,
  String? yes,
  String? no,
  bool destructive = false,
}) async {
  final root = _stable(context);
  final ok = await showGlassDialog<bool>(
    root,
    title: title,
    message: body,
    dismissible: true,
    actions: [
      GlassDialogAction(label: no ?? tr.no, onPressed: () => Navigator.pop(root, false)),
      GlassDialogAction(
        label: yes ?? tr.yes,
        isPrimary: !destructive,
        isDestructive: destructive,
        onPressed: () => Navigator.pop(root, true),
      ),
    ],
  );
  return ok ?? false;
}

/// A message with an OK button. Said once: leaving the drawer keeps it ([once]).
Future<void> inform(BuildContext context, String title, String message) {
  final root = _stable(context);
  return once(
    showGlassDialog<void>(
      root,
      title: title,
      content: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(root).height * 0.5),
        child: SingleChildScrollView(child: Text(message, textAlign: TextAlign.center)),
      ),
      actions: [GlassDialogAction(label: tr.ok, isPrimary: true, onPressed: () => Navigator.pop(root))],
    ),
  );
}

/// Dragging icons into place only makes sense in custom order: offer to switch to it.
Future<bool> confirmCustomOrder(BuildContext context, DrawerStore store) async {
  if (store.sort == SortMode.custom) return true;
  final ok = await confirm(
    context,
    tr.customOrderTitle,
    body: tr.customOrderBody(store.sort.label, SortMode.custom.label),
  );
  if (ok) store.useCustomOrder();
  return ok;
}

Future<String?> pickCategory(BuildContext context, DrawerStore store, {String? exclude, String? title}) {
  return _sheet<String>(
    context,
    title: title ?? tr.moveTo,
    (sheet) => [
      sheetSection([
        for (final c in store.categories)
          if (c.id != exclude)
            GlassListTile(
              leading: Icon(categoryIcon(c.icon), color: Palette.of(sheet).accent),
              title: Text(c.name),
              trailing: Text('${store.countIn(c.id)}', style: TextStyle(color: Palette.of(sheet).dim)),
              onTap: () => Navigator.pop(sheet, c.id),
            ),
      ]),
    ],
  );
}

/// Lets the user tick apps; returns their components.
Future<List<String>> pickApps(
  BuildContext context,
  DrawerStore store, {
  required String title,
  Set<String> exclude = const {},
}) async {
  final picked = await showGlassSheet<List<String>>(
    context,
    (_) => _AppPicker(store: store, title: title, exclude: exclude),
    tall: true,
  );
  return picked ?? const [];
}

/// Ticks apps from a list, under a search bar. Ticked apps stay ticked while the list is
/// searched.
class _AppPicker extends StatefulWidget {
  const _AppPicker({required this.store, required this.title, required this.exclude});
  final DrawerStore store;
  final String title;
  final Set<String> exclude;

  @override
  State<_AppPicker> createState() => _AppPickerState();
}

class _AppPickerState extends State<_AppPicker> {
  late final _apps = [
    for (final a in widget.store.visibleApps)
      if (!widget.exclude.contains(a.component)) a,
  ];
  final _picked = <String>{};
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final palette = Palette.of(context);
    final shown = _query.text.trim().isEmpty ? _apps : store.search(_query.text, among: _apps);
    return Material(
      type: MaterialType.transparency,
      child: Padding(
        // Clear of the sheet's grabber.
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
        child: Column(
          children: [
            // As iOS's sheets: Cancel, the title, and the action that keeps the choice.
            Row(
              children: [
                CupertinoButton(
                  padding: EdgeInsets.zero,
                  onPressed: () => Navigator.pop(context),
                  child: Text(tr.cancel, style: TextStyle(color: palette.accent)),
                ),
                Expanded(
                  child: Text(
                    widget.title,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: palette.text),
                  ),
                ),
                CupertinoButton(
                  padding: EdgeInsets.zero,
                  onPressed: () => Navigator.pop(context, _picked.toList()),
                  child: Text(
                    tr.addCount(_picked.length),
                    style: TextStyle(color: palette.accent, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // A plain field: the sheet is glass already.
            SearchField(controller: _query, glass: false, onChanged: (_) => setState(() {})),
            const SizedBox(height: 12),
            Expanded(
              child: shown.isEmpty
                  ? Center(
                      child: Text(tr.noAppsFound, style: TextStyle(color: palette.dim)),
                    )
                  : ListView.builder(
                      controller: ScrollControllerProvider.of(context)?.controller,
                      physics: ScrollControllerProvider.of(context)?.physics,
                      padding: EdgeInsets.only(bottom: 16 + MediaQuery.paddingOf(context).bottom),
                      itemCount: shown.length,
                      itemBuilder: (_, i) {
                        final a = shown[i];
                        final on = _picked.contains(a.component);
                        return _AppChoice(
                          app: a,
                          subtitle: store.category(store.categoryOf(a.component) ?? '')?.name ?? '',
                          picked: on,
                          onTap: () =>
                              setState(() => on ? _picked.remove(a.component) : _picked.add(a.component)),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// An app in the picker: its icon, name and category, and a tick circle as iOS's.
class _AppChoice extends StatelessWidget {
  const _AppChoice({required this.app, required this.subtitle, required this.picked, required this.onTap});
  final AppInfo app;
  final String subtitle;
  final bool picked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Semantics(
      checked: picked,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Row(
            children: [
              AppIcon(app.component, size: 40),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      app.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16, color: palette.text),
                    ),
                    Text(subtitle, maxLines: 1, style: TextStyle(fontSize: 13, color: palette.dim)),
                  ],
                ),
              ),
              Icon(
                picked ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle,
                color: picked ? palette.accent : palette.dim,
                size: 26,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<String?> pickIcon(BuildContext context) {
  return _sheet<String>(
    context,
    title: tr.icon,
    (sheet) => [
      Wrap(
        alignment: WrapAlignment.center,
        children: [
          for (final e in categoryIcons.entries)
            IconButton(
              iconSize: 28,
              padding: const EdgeInsets.all(12),
              color: Palette.of(sheet).text,
              icon: Icon(e.value),
              onPressed: () => Navigator.pop(sheet, e.key),
            ),
        ],
      ),
    ],
  );
}

// ---- Item menus (long press) ---------------------------------------------------------------

/// An app's long press menu: a small glass popup next to its icon ([anchor]), as iOS's
/// context menus.
Future<void> showAppMenu(
  BuildContext context,
  DrawerStore store,
  AppInfo app, {
  required Rect anchor,
  MenuHold? hold,
}) {
  final root = _stable(context);
  final folder = store.folderOf(app.component);
  final category = store.category(store.categoryOf(app.component) ?? '');
  return showPopup(
    root,
    anchor: anchor,
    hold: hold,
    children: (popup) => [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
        child: Row(
          children: [
            AppIcon(app.component, size: 36, paused: app.paused),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    app.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Palette.of(popup).text,
                    ),
                  ),
                  _AppVersion(app),
                ],
              ),
            ),
            // App details is a button in the popup's header.
            IconButton(
              tooltip: tr.appInfo,
              visualDensity: VisualDensity.compact,
              color: Palette.of(popup).accent,
              icon: const Icon(CupertinoIcons.info_circle, size: 24),
              onPressed: () {
                Navigator.pop(popup);
                Native.appInfo(app.component);
              },
            ),
          ],
        ),
      ),
      popupGap(popup),
      if (folder == null)
        popupItem(
          popup,
          CupertinoIcons.folder_badge_plus,
          tr.addToFolder,
          () => _addToFolder(root, store, app),
        )
      else
        popupItem(
          popup,
          CupertinoIcons.folder_badge_minus,
          tr.removeFromFolder,
          () => store.removeFromFolder(app.component),
        ),
      popupItem(popup, CupertinoIcons.arrow_right_square, tr.moveToCategory, () async {
        final id = await pickCategory(root, store, exclude: category?.id);
        if (id != null) store.moveToCategory(app.component, id);
      }),
      popupItem(popup, CupertinoIcons.eye_slash, tr.hide, () {
        store.hide(app.component);
        toast(root, tr.appHidden(app.label));
      }),
      // Uninstall last, apart.
      if (!app.system) ...[
        popupGap(popup),
        popupItem(
          popup,
          CupertinoIcons.trash,
          tr.uninstall,
          () => Native.uninstall(app.component),
          destructive: true,
        ),
      ],
    ],
  );
}

Future<void> _addToFolder(BuildContext root, DrawerStore store, AppInfo app) async {
  final categoryId = store.categoryOf(app.component)!;
  final existing = [
    for (final f in store.folders.values)
      if (f.category == categoryId) f,
  ];
  final choice = existing.isEmpty
      ? ''
      : await _sheet<String>(
          root,
          title: tr.addToFolder,
          (sheet) => [
            sheetSection([
              GlassListTile(
                leading: Icon(CupertinoIcons.folder_badge_plus, color: Palette.of(sheet).accent),
                title: Text(tr.newFolder),
                onTap: () => Navigator.pop(sheet, ''),
              ),
              for (final f in existing)
                GlassListTile(
                  leading: FolderIcon(store.folderApps(f), size: 36, glass: false),
                  title: Text(f.title),
                  onTap: () => Navigator.pop(sheet, f.id),
                ),
            ]),
          ],
        );
  if (choice == null) return;
  if (choice.isNotEmpty) {
    store.addToFolder(choice, app.component);
    return;
  }
  if (!root.mounted) return;
  final name = await textPrompt(root, title: tr.newFolder, initial: tr.folder);
  if (name == null) return;
  store.createFolder(categoryId, name: name.trim().isEmpty ? tr.folder : name.trim(), apps: [app.component]);
}

/// A folder's long press menu: a small glass popup next to it ([anchor]).
Future<void> showFolderMenu(
  BuildContext context,
  DrawerStore store,
  String folderId, {
  required Rect anchor,
  MenuHold? hold,
}) {
  final root = _stable(context);
  final folder = store.folders[folderId]!;
  final apps = store.folderApps(folder);
  return showPopup(
    root,
    anchor: anchor,
    hold: hold,
    children: (popup) => [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Row(
          children: [
            FolderIcon(apps, size: 36, glass: false),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    folder.title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Palette.of(popup).text,
                    ),
                  ),
                  Text(
                    tr.appCount(apps.length),
                    style: TextStyle(fontSize: 12, color: Palette.of(popup).dim),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      popupGap(popup),
      popupItem(popup, CupertinoIcons.pencil, tr.rename, () async {
        final name = await textPrompt(root, title: tr.folderName, initial: folder.name);
        if (name != null) store.renameFolder(folderId, name);
      }),
      popupItem(popup, CupertinoIcons.arrow_right_square, tr.moveToCategory, () async {
        final id = await pickCategory(root, store, exclude: folder.category);
        if (id != null) store.moveToCategory(folder.key, id);
      }),
      popupItem(
        popup,
        CupertinoIcons.folder_badge_minus,
        tr.removeFolder,
        () => store.ungroup(folderId),
        destructive: true,
      ),
    ],
  );
}

// ---- Categories ----------------------------------------------------------------------------

Future<void> showCategoryMenu(BuildContext context, DrawerStore store, String categoryId) {
  final root = _stable(context);
  final c = store.category(categoryId)!;
  return _sheet(
    root,
    title: c.name,
    (sheet) => [
      sheetSection(footer: tr.itemCount(store.countIn(c.id)), [
        _action(sheet, CupertinoIcons.pencil, tr.rename, () async {
          final name = await textPrompt(root, title: tr.categoryName, initial: c.name);
          if (name != null) store.renameCategory(c.id, name);
        }),
        _action(sheet, CupertinoIcons.photo, tr.changeIcon, () async {
          final icon = await pickIcon(root);
          if (icon != null) store.setCategoryIcon(c.id, icon);
        }),
      ]),
      sheetSection([
        _action(
          sheet,
          CupertinoIcons.trash,
          tr.removeCategory(c.name),
          () => _removeCategory(root, store, c),
          destructive: true,
        ),
      ]),
    ],
  );
}

Future<void> _removeCategory(BuildContext root, DrawerStore store, Category c) async {
  if (store.categories.length <= 1) {
    toast(root, tr.cannotRemoveLastCategory, type: GlassToastType.warning);
    return;
  }
  final count = store.countIn(c.id);
  if (count == 0) {
    if (await confirm(
      root,
      tr.removeCategoryQuestion(c.name),
      yes: tr.remove,
      no: tr.cancel,
      destructive: true,
    )) {
      store.removeCategory(c.id);
    }
    return;
  }
  // "Before removing this category, you need to move these apps into a different category."
  final dest = await pickCategory(root, store, exclude: c.id, title: tr.moveItemsTo(count));
  if (dest != null) store.removeCategory(c.id, moveTo: dest);
}

/// tr.addCategory: a built-in one (offering to move its apps in) or a custom one.
/// Returns the new category's id.
Future<String?> addCategory(BuildContext context, DrawerStore store) async {
  final root = _stable(context);
  final missing = store.missingBuiltIns;
  final choice = await _sheet<Object>(
    root,
    title: tr.addCategory,
    (sheet) => [
      sheetSection([
        GlassListTile(
          leading: Icon(CupertinoIcons.plus_circle, color: Palette.of(sheet).accent),
          title: Text(tr.customCategory),
          trailing: GlassListTile.chevron,
          onTap: () => Navigator.pop(sheet, 'custom'),
        ),
      ]),
      if (missing.isNotEmpty)
        sheetSection(header: tr.suggested, [
          for (final d in missing)
            GlassListTile(
              leading: Icon(categoryIcon(d.icon), color: Palette.of(sheet).accent),
              title: Text(d.name),
              onTap: () => Navigator.pop(sheet, d),
            ),
        ]),
    ],
  );
  if (choice == null || !root.mounted) return null;
  if (choice is! CategoryDef) {
    final name = await textPrompt(root, title: tr.newCategory);
    if (name == null) return null;
    final icon = root.mounted ? await pickIcon(root) : null;
    return store.addCategory(label: name, icon: icon ?? 'folder').id;
  }
  final c = store.addCategory(def: choice);
  final fits = store.appsBelongingTo(c.id);
  if (fits.isNotEmpty && root.mounted) {
    final shown = fits.take(6).map((a) => a.label).join(', ');
    final names = fits.length > 6 ? tr.listAndMore(shown, fits.length - 6) : shown;
    if (await confirm(root, tr.organizeTitle, body: tr.organizeBody(names, c.name))) {
      store.moveAppsTo(fits.map((a) => a.component), c.id);
    }
  }
  return c.id;
}

// ---- The App page menu ---------------------------------------------------------------------

/// The ⋯ menu: adding folders and categories, sorting, and the rest, on a glass sheet. It is
/// compact, so all of it is near the bottom of the screen, within reach of the thumb; the
/// layout options are in Settings.
Future<void> showDrawerMenu(
  BuildContext context,
  DrawerStore store, {
  required String? currentCategory,
  required void Function(String id) openCategory,
}) {
  final root = _stable(context);
  return _sheet(
    root,
    (sheet) => [
      ListenableBuilder(
        listenable: store,
        builder: (sheet, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The two things made here most often, first and big.
            Row(
              children: [
                _quickAction(
                  sheet,
                  CupertinoIcons.folder_badge_plus,
                  tr.addFolder,
                  currentCategory == null
                      ? null
                      : () {
                          final f = store.createFolder(currentCategory);
                          openFolder(root, store, f.id);
                        },
                ),
                const SizedBox(width: 12),
                _quickAction(sheet, CupertinoIcons.square_grid_2x2, tr.addCategory, () async {
                  final id = await addCategory(root, store);
                  if (id != null) openCategory(id);
                }),
              ],
            ),
            const SizedBox(height: 14),
            _label(sheet, tr.sorting),
            _SortPicker(store: store),
            const SizedBox(height: 14),
            sheetSection([
              _action(sheet, CupertinoIcons.square_list, tr.editCategories, () {
                Navigator.of(root)
                    .push(MaterialPageRoute<void>(builder: (_) => EditCategoriesPage(store: store)));
              }, trailing: GlassListTile.chevron),
              _action(sheet, CupertinoIcons.wand_stars, tr.reorderApps, () async {
                if (await confirm(
                  root,
                  tr.reorderQuestion,
                  body: tr.reorderBody,
                  yes: tr.reorder,
                  no: tr.cancel,
                )) {
                  store.autoSortAgain();
                  if (root.mounted) {
                    toast(root, tr.reorderDone, type: GlassToastType.success);
                  }
                }
              }),
              _action(
                sheet,
                CupertinoIcons.eye_slash,
                tr.hiddenApps,
                () => showHiddenApps(root, store),
                trailing: Text('${store.hiddenApps.length}', style: TextStyle(color: Palette.of(sheet).dim)),
              ),
              _action(
                sheet,
                CupertinoIcons.gear,
                tr.settings,
                () => openSettings(root, store),
                trailing: GlassListTile.chevron,
              ),
            ]),
          ],
        ),
      ),
    ],
  );
}

/// The sorting modes, as capsules that light up when chosen (the package's toggle buttons,
/// plain wells here, on the sheet's glass).
class _SortPicker extends StatelessWidget {
  const _SortPicker({required this.store});
  final DrawerStore store;

  @override
  Widget build(BuildContext context) {
    // One row that scrolls sideways, as iOS's filter capsules, rather than two rows.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          for (final m in SortMode.values)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              // One of several: picking one unpicks the others.
              child: GlassToggle.button(
                label: m.short,
                value: store.sort == m,
                onChanged: (_) => store.setSort(m),
                semanticsInMutuallyExclusiveGroup: true,
              ),
            ),
        ],
      ),
    );
  }
}

/// A small heading over a part of a sheet, as iOS's section headers.
Widget _label(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
  child: Text(text.toUpperCase(), style: TextStyle(fontSize: 13, color: Palette.of(context).dim)),
);

/// A big button with its icon above its label, for the top of the menu (the package's
/// GlassButton, a plain well here, on the sheet's glass). It closes the menu, then runs
/// [action]; without one, it is greyed out.
Widget _quickAction(BuildContext sheet, IconData icon, String label, VoidCallback? action) {
  final palette = Palette.of(sheet);
  return Expanded(
    child: GlassButton.custom(
      label: label,
      height: 68,
      shape: const LiquidRoundedSuperellipse(borderRadius: 22),
      enabled: action != null,
      onTap: () {
        if (action == null) return;
        Navigator.pop(sheet);
        action();
      },
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: action == null ? palette.dim : palette.accent, size: 26),
          const SizedBox(height: 6),
          // On one line, a little smaller where a language says it at length, rather than on two,
          // which the button is not tall enough for.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(color: action == null ? palette.dim : palette.text, fontSize: 14),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

Future<void> showHiddenApps(BuildContext context, DrawerStore store) {
  return _sheet(
    _stable(context),
    title: tr.hiddenApps,
    (sheet) => [
      ListenableBuilder(
        listenable: store,
        builder: (sheet, _) {
          final palette = Palette.of(sheet);
          final apps = store.hiddenApps;
          if (apps.isEmpty) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: Column(
                children: [
                  Icon(CupertinoIcons.eye_slash, size: 40, color: palette.dim),
                  const SizedBox(height: 12),
                  Text(
                    tr.noHiddenTitle,
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: palette.text),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    tr.noHiddenBody,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: palette.dim),
                  ),
                ],
              ),
            );
          }
          return sheetSection([
            for (final a in apps)
              GlassListTile(
                leading: AppIcon(a.component, size: 36),
                title: Text(a.label),
                trailing: CupertinoButton(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(44, 32),
                  onPressed: () => store.unhide(a.component),
                  child: Text(tr.makeVisible, style: TextStyle(color: palette.accent, fontSize: 15)),
                ),
              ),
          ]);
        },
      ),
    ],
  );
}

// ---- Import --------------------------------------------------------------------------------

/// The import in Settings: takes over the categories, folders, order and hidden apps of a
/// backup (.slbk).
/// Saves a backup of the categories, folders, hidden apps and settings to a file the user
/// places with Android's file picker.
Future<void> exportBackup(BuildContext root, DrawerStore store) async {
  final now = DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  final name =
      'Drawer-backup-${now.year}${two(now.month)}${two(now.day)}-'
      '${two(now.hour)}${two(now.minute)}${two(now.second)}.json';
  try {
    final saved = await Native.saveTextFile(name, store.exportBackup(now: now));
    if (saved && root.mounted) toast(root, tr.backupSaved, type: GlassToastType.success);
  } on PlatformException catch (e) {
    if (root.mounted) toast(root, e.message ?? tr.backupSaveFailed, type: GlassToastType.error);
  }
}

/// Replaces the categories, folders, hidden apps and settings with those of a backup file
/// the user picks, after asking.
Future<void> importBackup(BuildContext root, DrawerStore store) async {
  final go = await confirm(
    root,
    tr.importBackupQuestion,
    body: tr.importBackupBody,
    yes: tr.pickBackup,
    no: tr.cancel,
  );
  if (!go) return;
  try {
    final text = await Native.pickTextFile();
    if (text == null) return;
    store.importBackup(text);
    if (root.mounted) toast(root, tr.backupImported, type: GlassToastType.success);
  } on PlatformException catch (e) {
    if (root.mounted) toast(root, e.message ?? tr.backupReadFailed, type: GlassToastType.error);
  } on BackupException catch (e) {
    if (!root.mounted) return;
    toast(root, switch (e.problem) {
      BackupProblem.notABackup => tr.notADrawerBackup,
      BackupProblem.newer => tr.backupNewer,
    }, type: GlassToastType.error);
  }
}

Future<void> importFromSmartLauncher(BuildContext root, DrawerStore store) async {
  final go = await confirm(
    root,
    tr.slImportQuestion,
    body: tr.slImportBody,
    yes: tr.pickBackup,
    no: tr.cancel,
  );
  if (!go) return;
  final SmartLauncherImport result;
  try {
    final backup = await Native.pickSmartLauncherBackup();
    if (backup == null) return;
    result = importSmartLauncher(store, backup);
  } on PlatformException catch (e) {
    if (root.mounted) toast(root, e.message ?? tr.backupReadFailed, type: GlassToastType.error);
    return;
  } on FormatException catch (e) {
    if (root.mounted) toast(root, e.message, type: GlassToastType.error);
    return;
  }
  if (!root.mounted) return;

  String list(List<String> labels) {
    final unique = labels.where((l) => l.isNotEmpty).toSet().toList();
    final shown = unique.take(8).join(', ');
    return unique.length > 8 ? tr.listAndMore(shown, unique.length - 8) : shown;
  }

  await inform(
    root,
    tr.slImportedTitle,
    [
      result.hidden > 0
          ? tr.slSummaryHidden(result.categories, result.folders, result.apps, result.hidden)
          : tr.slSummary(result.categories, result.folders, result.apps),
      if (result.otherProfile.isNotEmpty) tr.slOtherProfile(list(result.otherProfile)),
      if (result.shortcuts.isNotEmpty)
        tr.slShortcuts(result.shortcuts.toSet().length, list(result.shortcuts)),
      if (result.notInstalled.isNotEmpty) tr.slNotInstalled(list(result.notInstalled)),
    ].join('\n\n'),
  );
}

/// Forgets the versions known for a package (it was updated or removed).
void forgetAppVersions(String package) => _AppVersionState.forget(package);

/// The package name and, on the next line, the version, under an app's name in its popup. The
/// version is asked of Android when the popup opens.
class _AppVersion extends StatefulWidget {
  const _AppVersion(this.app);
  final AppInfo app;

  @override
  State<_AppVersion> createState() => _AppVersionState();
}

class _AppVersionState extends State<_AppVersion> {
  /// Versions asked of Android, by app: asked once, so the popup drawn while the finger is
  /// down and the one that takes over share it, and the second shows it at once.
  static final _asked = <String, Future<String?>>{};
  static final _known = <String, String?>{};

  static void forget(String package) {
    _asked.removeWhere((k, _) => k.startsWith('$package/'));
    _known.removeWhere((k, _) => k.startsWith('$package/'));
  }

  late final Future<String?> _version = _asked[widget.app.component] ??= Native.appVersion(
    widget.app.component,
  ).catchError((_) => null).then((v) => _known[widget.app.component] = v);

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: 12, color: Palette.of(context).dim);
    final app = widget.app;
    Widget line(String text) => Text(text, style: style, maxLines: 1, overflow: TextOverflow.ellipsis);
    // A web app's package name is made up by its browser: the site it opens says more, and
    // its version is the browser's wrapper's. An archived app has no code to read one from.
    if (app.web || app.archived) {
      final site = app.site == null ? null : Uri.tryParse(app.site!)?.host;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          line(app.web && site != null && site.isNotEmpty ? site : app.package),
          line(app.archived ? tr.archivedApp : tr.webApp),
        ],
      );
    }
    return FutureBuilder<String?>(
      future: _version,
      initialData: _known[widget.app.component],
      builder: (context, snap) {
        final version = snap.data;
        // The package, then the version on its own line. Each is one line, and the version's
        // is there before the version comes in, so the popup does not change size.
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.app.package, style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(
              version == null ? ' ' : tr.versionLabel(version),
              style: style,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        );
      },
    );
  }
}

// ---- Quick menu ----------------------------------------------------------------------------

/// The popup menu that tapping the category title opens: Add (folder, category), Sorting,
/// Category bar, Hidden apps and Settings. It is a glass popup next to the title; a row with
/// more under it (Add, Sorting, Category bar) shows those in its place, as iOS's submenus.
class QuickMenu extends StatelessWidget {
  const QuickMenu({
    super.key,
    required this.store,
    required this.currentCategory,
    required this.openCategory,
    required this.trigger,
  });

  final DrawerStore store;
  final String? currentCategory;
  final void Function(String id) openCategory;

  /// What opens the menu when tapped (the title).
  final Widget trigger;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tr.quickMenu,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          final box = context.findRenderObject() as RenderBox?;
          // Looked up now, not when the popup is built: it is built again whenever the store
          // changes, and by then the title may be gone (moving the category bar from the
          // menu puts the pages, and the title in them, in the tree anew).
          final root = _stable(context);
          showPopup(
            context,
            anchor: box == null ? Rect.zero : box.localToGlobal(Offset.zero) & box.size,
            children: (popup) => [
              _QuickMenuRows(
                store: store,
                popup: popup,
                root: root,
                currentCategory: currentCategory,
                openCategory: openCategory,
              ),
            ],
          );
        },
        child: trigger,
      ),
    );
  }
}

class _QuickMenuRows extends StatefulWidget {
  const _QuickMenuRows({
    required this.store,
    required this.popup,
    required this.root,
    required this.currentCategory,
    required this.openCategory,
  });
  final DrawerStore store;

  /// The popup's context, to close it; and one that outlives it, for what a row opens.
  final BuildContext popup;
  final BuildContext root;
  final String? currentCategory;
  final void Function(String id) openCategory;

  @override
  State<_QuickMenuRows> createState() => _QuickMenuRowsState();
}

/// The rows of the quick menu that have more under them.
enum _More { add, sorting, bar }

class _QuickMenuRowsState extends State<_QuickMenuRows> {
  /// The row whose submenu shows, or null for the menu itself.
  _More? _open;

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final root = widget.root;
    final palette = Palette.of(context);

    Widget row(String label, {IconData? icon, VoidCallback? onTap, bool heading = false}) => InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: Row(
          children: [
            if (heading) ...[
              Icon(CupertinoIcons.chevron_back, size: 18, color: palette.dim),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: heading ? FontWeight.w600 : FontWeight.w400,
                  color: onTap == null ? palette.dim : palette.text,
                ),
              ),
            ),
            if (icon != null) ...[
              const SizedBox(width: 12),
              Icon(icon, size: 20, color: onTap == null ? palette.dim : palette.text),
            ],
          ],
        ),
      ),
    );
    // A row that closes the menu, then does something.
    Widget action(String label, IconData? icon, VoidCallback? run) => row(
      label,
      icon: icon,
      onTap: run == null
          ? null
          : () {
              Navigator.pop(widget.popup);
              run();
            },
    );
    String title(_More more) => switch (more) {
      _More.add => tr.add,
      _More.sorting => tr.sorting,
      _More.bar => tr.categoryBar,
    };
    Widget more(_More more) =>
        row(title(more), icon: CupertinoIcons.chevron_forward, onTap: () => setState(() => _open = more));
    IconData? check(bool on) => on ? CupertinoIcons.checkmark : null;

    final category = widget.currentCategory;
    final rows = switch (_open) {
      null => [
        more(_More.add),
        more(_More.sorting),
        more(_More.bar),
        popupGap(context),
        action(tr.hiddenApps, CupertinoIcons.eye_slash, () => showHiddenApps(root, store)),
        action(tr.settings, CupertinoIcons.gear, () => openSettings(root, store)),
      ],
      final open => [
        row(title(open), heading: true, onTap: () => setState(() => _open = null)),
        popupGap(context),
        ...switch (open) {
          _More.add => [
            action(
              tr.folder,
              CupertinoIcons.folder_badge_plus,
              category == null ? null : () => openFolder(root, store, store.createFolder(category).id),
            ),
            action(tr.category, CupertinoIcons.square_grid_2x2, () async {
              final id = await addCategory(root, store);
              if (id != null) widget.openCategory(id);
            }),
          ],
          _More.sorting => [
            for (final m in SortMode.values) action(m.label, check(store.sort == m), () => store.setSort(m)),
          ],
          _More.bar => [
            for (final p in BarPosition.values)
              action(p.label, check(store.barPosition == p), () => store.setBarPosition(p)),
          ],
        },
      ],
    };
    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      alignment: Alignment.bottomCenter,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: rows,
      ),
    );
  }
}
