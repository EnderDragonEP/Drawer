import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../appearance.dart';
import '../categories.dart';
import '../native.dart';
import '../smart_launcher.dart';
import '../store.dart';
import 'folder_view.dart';
import 'popup.dart';
import 'settings_page.dart';
import 'tiles.dart';

/// A context that outlives the tile, popup or sheet a flow started from.
BuildContext _stable(BuildContext context) => Navigator.of(context).context;

/// A short message: a Liquid Glass toast, as iOS's. It shows at the top, clear of the
/// category bar, the sheets and the thumb.
void toast(BuildContext context, String message, {GlassToastType type = GlassToastType.neutral}) {
  final overlay = Navigator.maybeOf(context)?.overlay;
  if (overlay == null || !overlay.mounted) return;
  // The toast goes on the overlay above the context it is given: find one in the navigator's
  // overlay (the first element down from it that sees it), which outlives the popup or sheet
  // that showed the message.
  BuildContext? inside;
  void visit(Element e) {
    if (inside != null) return;
    if (Overlay.maybeOf(e) != null) {
      inside = e;
    } else {
      e.visitChildren(visit);
    }
  }

  overlay.context.visitChildElements(visit);
  final host = inside;
  if (host == null) return;
  GlassToast.show(host, message: message, type: type, position: GlassToastPosition.top);
}

/// The dim behind a glass sheet: the sheet's own (lighter in light appearance), deeper as the
/// glass gets clear (see [Palette.dimBehindGlass]).
Color sheetBarrier(BuildContext context) {
  final palette = Palette.of(context);
  return palette.dimBehindGlass(regular: Color(palette.dark ? 0x6D000000 : 0x2B000000));
}

