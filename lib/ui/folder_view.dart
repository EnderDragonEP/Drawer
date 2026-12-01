import 'dart:math';

import 'package:flutter/material.dart';

import '../store.dart';
import 'sheets.dart';
import 'tiles.dart';

/// Opens a folder as a panel over the grid.
Future<void> openFolder(BuildContext context, DrawerStore store, String folderId) {
  return showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close folder',
    barrierColor: Colors.black38,
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (_, _, _) => FolderView(store: store, folderId: folderId),
    transitionBuilder: (_, animation, _, child) {
      final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: ScaleTransition(scale: Tween(begin: 0.92, end: 1.0).animate(curved), child: child),
      );
    },
  );
}

class FolderView extends StatelessWidget {
  const FolderView({super.key, required this.store, required this.folderId});
  final DrawerStore store;
  final String folderId;

  @override
  Widget build(BuildContext context) {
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
        return Center(
          child: Material(
            color: const Color(0xF2202124),
            borderRadius: BorderRadius.circular(28),
            clipBehavior: Clip.antiAlias,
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
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Add apps',
                          color: Colors.white,
                          icon: const Icon(Icons.add),
                          onPressed: () => _addApps(context, folder),
                        ),
                      ],
                    ),
                    if (apps.isEmpty)
                      const Padding(
                        padding: EdgeInsets.fromLTRB(24, 16, 24, 8),
                        child: Column(
                          children: [
                            Text('This folder is empty', style: TextStyle(color: Colors.white, fontSize: 16)),
                            SizedBox(height: 6),
                            Text(
                              'Tap the "+" button to start adding icons here',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.white70),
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
