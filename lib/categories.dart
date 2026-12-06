import 'package:flutter/material.dart';

import 'native.dart';

/// A built-in category: what auto sorting can put apps in.
class CategoryDef {
  const CategoryDef(this.id, this.label, this.icon);
  final String id;
  final String label;
  final String icon;
}

/// Built-in categories, in the order they first appear in the category bar.
const builtInCategories = <CategoryDef>[
  CategoryDef('phone', 'Communication', 'phone'),
  CategoryDef('social', 'Social', 'social'),
  CategoryDef('internet', 'Internet', 'internet'),
  CategoryDef('media', 'Media', 'media'),
  CategoryDef('camera', 'Photography', 'camera'),
  CategoryDef('music', 'Music', 'music'),
  CategoryDef('games', 'Games', 'games'),
  CategoryDef('entertain', 'Entertainment', 'entertain'),
  CategoryDef('reading', 'News & Reading', 'reading'),
  CategoryDef('productivity', 'Productivity', 'productivity'),
  CategoryDef('business', 'Business', 'business'),
  CategoryDef('education', 'Education', 'education'),
  CategoryDef('finance', 'Finance', 'finance'),
  CategoryDef('shopping', 'Shopping', 'shopping'),
  CategoryDef('lifestyle', 'Lifestyle', 'lifestyle'),
  CategoryDef('travel', 'Travel', 'travel'),
  CategoryDef('navigation', 'Navigation', 'navigation'),
  CategoryDef('fitness', 'Fitness', 'fitness'),
  CategoryDef('medical', 'Health', 'medical'),
  CategoryDef('sport', 'Sport', 'sport'),
  CategoryDef('weather', 'Weather', 'weather'),
  CategoryDef('wearable', 'Wearables', 'wearable'),
  CategoryDef('theming', 'Personalization', 'theming'),
  CategoryDef('utility', 'Utilities', 'utility'),
  CategoryDef('settings', 'Settings', 'settings'),
];

/// Where apps go when nothing else fits.
const fallbackCategory = 'utility';

/// The broad categories auto sorting makes by itself, when it has apps for them: a short bar
/// to start with. The narrower ones (Social, Photography, Music...) are there only once they
/// are added (⋯ › Add category, which offers to move their apps in); until then their apps go
/// to a broader one ([categoryParents]).
const autoCategories = {'phone', 'internet', 'games', 'media', fallbackCategory, 'settings'};

/// A broader category for each narrow one, for when the narrow one is not in the bar.
/// Anything without one goes to [fallbackCategory].
const categoryParents = <String, String>{
  'social': 'phone',
  'camera': 'media',
  'music': 'media',
  'entertain': 'media',
  'reading': 'media',
  'shopping': 'internet',
  'theming': 'settings',
  'wearable': 'settings',
};

CategoryDef? builtInCategory(String id) {
  for (final c in builtInCategories) {
    if (c.id == id) return c;
  }
  return null;
}

/// Icons a category can have, by name. A fixed table so release builds can tree-shake the
/// icon font.
const categoryIcons = <String, IconData>{
  'phone': Icons.call_outlined,
  'social': Icons.people_outline,
  'internet': Icons.public,
  'media': Icons.play_circle_outline,
  'camera': Icons.photo_camera_outlined,
  'music': Icons.music_note_outlined,
  'games': Icons.sports_esports_outlined,
  'entertain': Icons.theaters_outlined,
  'reading': Icons.menu_book_outlined,
  'productivity': Icons.task_alt,
  'business': Icons.work_outline,
  'education': Icons.school_outlined,
  'finance': Icons.account_balance_outlined,
  'shopping': Icons.shopping_bag_outlined,
  'lifestyle': Icons.local_cafe_outlined,
  'travel': Icons.flight_outlined,
  'navigation': Icons.explore_outlined,
  'fitness': Icons.fitness_center,
  'medical': Icons.favorite_border,
  'sport': Icons.sports_soccer,
  'weather': Icons.wb_sunny_outlined,
  'wearable': Icons.watch_outlined,
  'theming': Icons.palette_outlined,
  'utility': Icons.build_outlined,
  'settings': Icons.settings_outlined,
  'star': Icons.star_border,
  'home': Icons.home_outlined,
  'code': Icons.code,
  'chat': Icons.chat_bubble_outline,
  'mail': Icons.mail_outline,
  'food': Icons.restaurant,
  'car': Icons.directions_car_outlined,
  'kids': Icons.child_care,
  'lock': Icons.lock_outline,
  'cloud': Icons.cloud_outlined,
  'folder': Icons.folder_outlined,
};

