import 'package:drawer/ui/folder_glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

void main() {
  /// A page 400 by 600 (the test's screen is no taller) with a picture of 100 by 200 behind
  /// it, which fills it as the wallpaper's does: one of its pixels is four of the page's
  /// points, and 100 points of it are cut off above the page and below. And a folder's glass
  /// of 50 by 50 in a list that scrolls, 100 from the left and 300 down it.
  Future<ScrollController> page(
    WidgetTester tester, {
    required LiquidGlassSettings settings,
    bool picture = true,
  }) async {
    final copy = BackdropPicture();
    addTearDown(copy.dispose);
    if (picture) copy.image = (await tester.runAsync(() => createTestImage(width: 100, height: 200)))!;
    final backdrop = GlobalKey();
    final list = ScrollController();
    addTearDown(list.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 400,
            height: 800,
            child: FolderGlassScope(
              picture: copy,
              dim: 0,
              backdrop: backdrop,
              motion: const AlwaysStoppedAnimation(0),
              child: Stack(
                key: backdrop,
                children: [
                  SingleChildScrollView(
                    controller: list,
                    child: SizedBox(
                      height: 2000,
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 100, top: 300),
                          child: SizedBox.square(
                            dimension: 50,
                            child: Builder(
                              builder: (context) => FolderGlass(
                                scope: FolderGlassScope.maybeOf(context)!,
                                radius: 15,
                                settings: settings,
                                dark: true,
                                child: const SizedBox.expand(),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return list;
  }

  final glass = find.byWidgetPredicate((w) => w.runtimeType.toString() == '_FolderGlass');

  testWidgets('draws the part of the picture that is behind it, and follows it as the list scrolls', (
    tester,
  ) async {
    final list = await page(tester, settings: LiquidGlassSettings.ios27Dark);
    const where = Rect.fromLTWH(0, 0, 50, 50);
    // Within its shape: the picture there, the glass's own colour over it, and then its rim.
    expect(
      glass,
      paints
        ..clipPath()
        ..drawImageRect(source: const Rect.fromLTWH(25, 100, 12.5, 12.5), destination: where)
        ..rect(rect: where, color: LiquidGlassSettings.ios27Dark.glassColor)
        ..path(style: PaintingStyle.stroke, strokeWidth: 1),
    );
    // Scrolled up by 200, it is over another part of the picture: drawn anew, from there.
    list.jumpTo(200);
    await tester.pump();
    expect(glass, paints..drawImageRect(source: const Rect.fromLTWH(25, 50, 12.5, 12.5), destination: where));
  });

  testWidgets('reads nothing back: no layer of its own but the one it is drawn in', (tester) async {
    await page(tester, settings: LiquidGlassSettings.ios27Dark);
    expect(find.byType(BackdropFilter), findsNothing);
    final layers = <Type>{};
    void walk(Layer layer) {
      layers.add(layer.runtimeType);
      if (layer is ContainerLayer) {
        for (Layer? child = layer.firstChild; child != null; child = child.nextSibling) {
          walk(child);
        }
      }
    }

    walk(tester.binding.renderViews.first.debugLayer!);
    expect(layers, isNot(contains(BackdropFilterLayer)));
  });

  testWidgets('glass that blurs nothing, or has no picture behind it, is its colour and its rim', (
    tester,
  ) async {
    const where = Rect.fromLTWH(0, 0, 50, 50);
    // As the app's glass straight over the real wallpaper: no blur, no frost.
    final bare = LiquidGlassSettings.ios27Dark.copyWith(blur: 0, frost: 0);
    await page(tester, settings: bare);
    expect(glass, isNot(paints..drawImageRect()));
    expect(
      glass,
      paints
        ..clipPath()
        ..rect(rect: where, color: bare.glassColor)
        ..path(style: PaintingStyle.stroke),
    );
    await page(tester, settings: LiquidGlassSettings.ios27Dark, picture: false);
    expect(glass, isNot(paints..drawImageRect()));
  });
}
