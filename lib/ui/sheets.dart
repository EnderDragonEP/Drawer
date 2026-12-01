import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../categories.dart';
import '../look.dart';
import '../native.dart';
import '../smart_launcher.dart';
import '../store.dart';
import 'folder_view.dart';
import 'tiles.dart';

/// A context that outlives the tile or sheet a flow started from.
BuildContext _stable(BuildContext context) => Navigator.of(context).context;

void _snack(BuildContext context, String text) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

Widget _sheetHeader(Widget leading, String title, [String? subtitle]) => ListTile(
  leading: leading,
  title: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
  subtitle: subtitle == null ? null : Text(subtitle),
);

/// A menu row that closes its sheet, then runs [action].
Widget _action(BuildContext sheet, IconData icon, String label, VoidCallback action) => ListTile(
  leading: Icon(icon),
  title: Text(label),
  onTap: () {
    Navigator.pop(sheet);
    action();
  },
);

/// Opens a bottom sheet. With [hold], it is a long press menu opened while the finger is
/// still down (see [MenuHold]).
Future<T?> _sheet<T>(
  BuildContext context,
  List<Widget> Function(BuildContext) children, {
  MenuHold? hold,
  bool dragHandle = true,
}) {
  final navigator = Navigator.of(context);
  Widget content(BuildContext sheet) => ConstrainedBox(
    constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheet).height * 0.8),
    child: SafeArea(
      child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: 8), children: children(sheet)),
    ),
  );
  ModalBottomSheetRoute<T> route([AnimationController? shown]) => ModalBottomSheetRoute<T>(
    isScrollControlled: true,
    showDragHandle: dragHandle,
    barrierLabel: MaterialLocalizations.of(context).scrimLabel,
    capturedThemes: InheritedTheme.capture(from: context, to: navigator.context),
    transitionAnimationController: shown,
    builder: content,
  );
  if (hold == null) return navigator.push(route());

  // Pushing a route cancels every pointer that is down, which would end the drag: until the
  // finger lifts, the menu is drawn straight on the overlay, and ignores touches.
  final preview = GlobalKey<_HeldSheetState>();
  final entry = OverlayEntry(
    builder: (_) => _HeldSheet(
      key: preview,
      child: Builder(builder: content),
    ),
  );
  navigator.overlay!.insert(entry);
  hold._cancel = () {
    final state = preview.currentState;
    state == null ? entry.remove() : state.close().whenComplete(entry.remove);
  };
  hold._release = () {
    // The real menu takes over, already open, in the same frame.
    final shown = AnimationController(
      vsync: navigator,
      duration: const Duration(milliseconds: 250),
      value: 1,
    );
    shown.addStatusListener((s) {
      if (s == AnimationStatus.dismissed) Future<void>.delayed(Duration.zero, shown.dispose);
    });
    navigator.push(route(shown));
    entry.remove();
  };
  return Future.value();
}

/// A long press menu opened with the finger still down. It shows at once; [cancel] closes it
/// when the finger moves on to drag the item, and [release] keeps it open when the finger
/// lifts without moving.
class MenuHold {
  VoidCallback? _cancel;
  VoidCallback? _release;
  bool _done = false;

  void cancel() {
    if (_done) return;
    _done = true;
    _cancel?.call();
  }

  void release() {
    if (_done) return;
    _done = true;
    _release?.call();
  }
}

/// The menu while the finger is down: looks like the bottom sheet that replaces it.
class _HeldSheet extends StatefulWidget {
  const _HeldSheet({super.key, required this.child});
  final Widget child;

  @override
  State<_HeldSheet> createState() => _HeldSheetState();
}

