import 'categories.dart';
import 'l10n/l10n.dart';
import 'store.dart';

/// What an import took over, and what it had to leave out.
class SmartLauncherImport {
  int categories = 0;
  int folders = 0;
  int apps = 0;
  int hidden = 0;

  /// Apps in a profile Drawer cannot see (removed, or a private space). They keep their
  /// place too.
  final otherProfile = <String>[];

  /// Shortcuts pinned in the App page, web pages pinned as shortcuts among them: Android lets
  /// only the default launcher read pinned shortcuts. (A web app installed as an app is an
  /// app, and comes over as one.)
  final shortcuts = <String>[];

  /// Apps in the backup that are not installed on this phone. They keep their place, so they
  /// are back in it if they are installed again. (An archived app is still installed, and
  /// comes over as any app.)
  final notInstalled = <String>[];
}

/// Applies the App page of a backup, as read by the Kotlin side ([Native.pickSmartLauncherBackup]).
///
/// The backup's database has a Category table (id, customLabel, enabled), and a DrawerItem
/// table with one row per app, folder or shortcut in the App page:
///   - categoryId: its category. The backup's ids are the built-in ids used here.
///   - parentId: the folder it is in. Folders are rows with no package and no intent.
///   - position: its place in its category or folder (rows come ordered by it).
///   - active: 0 for apps that were uninstalled; hidden; launch counts.
///   - userId: the Android user id of its profile (0 for the main one), as in our keys.
///
/// The order is taken exactly as the backup has it, as Custom sorting, whichever sort mode
/// made it. Installed apps the backup does not mention are sorted
/// automatically into the backup's categories.
SmartLauncherImport importSmartLauncher(DrawerStore store, Map<Object?, Object?> backup) {
  List<Map<Object?, Object?>> table(String name) => [
    for (final row in (backup[name] as List? ?? const [])) row as Map<Object?, Object?>,
  ];
  final result = SmartLauncherImport();

  final categories = <Category>[];
  for (final row in table('categories')) {
    if (row['enabled'] == 0) continue;
    final id = row['id']! as String;
    final def = builtInCategory(id);
    final custom = (row['customLabel'] as String?)?.trim() ?? '';
    categories.add(
      Category(id: id, label: custom.isNotEmpty ? custom : def?.label ?? id, icon: def?.icon ?? 'folder'),
    );
  }
  if (categories.isEmpty) {
    throw FormatException(tr.slNoCategories);
  }
  final ids = {for (final c in categories) c.id};
  String categoryOf(Map<Object?, Object?> row) {
    final id = row['categoryId'] as String?;
    return ids.contains(id) ? id! : categories.first.id;
  }

  final rows = [
    for (final row in table('items'))
      if (row['active'] == 1) row,
  ];
  final folders = <Object?, Folder>{};
  for (final row in rows) {
    if (row['packageName'] != null || row['intent'] != null || row['deepShortcutId'] != null) continue;
    final f = Folder(
      id: 'f${folders.length + 1}',
      name: (row['label'] as String? ?? '').trim(),
      category: categoryOf(row),
    );
    folders[row['id']] = f;
  }

  // An app whose launcher activity changed since the backup is found by its package, in
  // the same profile.
  final byPackage = <String, List<String>>{};
  final profiles = <int?>{};
  for (final a in store.apps.values) {
    (byPackage['${a.package}@${a.profile}'] ??= []).add(a.component);
    profiles.add(a.profile);
  }

  final assigned = <String, String>{};
  final order = <String, List<String>>{};
  final hidden = <String>{};
  final launches = <String, int>{};
  final placed = <String>{};

  // Rows come by position, so lists fill up in the backup's order.
  for (final row in rows) {
    final label = (row['label'] as String? ?? '').trim();
    final folder = folders[row['id']];
    if (folder != null) {
      (order[folder.category] ??= []).add(folder.key);
      continue;
    }
    final package = row['packageName'] as String?;
    final activity = row['activityName'] as String?;
    if (package == null || activity == null || row['deepShortcutId'] != null) {
      result.shortcuts.add(label);
      continue;
    }
    final user = row['userId'] as int?;
    final profile = user == null || user == 0 || user == -1 ? null : user;
    var component = profile == null ? '$package/$activity' : '$package/$activity@$profile';
    if (!store.apps.containsKey(component)) {
      final same = byPackage['$package@$profile'];
      if (same != null && same.length == 1) {
        component = same.single;
      } else if (!profiles.contains(profile)) {
        result.otherProfile.add(label); // placed all the same, below
      } else {
        result.notInstalled.add(label); // placed all the same, below
      }
    }
    if (!placed.add(component)) continue; // listed twice: the first place wins

    final parent = folders[row['parentId']];
    if (parent != null) {
      parent.apps.add(component);
      assigned[component] = parent.category;
    } else {
      final category = categoryOf(row);
      assigned[component] = category;
      (order[category] ??= []).add(component);
    }
    if (row['hidden'] == 1) hidden.add(component);
    final count = (row['launches'] as int?) ?? 0;
    if (count > 0) launches[component] = count;
  }

  // Counted first: the store may add a category for apps the backup does not place.
  result
    ..categories = categories.length
    ..folders = folders.length
    ..apps = placed.where(store.apps.containsKey).length
    ..hidden = hidden.where(store.apps.containsKey).length;
  store.replaceArrangement(
    categories: categories,
    assigned: assigned,
    folders: {for (final f in folders.values) f.id: f},
    order: order,
    hidden: hidden,
    launches: launches,
  );
  return result;
}
