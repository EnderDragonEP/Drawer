import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../l10n/labels.dart';
import '../appearance.dart';
import '../native.dart' show AppInfo;
import '../store.dart';
import 'glass.dart';
import 'moving.dart';
import 'popup.dart';
import 'sheets.dart';
import 'tiles.dart';

/// Opens a folder as a panel over the grid. With [from], the folder icon's rectangle on screen,
/// the panel opens next to it: its position across the screen follows the icon's (the icon's
/// centre over the screen's size), so it sits over the icon, leans towards the edge the icon
/// is near, and stays on screen. It grows out of the icon.
/// Without [from] (a folder just made from the menu) it opens in the middle.
Future<void> openFolder(BuildContext context, DrawerStore store, String folderId, {Rect? from}) {
  final screen = MediaQuery.sizeOf(context);
  final at = from == null
      ? Alignment.center
      : Alignment(
          (from.center.dx / screen.width * 2 - 1).clamp(-1.0, 1.0),
          (from.center.dy / screen.height * 2 - 1).clamp(-1.0, 1.0),
        );
  late final FolderRoute route;
  route = FolderRoute(
    barrierLabel: tr.closeFolder,
    barrierColor: Palette.of(context).dimBehindGlass(regular: Colors.black38),
    pageBuilder: (_, _, _) => OnGlass(
      child: FolderView(store: store, folderId: folderId, route: route, alignment: at),
    ),
    // The page fills the screen, so [at] is the icon's centre.
    transitionBuilder: (_, animation, _, child) =>
        growGlass(animation, alignment: at, from: from == null ? 0.92 : 0.5, child: child),
  );
  return Navigator.of(context, rootNavigator: true).push(route);
}

/// An open folder. An app dragged out of its panel closes it with the finger still down, so
/// that the app can be dropped on what is behind: the page, a category in the bar, another
/// folder.
///
/// Taking the route off the navigator then would cancel every pointer that is down, and the
/// drag with it. So until the drag ends, the folder only looks closed: it plays its closing
/// animation, and its panel lets touches and drops through to the page.
///
/// Its barrier lets them through as soon as an app is picked up: a drag finds what is under
/// the finger before it tells where the finger is, so the page has to be there to be found
/// on the very move that leaves the panel, for an app let go of right there. The panel is
/// over the barrier, so while the finger is on it, the folder's own apps take the drop.
class FolderRoute extends RawDialogRoute<void> {
  FolderRoute({
    required super.pageBuilder,
    required super.transitionBuilder,
    required super.barrierLabel,
    required super.barrierColor,
  }) : super(barrierDismissible: true, transitionDuration: const Duration(milliseconds: 180));

  /// On the folder's glass panel (see [FolderView]): out of it, a dragged app leaves.
  final panel = GlobalKey();

  /// Whether one of the folder's apps is being dragged.
  bool _dragging = false;

  /// The closing animation, once an app has been dragged out of the panel.
  TickerFuture? _closing;

  bool get _aside => _closing != null;

  /// An app in the folder has been picked up.
  void dragStarted() {
    if (_dragging || !isActive) return;
    _dragging = true;
    // The barrier is built again for it (see buildModalBarrier).
    changedInternalState();
  }

  /// An app in the folder is dragged, the finger at [position] on the screen. Out of the
  /// panel, the folder closes.
  void dragged(Offset position) {
    if (_aside || !isCurrent) return;
    final box = panel.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final rect = MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size);
    if (rect.contains(position)) return;
    _closing = controller!.reverse();
    // The room the folder's apps made for it goes with the folder.
    IconMotion.closeRoom();
    changedInternalState();
  }

  /// The drag of an app in the folder has ended. If the folder closed for it, the route goes
  /// now, once it is out of sight; else the barrier takes touches again.
  void dragEnded() {
    _dragging = false;
    final closing = _closing;
    if (closing == null) {
      if (isActive) changedInternalState();
      return;
    }
    closing.whenCompleteOrCancel(() {
      if (isActive) navigator?.removeRoute(this);
    });
  }

  @override
  Widget buildModalBarrier() =>
      IgnorePointer(ignoring: _dragging || _aside, child: super.buildModalBarrier());

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => IgnorePointer(
    // Even once closed: a route at rest takes touches again, though nothing of it shows.
    ignoring: _aside,
    child: super.buildTransitions(context, animation, secondaryAnimation, child),
  );
}