IconData categoryIcon(String name) => categoryIcons[name] ?? Icons.folder_outlined;

// ---- Auto sorting --------------------------------------------------------------------------
//
// This works offline, in four steps:
//   1. well-known apps, by a word of their package name or label;
//   2. the category the app declares to Android, when it declares one;
//   3. generic words in the package name or label ("camera", "bank", "weather", ...);
//   4. an app that offers what it plays to Android's media controls goes to Media.
// Anything left goes to Utilities (a web app to Internet). Apps can always be moved by hand.

/// Words that name a specific app or brand.
const _brands = <String, String>{
  // Communication
  'dialer': 'phone', 'contacts': 'phone', 'mms': 'phone', 'messaging': 'phone',
  'whatsapp': 'phone', 'telegram': 'phone', 'thoughtcrime': 'phone', 'signal': 'phone',
  'viber': 'phone', 'skype': 'phone', 'orca': 'phone', 'gm': 'phone', 'outlook': 'phone',
  'protonmail': 'phone', 'k9': 'phone', 'fairemail': 'phone', 'line': 'phone',
  'wechat': 'phone', 'tencent': 'phone', 'duo': 'phone', 'tachyon': 'phone', 'zoom': 'phone',
  'incallui': 'phone', 'telecom': 'phone',
  // Social
  'facebook': 'social', 'katana': 'social', 'instagram': 'social', 'twitter': 'social',
  'reddit': 'social', 'snapchat': 'social', 'musically': 'social', 'tiktok': 'social',
  'linkedin': 'social', 'pinterest': 'social', 'tumblr': 'social', 'discord': 'social',
  'mastodon': 'social', 'barcelona': 'social', 'bluesky': 'social', 'threads': 'social',
  // Internet
  'chrome': 'internet', 'firefox': 'internet', 'fenix': 'internet', 'opera': 'internet',
  'brave': 'internet', 'duckduckgo': 'internet', 'sbrowser': 'internet', 'emmx': 'internet',
  'vivaldi': 'internet', 'browser': 'internet', 'vending': 'internet', 'quicksearchbox': 'internet',
  'googlequicksearchbox': 'internet', 'vpn': 'internet', 'nordvpn': 'internet',
  'wireguard': 'internet', 'cloudflare': 'internet', 'samsungapps': 'internet', 'fdroid': 'internet',
  // Media
  'youtube': 'media', 'netflix': 'media', 'vlc': 'media', 'mxtech': 'media', 'twitch': 'media',
  'hulu': 'media', 'disney': 'media', 'plex': 'media', 'kodi': 'media', 'primevideo': 'media',
  'avod': 'media', 'crunchyroll': 'media', 'jellyfin': 'media', 'videos': 'media',
  'newpipe': 'media', 'tubular': 'media', 'libretube': 'media', 'grayjay': 'media', 'mpv': 'media',
  'peertube': 'media', 'vimeo': 'media', 'dailymotion': 'media', 'bilibili': 'media',
  'stremio': 'media', 'emby': 'media',
  // Photography
  'gallery': 'camera', 'gallery3d': 'camera', 'photos': 'camera', 'snapseed': 'camera',
  'lightroom': 'camera', 'picsart': 'camera', 'vsco': 'camera', 'gcam': 'camera',
  // Music
  'spotify': 'music', 'deezer': 'music', 'soundcloud': 'music', 'shazam': 'music',
  'pandora': 'music', 'tidal': 'music', 'podcasts': 'music', 'audible': 'music',
  'ytmusic': 'music', 'poweramp': 'music', 'antennapod': 'music', 'pocketcasts': 'music',
  'podcastaddict': 'music', 'castbox': 'music', 'audiobookshelf': 'music',
  // Entertainment
  'imdb': 'entertain', 'webtoon': 'entertain', '9gag': 'entertain', 'ticketmaster': 'entertain',
  // Reading
  'kindle': 'reading', 'books': 'reading', 'magazines': 'reading', 'feedly': 'reading',
  'medium': 'reading', 'wikipedia': 'reading', 'bbc': 'reading', 'cnn': 'reading',
  'nytimes': 'reading', 'guardian': 'reading', 'flipboard': 'reading', 'newsstand': 'reading',
  // Productivity
  'docs': 'productivity', 'sheets': 'productivity', 'slides': 'productivity',
  'drive': 'productivity', 'keep': 'productivity', 'calendar': 'productivity',
  'office': 'productivity', 'word': 'productivity', 'excel': 'productivity',
  'powerpoint': 'productivity', 'onenote': 'productivity', 'evernote': 'productivity',
  'notion': 'productivity', 'todoist': 'productivity', 'tasks': 'productivity',
  'dropbox': 'productivity', 'onedrive': 'productivity', 'obsidian': 'productivity',
  'notes': 'productivity', 'memo': 'productivity', 'acrobat': 'productivity', 'pdf': 'productivity',
  // Business
  'slack': 'business', 'teams': 'business', 'webex': 'business', 'jira': 'business',
  'salesforce': 'business', 'trello': 'business', 'asana': 'business',
  // Education
  'duolingo': 'education', 'classroom': 'education', 'khan': 'education',
  'coursera': 'education', 'udemy': 'education', 'quizlet': 'education',
  // Finance
  'paypal': 'finance', 'revolut': 'finance', 'wise': 'finance', 'venmo': 'finance',
  'coinbase': 'finance', 'binance': 'finance', 'wallet': 'finance', 'gpay': 'finance',
  'nbu': 'finance', 'paisa': 'finance', 'klarna': 'finance', 'n26': 'finance',
  'monzo': 'finance', 'cashapp': 'finance', 'squareup': 'finance',
  // Shopping
  'amazon': 'shopping', 'mshop': 'shopping', 'ebay': 'shopping', 'aliexpress': 'shopping',
  'etsy': 'shopping', 'temu': 'shopping', 'shein': 'shopping', 'walmart': 'shopping',
  'ikea': 'shopping', 'vinted': 'shopping', 'wish': 'shopping', 'zalando': 'shopping',
  // Lifestyle
  'tinder': 'lifestyle', 'bumble': 'lifestyle', 'hinge': 'lifestyle', 'doordash': 'lifestyle',
  'deliveroo': 'lifestyle', 'glovo': 'lifestyle', 'ubereats': 'lifestyle', 'grubhub': 'lifestyle',
  'starbucks': 'lifestyle', 'mcdonalds': 'lifestyle', 'oneconnect': 'lifestyle',
  'smartthings': 'lifestyle', 'chromecast': 'lifestyle', 'homeassistant': 'lifestyle',
  // Travel
  'uber': 'travel', 'lyft': 'travel', 'bolt': 'travel', 'airbnb': 'travel', 'booking': 'travel',
  'expedia': 'travel', 'tripadvisor': 'travel', 'skyscanner': 'travel', 'ryanair': 'travel',
  'trainline': 'travel',
  // Navigation
  'maps': 'navigation', 'waze': 'navigation', 'osmand': 'navigation', 'citymapper': 'navigation',
  'moovit': 'navigation',
  // Fitness
  'strava': 'fitness', 'fitbit': 'fitness', 'myfitnesspal': 'fitness', 'garmin': 'fitness',
  'shealth': 'fitness', 'fitness': 'fitness', 'nike': 'fitness', 'zepp': 'fitness', 'fit': 'fitness',
  // Health
  'health': 'medical', 'medisafe': 'medical', 'flo': 'medical', 'calm': 'medical',
  'headspace': 'medical',
  // Sport
  'espn': 'sport', 'onefootball': 'sport', 'livescore': 'sport', 'fotmob': 'sport',
  'sofascore': 'sport', 'nba': 'sport', 'nfl': 'sport', 'formula1': 'sport', 'dazn': 'sport',
  // Weather
  'weather': 'weather', 'accuweather': 'weather', 'meteo': 'weather', 'windy': 'weather',
  // Wearables
  'watchmanager': 'wearable', 'wearable': 'wearable', 'wear': 'wearable', 'buds': 'wearable',
  'galaxybuds': 'wearable', 'mifit': 'wearable',
  // Personalization
  'themestore': 'theming', 'zedge': 'theming', 'kwgt': 'theming', 'klwp': 'theming',
  'wallpaper': 'theming', 'wallpapers': 'theming', 'launcher': 'theming', 'iconpack': 'theming',
  'themes': 'theming', 'goodlock': 'theming',
  // Plain words that are only safe as whole words
  'music': 'music', 'camera': 'camera', 'video': 'media', 'phone': 'phone', 'messages': 'phone',
  'email': 'phone', 'shopping': 'shopping', 'icon': 'theming', 'icons': 'theming',
  'watch': 'wearable', 'edu': 'education', 'news': 'reading',
  // Settings
  'settings': 'settings', 'lool': 'settings', 'devicecare': 'settings', 'securitycenter': 'settings',
};