class _HeldSheetState extends State<_HeldSheet> with SingleTickerProviderStateMixin {
  late final _shown = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 250),
    reverseDuration: const Duration(milliseconds: 150),
  )..forward();

  TickerFuture close() => _shown.reverse();

  @override
  void dispose() {
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curve = CurvedAnimation(parent: _shown, curve: Curves.easeOutCubic);
    final barrier = Theme.of(context).bottomSheetTheme.modalBarrierColor ?? Colors.black54;
    return IgnorePointer(
      child: Stack(
        children: [
          Positioned.fill(
            child: FadeTransition(
              opacity: _shown,
              child: ColoredBox(color: barrier),
            ),
          ),
          Align(
            alignment: Alignment.bottomCenter,
            child: SlideTransition(
              position: Tween(begin: const Offset(0, 1), end: Offset.zero).animate(curve),
              child: BottomSheet(
                onClosing: () {},
                enableDrag: false,
                showDragHandle: true,
                builder: (_) => widget.child,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---- Small dialogs -------------------------------------------------------------------------

Future<String?> textPrompt(BuildContext context, {required String title, String initial = ''}) {
  final controller = TextEditingController(text: initial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
  return showDialog<String>(
    context: _stable(context),
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, controller.text), child: const Text('OK')),
      ],
    ),
  );
}

Future<bool> confirm(
  BuildContext context,
  String title, {
  String? body,
  String yes = 'Yes',
  String no = 'No',
}) async {
  final ok = await showDialog<bool>(
    context: _stable(context),
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: body == null ? null : Text(body),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(no)),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(yes)),
      ],
    ),
  );
  return ok ?? false;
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
    _stable(context),
    (sheet) => [
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
        child: Text(title, style: Theme.of(sheet).textTheme.titleMedium),
      ),
      for (final c in store.categories)
        if (c.id != exclude)
          ListTile(
            leading: Icon(categoryIcon(c.icon)),
            title: Text(c.label),
            onTap: () => Navigator.pop(sheet, c.id),
          ),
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
  final picked = await showDialog<List<String>>(
    context: _stable(context),
    builder: (_) => _AppPicker(store: store, title: title, exclude: exclude),
  );
  return picked ?? const [];
}

/// Ticks apps from a list, with a search button in its title. Ticked apps stay ticked while
/// the list is searched.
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
  bool _searching = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _closeSearch() => setState(() {
    _searching = false;
    _query.clear();
  });

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final shown = _query.text.trim().isEmpty ? _apps : store.search(_query.text, among: _apps);
    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 16, 12, 0),
      title: Row(
        children: [
          Expanded(
            child: _searching
                ? TextField(
                    controller: _query,
                    autofocus: true,
                    decoration: const InputDecoration(hintText: 'Search apps', border: InputBorder.none),
                    onChanged: (_) => setState(() {}),
                  )
                : Text(widget.title),
          ),
          IconButton(
            tooltip: _searching ? 'Close search' : 'Search',
            icon: Icon(_searching ? Icons.close : Icons.search),
            onPressed: _searching ? _closeSearch : () => setState(() => _searching = true),
          ),
        ],
      ),
      contentPadding: const EdgeInsets.symmetric(vertical: 8),
      content: SizedBox(
        width: double.maxFinite,
        height: MediaQuery.sizeOf(context).height * 0.6,
        child: shown.isEmpty
            ? const Center(child: Text('No apps found'))
            : ListView.builder(
                itemCount: shown.length,
                itemBuilder: (_, i) {
                  final a = shown[i];
                  return CheckboxListTile(
                    secondary: AppIcon(a.component, size: 36),
                    title: Text(a.label),
                    subtitle: Text(store.category(store.categoryOf(a.component) ?? '')?.label ?? ''),
                    value: _picked.contains(a.component),
                    onChanged: (v) =>
                        setState(() => v! ? _picked.add(a.component) : _picked.remove(a.component)),
                  );
                },
              ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () => Navigator.pop(context, _picked.toList()),
          child: Text('Add ${_picked.length}'),
        ),
      ],
    );
  }
}

