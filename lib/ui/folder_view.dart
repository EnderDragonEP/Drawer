import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../appearance.dart';
import '../store.dart';
import 'popup.dart';
import 'sheets.dart';
import 'tiles.dart';

/// Opens a folder as a panel over the grid. With [from], the folder icon's rectangle on screen,
/// the panel opens next to it, as Smart Launcher does: its position across the screen follows
/// the icon's (ConstraintLayout bias = icon centre / screen size), so it sits over the icon,
/// leans towards the edge the icon is near, and stays on screen. It grows out of the icon.
/// Without [from], or with Center folders on, it opens in the middle.
Future<void> openFolder(BuildContext context, DrawerStore store, String folderId, {Rect? from}) {
  final screen = MediaQuery.sizeOf(context);
  final at = from == null || store.centerFolders
      ? Alignment.center
      : Alignment(
          (from.center.dx / screen.width * 2 - 1).clamp(-1.0, 1.0),
          (from.center.dy / screen.height * 2 - 1).clamp(-1.0, 1.0),
        );
  return showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close folder',
    barrierColor: Colors.black38,
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (_, _, _) => FolderView(store: store, folderId: folderId, alignment: at),
    transitionBuilder: (_, animation, _, child) {
      final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        // The page fills the screen, so this point is the icon's centre.
        child: ScaleTransition(
          alignment: at,
          scale: Tween(begin: from == null ? 0.92 : 0.5, end: 1.0).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class FolderView extends StatelessWidget {
  const FolderView({
    super.key,
    required this.store,
    required this.folderId,
    this.alignment = Alignment.center,
  });
  final DrawerStore store;

  /// Where the panel sits on screen (see [openFolder]).
  final Alignment alignment;
  final String folderId;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final screen = MediaQuery.sizeOf(context);
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final folder = store.folders[folderId];
        if (folder == null) {
          // Ungrouped from its menu while open.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) Navigator.of(context).maybePop();
          });
          return const SizedBox.shrink();
        }
        final apps = store.folderApps(folder);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Align(
              alignment: alignment,
              // A floating glass card (iOS 26): it refracts the icons and wallpaper behind it.
              child: MenuGlass(
                radius: 34,
                child: Material(
                  type: MaterialType.transparency,
                  child: SizedBox(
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
                                        title: 'Folder name',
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
                                tooltip: 'Add apps',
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
                                    'This folder is empty',
                                    style: TextStyle(color: palette.text, fontSize: 16),
                                  ),
                                  SizedBox(height: 6),
                                  Text(
                                    'Tap the "+" button to start adding icons here',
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
                                tileBuilder: (context, i, width) => ItemTile(
                                  store: store,
                                  item: AppItem(apps[i]),
                                  width: width,
                                  categoryId: folder.category,
                                  folderId: folder.id,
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
        );
      },
    );
  }

  Future<void> _addApps(BuildContext context, Folder folder) async {
    final picked = await pickApps(
      context,
      store,
      title: 'Add to ${folder.title}',
      exclude: folder.apps.toSet(),
    );
    for (final c in picked) {
      store.addToFolder(folder.id, c);
    }
  }
}