/// Android's ApplicationInfo.CATEGORY_* values.
const _androidCategories = <int, String>{
  0: 'games', // GAME
  1: 'music', // AUDIO
  2: 'media', // VIDEO
  3: 'camera', // IMAGE
  4: 'social', // SOCIAL
  5: 'reading', // NEWS
  6: 'navigation', // MAPS
  7: 'productivity', // PRODUCTIVITY
  8: 'utility', // ACCESSIBILITY
};

/// Generic words, matched anywhere inside a word of the package name or label.
const _keywords = <String, String>{
  'camera': 'camera',
  'photo': 'camera',
  'gallery': 'camera',
  'selfie': 'camera',
  'video': 'media',
  'player': 'media',
  'movie': 'media',
  'tv': 'media',
  'stream': 'media',
  'music': 'music',
  'radio': 'music',
  'podcast': 'music',
  'audio': 'music',
  'mp3': 'music',
  'game': 'games',
  'puzzle': 'games',
  'chess': 'games',
  'solitaire': 'games',
  'arcade': 'games',
  'message': 'phone',
  'messenger': 'phone',
  'sms': 'phone',
  'mail': 'phone',
  'phone': 'phone',
  'call': 'phone',
  'chat': 'phone',
  'social': 'social',
  'browser': 'internet',
  'web': 'internet',
  'download': 'internet',
  'torrent': 'internet',
  'news': 'reading',
  'book': 'reading',
  'reader': 'reading',
  'comic': 'reading',
  'manga': 'reading',
  'bank': 'finance',
  'pay': 'finance',
  'money': 'finance',
  'finance': 'finance',
  'invest': 'finance',
  'crypto': 'finance',
  'budget': 'finance',
  'stock': 'finance',
  'shop': 'shopping',
  'market': 'shopping',
  'deals': 'shopping',
  'food': 'lifestyle',
  'recipe': 'lifestyle',
  'deliver': 'lifestyle',
  'dating': 'lifestyle',
  'travel': 'travel',
  'flight': 'travel',
  'hotel': 'travel',
  'airline': 'travel',
  'taxi': 'travel',
  'train': 'travel',
  'map': 'navigation',
  'gps': 'navigation',
  'transit': 'navigation',
  'navi': 'navigation',
  'workout': 'fitness',
  'running': 'fitness',
  'steps': 'fitness',
  'gym': 'fitness',
  'yoga': 'fitness',
  'health': 'medical',
  'medic': 'medical',
  'doctor': 'medical',
  'pharma': 'medical',
  'sleep': 'medical',
  'sport': 'sport',
  'football': 'sport',
  'soccer': 'sport',
  'score': 'sport',
  'forecast': 'weather',
  'weather': 'weather',
  'smartwatch': 'wearable',
  'theme': 'theming',
  'wallpaper': 'theming',
  'learn': 'education',
  'school': 'education',
  'dictionary': 'education',
  'language': 'education',
  'course': 'education',
  'office': 'productivity',
  'note': 'productivity',
  'task': 'productivity',
  'todo': 'productivity',
  'calendar': 'productivity',
  'scan': 'productivity',
  'document': 'productivity',
  'meeting': 'business',
  'crm': 'business',
  'setting': 'settings',
  'security': 'settings',
  'battery': 'settings',
};