Future<String?> pickIcon(BuildContext context) {
  return showDialog<String>(
    context: _stable(context),
    builder: (ctx) => AlertDialog(
      title: const Text('Icon'),
      content: SizedBox(
        width: double.maxFinite,
        child: GridView.count(
          crossAxisCount: 5,
          shrinkWrap: true,
          children: [
            for (final e in categoryIcons.entries)
              IconButton(icon: Icon(e.value), onPressed: () => Navigator.pop(ctx, e.key)),
          ],
        ),
      ),
    ),
  );
}

// ---- Item menus (long press) ---------------------------------------------------------------

Future<void> showAppMenu(BuildContext context, DrawerStore store, AppInfo app, {MenuHold? hold}) {
  final root = _stable(context);
  final folder = store.folderOf(app.component);
  final category = store.category(store.categoryOf(app.component) ?? '');
  return _sheet(
    root,
    (sheet) => [
      ListTile(
        leading: AppIcon(app.component, size: 40, paused: app.paused),
        title: Text(app.label, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              [
                category?.label,
                folder?.title,
                if (app.profile != null) app.paused ? 'Work profile (paused)' : 'Work profile',
              ].nonNulls.join('  ›  '),
            ),
            _AppVersion(app),
          ],
        ),
      ),
      const Divider(),
      if (folder == null)
        _action(
          sheet,
          Icons.create_new_folder_outlined,
          'Add to folder',
          () => _addToFolder(root, store, app),
        )
      else
        _action(
          sheet,
          Icons.folder_off_outlined,
          'Remove from folder',
          () => store.removeFromFolder(app.component),
        ),
      _action(sheet, Icons.drive_file_move_outlined, 'Move to category', () async {
        final id = await pickCategory(root, store, exclude: category?.id);
        if (id != null) store.moveToCategory(app.component, id);
      }),
      _action(sheet, Icons.visibility_off_outlined, 'Hide', () {
        store.hide(app.component);
        _snack(root, '${app.label} is hidden. Menu › Hidden apps brings it back.');
      }),
      _action(sheet, Icons.info_outline, 'App info', () => Native.appInfo(app.component)),
      if (!app.system)
        _action(sheet, Icons.delete_outline, 'Uninstall', () => Native.uninstall(app.component)),
    ],
    hold: hold,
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
          (sheet) => [
            ListTile(
              leading: const Icon(Icons.create_new_folder_outlined),
              title: const Text('New folder'),
              onTap: () => Navigator.pop(sheet, ''),
            ),
            for (final f in existing)
              ListTile(
                leading: FolderIcon(store.folderApps(f), size: 40),
                title: Text(f.title),
                onTap: () => Navigator.pop(sheet, f.id),
              ),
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

Future<void> showFolderMenu(BuildContext context, DrawerStore store, String folderId, {MenuHold? hold}) {
  final root = _stable(context);
  final folder = store.folders[folderId]!;
  return _sheet(
    root,
    (sheet) => [
      _sheetHeader(
        FolderIcon(store.folderApps(folder), size: 40),
        folder.title,
        '${store.folderApps(folder).length} apps',
      ),
      const Divider(),
      _action(sheet, Icons.edit_outlined, 'Rename', () async {
        final name = await textPrompt(root, title: 'Folder name', initial: folder.name);
        if (name != null) store.renameFolder(folderId, name);
      }),
      _action(sheet, Icons.drive_file_move_outlined, 'Move to category', () async {
        final id = await pickCategory(root, store, exclude: folder.category);
        if (id != null) store.moveToCategory(folder.key, id);
      }),
      _action(
        sheet,
        Icons.folder_delete_outlined,
        'Remove folder (keep apps)',
        () => store.ungroup(folderId),
      ),
    ],
    hold: hold,
  );
}

// ---- Categories ----------------------------------------------------------------------------

Future<void> showCategoryMenu(BuildContext context, DrawerStore store, String categoryId) {
  final root = _stable(context);
  final c = store.category(categoryId)!;
  return _sheet(
    root,
    (sheet) => [
      _sheetHeader(Icon(categoryIcon(c.icon)), c.label, '${store.countIn(c.id)} items'),
      const Divider(),
      _action(sheet, Icons.edit_outlined, 'Rename', () async {
        final name = await textPrompt(root, title: 'Category name', initial: c.label);
        if (name != null) store.renameCategory(c.id, name);
      }),
      _action(sheet, Icons.image_outlined, 'Change icon', () async {
        final icon = await pickIcon(root);
        if (icon != null) store.setCategoryIcon(c.id, icon);
      }),
      _action(
        sheet,
        Icons.delete_outline,
        'Remove "${c.label}" category',
        () => _removeCategory(root, store, c),
      ),
    ],
  );
}

Future<void> _removeCategory(BuildContext root, DrawerStore store, Category c) async {
  if (store.categories.length <= 1) {
    _snack(root, 'You cannot remove the last category.');
    return;
  }
  final count = store.countIn(c.id);
  if (count == 0) {
    if (await confirm(root, 'Remove "${c.label}" category?', yes: 'Remove', no: 'Cancel')) {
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
  final choice = await _sheet<Object>(
    root,
    (sheet) => [
      ListTile(
        leading: const Icon(Icons.add),
        title: const Text('Custom category'),
        onTap: () => Navigator.pop(sheet, 'custom'),
      ),
      const Divider(),
      for (final d in store.missingBuiltIns)
        ListTile(
          leading: Icon(categoryIcon(d.icon)),
          title: Text(d.label),
          onTap: () => Navigator.pop(sheet, d),
        ),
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

class EditCategoriesPage extends StatelessWidget {
  const EditCategoriesPage({super.key, required this.store});
  final DrawerStore store;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      appBar: AppBar(title: const Text('Edit categories')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => addCategory(context, store),
        icon: const Icon(Icons.add),
        label: const Text('Add category'),
      ),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) => ReorderableListView.builder(
          buildDefaultDragHandles: false,
          padding: const EdgeInsets.only(bottom: 96),
          itemCount: store.categories.length,
          onReorderItem: store.reorderCategories,
          itemBuilder: (context, i) {
            final c = store.categories[i];
            return ListTile(
              key: ValueKey(c.id),
              leading: Icon(categoryIcon(c.icon)),
              title: Text(c.label),
              subtitle: Text('${store.countIn(c.id)} items'),
              onTap: () => showCategoryMenu(context, store, c.id),
              trailing: ReorderableDragStartListener(index: i, child: const Icon(Icons.drag_handle)),
            );
          },
        ),
      ),
    );
  }
}

// ---- The App page menu ---------------------------------------------------------------------

/// The ⋮ menu: sorting, folders, categories, hidden apps and layout.
Future<void> showDrawerMenu(
  BuildContext context,
  DrawerStore store, {
  required String? currentCategory,
  required void Function(String id) openCategory,
}) {
  final root = _stable(context);
  // Compact, so all of it is near the bottom of the screen, within reach of the thumb; the
  // layout options are in Settings.
  return _sheet(
    root,
    dragHandle: false,
    (sheet) => [
      ListenableBuilder(
        listenable: store,
        builder: (sheet, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 12),
            // The two things made here most often, first and big.
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
              child: Row(
                children: [
                  _quickAction(
                    sheet,
                    Icons.create_new_folder_outlined,
                    'Add folder',
                    currentCategory == null
                        ? null
                        : () {
                            final f = store.createFolder(currentCategory);
                            openFolder(root, store, f.id);
                          },
                  ),
                  _quickAction(sheet, Icons.add_circle_outline, 'Add category', () async {
                    final id = await addCategory(root, store);
                    if (id != null) openCategory(id);
                  }),
                ],
              ),
            ),
            _section(sheet, 'Sorting'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                children: [
                  for (final m in SortMode.values)
                    ChoiceChip(
                      label: Text(m.short),
                      selected: store.sort == m,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => store.setSort(m),
                    ),
                ],
              ),
            ),
            const Divider(),
            _row(sheet, Icons.category_outlined, 'Edit categories', () {
              Navigator.of(root)
                  .push(MaterialPageRoute<void>(builder: (_) => EditCategoriesPage(store: store)));
            }),
            _row(sheet, Icons.auto_awesome_outlined, 'Reorder apps in categories', () async {
              if (await confirm(
                root,
                'Reorder apps in categories?',
                body: 'Every app outside a folder is sorted into a category again. Apps you moved by hand go back to where auto sorting puts them.',
                yes: 'Reorder',
                no: 'Cancel',
              )) {
                store.autoSortAgain();
                if (root.mounted) _snack(root, 'Done! Your apps are now sorted into categories.');
              }
            }),
            _row(
              sheet,
              Icons.visibility_off_outlined,
              'Hidden apps (${store.hiddenApps.length})',
              () => showHiddenApps(root, store),
            ),
            _row(sheet, Icons.tune, 'Settings', () => showDrawerSettings(root, store)),
          ],
        ),
      ),
    ],
  );
}

