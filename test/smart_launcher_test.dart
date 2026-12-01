import 'package:drawer/native.dart';
import 'package:drawer/smart_launcher.dart';
import 'package:drawer/store.dart';
import 'package:flutter_test/flutter_test.dart';

AppInfo app(String package, String label, [String activity = '.Main']) =>
    AppInfo(component: '$package/$package$activity', package: package, label: label);

/// A DrawerItem row as SmartLauncherBackup.kt returns it.
Map<String, Object?> row(
  int id,
  String label,
  String category,
  int position, {
  String? package,
  String activity = '.Main',
  int? parent,
  int active = 1,
  int hidden = 0,
  int? user = 0,
  String? shortcut,
  int launches = 0,
}) => {
  'id': id,
  'parentId': parent,
  'label': label,
  'categoryId': category,
  'active': active,
  'hidden': hidden,
  'position': position,
  'packageName': package,
  'activityName': package == null ? null : '$package$activity',
  'userId': user,
  'intent': null,
  'deepShortcutId': shortcut,
  'launches': launches,
};

List<String> labels(DrawerStore s, String category) => [for (final i in s.items(category)) i.label];

void main() {
  final installed = [
    app('com.whatsapp', 'WhatsApp'),
    app('org.telegram.messenger', 'Telegram'),
    app('com.android.chrome', 'Chrome'),
    app('org.mozilla.firefox', 'Firefox'),
    app('com.brave.browser', 'Brave', '.NewMain'), // launcher activity changed since the backup
    app('com.termux', 'Termux'),
    app('com.spotify.music', 'Spotify'), // installed after the backup
  ];

  final backup = {
    'categories': [
      {'id': 'internet', 'customLabel': null, 'enabled': 1},
      {'id': 'phone', 'customLabel': 'Chat', 'enabled': 1},
      {'id': 'games', 'customLabel': null, 'enabled': 0},
    ],
    // Ordered by position, then id, as the Kotlin side queries them.
    'items': [
      row(10, 'Browsers ', 'internet', 0),
      row(1, 'Chrome', 'internet', 0, package: 'com.android.chrome', parent: 10, launches: 40),
      row(2, 'WhatsApp', 'phone', 0, package: 'com.whatsapp'),
      row(3, 'Telegram', 'phone', 1, package: 'org.telegram.messenger', hidden: 1),
      row(4, 'Brave', 'internet', 1, package: 'com.brave.browser', parent: 10),
      row(5, 'Termux', 'internet', 1, package: 'com.termux'),
      row(6, 'Firefox', 'internet', 2, package: 'org.mozilla.firefox'),
      row(7, 'Firefox', 'internet', 3, package: 'org.mozilla.firefox', active: 0),
      row(8, 'WeChat', 'phone', 3, package: 'com.tencent.mm', user: 10),
      row(9, 'Web app', 'internet', 4, package: 'com.brave.browser', shortcut: 'abc'),
      row(11, 'Old game', 'games', 5, package: 'com.old.game'),
    ],
  };

  late DrawerStore s;
  late SmartLauncherImport result;
  setUp(() {
    s = DrawerStore()..setApps(installed);
    result = importSmartLauncher(s, backup);
  });

  test('takes categories, folders and order as Smart Launcher has them', () {
    // Utilities is added for Spotify, which the backup does not place (see below).
    expect([for (final c in s.categories) c.label], ['Internet', 'Chat', 'Utilities']);
    expect(s.sort, SortMode.custom);
    expect(labels(s, 'internet'), ['Browsers', 'Termux', 'Firefox']);
    final folder = s.folders.values.single;
    expect([for (final a in s.folderApps(folder)) a.label], ['Chrome', 'Brave']);
    expect(labels(s, 'phone'), ['WhatsApp']);
    expect(s.hiddenApps.single.label, 'Telegram');
    expect(s.launches['com.android.chrome/com.android.chrome.Main'], 40);
  });

  test('reports what it left out', () {
    expect(result.categories, 2);
    expect(result.folders, 1);
    expect(result.apps, 6);
    expect(result.otherProfile, ['WeChat']);
    expect(result.shortcuts, ['Web app']);
    expect(result.notInstalled, ['Old game']);
  });

  test('an app that is not installed comes back to its place', () {
    // Its category (Games) is switched off in the backup, so it is in the first category.
    s.setApps([...installed, app('com.old.game', 'Old game')]);
    expect(labels(s, 'internet'), ['Browsers', 'Termux', 'Firefox', 'Old game']);
  });

  test('apps it did not place go to a category that is there', () {
    // Spotify is Music, which is not in the bar: Media is not either, so Utilities is added.
    expect(s.categoryOf('com.spotify.music/com.spotify.music.Main'), 'utility');
    // A new social app goes to Communication (here "Chat") rather than bringing Social back.
    s.setApps([...installed, app('com.instagram.android', 'Instagram')]);
    expect(s.categoryOf('com.instagram.android/com.instagram.android.Main'), 'phone');
    expect(s.category('social'), isNull);
  });
}