/// Opens a Liquid Glass sheet from the bottom, as tall as what is in it. Its rows sit straight
/// on its glass ([sheetSection]), and its buttons are plain wells, not glass of their own (no
/// glass on glass), as in iOS's sheets.
Future<T?> _sheet<T>(
  BuildContext context,
  List<Widget> Function(BuildContext sheet) children, {
  String? title,
}) {
  return GlassModalSheet.show<T>(
    context: _stable(context),
    detents: const {GlassSheetDetent.fitted},
    barrierColor: sheetBarrier(context),
    builder: (sheet) => SheetBody(title: title, children: children(sheet)),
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
    return InheritedGlassSurfaceStyle(
      surfaceStyle: GlassSurfaceStyle.solid,
      child: Material(
        type: MaterialType.transparency,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: media.size.height * 0.85),
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.fromLTRB(16, title == null ? 14 : 20, 16, 8 + media.padding.bottom),
            children: [
              if (title != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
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
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

/// A group of rows in a glass sheet: straight on the sheet's glass, with hairlines between
/// them, as iOS 26's sheets and menus, rather than on a solid card ([section]), which hid the
/// glass behind an opaque white or black panel.
Widget sheetSection(List<Widget> children, {String? header, String? footer}) =>
    _SheetSection(header: header, footer: footer, children: children);

class _SheetSection extends StatelessWidget {
  const _SheetSection({required this.children, this.header, this.footer});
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
          // The rows' press highlight keeps to rounded corners, as the card's did.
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

/// A group of rows on a card, as iOS's inset grouped lists, for the solid Settings pages.
Widget section(List<Widget> children, {String? header, String? footer}) => Padding(
  padding: const EdgeInsets.only(bottom: 14),
  child: GlassGroupedSection(
    surfaceStyle: GlassSurfaceStyle.solid,
    // Lined up with the rest of the sheet or page, which has its own margins.
    margin: EdgeInsets.zero,
    header: header == null ? null : Text(header.toUpperCase()),
    footer: footer == null ? null : Text(footer),
    children: children,
  ),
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

/// Shows the report of Drawer's last crash (its stack trace), to copy and send on.
Future<void> showLastCrash(BuildContext context, String report) {
  final root = _stable(context);
  final lines = report.split('\n');
  final shown = lines.take(14).join('\n') + (lines.length > 14 ? '\n…' : '');
  return GlassDialog.show<void>(
    context: root,
    title: 'Drawer stopped last time',
    content: ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(root).height * 0.45),
      child: SingleChildScrollView(
        child: Text(shown, style: const TextStyle(fontSize: 11, fontFamily: 'monospace')),
      ),
    ),
    actions: [
      GlassDialogAction(label: 'OK', onPressed: () => Navigator.pop(root)),
      GlassDialogAction(
        label: 'Copy',
        isPrimary: true,
        onPressed: () {
          Clipboard.setData(ClipboardData(text: report));
          Navigator.pop(root);
          toast(root, 'Copied the crash report', type: GlassToastType.success);
        },
      ),
    ],
  );
}

Future<String?> textPrompt(BuildContext context, {required String title, String initial = ''}) {
  final root = _stable(context);
  final controller = TextEditingController(text: initial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
  return GlassDialog.show<String>(
    context: root,
    title: title,
    barrierDismissible: true,
    content: Padding(
      padding: const EdgeInsets.only(top: 12),
      child: GlassTextField(
        controller: controller,
        autofocus: true,
        surfaceStyle: GlassSurfaceStyle.solid,
        textCapitalization: TextCapitalization.sentences,
        onSubmitted: (v) => Navigator.pop(root, v),
      ),
    ),
    actions: [
      GlassDialogAction(label: 'Cancel', onPressed: () => Navigator.pop(root)),
      GlassDialogAction(label: 'OK', isPrimary: true, onPressed: () => Navigator.pop(root, controller.text)),
    ],
  );
}

Future<bool> confirm(
  BuildContext context,
  String title, {
  String? body,
  String yes = 'Yes',
  String no = 'No',
  bool destructive = false,
}) async {
  final root = _stable(context);
  final ok = await GlassDialog.show<bool>(
    context: root,
    title: title,
    message: body,
    barrierDismissible: true,
    actions: [
      GlassDialogAction(label: no, onPressed: () => Navigator.pop(root, false)),
      GlassDialogAction(
        label: yes,
        isPrimary: !destructive,
        isDestructive: destructive,
        onPressed: () => Navigator.pop(root, true),
      ),
    ],
  );
  return ok ?? false;
}

/// A message with an OK button.
Future<void> inform(BuildContext context, String title, String message) {
  final root = _stable(context);
  return GlassDialog.show<void>(
    context: root,
    title: title,
    content: ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(root).height * 0.5),
      child: SingleChildScrollView(child: Text(message, textAlign: TextAlign.center)),
    ),
    actions: [GlassDialogAction(label: 'OK', isPrimary: true, onPressed: () => Navigator.pop(root))],
  );
}

/// Dragging icons into place only makes sense in custom order: offer to switch to it.
Future<bool> confirmCustomOrder(BuildContext context, DrawerStore store) async {
  if (store.sort == SortMode.custom) return true;
  final ok = await confirm(
    context,
    'Do you want to use a custom order for your icons?',
    body: 'Sorting changes from "${store.sort.label}" to "Custom": icons stay where you drag them.',
  );
  if (ok) store.useCustomOrder();
  return ok;
}

Future<String?> pickCategory(
  BuildContext context,
  DrawerStore store, {
  String? exclude,
  String title = 'Move to',
}) {
  return _sheet<String>(
    context,
    title: title,
    (sheet) => [
      sheetSection([
        for (final c in store.categories)
          if (c.id != exclude)
            GlassListTile(
              leading: Icon(categoryIcon(c.icon), color: Palette.of(sheet).accent),
              title: Text(c.label),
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
  final picked = await GlassModalSheet.show<List<String>>(
    context: _stable(context),
    barrierColor: sheetBarrier(context),
    detents: const {GlassSheetDetent.large},
    initialState: GlassSheetState.full,
    builder: (_) => _AppPicker(store: store, title: title, exclude: exclude),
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
    return InheritedGlassSurfaceStyle(
      surfaceStyle: GlassSurfaceStyle.solid,
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Column(
            children: [
              // As iOS's sheets: Cancel, the title, and the action that keeps the choice.
              Row(
                children: [
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    onPressed: () => Navigator.pop(context),
                    child: Text('Cancel', style: TextStyle(color: palette.accent)),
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
                      'Add ${_picked.length}',
                      style: TextStyle(color: palette.accent, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              GlassSearchBar(
                controller: _query,
                placeholder: 'Search apps',
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: shown.isEmpty
                    ? Center(
                        child: Text('No apps found', style: TextStyle(color: palette.dim)),
                      )
                    : ListView.builder(
                        padding: EdgeInsets.only(bottom: 16 + MediaQuery.paddingOf(context).bottom),
                        itemCount: shown.length,
                        itemBuilder: (_, i) {
                          final a = shown[i];
                          final on = _picked.contains(a.component);
                          return _AppChoice(
                            app: a,
                            subtitle: store.category(store.categoryOf(a.component) ?? '')?.label ?? '',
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
    title: 'Icon',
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

/// An app's long press menu: a small glass popup next to its icon ([anchor]), as in Smart
/// Launcher (and as iOS's context menus).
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
            // As in Smart Launcher, app details is a button in the popup's header.
            IconButton(
              tooltip: 'App info',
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
          'Add to folder',
          () => _addToFolder(root, store, app),
        )
      else
        popupItem(
          popup,
          CupertinoIcons.folder_badge_minus,
          'Remove from folder',
          () => store.removeFromFolder(app.component),
        ),
      popupItem(popup, CupertinoIcons.arrow_right_square, 'Move to category', () async {
        final id = await pickCategory(root, store, exclude: category?.id);
        if (id != null) store.moveToCategory(app.component, id);
      }),
      popupItem(popup, CupertinoIcons.eye_slash, 'Hide', () {
        store.hide(app.component);
        toast(root, '${app.label} is hidden. Menu › Hidden apps brings it back.');
      }),
      // Uninstall last, apart, as in Smart Launcher.
      if (!app.system) ...[
        popupGap(popup),
        popupItem(
          popup,
          CupertinoIcons.trash,
          'Uninstall',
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
          title: 'Add to folder',
          (sheet) => [
            sheetSection([
              GlassListTile(
                leading: Icon(CupertinoIcons.folder_badge_plus, color: Palette.of(sheet).accent),
                title: const Text('New folder'),
                onTap: () => Navigator.pop(sheet, ''),
              ),
              for (final f in existing)
                GlassListTile(
                  leading: FolderIcon(store.folderApps(f), size: 36),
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
  final name = await textPrompt(root, title: 'New folder', initial: 'Folder');
  if (name == null) return;
  store.createFolder(categoryId, name: name.trim().isEmpty ? 'Folder' : name.trim(), apps: [app.component]);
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
            FolderIcon(apps, size: 36),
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
                  Text('${apps.length} apps', style: TextStyle(fontSize: 12, color: Palette.of(popup).dim)),
                ],
              ),
            ),
          ],
        ),
      ),
      popupGap(popup),
      popupItem(popup, CupertinoIcons.pencil, 'Rename', () async {
        final name = await textPrompt(root, title: 'Folder name', initial: folder.name);
        if (name != null) store.renameFolder(folderId, name);
      }),
      popupItem(popup, CupertinoIcons.arrow_right_square, 'Move to category', () async {
        final id = await pickCategory(root, store, exclude: folder.category);
        if (id != null) store.moveToCategory(folder.key, id);
      }),
      popupItem(
        popup,
        CupertinoIcons.folder_badge_minus,
        'Remove folder (keep apps)',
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
    title: c.label,
    (sheet) => [
      sheetSection(footer: '${store.countIn(c.id)} items', [
        _action(sheet, CupertinoIcons.pencil, 'Rename', () async {
          final name = await textPrompt(root, title: 'Category name', initial: c.label);
          if (name != null) store.renameCategory(c.id, name);
        }),
        _action(sheet, CupertinoIcons.photo, 'Change icon', () async {
          final icon = await pickIcon(root);
          if (icon != null) store.setCategoryIcon(c.id, icon);
        }),
      ]),
      sheetSection([
        _action(
          sheet,
          CupertinoIcons.trash,
          'Remove "${c.label}" category',
          () => _removeCategory(root, store, c),
          destructive: true,
        ),
      ]),
    ],
  );
}

Future<void> _removeCategory(BuildContext root, DrawerStore store, Category c) async {
  if (store.categories.length <= 1) {
    toast(root, 'You cannot remove the last category.', type: GlassToastType.warning);
    return;
  }
  final count = store.countIn(c.id);
  if (count == 0) {
    if (await confirm(
      root,
      'Remove "${c.label}" category?',
      yes: 'Remove',
      no: 'Cancel',
      destructive: true,
    )) {
      store.removeCategory(c.id);
    }
    return;
  }
  // "Before removing this category, you need to move these apps into a different category."
  final dest = await pickCategory(root, store, exclude: c.id, title: 'Move its $count items to');
  if (dest != null) store.removeCategory(c.id, moveTo: dest);
}

/// "Add category": a built-in one (offering to move its apps in) or a custom one.
/// Returns the new category's id.
Future<String?> addCategory(BuildContext context, DrawerStore store) async {
  final root = _stable(context);
  final missing = store.missingBuiltIns;
  final choice = await _sheet<Object>(
    root,
    title: 'Add category',
    (sheet) => [
      sheetSection([
        GlassListTile(
          leading: Icon(CupertinoIcons.plus_circle, color: Palette.of(sheet).accent),
          title: const Text('Custom category'),
          trailing: GlassListTile.chevron,
          onTap: () => Navigator.pop(sheet, 'custom'),
        ),
      ]),
      if (missing.isNotEmpty)
        sheetSection(header: 'Suggested', [
          for (final d in missing)
            GlassListTile(
              leading: Icon(categoryIcon(d.icon), color: Palette.of(sheet).accent),
              title: Text(d.label),
              onTap: () => Navigator.pop(sheet, d),
            ),
        ]),
    ],
  );
  if (choice == null || !root.mounted) return null;
  if (choice is! CategoryDef) {
    final name = await textPrompt(root, title: 'New category');
    if (name == null) return null;
    final icon = root.mounted ? await pickIcon(root) : null;
    return store.addCategory(label: name, icon: icon ?? 'folder').id;
  }
  final c = store.addCategory(def: choice);
  final fits = store.appsBelongingTo(c.id);
  if (fits.isNotEmpty && root.mounted) {
    final names = fits.take(6).map((a) => a.label).join(', ');
    final more = fits.length > 6 ? ' and ${fits.length - 6} more' : '';
    if (await confirm(
      root,
      'Do you want to automatically organize apps into the new category?',
      body: '$names$more would move to "${c.label}".',
    )) {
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
                  'Add folder',
                  currentCategory == null
                      ? null
                      : () {
                          final f = store.createFolder(currentCategory);
                          openFolder(root, store, f.id);
                        },
                ),
                const SizedBox(width: 12),
                _quickAction(sheet, CupertinoIcons.square_grid_2x2, 'Add category', () async {
                  final id = await addCategory(root, store);
                  if (id != null) openCategory(id);
                }),
              ],
            ),
            const SizedBox(height: 14),
            _label(sheet, 'Sorting'),
            _SortPicker(store: store),
            const SizedBox(height: 14),
            sheetSection([
              _action(sheet, CupertinoIcons.square_list, 'Edit categories', () {
                Navigator.of(root)
                    .push(MaterialPageRoute<void>(builder: (_) => EditCategoriesPage(store: store)));
              }, trailing: GlassListTile.chevron),
              _action(sheet, CupertinoIcons.wand_stars, 'Reorder apps in categories', () async {
                if (await confirm(
                  root,
                  'Reorder apps in categories?',
                  body: 'Every app outside a folder is sorted into a category again. Apps you moved by hand go back to where auto sorting puts them.',
                  yes: 'Reorder',
                  no: 'Cancel',
                )) {
                  store.autoSortAgain();
                  if (root.mounted) {
                    toast(
                      root,
                      'Done! Your apps are now sorted into categories.',
                      type: GlassToastType.success,
                    );
                  }
                }
              }),
              _action(
                sheet,
                CupertinoIcons.eye_slash,
                'Hidden apps',
                () => showHiddenApps(root, store),
                trailing: Text('${store.hiddenApps.length}', style: TextStyle(color: Palette.of(sheet).dim)),
              ),
              _action(
                sheet,
                CupertinoIcons.gear,
                'Settings',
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

/// The sorting modes, as glass capsules that light up when chosen.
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
              child: GlassToggle.button(
                value: store.sort == m,
                label: m.short,
                labelStyle: const TextStyle(fontSize: 15),
                onChanged: (_) => store.setSort(m),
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

/// A big button with its icon above its label, for the top of the menu. It closes the menu,
/// then runs [action]; without one, it is greyed out.
Widget _quickAction(BuildContext sheet, IconData icon, String label, VoidCallback? action) {
  final palette = Palette.of(sheet);
  final color = action == null ? palette.dim : palette.accent;
  return Expanded(
    child: GlassButton.custom(
      height: 68,
      enabled: action != null,
      label: label,
      shape: const LiquidRoundedSuperellipse(borderRadius: 22),
      onTap: () {
        if (action == null) return;
        Navigator.pop(sheet);
        action();
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 26),
          const SizedBox(height: 6),
          Text(label, style: TextStyle(color: action == null ? palette.dim : palette.text, fontSize: 14)),
        ],
      ),
    ),
  );
}

Future<void> showHiddenApps(BuildContext context, DrawerStore store) {
  return _sheet(
    _stable(context),
    title: 'Hidden apps',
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
                    "You didn't hide any icon yet",
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: palette.text),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'To hide an icon, long press it, then select "Hide".',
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
                  child: Text('Make visible', style: TextStyle(color: palette.accent, fontSize: 15)),
                ),
              ),
          ]);
        },
      ),
    ],
  );
}

// ---- Import --------------------------------------------------------------------------------

/// "Import from Smart Launcher": takes over the categories, folders, order and hidden apps of
/// a Smart Launcher 6 backup (.slbk, made in its Backup settings).
Future<void> importFromSmartLauncher(BuildContext root, DrawerStore store) async {
  final go = await confirm(
    root,
    'Import from Smart Launcher?',
    body:
        'Pick a Smart Launcher backup (.slbk). Its categories, folders, icon order and hidden apps '
        'replace the ones here.',
    yes: 'Pick backup',
    no: 'Cancel',
  );
  if (!go) return;
  final SmartLauncherImport result;
  try {
    final backup = await Native.pickSmartLauncherBackup();
    if (backup == null) return;
    result = importSmartLauncher(store, backup);
  } on PlatformException catch (e) {
    if (root.mounted) toast(root, e.message ?? 'Could not read the backup.', type: GlassToastType.error);
    return;
  } on FormatException catch (e) {
    if (root.mounted) toast(root, e.message, type: GlassToastType.error);
    return;
  }
  if (!root.mounted) return;

  String list(List<String> labels) {
    final unique = labels.where((l) => l.isNotEmpty).toSet().toList();
    final shown = unique.take(8).join(', ');
    return unique.length > 8 ? '$shown and ${unique.length - 8} more' : shown;
  }

  await inform(
    root,
    'Imported from Smart Launcher',
    [
      '${result.categories} categories, ${result.folders} folders and ${result.apps} apps'
          '${result.hidden > 0 ? ' (${result.hidden} hidden)' : ''}, in Smart Launcher\'s order. '
          'Sorting is now Custom.',
      if (result.otherProfile.isNotEmpty)
        'From a profile Drawer cannot see: ${list(result.otherProfile)}. They keep their '
            'place, in case it comes back.',
      if (result.shortcuts.isNotEmpty)
        'Not shown: ${result.shortcuts.toSet().length} shortcuts (${list(result.shortcuts)}). '
            'Drawer has no shortcuts yet.',
      if (result.notInstalled.isNotEmpty)
        'Not installed here (or archived): ${list(result.notInstalled)}. They keep their place, '
            'in case you install them again.',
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
              version == null ? ' ' : 'Version $version',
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

/// The text popup menu that tapping the category title opens, as in Smart Launcher's App page:
/// Add (folder, category), Sorting, Category bar, Hidden apps and Settings. It is a Liquid
/// Glass menu that grows out of the title, with iOS's submenus.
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
    final root = _stable(context);
    Widget? check(bool on) => on ? const Icon(CupertinoIcons.checkmark, size: 18) : null;
    return GlassMenu(
      trigger: trigger,
      semanticLabel: 'Quick menu',
      menuWidth: 240,
      items: [
        GlassMenuItem(
          title: 'Add',
          icon: const Icon(CupertinoIcons.plus),
          onTap: () {},
          submenu: [
            GlassMenuItem(
              title: 'Folder',
              icon: const Icon(CupertinoIcons.folder_badge_plus),
              enabled: currentCategory != null,
              onTap: () => openFolder(root, store, store.createFolder(currentCategory!).id),
            ),
            GlassMenuItem(
              title: 'Category',
              icon: const Icon(CupertinoIcons.square_grid_2x2),
              onTap: () async {
                final id = await addCategory(root, store);
                if (id != null) openCategory(id);
              },
            ),
          ],
        ),
        GlassMenuItem(
          title: 'Sorting',
          icon: const Icon(CupertinoIcons.arrow_up_arrow_down),
          onTap: () {},
          submenu: [
            for (final m in SortMode.values)
              GlassMenuItem(
                title: m.label,
                trailing: check(store.sort == m),
                isSelected: store.sort == m,
                onTap: () => store.setSort(m),
              ),
          ],
        ),
        GlassMenuItem(
          title: 'Category bar',
          icon: const Icon(CupertinoIcons.sidebar_left),
          onTap: () {},
          submenu: [
            for (final p in BarPosition.values)
              GlassMenuItem(
                title: p.label,
                trailing: check(store.barPosition == p),
                isSelected: store.barPosition == p,
                onTap: () => store.setBarPosition(p),
              ),
          ],
        ),
        const GlassMenuDivider(),
        GlassMenuItem(
          title: 'Hidden apps',
          icon: const Icon(CupertinoIcons.eye_slash),
          onTap: () => showHiddenApps(root, store),
        ),
        GlassMenuItem(
          title: 'Settings',
          icon: const Icon(CupertinoIcons.gear),
          onTap: () => openSettings(root, store),
        ),
      ],
    );
  }
}