/// A compact menu row that closes its sheet, then runs [action].
Widget _row(BuildContext sheet, IconData icon, String label, VoidCallback action) => ListTile(
  dense: true,
  visualDensity: VisualDensity.compact,
  leading: Icon(icon, size: 22),
  title: Text(label, style: const TextStyle(fontSize: 15)),
  onTap: () {
    Navigator.pop(sheet);
    action();
  },
);

/// ⋮ › Settings: how the App page looks and behaves.
Future<void> showDrawerSettings(BuildContext context, DrawerStore store) {
  final root = _stable(context);
  return _sheet(
    root,
    (sheet) => [
      ListenableBuilder(
        listenable: store,
        builder: (sheet, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _section(sheet, 'Settings'),
            ListTile(
              leading: const Icon(Icons.palette_outlined),
              title: const Text('Theme'),
              subtitle: const Text('Style, colors, background, folders, text'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.pop(sheet);
                showThemeSettings(sheet, store);
              },
            ),
            ListTile(
              leading: const Icon(Icons.apps_outlined),
              title: const Text('Icon pack'),
              subtitle: Text(
                store.iconPack == null ? 'System icons' : store.iconPackLabel ?? store.iconPack!,
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.pop(sheet);
                showIconPacks(sheet, store);
              },
            ),
            ListTile(
              leading: const Icon(Icons.grid_view),
              title: const Text('Columns'),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    onPressed: () => store.setColumns(store.columns - 1),
                    icon: const Icon(Icons.remove),
                  ),
                  Text('${store.columns}', style: const TextStyle(fontSize: 16)),
                  IconButton(
                    onPressed: () => store.setColumns(store.columns + 1),
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.vertical_split_outlined),
              title: const Text('Category bar position'),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: SegmentedButton<BarPosition>(
                  showSelectedIcon: false,
                  segments: [
                    for (final p in BarPosition.values) ButtonSegment(value: p, label: Text(p.label)),
                  ],
                  selected: {store.barPosition},
                  onSelectionChanged: (s) => store.setBarPosition(s.single),
                ),
              ),
            ),
            SwitchListTile(
              secondary: const Icon(Icons.vertical_align_bottom),
              title: const Text('Stack apps from bottom'),
              subtitle: const Text('The first apps are in the bottom row, and the rows fill upwards'),
              value: store.stackFromBottom,
              onChanged: store.setStackFromBottom,
            ),
            SwitchListTile(
              secondary: const Icon(Icons.south),
              title: const Text('Move icons down'),
              subtitle: const Text('Brings the icons closer to your thumb to reach them more easily'),
              value: store.moveIconsDown,
              onChanged: store.setMoveIconsDown,
            ),
            SwitchListTile(
              secondary: const Icon(Icons.label_outline),
              title: const Text('Icon labels'),
              value: store.showLabels,
              onChanged: store.setShowLabels,
            ),
            SwitchListTile(
              secondary: const Icon(Icons.short_text),
              title: const Text('Categories label'),
              subtitle: const Text("Show the category's name under its icon"),
              value: store.categoryLabels,
              onChanged: store.setCategoryLabels,
            ),
            SwitchListTile(
              secondary: const Icon(Icons.sort_by_alpha),
              title: const Text('Search apps by index'),
              subtitle: const Text('Slide along the A to Z strip to find apps by their first letter'),
              value: store.searchByIndex,
              onChanged: store.setSearchByIndex,
            ),
            SwitchListTile(
              secondary: const Icon(Icons.swipe_down_outlined),
              title: const Text('Gesture support'),
              subtitle: const Text('Pull the drawer down to close it'),
              value: store.gestures,
              onChanged: store.setGestures,
            ),
            SwitchListTile(
              secondary: const Icon(Icons.center_focus_strong_outlined),
              title: const Text('Center folders'),
              subtitle: const Text('Folders open in the middle of the screen instead of next to their icon'),
              value: store.centerFolders,
              onChanged: store.setCenterFolders,
            ),
            const Divider(),
            _row(
              sheet,
              Icons.move_to_inbox_outlined,
              'Import from Smart Launcher',
              () => importFromSmartLauncher(root, store),
            ),
          ],
        ),
      ),
    ],
  );
}