List<String> _words(String s) =>
    s.toLowerCase().split(RegExp(r'[^a-z0-9]+')).where((w) => w.isNotEmpty).toList();

/// Picks the built-in category an app belongs in.
String classify(AppInfo app) {
  // The first two words of a package name are its owner ("com.google"), not what it does,
  // and the last words of both the package and the label are the most specific
  // ("com.google.android.apps.youtube.music", "Amazon Music").
  final pkg = _words(app.package);
  final owner = pkg.length > 2 ? pkg.take(2) : const <String>[];
  final specific = pkg.length > 2 ? pkg.sublist(2) : pkg;
  final label = _words(app.label).reversed;
  // A web app's package name is made up by the browser that installed it, and says nothing of
  // the app ("webapk" in Chrome's would even read as "web"): its name alone does.
  final words = app.web ? [...label] : [...specific.reversed, ...label, ...owner];

  if (app.androidCategory == 0) return 'games';
  for (final w in words) {
    final hit = _brands[w];
    if (hit != null) return hit;
  }
  final declared = _androidCategories[app.androidCategory];
  if (declared != null) return declared;
  for (final w in words) {
    for (final entry in _keywords.entries) {
      if (w.contains(entry.key)) return entry.value;
    }
  }
  // A player of sound or video that is known by none of the above. Android doesn't say which
  // of the two it plays, so Media, which holds both.
  if (app.plays) return 'media';
  // A web app that says nothing else of itself is a site: Internet, not Utilities.
  return app.web ? 'internet' : fallbackCategory;
}
