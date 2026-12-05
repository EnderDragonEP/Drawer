import 'package:flutter/widgets.dart';

import 'app_localizations.dart';

export 'app_localizations.dart';

// Drawer's text is not written in its code. It is in lib/l10n/app_en.arb, in English, and
// each translation is a file beside it (app_de.arb, app_zh.arb, ...) with the same keys.
// Flutter generates AppLocalizations from them, with a getter (or a method, for text that
// takes values) for every key, and the app reads the text for the phone's language from
// [tr]: `tr.cancel`, `tr.itemCount(3)`. What Android itself shows or says (the app's name, the
// capture notification, the file pickers' errors) is in android/.../res/values/strings.xml.

/// The app's text in the language in use. English until the app has been built for the
/// phone's language ([useStrings]), and wherever there is no translation.
AppLocalizations get tr => _tr;
AppLocalizations _tr = lookupAppLocalizations(const Locale('en'));

/// Makes [strings] the text the app uses: those of the language Flutter has chosen for the
/// phone's (see `DrawerApp`).
void useStrings(AppLocalizations strings) => _tr = strings;

/// The language the app is in: the first of the phone's languages ([phone], in the order the
/// user put them) that there is a translation for ([supported]), else English.
///
/// Chinese is written in two scripts, and the translations are told apart by script
/// (zh_Hant, Traditional; zh, Simplified). A phone's language usually says which, but one
/// named by its region alone (zh-TW, as an app's language can be set to on Android 13) is
/// read as the script written there ([withScript]).
Locale appLocale(List<Locale>? phone, Iterable<Locale> supported) =>
    basicLocaleListResolution([for (final l in phone ?? const <Locale>[]) withScript(l)], supported);

/// [locale], with the script it is written in when it is Chinese and does not say: Traditional
/// in Taiwan, Hong Kong and Macau, else Simplified.
Locale withScript(Locale locale) {
  if (locale.languageCode != 'zh' || locale.scriptCode != null) return locale;
  const traditional = {'TW', 'HK', 'MO'};
  return Locale.fromSubtags(
    languageCode: 'zh',
    scriptCode: traditional.contains(locale.countryCode) ? 'Hant' : 'Hans',
    countryCode: locale.countryCode,
  );
}