/// A big button with its icon above its label, for the top of the menu. It closes the menu,
/// then runs [action]; without one, it is greyed out.
Widget _quickAction(BuildContext sheet, IconData icon, String label, VoidCallback? action) => Expanded(
  child: Padding(
    padding: const EdgeInsets.symmetric(horizontal: 6),
    child: FilledButton.tonal(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      onPressed: action == null
          ? null
          : () {
              Navigator.pop(sheet);
              action();
            },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [Icon(icon), const SizedBox(height: 6), Text(label)],
      ),
    ),
  ),
);

Widget _section(BuildContext context, String title) => Padding(
  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
  child: Text(
    title,
    style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600),
  ),
);

Future<void> showHiddenApps(BuildContext context, DrawerStore store) {
  return _sheet(
    _stable(context),
    (sheet) => [
      ListenableBuilder(
        listenable: store,
        builder: (sheet, _) {
          final apps = store.hiddenApps;
          if (apps.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Column(
                children: [
                  Text("You didn't hide any icon yet", style: TextStyle(fontSize: 16)),
                  SizedBox(height: 8),
                  Text('To hide an icon, long press it, then select "Hide".', textAlign: TextAlign.center),
                ],
              ),
            );
          }
          return Column(
            children: [
              for (final a in apps)
                ListTile(
                  leading: AppIcon(a.component, size: 40),
                  title: Text(a.label),
                  trailing: TextButton(
                    onPressed: () => store.unhide(a.component),
                    child: const Text('Make visible'),
                  ),
                ),
            ],
          );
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
    if (root.mounted) _snack(root, e.message ?? 'Could not read the backup.');
    return;
  } on FormatException catch (e) {
    if (root.mounted) _snack(root, e.message);
    return;
  }
  if (!root.mounted) return;

  String list(List<String> labels) {
    final unique = labels.where((l) => l.isNotEmpty).toSet().toList();
    final shown = unique.take(8).join(', ');
    return unique.length > 8 ? '$shown and ${unique.length - 8} more' : shown;
  }

  await showDialog<void>(
    context: root,
    builder: (ctx) => AlertDialog(
      title: const Text('Imported from Smart Launcher'),
      content: SingleChildScrollView(
        child: Text(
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
        ),
      ),
      actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
    ),
  );
}

/// The package name and version, under an app's name in its menu. The version is asked of
/// Android when the menu opens.
class _AppVersion extends StatefulWidget {
  const _AppVersion(this.app);
  final AppInfo app;

  @override
  State<_AppVersion> createState() => _AppVersionState();
}

class _AppVersionState extends State<_AppVersion> {
  late final Future<String?> _version = Native.appVersion(widget.app.component).catchError((_) => null);

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.white54);
    return FutureBuilder<String?>(
      future: _version,
      builder: (context, snap) {
        final version = snap.data;
        return Text(
          version == null ? widget.app.package : '${widget.app.package}  ·  $version',
          style: style,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        );
      },
    );
  }
}

