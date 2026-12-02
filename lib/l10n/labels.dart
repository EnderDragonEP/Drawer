import '../appearance.dart';
import '../categories.dart';
import '../store.dart';
import 'l10n.dart';

export 'l10n.dart';

// What the app's own kinds of things are called, in the language in use ([tr]). They are
// kept apart from the things themselves, which are saved and compared by what they are, not
// by a name.

extension SortModeText on SortMode {
  String get label => switch (this) {
    SortMode.name => tr.sortByName,
    SortMode.install => tr.sortByInstallTime,
    SortMode.usage => tr.sortByUsage,
    SortMode.color => tr.sortByIconColor,
    SortMode.custom => tr.sortCustom,
  };

  /// For a button: the label without "By".
  String get short => switch (this) {
    SortMode.name => tr.sortName,
    SortMode.install => tr.sortInstallTime,
    SortMode.usage => tr.sortUsage,
    SortMode.color => tr.sortIconColor,
    SortMode.custom => tr.sortCustom,
  };
}

extension BarPositionText on BarPosition {
  String get label => switch (this) {
    BarPosition.left => tr.left,
    BarPosition.bottom => tr.bottom,
    BarPosition.right => tr.right,
  };
}

extension AppearanceModeText on AppearanceMode {
  String get label => switch (this) {
    AppearanceMode.light => tr.light,
    AppearanceMode.dark => tr.dark,
    AppearanceMode.automatic => tr.automatic,
  };
}

extension GlassLevelText on GlassLevel {
  String get label => switch (this) {
    GlassLevel.best => tr.best,
    GlassLevel.balanced => tr.balanced,
    GlassLevel.fast => tr.fast,
  };
}

/// A built-in category's name in the language in use, or null for an id that is not one.
String? builtInCategoryName(String id) => switch (id) {
  'phone' => tr.categoryPhone,
  'social' => tr.categorySocial,
  'internet' => tr.categoryInternet,
  'media' => tr.categoryMedia,
  'camera' => tr.categoryCamera,
  'music' => tr.categoryMusic,
  'games' => tr.categoryGames,
  'entertain' => tr.categoryEntertain,
  'reading' => tr.categoryReading,
  'productivity' => tr.categoryProductivity,
  'business' => tr.categoryBusiness,
  'education' => tr.categoryEducation,
  'finance' => tr.categoryFinance,
  'shopping' => tr.categoryShopping,
  'lifestyle' => tr.categoryLifestyle,
  'travel' => tr.categoryTravel,
  'navigation' => tr.categoryNavigation,
  'fitness' => tr.categoryFitness,
  'medical' => tr.categoryMedical,
  'sport' => tr.categorySport,
  'weather' => tr.categoryWeather,
  'wearable' => tr.categoryWearable,
  'theming' => tr.categoryTheming,
  'utility' => tr.categoryUtility,
  'settings' => tr.categorySettings,
  _ => null,
};

extension CategoryDefText on CategoryDef {
  /// Its name in the language in use. ([label] is its English name, which a category made of
  /// it is saved with.)
  String get name => builtInCategoryName(id) ?? label;
}

extension CategoryText on Category {
  /// The name to show. A built-in category is saved with its English name ([label]), and
  /// shown by its name in the language in use for as long as that is still its name; one the
  /// user named keeps the name it was given.
  String get name {
    final def = builtInCategory(id);
    return def != null && label == def.label ? def.name : label;
  }
}
