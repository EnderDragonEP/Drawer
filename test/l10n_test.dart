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
      // The scripts Chinese is written in (ISO 15924 codes).
      r'^Han[st]$',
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

  group('translations', () {
    /// Each translation's file, by its language (zh_Hant), and what is in it.
    final translations = {
      for (final f in Directory('lib/l10n').listSync().whereType<File>())
        if (RegExp(r'app_(\w+)\.arb$').firstMatch(f.path)?.group(1) case final lang? when lang != 'en')
          lang: jsonDecode(f.readAsStringSync()) as Map<String, Object?>,
    };

    /// The values put into [text]: `{name}`, and a plural's `{count, plural, ...}`.
    Set<String> places(String text) =>
        RegExp(r'\{(\w+)(?=[,}])').allMatches(text).map((m) => m.group(1)!).toSet();

    test('are there for every language the app offers', () {
      expect(translations.keys.toSet(), {'zh_Hant', 'zh', 'ja', 'de', 'fr', 'es'});
    });

    test('have every piece of text, and no other, with the same values put into it', () {
      translations.forEach((lang, t) {
        expect(t['@@locale'], lang, reason: 'app_$lang.arb names another language');
        final texts = [
          for (final k in t.keys)
            if (!k.startsWith('@')) k,
        ];
        expect(texts.toSet(), keys.toSet(), reason: 'app_$lang.arb has other keys than app_en.arb');
        for (final k in keys) {
          expect(places(t[k]! as String), places(arb[k]! as String), reason: '$lang: $k');
        }
      });
    });

    test("Android's own text has every translatable string, with the same values put into it", () {
      Map<String, String> strings(String folder) {
        final xml = File('android/app/src/main/res/$folder/strings.xml').readAsStringSync();
        return {
          for (final m in RegExp(
            r'<string name="(\w+)"( translatable="false")?>([^<]*)</string>',
          ).allMatches(xml))
            if (m.group(2) == null) m.group(1)!: m.group(3)!,
        };
      }

      Set<String> args(String text) => RegExp(r'%\d\$s').allMatches(text).map((m) => m.group(0)!).toSet();
      final english = strings('values');
      final folders = Directory('android/app/src/main/res')
          .listSync()
          .whereType<Directory>()
          .map((d) => d.path.replaceAll('\\', '/').split('/').last)
          .where((f) => File('android/app/src/main/res/$f/strings.xml').existsSync() && f != 'values')
          .toSet();
      expect(folders, {'values-b+zh+Hant', 'values-zh', 'values-ja', 'values-de', 'values-fr', 'values-es'});
      for (final f in folders) {
        final t = strings(f);
        expect(t.keys.toSet(), english.keys.toSet(), reason: f);
        for (final k in english.keys) {
          expect(args(t[k]!), args(english[k]!), reason: '$f: $k');
        }
      }
    });

    test("Android offers the app's languages in its settings, English first", () {
      final xml = File('android/app/src/main/res/xml/locales_config.xml').readAsStringSync();
      final offered = RegExp(r'<locale android:name="([\w-]+)"')
          .allMatches(xml)
          .map((m) => m.group(1)!)
          .toList();
      String tag(String lang) => switch (lang) {
        'zh' => 'zh-Hans',
        _ => lang.replaceAll('_', '-'),
      };
      expect(offered.first, 'en');
      expect(offered.toSet(), {'en', for (final l in translations.keys) tag(l)});
    });

    test('the language is the first of the phone\'s that there is a translation for, else English', () {
      final supported = AppLocalizations.supportedLocales;
      String chosen(List<Locale>? phone) => appLocale(phone, supported).toLanguageTag();
      expect(chosen([const Locale('ja', 'JP')]), 'ja');
      expect(chosen([const Locale('de', 'AT')]), 'de');
      expect(chosen([const Locale('pt', 'BR'), const Locale('fr', 'CA')]), 'fr');
      expect(chosen([const Locale('pt', 'BR')]), 'en');
      expect(chosen([]), 'en');
      expect(chosen(null), 'en');
      // Chinese, by script: as the phone says, or as its region writes.
      Locale zh(String? script, String? region) =>
          Locale.fromSubtags(languageCode: 'zh', scriptCode: script, countryCode: region);
      expect(chosen([zh('Hant', 'TW')]), 'zh-Hant');
      expect(chosen([zh('Hant', 'HK')]), 'zh-Hant');
      expect(chosen([zh('Hans', 'CN')]), 'zh');
      expect(chosen([zh('Hans', 'SG')]), 'zh');
      expect(chosen([zh(null, 'TW')]), 'zh-Hant');
      expect(chosen([zh(null, 'HK')]), 'zh-Hant');
      expect(chosen([zh(null, 'MO')]), 'zh-Hant');
      expect(chosen([zh(null, 'CN')]), 'zh');
      expect(chosen([zh(null, null)]), 'zh');
    });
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
