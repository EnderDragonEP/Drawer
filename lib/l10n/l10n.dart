import 'dart:ui' show Locale;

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