// ---- Quick menu ----------------------------------------------------------------------------

/// The text popup menu that tapping the category title opens, as in Smart Launcher's App page:
/// Add (folder, category), Sorting, Category bar, Hidden apps and Settings, with submenus,
/// next to the title. The ⋮ menu has the rest.
class QuickMenu extends StatelessWidget {
  const QuickMenu({
    super.key,
    required this.store,
    required this.currentCategory,
    required this.openCategory,
    required this.builder,
  });

  final DrawerStore store;
  final String? currentCategory;
  final void Function(String id) openCategory;

  /// Builds what opens the menu; call `open` to open it.
  final Widget Function(VoidCallback open) builder;

  @override
  Widget build(BuildContext context) {
    final root = _stable(context);
    Widget check(bool on) => SizedBox(width: 24, child: on ? const Icon(Icons.check, size: 20) : null);
    return MenuAnchor(
      alignmentOffset: const Offset(0, 4),
      menuChildren: [
        SubmenuButton(
          menuChildren: [
            MenuItemButton(
              onPressed: currentCategory == null
                  ? null
                  : () => openFolder(root, store, store.createFolder(currentCategory!).id),
              child: const Text('Folder'),
            ),
            MenuItemButton(
              onPressed: () async {
                final id = await addCategory(root, store);
                if (id != null) openCategory(id);
              },
              child: const Text('Category'),
            ),
          ],
          child: const Text('Add'),
        ),
        SubmenuButton(
          menuChildren: [
            for (final m in SortMode.values)
              MenuItemButton(
                leadingIcon: check(store.sort == m),
                onPressed: () => store.setSort(m),
                child: Text(m.label),
              ),
          ],
          child: const Text('Sorting'),
        ),
        SubmenuButton(
          menuChildren: [
            for (final p in BarPosition.values)
              MenuItemButton(
                leadingIcon: check(store.barPosition == p),
                onPressed: () => store.setBarPosition(p),
                child: Text(p.label),
              ),
          ],
          child: const Text('Category bar'),
        ),
        MenuItemButton(onPressed: () => showHiddenApps(root, store), child: const Text('Hidden apps')),
        MenuItemButton(onPressed: () => showDrawerSettings(root, store), child: const Text('Settings')),
      ],
      builder: (context, controller, _) =>
          builder(() => controller.isOpen ? controller.close() : controller.open()),
    );
  }
}

