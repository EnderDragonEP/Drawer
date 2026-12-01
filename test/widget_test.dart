import 'package:drawer/look.dart';
import 'package:drawer/main.dart';
import 'package:drawer/native.dart';
import 'package:drawer/store.dart';
import 'package:drawer/ui/folder_view.dart';
import 'package:drawer/ui/popup.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object> app(String package, String label) => {
  'component': '$package/.Main',
  'package': package,
  'label': label,
  'category': -1,
};

void main() {
  final launched = <String>[];
  final iconSizes = <double>{};
  final iconsAsked = <String>{};
  final iconColors = <String, int>{};
  final windowLooks = <Map<String, Object?>>[];
  final iconPacksAsked = <String?>[];
  final blurAmounts = <int>[];

  setUp(() {
    launched.clear();
    iconsAsked.clear();
    windowLooks.clear();
    iconPacksAsked.clear();
    IconCache.instance.setPack(null);
    blurAmounts.clear();
    iconColors.clear();
    IconCache.instance.clear();
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('drawer/apps'), (call) async {
      switch (call.method) {
        case 'getApps':
          return [
            app('com.android.chrome', 'Chrome'),
            app('org.mozilla.firefox', 'Firefox'),
            app('com.whatsapp', 'WhatsApp'),
            app('com.termux', 'Termux'),
          ];
        case 'launch':
          launched.add((call.arguments as Map)['component'] as String);
          return true;
        case 'pickBlurPicture':
          return '/data/drawer/blur_1.png';
        case 'blurPicture':
          blurAmounts.add((call.arguments as Map)['amount'] as int);
          return '/data/drawer/blur_2.png';
        case 'setWindowLook':
          windowLooks.add(Map<String, Object?>.from(call.arguments as Map));
          return null;
        case 'appVersion':
          return {'name': '2.24.1', 'code': 241};
        case 'iconPacks':
          return [
            {'package': 'ginlemon.iconpackstudio', 'label': 'Icon Pack Studio', 'generator': true},
          ];
        case 'getIcon':
          final args = call.arguments as Map;
          iconSizes.add(args['dp'] as double);
          iconPacksAsked.add(args['pack'] as String?);
          iconsAsked.add(args['component'] as String);
          final color = iconColors[args['component']];
          if (color == null) return null;
          // What Android sends: the icon's main colour, then the PNG (not decoded here).
          return (ByteData(4)..setUint32(0, color)).buffer.asUint8List() + [0x89, 0x50, 0x4e, 0x47];
      }
      return null;
    });
    messenger.setMockMethodCallHandler(const MethodChannel('drawer/changes'), (_) async => null);
  });

  testWidgets('shows a category, switches with the bar, launches, searches', (tester) async {
    final store = DrawerStore();
    await tester.pumpWidget(DrawerApp(store: store));
    await tester.pumpAndSettle();

    // Icons are asked for in dp; Android picks the pixels (Flutter reads 1.0 at start).
    expect(iconSizes, {52.0});

    // First category, with the first-run message.
    expect(find.text('Communication'), findsOneWidget);
    expect(find.text('WhatsApp'), findsOneWidget);
    expect(find.text('Done! Your apps are now sorted into categories.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5)); // let the message go
    await tester.pumpAndSettle();

    // Category bar.
    await tester.tap(find.byIcon(Icons.public));
    await tester.pumpAndSettle();
    expect(find.text('Internet'), findsOneWidget);
    expect(find.text('Chrome'), findsOneWidget);

    await tester.tap(find.text('Firefox'));
    await tester.pump();
    expect(launched, ['org.mozilla.firefox/.Main']);

    // Swipe to the next category.
    await tester.fling(find.text('Chrome'), const Offset(-400, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Utilities'), findsOneWidget);
    expect(store.lastCategory, 'utility');

    // Search.
    await tester.tap(find.byIcon(Icons.search));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'chr');
    await tester.pumpAndSettle();
    expect(find.text('Chrome'), findsOneWidget);
    expect(find.text('Termux'), findsNothing);
  });

  testWidgets('search by index shows the apps under a letter, from every category', (tester) async {
    final store = DrawerStore();
    await tester.pumpWidget(DrawerApp(store: store));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5)); // let the first-run message go
    await tester.pumpAndSettle();

    // On Communication; Chrome is in Internet.
    expect(find.text('Chrome'), findsNothing);
    await tester.tap(find.text('C'));
    await tester.pumpAndSettle();
    expect(find.text('Chrome'), findsOneWidget);
    expect(find.text('WhatsApp'), findsNothing);
    expect(find.text('C'), findsNWidgets(2)); // the strip, and the title
    // Its title bar sits right above its apps, as on a category page.
    final title = tester.getRect(find.text('C').first); // the title (the strip's comes after)
    final app = tester.getRect(find.text('Chrome'));
    expect(title.top, greaterThan(300));
    expect(app.top - title.bottom, lessThan(90));

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.text('Communication'), findsOneWidget);
    expect(find.text('WhatsApp'), findsOneWidget);

    store.setSearchByIndex(false);
    await tester.pumpAndSettle();
    expect(find.text('C'), findsNothing);
  });

  testWidgets('Move icons down puts a short category at the bottom', (tester) async {
    final store = DrawerStore();
    await tester.pumpWidget(DrawerApp(store: store));
    await tester.pumpAndSettle();
    expect(store.moveIconsDown, isTrue);
    final down = tester.getTopLeft(find.text('WhatsApp')).dy;
    store.setMoveIconsDown(false);
    await tester.pumpAndSettle();
    final up = tester.getTopLeft(find.text('WhatsApp')).dy;
    // The test screen is 600 high; the grid area is most of it.
    expect(down - up, greaterThan(200));
  });

  testWidgets('Stack apps from bottom puts the first row at the bottom', (tester) async {
    final store = DrawerStore()..columns = 3;
    await tester.pumpWidget(DrawerApp(store: store));
    await tester.pumpAndSettle();
    store.setApps([
      for (var i = 0; i < 5; i++)
        AppInfo(component: 'com.whatsapp$i/.Main', package: 'com.whatsapp$i', label: 'Chat $i'),
    ]);
    await tester.pumpAndSettle();
    double y(String label) => tester.getTopLeft(find.text(label)).dy;
    double x(String label) => tester.getTopLeft(find.text(label)).dx;
    expect(store.stackFromBottom, isFalse); // as in Smart Launcher
    expect(y('Chat 0'), lessThan(y('Chat 3'))); // first row on top

    store.setStackFromBottom(true);
    await tester.pumpAndSettle();
    expect(y('Chat 0'), greaterThan(y('Chat 3'))); // first row at the bottom
    expect(y('Chat 0'), y('Chat 2'));
    expect(x('Chat 0'), lessThan(x('Chat 1'))); // each row still reads left to right
    expect(x('Chat 3'), x('Chat 0')); // the short row starts on the left
  });

  group('pulling the drawer down closes it', () {
    late int closed;
    setUp(() {
      closed = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'SystemNavigator.pop') closed++;
          return null;
        },
      );
    });

    Future<DrawerStore> open(WidgetTester tester) async {
      final store = DrawerStore();
      await tester.pumpWidget(DrawerApp(store: store));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5)); // let the first-run message go
      await tester.pumpAndSettle();
      return store;
    }

    testWidgets('from a grid that fits, or the top bar', (tester) async {
      await open(tester);
      final rest = tester.getTopLeft(find.text('Communication')).dy;
      await tester.drag(find.text('WhatsApp'), const Offset(0, 40)); // a little: springs back
      await tester.pumpAndSettle();
      expect(closed, 0);
      expect(tester.getTopLeft(find.text('Communication')).dy, rest);

      await tester.drag(find.text('WhatsApp'), const Offset(0, 200));
      await tester.pumpAndSettle();
      expect(closed, 1);

      // Android puts the drawer in the background; it is back in place for next time.
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Communication')).dy, rest);

      await tester.drag(find.text('Communication'), const Offset(0, 200));
      await tester.pumpAndSettle();
      expect(closed, 2);
    });

    testWidgets('from the top of a grid that scrolls', (tester) async {
      final store = await open(tester);
      store.setApps([
        for (var i = 0; i < 80; i++)
          AppInfo(component: 'com.whatsapp$i/.Main', package: 'com.whatsapp$i', label: 'Chat $i'),
      ]);
      await tester.pumpAndSettle();
      await tester.drag(find.text('Chat 1'), const Offset(0, 250));
      await tester.pumpAndSettle();
      expect(closed, 1);
    });

    testWidgets('not when Gesture support is off', (tester) async {
      final store = await open(tester);
      store.setGestures(false);
      await tester.pumpAndSettle();
      await tester.drag(find.text('WhatsApp'), const Offset(0, 200));
      await tester.pumpAndSettle();
      expect(closed, 0);
    });
  });

  testWidgets('the long press menu shows the package name and version', (tester) async {
    await tester.pumpWidget(DrawerApp(store: DrawerStore()));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('WhatsApp'));
    await tester.pumpAndSettle();
    // The package and the version, each on its own line.
    final package = tester.getRect(find.text('com.whatsapp'));
    final version = tester.getRect(find.text('Version 2.24.1 (241)'));
    expect(version.top, greaterThanOrEqualTo(package.bottom));
    expect(find.text('Move to category'), findsOneWidget);
    expect(find.byTooltip('App info'), findsOneWidget);

    // A small popup next to the icon, as in Smart Launcher, not a bottom sheet.
    expect(find.byType(BottomSheet), findsNothing);
    final card = tester.getRect(
      find.ancestor(of: find.text('Move to category'), matching: find.byType(Material)).first,
    );
    final tile = tester.getRect(find.text('WhatsApp').first);
    expect(card.width, popupWidth);
    expect(card.bottom, lessThanOrEqualTo(tile.top)); // above it
    expect(tile.top - card.bottom, lessThan(80));
  });

  testWidgets('the long press popup keeps its size while its content comes in', (tester) async {
    await tester.pumpWidget(DrawerApp(store: DrawerStore()));
    await tester.pumpAndSettle();
    Size card() => tester.getSize(
      find.ancestor(of: find.text('Move to category'), matching: find.byType(Material)).first,
    );
    final hold = await tester.startGesture(tester.getCenter(find.text('WhatsApp')));
    await tester.pump(const Duration(milliseconds: 600)); // long press: the popup drawn while held
    await tester.pump();
    final held = card();
    await hold.up(); // the real popup takes over
    await tester.pump();
    expect(card(), held);
    await tester.pumpAndSettle(); // the version has come in
    expect(card(), held);
    expect(held.width, popupWidth);
  });

  testWidgets('the long press menu opens while the finger is down; dragging closes it', (tester) async {
    final store = DrawerStore();
    await tester.pumpWidget(DrawerApp(store: store));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5)); // let the first-run message go
    await tester.pumpAndSettle();
    const hold = Duration(milliseconds: 600); // longer than a long press

    final drag = await tester.startGesture(tester.getCenter(find.text('WhatsApp')));
    await tester.pump(hold);
    await tester.pumpAndSettle();
    expect(find.text('Move to category'), findsOneWidget); // finger still down
    await drag.moveBy(const Offset(0, -60));
    await tester.pumpAndSettle();
    expect(find.text('Move to category'), findsNothing); // dragging the icon instead
    await drag.moveTo(tester.getCenter(find.byIcon(Icons.public))); // Internet, in the bar
    await tester.pumpAndSettle();
    await drag.up();
    await tester.pumpAndSettle();
    expect(store.categoryOf('com.whatsapp/.Main'), 'internet');
    await tester.tap(find.byIcon(Icons.call_outlined)); // back to Communication
    await tester.pumpAndSettle();
    store.moveToCategory('com.whatsapp/.Main', 'phone');
    await tester.pumpAndSettle();

    final still = await tester.startGesture(tester.getCenter(find.text('WhatsApp')));
    await tester.pump(hold);
    await still.up();
    await tester.pumpAndSettle();
    expect(find.text('Move to category'), findsOneWidget); // lifted without moving: it stays
  });

  testWidgets('Settings in the menu holds the layout options', (tester) async {
    final store = DrawerStore();
    await tester.pumpWidget(DrawerApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Right'));
    await tester.pumpAndSettle();
    expect(store.barPosition, BarPosition.right);
    await tester.ensureVisible(find.text('Gesture support'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gesture support'));
    await tester.pumpAndSettle();
    expect(store.gestures, isFalse);
    await tester.ensureVisible(find.text('Import from Smart Launcher'));
    expect(find.text('Import from Smart Launcher'), findsOneWidget);
  });

  testWidgets('Add folder in the menu opens a new, empty folder', (tester) async {
    final store = DrawerStore();
    await tester.pumpWidget(DrawerApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add folder'));
    await tester.pumpAndSettle();
    expect(find.text('This folder is empty'), findsOneWidget);
    final folder = store.folders.values.single;
    expect(folder.category, 'phone');

    // The add button is at the top right, beside the name; there is no add tile.
    final add = find.byTooltip('Add apps');
    final name = tester.getCenter(find.text('Folder').last); // the panel's title, not the tile
    expect(tester.getCenter(add).dx, greaterThan(name.dx + 100));
    expect((tester.getCenter(add).dy - name.dy).abs(), lessThan(8));
    expect(find.text('Add'), findsNothing);

    await tester.tap(add);
    await tester.pumpAndSettle();
    // Search the list, tick a result, close the search, tick another: both stay ticked.
    final picker = find.byType(AlertDialog);
    await tester.tap(find.descendant(of: picker, matching: find.byIcon(Icons.search)));
    await tester.pumpAndSettle();
    await tester.enterText(find.descendant(of: picker, matching: find.byType(TextField)), 'fire');
    await tester.pumpAndSettle();
    expect(find.descendant(of: picker, matching: find.text('Chrome')), findsNothing);
    await tester.tap(find.descendant(of: picker, matching: find.text('Firefox')));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: picker, matching: find.byIcon(Icons.close)));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: picker, matching: find.text('Chrome')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add 2'));
    await tester.pumpAndSettle();
    expect([for (final a in store.folderApps(folder)) a.label], ['Chrome', 'Firefox']);
    expect(find.text('This folder is empty'), findsNothing);
  });

  testWidgets('scrolling a category moves the painted grid without painting it again', (tester) async {
    final store = DrawerStore();
    await tester.pumpWidget(DrawerApp(store: store));
    await tester.pumpAndSettle();
    store.setApps([
      for (var i = 0; i < 80; i++)
        AppInfo(component: 'com.whatsapp$i/.Main', package: 'com.whatsapp$i', label: 'Chat $i'),
    ]);
    await tester.pumpAndSettle();
    // No blurred label shadows: Impeller would blur them again on every frame.
    final label = tester.widget<Text>(find.text('Chat 1'));
    expect(label.style!.shadows!.every((s) => s.blurRadius == 0), isTrue);

    final grid = tester.renderObject<RenderRepaintBoundary>(
      find.ancestor(of: find.text('Chat 1'), matching: find.byType(RepaintBoundary)).first,
    );
    grid.debugResetMetrics();
    await tester.drag(find.text('Chat 1'), const Offset(0, -300));
    await tester.pumpAndSettle();
    expect(grid.debugAsymmetricPaintCount, greaterThan(0)); // the scroll view repainted, moving it
    expect(grid.debugSymmetricPaintCount, 0); // the tiles were not painted again
  });

  testWidgets('a category sorted by colour is in order at once, and stays so as icons load', (tester) async {
    // Kept from last time; the icons report the same colours when they load.
    iconColors['com.android.chrome/.Main'] = 0xFF2060FF; // blue
    iconColors['org.mozilla.firefox/.Main'] = 0xFFFF8000; // orange
    IconCache.instance.seedColors({for (final e in iconColors.entries) e.key: Color(e.value)});
    final store = DrawerStore()..sort = SortMode.color;
    List<String> internet() => [for (final i in store.items('internet')) i.label];

    await tester.pumpWidget(DrawerApp(store: store));
    expect(internet(), ['Firefox', 'Chrome']); // by colour before any icon has loaded
    await tester.pumpAndSettle();
    expect(iconsAsked, containsAll(iconColors.keys)); // every icon is loaded in the background
    expect(internet(), ['Firefox', 'Chrome']);
  });

  testWidgets('tapping the title opens the quick menu', (tester) async {
    final store = DrawerStore();
    await tester.pumpWidget(DrawerApp(store: store));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Communication'));
    await tester.pumpAndSettle();
    for (final item in ['Add', 'Sorting', 'Category bar', 'Hidden apps', 'Settings']) {
      expect(find.text(item), findsOneWidget);
    }
    await tester.tap(find.text('Sorting'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('By usage'));
    await tester.pumpAndSettle();
    expect(store.sort, SortMode.usage);
    expect(find.text('Hidden apps'), findsNothing); // closed

    await tester.tap(find.text('Communication'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Folder'));
    await tester.pumpAndSettle();
    expect(find.text('This folder is empty'), findsOneWidget);
  });

  testWidgets('a folder opens next to its icon, or in the middle with Center folders', (tester) async {
    final store = DrawerStore();
    await tester.pumpWidget(DrawerApp(store: store));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5)); // let the first-run message go
    await tester.pumpAndSettle();
    store.createFolder('phone', name: 'Chats', apps: ['com.whatsapp/.Main']);
    await tester.pumpAndSettle();
    final screen = tester.getSize(find.byType(Scaffold).first);
    final icon = tester.getCenter(find.text('Chats'));
    expect(icon.dx, lessThan(screen.width / 3)); // bottom left
    expect(icon.dy, greaterThan(screen.height / 2));

    Offset panel() =>
        tester.getCenter(find.descendant(of: find.byType(FolderView), matching: find.byType(Material)).first);
    await tester.tap(find.text('Chats'));
    await tester.pumpAndSettle();
    expect(panel().dx, lessThan(screen.width / 2 - 50));
    expect(panel().dy, greaterThan(screen.height / 2 + 20));
    await tester.tapAt(const Offset(780, 20)); // outside: closes
    await tester.pumpAndSettle();

    store.setCenterFolders(true);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chats'));
    await tester.pumpAndSettle();
    expect((panel().dx - screen.width / 2).abs(), lessThan(2));
  });

  testWidgets('the title bar sits right above the list and follows its height', (tester) async {
    final store = DrawerStore();
    await tester.pumpWidget(DrawerApp(store: store));
    await tester.pumpAndSettle();
    double gap() =>
        tester.getTopLeft(find.text('WhatsApp')).dy - tester.getBottomLeft(find.text('Communication')).dy;
    expect(gap(), lessThan(90)); // directly above the icon (the label is under its 52 dp icon)
    final short = tester.getTopLeft(find.text('Communication')).dy;
    expect(short, greaterThan(300));

    // More apps: the list grows and the title moves up with it; a long list pins it at the top.
    store.setApps([
      for (var i = 0; i < 80; i++)
        AppInfo(component: 'com.whatsapp$i/.Main', package: 'com.whatsapp$i', label: 'Chat $i'),
    ]);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Communication')).dy, lessThan(20));

    // Title bar above the app list off: the title stays at the top, the list still at the bottom.
    store.setApps([AppInfo(component: 'com.whatsapp/.Main', package: 'com.whatsapp', label: 'WhatsApp')]);
    store.setTitleAboveList(false);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Communication')).dy, lessThan(20));
    expect(tester.getTopLeft(find.text('WhatsApp')).dy, greaterThan(300));
    store.setTitleAboveList(true);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Communication')).dy, greaterThan(300));

    // Move icons down off: at the top either way.
    store.setApps([AppInfo(component: 'com.whatsapp/.Main', package: 'com.whatsapp', label: 'WhatsApp')]);
    store.setMoveIconsDown(false);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Communication')).dy, lessThan(20));
    expect(gap(), lessThan(90));
  });

  testWidgets('Theme: a style preset reaches Android, and dark text the labels', (tester) async {
    final store = DrawerStore();
    await tester.pumpWidget(DrawerApp(store: store));
    await tester.pumpAndSettle();
    expect(windowLooks.last, {'background': const Look().background});

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Theme'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Frosted glass'));
    await tester.pumpAndSettle();
    final frosted = Look.presets['Frosted glass']!;
    expect(store.look.matches(frosted), isTrue);
    expect(windowLooks.last, {'background': frosted.background});

    await tester.drag(find.text('Accent color'), const Offset(0, -400)); // scroll the sheet
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(store.look.darkText, isTrue);
    expect(tester.widget<Text>(find.text('WhatsApp')).style!.color, store.look.text);
  });

  testWidgets('choosing an icon pack loads the icons again from it', (tester) async {
    final store = DrawerStore();
    await tester.pumpWidget(DrawerApp(store: store));
    await tester.pumpAndSettle();
    expect(iconPacksAsked.toSet(), {null}); // the apps' own icons

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Icon pack'));
    await tester.pumpAndSettle();
    expect(find.text('System icons'), findsOneWidget);
    iconPacksAsked.clear();
    await tester.tap(find.text('Icon Pack Studio'));
    await tester.pumpAndSettle();
    expect(store.iconPack, 'ginlemon.iconpackstudio');
    expect(iconPacksAsked, isNotEmpty);
    expect(iconPacksAsked.toSet(), {'ginlemon.iconpackstudio'});
    expect(store.iconPackLabel, 'Icon Pack Studio');
    store.setIconPack(null);
  });

  testWidgets('Blur: a chosen picture of the wallpaper, blurred, goes behind the drawer', (tester) async {
    final store = DrawerStore();
    await tester.pumpWidget(DrawerApp(store: store));
    await tester.pumpAndSettle();
    Finder picture(String path) => find.byWidgetPredicate(
      (w) => w is Image && w.image is FileImage && (w.image as FileImage).file.path == path,
    );

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Theme'));
    await tester.pumpAndSettle();
    await tester.drag(find.text('Accent color'), const Offset(0, -300)); // scroll the sheet
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose'));
    await tester.pumpAndSettle();
    expect(store.look.blurImage, '/data/drawer/blur_1.png');
    expect(store.look.blur, isTrue);
    expect(picture('/data/drawer/blur_1.png'), findsOneWidget);

    // Stronger: Android blurs the kept picture again, into a new file.
    final strength = find.descendant(
      of: find.ancestor(of: find.text('Strength'), matching: find.byType(Row)).first,
      matching: find.byType(Slider),
    );
    await tester.ensureVisible(strength);
    await tester.pumpAndSettle();
    await tester.drag(strength, const Offset(60, 0));
    await tester.pumpAndSettle();
    expect(blurAmounts, isNotEmpty);
    expect(store.look.blurImage, '/data/drawer/blur_2.png');
    expect(picture('/data/drawer/blur_2.png'), findsOneWidget);

    store.setLook(store.look.copyWith(blur: false));
    await tester.pumpAndSettle();
    expect(picture('/data/drawer/blur_2.png'), findsNothing);
  });

  testWidgets('category names show in the bar only when turned on', (tester) async {
    final store = DrawerStore();
    await tester.pumpWidget(DrawerApp(store: store));
    await tester.pumpAndSettle();
    expect(find.text('Utilities'), findsNothing); // on Communication, labels off
    store.setCategoryLabels(true);
    await tester.pumpAndSettle();
    expect(find.text('Utilities'), findsOneWidget);
  });

  testWidgets('menu changes sorting and opens category editing', (tester) async {
    final store = DrawerStore();
    await tester.pumpWidget(DrawerApp(store: store));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    expect(find.text('Add category'), findsOneWidget);
    // Add folder and Add category come first, side by side.
    final sorting = tester.getTopLeft(find.text('Sorting')).dy;
    final addFolder = tester.getTopLeft(find.text('Add folder'));
    final addCategory = tester.getTopLeft(find.text('Add category'));
    expect(addFolder.dy, lessThan(sorting));
    expect(addFolder.dy, addCategory.dy);
    expect(addFolder.dx, lessThan(addCategory.dx));
    await tester.tap(find.text('Install time'));
    await tester.pumpAndSettle();
    expect(store.sort, SortMode.install);
    // Compact: the layout options are in Settings, not here.
    expect(find.text('Gesture support'), findsNothing);
    expect(find.text('Import from Smart Launcher'), findsNothing);
    // About 410 dp: under half a phone screen (it was capped at 80% before, and scrolled).
    expect(tester.getSize(find.byType(BottomSheet)).height, lessThan(420));

    await tester.tap(find.text('Edit categories'));
    await tester.pumpAndSettle();
    expect(find.text('Add category'), findsOneWidget);
    expect(find.text('Utilities'), findsOneWidget);
  });
}