class FolderView extends StatelessWidget {
  const FolderView({
    super.key,
    required this.store,
    required this.folderId,
    required this.route,
    this.alignment = Alignment.center,
  });
  final DrawerStore store;

  /// Where the panel sits on screen (see [openFolder]).
  final Alignment alignment;
  final String folderId;

  /// The route the folder is open in, which its apps tell when they are dragged.
  final FolderRoute route;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final screen = MediaQuery.sizeOf(context);
    return ListenableBuilder(
      listenable: Listenable.merge([store, IconMotion.room]),
      builder: (context, _) {
        final folder = store.folders[folderId];
        if (folder == null) {
          // Ungrouped from its menu while open.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) Navigator.of(context).maybePop();
          });
          return const SizedBox.shrink();
        }
        final grid = 'folder:${folder.id}';
        // With the app in hand where the others made room for it, if they did.
        final apps = IconMotion.arranged<AppInfo>(
          store.folderApps(folder),
          grid,
          (a) => a.component,
          (_) => null,
        );
        // Where they did, for the app in hand ([p]).
        int? gapFor(DragPayload p) {
          final room = IconMotion.room.value;
          return room != null && room.grid == grid && room.key == p.key ? room.index : null;
        }

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Align(
              alignment: alignment,
              // A floating glass card (iOS 26): it refracts the icons and wallpaper behind it.
              child: MenuGlass(
                key: route.panel,
                radius: 34,
                child: Material(
                  type: MaterialType.transparency,
                  // Let go of anywhere on the panel, an app goes where the others made room.
                  child: DragTarget<DragPayload>(
                    onWillAcceptWithDetails: (d) => gapFor(d.data) != null,
                    onAcceptWithDetails: (d) {
                      final gap = gapFor(d.data);
                      if (gap != null) store.placeInFolder(folder.id, d.data.key, gap);
                    },
                    builder: (context, _, _) => SizedBox(
                      width: min(screen.width - 32, 420),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(8, 12, 8, 8),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // The name in the middle (tap to rename), the add button top right.
                            Row(
                              children: [
                                const SizedBox(width: 48),
                                Expanded(
                                  child: Center(
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(12),
                                      onTap: () async {
                                        final name = await textPrompt(
                                          context,
                                          title: tr.folderName,
                                          initial: folder.name,
                                        );
                                        if (name != null) store.renameFolder(folder.id, name);
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                        child: Text(
                                          folder.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: palette.text,
                                            fontSize: 20,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                // Plain, not a glass button: no glass inside glass.
                                IconButton(
                                  tooltip: tr.addApps,
                                  color: palette.accent,
                                  icon: const Icon(CupertinoIcons.plus),
                                  onPressed: () => _addApps(context, folder),
                                ),
                              ],
                            ),
                            if (apps.isEmpty)
                              Padding(
                                padding: EdgeInsets.fromLTRB(24, 16, 24, 8),
                                child: Column(
                                  children: [
                                    Text(
                                      tr.emptyFolderTitle,
                                      style: TextStyle(color: palette.text, fontSize: 16),
                                    ),
                                    SizedBox(height: 6),
                                    Text(
                                      tr.emptyFolderBody,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(color: palette.dim),
                                    ),
                                  ],
                                ),
                              ),
                            if (apps.isNotEmpty)
                              ConstrainedBox(
                                constraints: BoxConstraints(maxHeight: screen.height * 0.55),
                                child: ItemGrid(
                                  columns: 4,
                                  fill: false,
                                  padding: const EdgeInsets.all(4),
                                  count: apps.length,
                                  keys: [for (final a in apps) a.component],
                                  tileBuilder: (context, i, width) => ItemTile(
                                    store: store,
                                    item: AppItem(apps[i]),
                                    width: width,
                                    categoryId: folder.category,
                                    folderId: folder.id,
                                    folderRoute: route,
                                    index: i,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _addApps(BuildContext context, Folder folder) async {
    final picked = await pickApps(
      context,
      store,
      title: tr.addToFolderNamed(folder.title),
      exclude: folder.apps.toSet(),
    );
    for (final c in picked) {
      store.addToFolder(folder.id, c);
    }
  }
}