// ---- Theme ---------------------------------------------------------------------------------

const _accents = [
  0xFF7FA7FF,
  0xFF4DD0E1,
  0xFF66BB6A,
  0xFFFFCA28,
  0xFFFF8A65,
  0xFFEF5350,
  0xFFF06292,
  0xFFB388FF,
];
const _backgrounds = [0x000000, 0x101216, 0x1F2A55, 0x2A1F45, 0x123326, 0x3A3A3A, 0xFFFFFF];
const _folders = [0x202124, 0x101216, 0x1F2A55, 0x2A1F45, 0x123326, 0x5A5A5A, 0xFFFFFF];

/// Settings › Theme: Smart Launcher's App page style presets, then each colour on its own.
Future<void> showThemeSettings(BuildContext context, DrawerStore store) {
  return _sheet(
    _stable(context),
    (sheet) => [
      ListenableBuilder(
        listenable: store,
        builder: (sheet, _) {
          final look = store.look;
          void set(Look v) => store.setLook(v);
          int rgb(int argb) => argb & 0xFFFFFF;
          int alpha(int argb) => argb >>> 24;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _section(sheet, 'Style'),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final e in Look.presets.entries)
                      ChoiceChip(
                        label: Text(e.key),
                        selected: look.matches(e.value),
                        onSelected: (_) => set(look.withPreset(e.value)),
                      ),
                  ],
                ),
              ),
              _section(sheet, 'Accent color'),
              _Swatches(
                colors: _accents,
                selected: look.accent,
                onPick: (c) => set(look.copyWith(accent: c)),
              ),
              _section(sheet, 'Background'),
              _Swatches(
                colors: [for (final c in _backgrounds) 0xFF000000 | c],
                selected: 0xFF000000 | rgb(look.background),
                onPick: (c) => set(look.copyWith(background: alpha(look.background) << 24 | rgb(c))),
              ),
              _OpacitySlider(
                value: alpha(look.background),
                onChanged: (a) => set(look.copyWith(background: a << 24 | rgb(look.background))),
              ),
              SwitchListTile(
                secondary: const Icon(Icons.blur_on),
                title: const Text('Blur wallpaper'),
                subtitle: const Text('Android 12 and later, where the phone supports it'),
                value: look.blur,
                onChanged: (v) => set(look.copyWith(blur: v)),
              ),
              _section(sheet, 'Folder background'),
              _Swatches(
                colors: [for (final c in _folders) 0xFF000000 | c],
                selected: 0xFF000000 | rgb(look.folder),
                onPick: (c) => set(look.copyWith(folder: alpha(look.folder) << 24 | rgb(c))),
              ),
              _OpacitySlider(
                value: alpha(look.folder),
                onChanged: (a) => set(look.copyWith(folder: a << 24 | rgb(look.folder))),
              ),
              _section(sheet, 'Text and icons'),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: false, label: Text('Light')),
                    ButtonSegment(value: true, label: Text('Dark')),
                  ],
                  selected: {look.darkText},
                  onSelectionChanged: (s) => set(look.copyWith(darkText: s.single)),
                ),
              ),
            ],
          );
        },
      ),
    ],
  );
}

