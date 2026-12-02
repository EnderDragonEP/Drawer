import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:drawer/categories.dart';
import 'package:drawer/l10n/app_localizations_en.dart';
import 'package:drawer/l10n/labels.dart';
import 'package:drawer/store.dart';
import 'package:flutter_test/flutter_test.dart';

/// The Dart files people write (not the generated ones), with their text.
Map<String, String> sources() => {
  for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
    if (f.path.endsWith('.dart') && !f.path.contains('app_localizations'))
      f.path.replaceAll('\\', '/'): f.readAsStringSync().replaceAll('\r\n', '\n'),
};

/// The string literals in a line of code, without what is in a comment after it.
List<String> literals(String line) {
  final found = <String>[];
  for (var i = 0; i < line.length; i++) {
    final c = line[i];
    if (c == '/' && line.startsWith('//', i)) break;
    if (c != "'" && c != '"') continue;
    var j = i + 1;
    while (j < line.length && line[j] != c) {
      j += line[j] == r'\' ? 2 : 1;
    }
    if (j >= line.length) break;
    found.add(line.substring(i + 1, j));
    i = j;
  }
  return found;
}

void main() {
  final arb = jsonDecode(File('lib/l10n/app_en.arb').readAsStringSync()) as Map<String, Object?>;
  final keys = [
    for (final k in arb.keys)
      if (!k.startsWith('@')) k,
  ];

  test('every piece of text in the .arb file is used by the app', () {
    final code = sources().values.join('\n');
    final unused = [
      for (final k in keys)
        if (!RegExp('\\.$k\\b').hasMatch(code)) k,
    ];
    expect(unused, isEmpty, reason: 'keys in lib/l10n/app_en.arb that no code reads');
  });

  test('text that takes values says what they are', () {
    for (final k in keys) {
      final text = arb[k]! as String;
      final places = RegExp(r'\{(\w+)[,}]').allMatches(text).map((m) => m.group(1)!).toSet();
      final declared = ((arb['@$k'] as Map?)?['placeholders'] as Map?)?.keys.toSet() ?? <Object?>{};
      expect(declared, containsAll(places), reason: '$k: "$text"');
    }
  });

  test('the code holds no text of its own', () {
    // Text for the user has words with spaces between them, or starts with a capital. What
    // is left over is listed here, with why it is not text to translate.
    const notText = {
      // Names of files and folders, ids, keys and formats.
      r'^[a-z0-9_./:@\-${}#()+ ]+$',
      // Messages for the log (debugPrint), which the user does not see.
      r'^Could not ',
      r'^BackupException',
      r'^\[',
      // Web addresses.
      r'^https://',
      r'/blob/main/',
      // The index letters, and the backup's file name.
      r'^ABCDEFGHIJKLMNOPQRSTUVWXYZ$',
      r'^Drawer-backup-',
    };
    final allowed = [for (final p in notText) RegExp(p)];
    final left = <String>[];
    sources().forEach((path, code) {
      // Where the built-in categories' saved (English) names are, and what the sorter looks
      // for in the names of apps.
      if (path.endsWith('/categories.dart')) return;
      final lines = code.split('\n');
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (RegExp(r'^\s*(import|export|part) ').hasMatch(line)) continue;
        for (final literal in literals(line)) {
          // Without the values put into it, which are code.
          final text = literal.replaceAll(RegExp(r'\$\{[^}]*\}|\$\w+'), '');
          final wordy =
              RegExp(r'[A-Za-z]{2,} [A-Za-z]{2,}').hasMatch(text) || RegExp(r'^[A-Z][a-z]+').hasMatch(text);
          if (!wordy || allowed.any((a) => a.hasMatch(text))) continue;
          left.add('$path:${i + 1}: $literal');
        }
      }
    });
    expect(left, isEmpty, reason: 'text in the code that belongs in lib/l10n/app_en.arb');
  });

  test('the app\'s own kinds of things have their names, in English until told otherwise', () {
    expect(SortMode.install.label, 'By install time');
    expect(SortMode.install.short, 'Install time');
    expect(BarPosition.left.label, 'Left');
    // A built-in category is saved with its English name, and shown by its name in the
    // language in use until it is renamed.
    final store = DrawerStore()..addCategory(def: builtInCategory('music'));
    final music = store.category('music')!;
    expect(music.label, 'Music');
    expect(music.name, 'Music');
    useStrings(_Dutch());
    addTearDown(() => useStrings(lookupAppLocalizations(const Locale('en'))));
    expect(music.name, 'Muziek');
    expect(builtInCategory('music')!.name, 'Muziek');
    expect(SortMode.install.label, 'Op installatietijd');
    expect(tr.itemCount(1), '1 item');
    store.renameCategory('music', 'Songs');
    expect(music.name, 'Songs');
    // A folder without a name is called what a folder is called.
    expect(store.createFolder('music').title, 'Map');
  });
}

/// A translation of a few pieces of text, standing in for a language with a file of its own.
class _Dutch extends AppLocalizationsEn {
  @override
  String get categoryMusic => 'Muziek';
  @override
  String get sortByInstallTime => 'Op installatietijd';
  @override
  String get folder => 'Map';
}
