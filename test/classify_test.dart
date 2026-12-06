import 'package:drawer/categories.dart';
import 'package:drawer/native.dart';
import 'package:flutter_test/flutter_test.dart';

String sort(String package, String label, {int category = -1, bool plays = false}) => classify(
  AppInfo(
    component: '$package/.Main',
    package: package,
    label: label,
    androidCategory: category,
    plays: plays,
  ),
);

void main() {
  test('well-known apps', () {
    expect(sort('com.whatsapp', 'WhatsApp'), 'phone');
    expect(sort('com.google.android.gm', 'Gmail'), 'phone');
    expect(sort('com.google.android.apps.messaging', 'Messages'), 'phone');
    expect(sort('com.instagram.android', 'Instagram'), 'social');
    expect(sort('com.zhiliaoapp.musically', 'TikTok'), 'social');
    expect(sort('com.twitter.android', 'X'), 'social');
    expect(sort('com.android.chrome', 'Chrome'), 'internet');
    expect(sort('com.sec.android.app.sbrowser', 'Samsung Internet'), 'internet');
    expect(sort('com.google.android.youtube', 'YouTube'), 'media');
    expect(sort('com.spotify.music', 'Spotify'), 'music');
    expect(sort('com.google.android.apps.maps', 'Maps'), 'navigation');
    expect(sort('com.google.android.apps.photos', 'Photos'), 'camera');
    expect(sort('com.paypal.android.p2pmobile', 'PayPal'), 'finance');
    expect(sort('com.google.android.apps.walletnfcrel', 'Wallet'), 'finance');
    expect(sort('com.samsung.android.app.watchmanager', 'Galaxy Wearable'), 'wearable');
    expect(sort('com.android.settings', 'Settings'), 'settings');
  });

  test('the most specific word wins', () {
    expect(sort('com.google.android.apps.youtube.music', 'YouTube Music'), 'music');
    expect(sort('com.amazon.mp3', 'Amazon Music'), 'music');
    expect(sort('com.amazon.mShop.android.shopping', 'Amazon Shopping'), 'shopping');
  });

  test('declared Android category, then generic words', () {
    expect(sort('com.supercell.clashofclans', 'Clash of Clans', category: 0), 'games');
    expect(sort('com.example.thing', 'Thing', category: 6), 'navigation');
    expect(sort('com.sec.android.app.camera', 'Camera'), 'camera');
    expect(sort('com.example.mybank', 'My Bank'), 'finance');
    expect(sort('com.example.schedule', 'Schedule'), 'utility'); // not "edu"cation
  });

  test("a web app goes to Internet, unless its name says where it belongs", () {
    AppInfo web(String package, String label) =>
        AppInfo(component: '$package/.Main', package: package, label: label, web: true);
    expect(classify(web('org.chromium.webapk.a9c3f81e2b', 'Squoosh')), 'internet');
    expect(classify(web('org.chromium.webapk.a5e0b2c7d4', 'Spotify')), 'music');
    expect(classify(web('org.chromium.webapk.a7d2e9b1f0', 'Weather Now')), 'weather');
    // A telling word in its name, not in the package name the browser made up.
    expect(classify(web('org.chromium.webapk.a1b2c3d4e5', 'Photo Editor')), 'camera');
    expect(classify(web('org.chromium.webapk.a6f7e8d9c0', 'My Bank')), 'finance');
    // The same name as an app, not a web app: Utilities, as before.
    expect(sort('org.example.squoosh', 'Squoosh'), 'utility');
  });

  test('podcast and video apps that declare no category', () {
    // Known by name, also where Android can't say what they play (a work profile).
    expect(sort('de.danoeh.antennapod', 'AntennaPod'), 'music');
    expect(sort('au.com.shiftyjelly.pocketcasts', 'Pocket Casts'), 'music');
    expect(sort('org.schabi.newpipe', 'NewPipe'), 'media');
    expect(sort('is.xyz.mpv', 'mpv'), 'media');
    // Known by name to no one, but it offers what it plays to Android: Media.
    expect(sort('org.example.harbor', 'Harbor', plays: true), 'media');
    expect(sort('org.example.harbor', 'Harbor'), 'utility');
    // A name, a declared category or a telling word still decides first.
    expect(sort('com.brave.browser', 'Brave', plays: true), 'internet');
    expect(sort('org.example.harbor', 'Harbor', category: 1, plays: true), 'music');
    expect(sort('org.example.harborradio', 'Harbor', plays: true), 'music');
  });

  test('anything else goes to Utilities', () {
    expect(sort('com.termux', 'Termux'), 'utility');
    expect(sort('com.sec.android.app.popupcalculator', 'Calculator'), 'utility');
  });
}