/// A row of colour circles; the selected one has a ring.
class _Swatches extends StatelessWidget {
  const _Swatches({required this.colors, required this.selected, required this.onPick});
  final List<int> colors;
  final int selected;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    final ring = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Wrap(
        children: [
          for (final c in colors)
            InkWell(
              customBorder: const CircleBorder(),
              onTap: () => onPick(c),
              child: Container(
                width: 40,
                height: 40,
                margin: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Color(c),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: c == selected ? ring : Colors.white24,
                    width: c == selected ? 3 : 1,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// How opaque a colour is, 0 to 100 %.
class _OpacitySlider extends StatelessWidget {
  const _OpacitySlider({required this.value, required this.onChanged});
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          const SizedBox(width: 8),
          const Text('Opacity'),
          Expanded(
            child: Slider(value: value / 255, onChanged: (v) => onChanged((v * 255).round())),
          ),
          SizedBox(width: 44, child: Text('${(value / 255 * 100).round()} %')),
        ],
      ),
    );
  }
}

// ---- Icon packs ----------------------------------------------------------------------------

/// Settings › Icon pack: the apps' own icons, or an installed icon pack.
Future<void> showIconPacks(BuildContext context, DrawerStore store) async {
  final root = _stable(context);
  List<IconPackInfo> packs;
  try {
    packs = await Native.iconPacks();
  } catch (_) {
    packs = const [];
  }
  if (!root.mounted) return;
  await _sheet(
    root,
    (sheet) => [
      ListenableBuilder(
        listenable: store,
        builder: (sheet, _) {
          Widget option(String? package, String label, String? subtitle) => ListTile(
            leading: Icon(
              store.iconPack == package ? Icons.radio_button_checked : Icons.radio_button_unchecked,
            ),
            title: Text(label),
            subtitle: subtitle == null ? null : Text(subtitle),
            onTap: () => store.setIconPack(package, label: label),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _section(sheet, 'Icon pack'),
              option(null, 'System icons', null),
              for (final p in packs)
                option(p.package, p.label, p.generator ? 'Styles each icon (Icon Pack Studio)' : null),
              if (packs.isEmpty)
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Text('No icon packs are installed. Icon packs from the Play Store work here.'),
                ),
            ],
          );
        },
      ),
    ],
  );
}
