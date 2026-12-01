import 'dart:async';
import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../appearance.dart';
import '../categories.dart';
import '../native.dart';
import '../smart_launcher.dart';
import '../store.dart';
import 'folder_view.dart';
import 'glass.dart';
import 'popup.dart';
import 'settings_page.dart';
import 'tiles.dart';

/// A context that outlives the tile, popup or sheet a flow started from.
BuildContext _stable(BuildContext context) => Navigator.of(context).context;

/// What a toast is about: its icon says so.
enum ToastType { neutral, success, warning, error }

/// The toast on screen, if any: a new one takes its place.
OverlayEntry? _toast;

/// A short message on a glass capsule. It shows at the top, clear of the category bar, the
/// sheets and the thumb, over whatever is open, and goes by itself.
void toast(BuildContext context, String message, {ToastType type = ToastType.neutral}) {
  final overlay = Navigator.maybeOf(context)?.overlay;
  if (overlay == null || !overlay.mounted) return;
  if (_toast?.mounted ?? false) _toast!.remove();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _Toast(
      message: message,
      type: type,
      onDone: () {
        if (entry.mounted) entry.remove();
        if (_toast == entry) _toast = null;
      },
    ),
  );
  _toast = entry;
  overlay.insert(entry);
}

class _Toast extends StatefulWidget {
  const _Toast({required this.message, required this.type, required this.onDone});
  final String message;
  final ToastType type;
  final VoidCallback onDone;

  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> with SingleTickerProviderStateMixin {
  /// It fades in, stays (a timer: nothing is drawn again meanwhile), and fades out.
  late final _shown = AnimationController(vsync: this, duration: const Duration(milliseconds: 250))
    ..forward();
  late final _stay = Timer(
    const Duration(milliseconds: 2900),
    () => _shown.reverse().whenComplete(widget.onDone),
  );

  @override
  void initState() {
    super.initState();
    _stay; // starts it
  }

  @override
  void dispose() {
    _stay.cancel();
    _shown.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (widget.type) {
      ToastType.neutral => (CupertinoIcons.info_circle_fill, null),
      ToastType.success => (CupertinoIcons.checkmark_circle_fill, CupertinoColors.systemGreen),
      ToastType.warning => (CupertinoIcons.exclamationmark_triangle_fill, CupertinoColors.systemOrange),
      ToastType.error => (CupertinoIcons.xmark_circle_fill, CupertinoColors.systemRed),
    };
    return IgnorePointer(
      child: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: OnGlass(
              child: GlassAppear(
                animation: _shown,
                alignment: Alignment.topCenter,
                from: 0.9,
                child: Glass(
                  radius: 24,
                  thick: true,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Builder(
                    builder: (context) {
                      final palette = Palette.of(context);
                      return Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: 22, color: color ?? palette.dim),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              widget.message,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                                color: palette.text,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The dim behind a glass sheet: the sheet's own (lighter in light appearance), deeper as the
/// glass gets clear (see [Palette.dimBehindGlass]).
Color sheetBarrier(BuildContext context) {
  final palette = Palette.of(context);
  return palette.dimBehindGlass(regular: Color(palette.dark ? 0x6D000000 : 0x2B000000));
}

/// Opens a glass sheet from the bottom, as tall as what is in it. Its rows sit straight on its
/// glass ([sheetSection]), and its buttons are plain wells, not glass of their own (no glass
/// on glass), as in iOS's sheets.
Future<T?> _sheet<T>(
  BuildContext context,
  List<Widget> Function(BuildContext sheet) children, {
  String? title,
}) => showGlassSheet<T>(context, (sheet) => SheetBody(title: title, children: children(sheet)));

/// Opens a glass sheet from the bottom: a floating panel of thick glass, with a grabber, that
/// slides up over the page and is dragged or tapped away. [tall] sheets take most of the
/// screen (a list to pick from); others are as tall as what [builder] makes.
Future<T?> showGlassSheet<T>(BuildContext context, WidgetBuilder builder, {bool tall = false}) {
  return showModalBottomSheet<T>(
    context: _stable(context),
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    barrierColor: sheetBarrier(context),
    builder: (_) => OnGlass(
      child: _SheetPanel(
        tall: tall,
        child: Builder(builder: builder),
      ),
    ),
  );
}

class _SheetPanel extends StatelessWidget {
  const _SheetPanel({required this.tall, required this.child});
  final bool tall;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // Clear of the navigation bar, or of the keyboard when it is up.
    final below = 8.0 + max(media.padding.bottom, media.viewInsets.bottom);
    return Padding(
      padding: EdgeInsets.fromLTRB(8, 0, 8, below),
      child: Glass(
        radius: 34,
        thick: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 5,
              margin: const EdgeInsets.only(top: 6),
              decoration: BoxDecoration(
                color: Palette.of(context).text.withValues(alpha: 0.22),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            if (tall) SizedBox(height: media.size.height * 0.86 - below, child: child) else child,
          ],
        ),
      ),
    );
  }
}

/// What is in a sheet: an optional title, then [children], scrolling when they do not fit.
class SheetBody extends StatelessWidget {
  const SheetBody({super.key, this.title, required this.children});
  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Material(
      type: MaterialType.transparency,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: media.size.height * 0.85),
        child: ListView(
          shrinkWrap: true,
          padding: EdgeInsets.fromLTRB(16, title == null ? 10 : 14, 16, 4),
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Text(
                  title!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: Palette.of(context).text,
                  ),
                ),
              ),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// A row of a list, as iOS's: an icon, a title (with a line under it), and something at the
/// end. In the colours of where it is: on see-through glass, those the wallpaper needs.
class ListRow extends StatelessWidget {
  const ListRow({super.key, this.leading, required this.title, this.subtitle, this.trailing, this.onTap});
  final Widget? leading;
  final Widget title;
  final Widget? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// At the end of a row that opens something.
  static const chevron = Icon(CupertinoIcons.chevron_forward, size: 16);

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 50),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              if (leading != null) ...[
                SizedBox(
                  width: 28,
                  child: IconTheme.merge(
                    data: IconThemeData(size: 24, color: palette.accent),
                    child: leading!,
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DefaultTextStyle.merge(
                      style: TextStyle(fontSize: 17, color: palette.text),
                      child: title,
                    ),
                    if (subtitle != null)
                      DefaultTextStyle.merge(
                        style: TextStyle(fontSize: 13, height: 1.25, color: palette.dim),
                        child: subtitle!,
                      ),
                  ],
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 8),
                IconTheme.merge(
                  data: IconThemeData(color: palette.dim),
                  child: DefaultTextStyle.merge(
                    style: TextStyle(fontSize: 17, color: palette.dim),
                    child: trailing!,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A group of rows in a glass sheet: straight on the sheet's glass, with hairlines between
/// them, as iOS 26's sheets and menus, rather than on a solid card ([section]), which hid the
/// glass behind an opaque white or black panel.
Widget sheetSection(List<Widget> children, {String? header, String? footer}) =>
    _Section(header: header, footer: footer, children: children);

class _Section extends StatelessWidget {
  const _Section({required this.children, this.header, this.footer, this.card = false});
  final List<Widget> children;
  final String? header;
  final String? footer;

  /// On a solid card (a Settings page), rather than straight on glass (a sheet).
  final bool card;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    final note = TextStyle(fontSize: 13, color: palette.dim);
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      final row = children[i];
      rows.add(row);
      if (i < children.length - 1) {
        // Under the text, past the icon, as in iOS's lists.
        final indent = row is ListRow && row.leading != null ? 56.0 : 16.0;
        rows.add(
          Padding(
            padding: EdgeInsets.only(left: indent),
            child: Container(height: 0.5, color: palette.text.withValues(alpha: 0.14)),
          ),
        );
      }
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (header != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Text(header!.toUpperCase(), style: note),
            ),
          // The rows' press highlight keeps to the rounded corners.
          ClipRRect(
            borderRadius: BorderRadius.circular(card ? 26 : 22),
            child: ColoredBox(
              // iOS's grouped list card.
              color: !card
                  ? Colors.transparent
                  : palette.dark
                  ? const Color(0xFF1C1C1E)
                  : const Color(0xFFFFFFFF),
              child: Material(
                type: MaterialType.transparency,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: rows,
                ),
              ),
            ),
          ),
          if (footer != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
              child: Text(footer!, style: note),
            ),
        ],
      ),
    );
  }
}

/// A group of rows on a card, as iOS's inset grouped lists, for the solid Settings pages.
Widget section(List<Widget> children, {String? header, String? footer}) =>
    _Section(header: header, footer: footer, card: true, children: children);

/// A row of a sheet's list that closes the sheet, then runs [action].
Widget _action(
  BuildContext sheet,
  IconData icon,
  String label,
  VoidCallback action, {
  bool destructive = false,
  Widget? trailing,
}) {
  final color = destructive ? CupertinoColors.systemRed : Palette.of(sheet).accent;
  return ListRow(
    leading: Icon(icon, color: color),
    title: Text(label, style: destructive ? const TextStyle(color: CupertinoColors.systemRed) : null),
    trailing: trailing,
    onTap: () {
      Navigator.pop(sheet);
      action();
    },
  );
}

// ---- Small dialogs -------------------------------------------------------------------------

/// A button of a dialog: [primary] is the one to press (filled with the accent colour),
/// [destructive] one that removes something (red).
class DialogAction {
  const DialogAction({
    required this.label,
    required this.onPressed,
    this.primary = false,
    this.destructive = false,
  });
  final String label;
  final VoidCallback onPressed;
  final bool primary;
  final bool destructive;
}

/// Shows a glass dialog in the middle of the screen, as iOS's alerts: a title, a message or
/// [content], and capsule buttons. With [dismissible], a tap outside closes it.
Future<T?> showGlassDialog<T>(
  BuildContext context, {
  required String title,
  String? message,
  Widget? content,
  required List<DialogAction> actions,
  bool dismissible = false,
}) {
  return showGeneralDialog<T>(
    context: _stable(context),
    barrierDismissible: dismissible,
    barrierLabel: 'Close',
    barrierColor: sheetBarrier(context),
    transitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (_, _, _) => OnGlass(
      child: DialogPanel(title: title, message: message, content: content, actions: actions),
    ),
    transitionBuilder: (_, animation, _, child) =>
        growGlass(animation, alignment: Alignment.center, from: 0.92, child: child),
  );
}

/// A dialog's panel (see [showGlassDialog]).
class DialogPanel extends StatelessWidget {
  const DialogPanel({super.key, required this.title, this.message, this.content, required this.actions});
  final String title;
  final String? message;
  final Widget? content;
  final List<DialogAction> actions;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    Widget button(DialogAction a) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: a.onPressed,
      child: Container(
        height: 46,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: a.primary ? palette.accent : palette.text.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(23),
        ),
        child: Text(
          a.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 17,
            fontWeight: a.primary ? FontWeight.w600 : FontWeight.w400,
            color: a.primary
                ? CupertinoColors.white
                : a.destructive
                ? CupertinoColors.systemRed
                : palette.text,
          ),
        ),
      ),
    );
    return AnimatedPadding(
      // Above the keyboard, when the dialog has a field.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      duration: const Duration(milliseconds: 150),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Glass(
              radius: 30,
              thick: true,
              child: Material(
                type: MaterialType.transparency,
                textStyle: TextStyle(fontSize: 14, color: palette.text),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 22, 18, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: palette.text),
                      ),
                      if (message != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          message!,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 14, color: palette.dim),
                        ),
                      ],
                      ?content,
                      const SizedBox(height: 18),
                      // Two side by side, as iOS's; more, one under the other.
                      if (actions.length == 2)
                        Row(
                          children: [
                            Expanded(child: button(actions[0])),
                            const SizedBox(width: 10),
                            Expanded(child: button(actions[1])),
                          ],
                        )
                      else
                        for (final (i, a) in actions.indexed)
                          Padding(
                            padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                            child: button(a),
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
  }
}

/// A search field: a magnifier, the text, and a button to clear it. On the wallpaper it is a
/// glass capsule ([glass]); on glass (a sheet), a plain well, as there is no glass on glass.
class SearchField extends StatelessWidget {
  const SearchField({
    super.key,
    required this.controller,
    required this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
    this.glass = true,
  });
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;
  final bool glass;

  @override
  Widget build(BuildContext context) {
    final ink = glass ? Palette.onGlass(context) : Palette.of(context);
    final field = Row(
      children: [
        Icon(CupertinoIcons.search, size: 20, color: ink.dim),
        const SizedBox(width: 8),
        Expanded(
          child: TextField(
            controller: controller,
            autofocus: autofocus,
            textInputAction: TextInputAction.search,
            cursorColor: ink.accent,
            style: TextStyle(fontSize: 17, color: ink.text),
            decoration: InputDecoration.collapsed(
              hintText: 'Search apps',
              hintStyle: TextStyle(fontSize: 17, color: ink.dim),
            ),
            onChanged: onChanged,
            onSubmitted: onSubmitted,
          ),
        ),
        if (controller.text.isNotEmpty)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              controller.clear();
              onChanged('');
            },
            child: Semantics(
              button: true,
              label: 'Clear',
              child: Icon(CupertinoIcons.clear_circled_solid, size: 20, color: ink.dim),
            ),
          ),
      ],
    );
    if (glass) {
      return Glass(radius: 22, height: 44, padding: const EdgeInsets.symmetric(horizontal: 12), child: field);
    }
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: ink.text.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: field,
    );
  }
}

/// Shows the report of Drawer's last crash (its stack trace), to copy and send on.
Future<void> showLastCrash(BuildContext context, String report) {
  final root = _stable(context);
  final lines = report.split('\n');
  final shown = lines.take(14).join('\n') + (lines.length > 14 ? '\n…' : '');
  return showGlassDialog<void>(
    root,
    title: 'Drawer stopped last time',
    content: ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(root).height * 0.45),
      child: SingleChildScrollView(
        child: Text(shown, style: const TextStyle(fontSize: 11, fontFamily: 'monospace')),
      ),
    ),
    actions: [
      DialogAction(label: 'OK', onPressed: () => Navigator.pop(root)),
      DialogAction(
        label: 'Copy',
        primary: true,
        onPressed: () {
          Clipboard.setData(ClipboardData(text: report));
          Navigator.pop(root);
          toast(root, 'Copied the crash report', type: ToastType.success);
        },
      ),
    ],
  );
}

Future<String?> textPrompt(BuildContext context, {required String title, String initial = ''}) {
  final root = _stable(context);
  final controller = TextEditingController(text: initial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
  return showGlassDialog<String>(
    root,
    title: title,
    dismissible: true,
    content: Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Builder(
        builder: (context) {
          final palette = Palette.of(context);
          return TextField(
            controller: controller,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            cursorColor: palette.accent,
            style: TextStyle(fontSize: 17, color: palette.text),
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: palette.text.withValues(alpha: 0.08),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
            onSubmitted: (v) => Navigator.pop(root, v),
          );
        },
      ),
    ),
    actions: [
      DialogAction(label: 'Cancel', onPressed: () => Navigator.pop(root)),
      DialogAction(label: 'OK', primary: true, onPressed: () => Navigator.pop(root, controller.text)),
    ],
  );
}

Future<bool> confirm(
  BuildContext context,
  String title, {
  String? body,
  String yes = 'Yes',
  String no = 'No',
  bool destructive = false,
}) async {
  final root = _stable(context);
  final ok = await showGlassDialog<bool>(
    root,
    title: title,
    message: body,
    dismissible: true,
    actions: [
      DialogAction(label: no, onPressed: () => Navigator.pop(root, false)),
      DialogAction(
        label: yes,
        primary: !destructive,
        destructive: destructive,
        onPressed: () => Navigator.pop(root, true),
      ),
    ],
  );
  return ok ?? false;
}

/// A message with an OK button.
Future<void> inform(BuildContext context, String title, String message) {
  final root = _stable(context);
  return showGlassDialog<void>(
    root,
    title: title,
    content: ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(root).height * 0.5),
      child: SingleChildScrollView(child: Text(message, textAlign: TextAlign.center)),
    ),
    actions: [DialogAction(label: 'OK', primary: true, onPressed: () => Navigator.pop(root))],
  );
}

/// Dragging icons into place only makes sense in custom order: offer to switch to it.
Future<bool> confirmCustomOrder(BuildContext context, DrawerStore store) async {
  if (store.sort == SortMode.custom) return true;
  final ok = await confirm(
    context,
    'Do you want to use a custom order for your icons?',
    body: 'Sorting changes from "${store.sort.label}" to "Custom": icons stay where you drag them.',
  );
  if (ok) store.useCustomOrder();
  return ok;
}

Future<String?> pickCategory(
  BuildContext context,
  DrawerStore store, {
  String? exclude,
  String title = 'Move to',
}) {
  return _sheet<String>(
    context,
    title: title,
    (sheet) => [
      sheetSection([
        for (final c in store.categories)
          if (c.id != exclude)
            ListRow(
              leading: Icon(categoryIcon(c.icon), color: Palette.of(sheet).accent),
              title: Text(c.label),
              trailing: Text('${store.countIn(c.id)}', style: TextStyle(color: Palette.of(sheet).dim)),
              onTap: () => Navigator.pop(sheet, c.id),
            ),
      ]),
    ],
  );
}

/// Lets the user tick apps; returns their components.
Future<List<String>> pickApps(
  BuildContext context,
  DrawerStore store, {
  required String title,
  Set<String> exclude = const {},
}) async {
  final picked = await showGlassSheet<List<String>>(
    context,
    (_) => _AppPicker(store: store, title: title, exclude: exclude),
    tall: true,
  );
  return picked ?? const [];
}

/// Ticks apps from a list, under a search bar. Ticked apps stay ticked while the list is
/// searched.
class _AppPicker extends StatefulWidget {
  const _AppPicker({required this.store, required this.title, required this.exclude});
  final DrawerStore store;
  final String title;
  final Set<String> exclude;

  @override
  State<_AppPicker> createState() => _AppPickerState();
}

class _AppPickerState extends State<_AppPicker> {
  late final _apps = [
    for (final a in widget.store.visibleApps)
      if (!widget.exclude.contains(a.component)) a,
  ];
  final _picked = <String>{};
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final palette = Palette.of(context);
    final shown = _query.text.trim().isEmpty ? _apps : store.search(_query.text, among: _apps);
    return Material(
      type: MaterialType.transparency,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
        child: Column(
          children: [
            // As iOS's sheets: Cancel, the title, and the action that keeps the choice.
            Row(
              children: [
                CupertinoButton(
                  padding: EdgeInsets.zero,
                  onPressed: () => Navigator.pop(context),
                  child: Text('Cancel', style: TextStyle(color: palette.accent)),
                ),
                Expanded(
                  child: Text(
                    widget.title,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: palette.text),
                  ),
                ),
                CupertinoButton(
                  padding: EdgeInsets.zero,
                  onPressed: () => Navigator.pop(context, _picked.toList()),
                  child: Text(
                    'Add ${_picked.length}',
                    style: TextStyle(color: palette.accent, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // A plain field: the sheet is glass already.
            SearchField(controller: _query, glass: false, onChanged: (_) => setState(() {})),
            const SizedBox(height: 12),
            Expanded(
              child: shown.isEmpty
                  ? Center(
                      child: Text('No apps found', style: TextStyle(color: palette.dim)),
                    )
                  : ListView.builder(
                      padding: EdgeInsets.only(bottom: 16 + MediaQuery.paddingOf(context).bottom),
                      itemCount: shown.length,
                      itemBuilder: (_, i) {
                        final a = shown[i];
                        final on = _picked.contains(a.component);
                        return _AppChoice(
                          app: a,
                          subtitle: store.category(store.categoryOf(a.component) ?? '')?.label ?? '',
                          picked: on,
                          onTap: () =>
                              setState(() => on ? _picked.remove(a.component) : _picked.add(a.component)),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// An app in the picker: its icon, name and category, and a tick circle as iOS's.
class _AppChoice extends StatelessWidget {
  const _AppChoice({required this.app, required this.subtitle, required this.picked, required this.onTap});
  final AppInfo app;
  final String subtitle;
  final bool picked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Semantics(
      checked: picked,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Row(
            children: [
              AppIcon(app.component, size: 40),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      app.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16, color: palette.text),
                    ),
                    Text(subtitle, maxLines: 1, style: TextStyle(fontSize: 13, color: palette.dim)),
                  ],
                ),
              ),
              Icon(
                picked ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle,
                color: picked ? palette.accent : palette.dim,
                size: 26,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<String?> pickIcon(BuildContext context) {
  return _sheet<String>(
    context,
    title: 'Icon',
    (sheet) => [
      Wrap(
        alignment: WrapAlignment.center,
        children: [
          for (final e in categoryIcons.entries)
            IconButton(
              iconSize: 28,
              padding: const EdgeInsets.all(12),
              color: Palette.of(sheet).text,
              icon: Icon(e.value),
              onPressed: () => Navigator.pop(sheet, e.key),
            ),
        ],
      ),
    ],
  );
}

// ---- Item menus (long press) ---------------------------------------------------------------

/// An app's long press menu: a small glass popup next to its icon ([anchor]), as in Smart
/// Launcher (and as iOS's context menus).
Future<void> showAppMenu(
  BuildContext context,
  DrawerStore store,
  AppInfo app, {
  required Rect anchor,
  MenuHold? hold,
}) {
  final root = _stable(context);
  final folder = store.folderOf(app.component);
  final category = store.category(store.categoryOf(app.component) ?? '');
  return showPopup(
    root,
    anchor: anchor,
    hold: hold,
    children: (popup) => [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
        child: Row(
          children: [
            AppIcon(app.component, size: 36, paused: app.paused),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    app.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Palette.of(popup).text,
                    ),
                  ),
                  _AppVersion(app),
                ],
              ),
            ),
            // App details is a button in the popup's header.
            IconButton(
              tooltip: 'App info',
              visualDensity: VisualDensity.compact,
              color: Palette.of(popup).accent,
              icon: const Icon(CupertinoIcons.info_circle, size: 24),
              onPressed: () {
                Navigator.pop(popup);
                Native.appInfo(app.component);
              },
            ),
          ],
        ),
      ),
      popupGap(popup),
      if (folder == null)
        popupItem(
          popup,
          CupertinoIcons.folder_badge_plus,
          'Add to folder',
          () => _addToFolder(root, store, app),
        )
      else
        popupItem(
          popup,
          CupertinoIcons.folder_badge_minus,
          'Remove from folder',
          () => store.removeFromFolder(app.component),
        ),
      popupItem(popup, CupertinoIcons.arrow_right_square, 'Move to category', () async {
        final id = await pickCategory(root, store, exclude: category?.id);
        if (id != null) store.moveToCategory(app.component, id);
      }),
      popupItem(popup, CupertinoIcons.eye_slash, 'Hide', () {
        store.hide(app.component);
        toast(root, '${app.label} is hidden. Menu › Hidden apps brings it back.');
      }),
      // Uninstall last, apart.
      if (!app.system) ...[
        popupGap(popup),
        popupItem(
          popup,
          CupertinoIcons.trash,
          'Uninstall',
          () => Native.uninstall(app.component),
          destructive: true,
        ),
      ],
    ],
  );
}

Future<void> _addToFolder(BuildContext root, DrawerStore store, AppInfo app) async {
  final categoryId = store.categoryOf(app.component)!;
  final existing = [
    for (final f in store.folders.values)
      if (f.category == categoryId) f,
  ];
  final choice = existing.isEmpty
      ? ''
      : await _sheet<String>(
          root,
          title: 'Add to folder',
          (sheet) => [
            sheetSection([
              ListRow(
                leading: Icon(CupertinoIcons.folder_badge_plus, color: Palette.of(sheet).accent),
                title: const Text('New folder'),
                onTap: () => Navigator.pop(sheet, ''),
              ),
              for (final f in existing)
                ListRow(
                  leading: FolderIcon(store.folderApps(f), size: 36),
                  title: Text(f.title),
                  onTap: () => Navigator.pop(sheet, f.id),
                ),
            ]),
          ],
        );
  if (choice == null) return;
  if (choice.isNotEmpty) {
    store.addToFolder(choice, app.component);
    return;
  }
  if (!root.mounted) return;
  final name = await textPrompt(root, title: 'New folder', initial: 'Folder');
  if (name == null) return;
  store.createFolder(categoryId, name: name.trim().isEmpty ? 'Folder' : name.trim(), apps: [app.component]);
}

/// A folder's long press menu: a small glass popup next to it ([anchor]).
Future<void> showFolderMenu(
  BuildContext context,
  DrawerStore store,
  String folderId, {
  required Rect anchor,
  MenuHold? hold,
}) {
  final root = _stable(context);
  final folder = store.folders[folderId]!;
  final apps = store.folderApps(folder);
  return showPopup(
    root,
    anchor: anchor,
    hold: hold,
    children: (popup) => [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Row(
          children: [
            FolderIcon(apps, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    folder.title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Palette.of(popup).text,
                    ),
                  ),
                  Text('${apps.length} apps', style: TextStyle(fontSize: 12, color: Palette.of(popup).dim)),
                ],
              ),
            ),
          ],
        ),
      ),
      popupGap(popup),
      popupItem(popup, CupertinoIcons.pencil, 'Rename', () async {
        final name = await textPrompt(root, title: 'Folder name', initial: folder.name);
        if (name != null) store.renameFolder(folderId, name);
      }),
      popupItem(popup, CupertinoIcons.arrow_right_square, 'Move to category', () async {
        final id = await pickCategory(root, store, exclude: folder.category);
        if (id != null) store.moveToCategory(folder.key, id);
      }),
      popupItem(
        popup,
        CupertinoIcons.folder_badge_minus,
        'Remove folder (keep apps)',
        () => store.ungroup(folderId),
        destructive: true,
      ),
    ],
  );
}

// ---- Categories ----------------------------------------------------------------------------

Future<void> showCategoryMenu(BuildContext context, DrawerStore store, String categoryId) {
  final root = _stable(context);
  final c = store.category(categoryId)!;
  return _sheet(
    root,
    title: c.label,
    (sheet) => [
      sheetSection(footer: '${store.countIn(c.id)} items', [
        _action(sheet, CupertinoIcons.pencil, 'Rename', () async {
          final name = await textPrompt(root, title: 'Category name', initial: c.label);
          if (name != null) store.renameCategory(c.id, name);
        }),
        _action(sheet, CupertinoIcons.photo, 'Change icon', () async {
          final icon = await pickIcon(root);
          if (icon != null) store.setCategoryIcon(c.id, icon);
        }),
      ]),
      sheetSection([
        _action(
          sheet,
          CupertinoIcons.trash,
          'Remove "${c.label}" category',
          () => _removeCategory(root, store, c),
          destructive: true,
        ),
      ]),
    ],
  );
}

Future<void> _removeCategory(BuildContext root, DrawerStore store, Category c) async {
  if (store.categories.length <= 1) {
    toast(root, 'You cannot remove the last category.', type: ToastType.warning);
    return;
  }
  final count = store.countIn(c.id);
  if (count == 0) {
    if (await confirm(
      root,
      'Remove "${c.label}" category?',
      yes: 'Remove',
      no: 'Cancel',
      destructive: true,
    )) {
      store.removeCategory(c.id);
    }
    return;
  }
  // "Before removing this category, you need to move these apps into a different category."
  final dest = await pickCategory(root, store, exclude: c.id, title: 'Move its $count items to');
  if (dest != null) store.removeCategory(c.id, moveTo: dest);
}

/// "Add category": a built-in one (offering to move its apps in) or a custom one.
/// Returns the new category's id.
Future<String?> addCategory(BuildContext context, DrawerStore store) async {
  final root = _stable(context);
  final missing = store.missingBuiltIns;
  final choice = await _sheet<Object>(
    root,
    title: 'Add category',
    (sheet) => [
      sheetSection([
        ListRow(
          leading: Icon(CupertinoIcons.plus_circle, color: Palette.of(sheet).accent),
          title: const Text('Custom category'),
          trailing: ListRow.chevron,
          onTap: () => Navigator.pop(sheet, 'custom'),
        ),
      ]),
      if (missing.isNotEmpty)
        sheetSection(header: 'Suggested', [
          for (final d in missing)
            ListRow(
              leading: Icon(categoryIcon(d.icon), color: Palette.of(sheet).accent),
              title: Text(d.label),
              onTap: () => Navigator.pop(sheet, d),
            ),
        ]),
    ],
  );
  if (choice == null || !root.mounted) return null;
  if (choice is! CategoryDef) {
    final name = await textPrompt(root, title: 'New category');
    if (name == null) return null;
    final icon = root.mounted ? await pickIcon(root) : null;
    return store.addCategory(label: name, icon: icon ?? 'folder').id;
  }
  final c = store.addCategory(def: choice);
  final fits = store.appsBelongingTo(c.id);
  if (fits.isNotEmpty && root.mounted) {
    final names = fits.take(6).map((a) => a.label).join(', ');
    final more = fits.length > 6 ? ' and ${fits.length - 6} more' : '';
    if (await confirm(
      root,
      'Do you want to automatically organize apps into the new category?',
      body: '$names$more would move to "${c.label}".',
    )) {
      store.moveAppsTo(fits.map((a) => a.component), c.id);
    }
  }
  return c.id;
}

// ---- The App page menu ---------------------------------------------------------------------

/// The ⋯ menu: adding folders and categories, sorting, and the rest, on a glass sheet. It is
/// compact, so all of it is near the bottom of the screen, within reach of the thumb; the
/// layout options are in Settings.
Future<void> showDrawerMenu(
  BuildContext context,
  DrawerStore store, {
  required String? currentCategory,
  required void Function(String id) openCategory,
}) {
  final root = _stable(context);
  return _sheet(
    root,
    (sheet) => [
      ListenableBuilder(
        listenable: store,
        builder: (sheet, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The two things made here most often, first and big.
            Row(
              children: [
                _quickAction(
                  sheet,
                  CupertinoIcons.folder_badge_plus,
                  'Add folder',
                  currentCategory == null
                      ? null
                      : () {
                          final f = store.createFolder(currentCategory);
                          openFolder(root, store, f.id);
                        },
                ),
                const SizedBox(width: 12),
                _quickAction(sheet, CupertinoIcons.square_grid_2x2, 'Add category', () async {
                  final id = await addCategory(root, store);
                  if (id != null) openCategory(id);
                }),
              ],
            ),
            const SizedBox(height: 14),
            _label(sheet, 'Sorting'),
            _SortPicker(store: store),
            const SizedBox(height: 14),
            sheetSection([
              _action(sheet, CupertinoIcons.square_list, 'Edit categories', () {
                Navigator.of(root)
                    .push(MaterialPageRoute<void>(builder: (_) => EditCategoriesPage(store: store)));
              }, trailing: ListRow.chevron),
              _action(sheet, CupertinoIcons.wand_stars, 'Reorder apps in categories', () async {
                if (await confirm(
                  root,
                  'Reorder apps in categories?',
                  body: 'Every app outside a folder is sorted into a category again. Apps you moved by hand go back to where auto sorting puts them.',
                  yes: 'Reorder',
                  no: 'Cancel',
                )) {
                  store.autoSortAgain();
                  if (root.mounted) {
                    toast(root, 'Done! Your apps are now sorted into categories.', type: ToastType.success);
                  }
                }
              }),
              _action(
                sheet,
                CupertinoIcons.eye_slash,
                'Hidden apps',
                () => showHiddenApps(root, store),
                trailing: Text('${store.hiddenApps.length}', style: TextStyle(color: Palette.of(sheet).dim)),
              ),
              _action(
                sheet,
                CupertinoIcons.gear,
                'Settings',
                () => openSettings(root, store),
                trailing: ListRow.chevron,
              ),
            ]),
          ],
        ),
      ),
    ],
  );
}

/// The sorting modes, as capsules that light up when chosen.
class _SortPicker extends StatelessWidget {
  const _SortPicker({required this.store});
  final DrawerStore store;

  @override
  Widget build(BuildContext context) {
    // One row that scrolls sideways, as iOS's filter capsules, rather than two rows.
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          for (final m in SortMode.values)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _Capsule(label: m.short, on: store.sort == m, onTap: () => store.setSort(m)),
            ),
        ],
      ),
    );
  }
}

/// A small heading over a part of a sheet, as iOS's section headers.
Widget _label(BuildContext context, String text) => Padding(
  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
  child: Text(text.toUpperCase(), style: TextStyle(fontSize: 13, color: Palette.of(context).dim)),
);

/// A choice among a few, as iOS's filter capsules: filled with the accent colour when [on].
class _Capsule extends StatelessWidget {
  const _Capsule({required this.label, required this.on, required this.onTap});
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = Palette.of(context);
    return Semantics(
      button: true,
      selected: on,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 36,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: on ? palette.accent : palette.text.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Text(
            label,
            style: TextStyle(fontSize: 15, color: on ? CupertinoColors.white : palette.text),
          ),
        ),
      ),
    );
  }
}

/// A big button with its icon above its label, for the top of the menu. It closes the menu,
/// then runs [action]; without one, it is greyed out.
Widget _quickAction(BuildContext sheet, IconData icon, String label, VoidCallback? action) {
  final palette = Palette.of(sheet);
  final color = action == null ? palette.dim : palette.accent;
  return Expanded(
    child: Semantics(
      button: true,
      enabled: action != null,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: action == null
            ? null
            : () {
                Navigator.pop(sheet);
                action();
              },
        child: Ink(
          height: 68,
          decoration: BoxDecoration(
            color: palette.text.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 26),
              const SizedBox(height: 6),
              Text(label, style: TextStyle(color: action == null ? palette.dim : palette.text, fontSize: 14)),
            ],
          ),
        ),
      ),
    ),
  );
}

Future<void> showHiddenApps(BuildContext context, DrawerStore store) {
  return _sheet(
    _stable(context),
    title: 'Hidden apps',
    (sheet) => [
      ListenableBuilder(
        listenable: store,
        builder: (sheet, _) {
          final palette = Palette.of(sheet);
          final apps = store.hiddenApps;
          if (apps.isEmpty) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: Column(
                children: [
                  Icon(CupertinoIcons.eye_slash, size: 40, color: palette.dim),
                  const SizedBox(height: 12),
                  Text(
                    "You didn't hide any icon yet",
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: palette.text),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'To hide an icon, long press it, then select "Hide".',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: palette.dim),
                  ),
                ],
              ),
            );
          }
          return sheetSection([
            for (final a in apps)
              ListRow(
                leading: AppIcon(a.component, size: 36),
                title: Text(a.label),
                trailing: CupertinoButton(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(44, 32),
                  onPressed: () => store.unhide(a.component),
                  child: Text('Make visible', style: TextStyle(color: palette.accent, fontSize: 15)),
                ),
              ),
          ]);
        },
      ),
    ],
  );
}

// ---- Import --------------------------------------------------------------------------------

/// The import in Settings: takes over the categories, folders, order and hidden apps of a
/// backup (.slbk).
Future<void> importFromSmartLauncher(BuildContext root, DrawerStore store) async {
  final go = await confirm(
    root,
    'Import from Smart Launcher?',
    body:
        'Pick a Smart Launcher backup (.slbk). Its categories, folders, icon order and hidden apps '
        'replace the ones here.',
    yes: 'Pick backup',
    no: 'Cancel',
  );
  if (!go) return;
  final SmartLauncherImport result;
  try {
    final backup = await Native.pickSmartLauncherBackup();
    if (backup == null) return;
    result = importSmartLauncher(store, backup);
  } on PlatformException catch (e) {
    if (root.mounted) toast(root, e.message ?? 'Could not read the backup.', type: ToastType.error);
    return;
  } on FormatException catch (e) {
    if (root.mounted) toast(root, e.message, type: ToastType.error);
    return;
  }
  if (!root.mounted) return;

  String list(List<String> labels) {
    final unique = labels.where((l) => l.isNotEmpty).toSet().toList();
    final shown = unique.take(8).join(', ');
    return unique.length > 8 ? '$shown and ${unique.length - 8} more' : shown;
  }

  await inform(
    root,
    'Imported from Smart Launcher',
    [
      '${result.categories} categories, ${result.folders} folders and ${result.apps} apps'
          '${result.hidden > 0 ? ' (${result.hidden} hidden)' : ''}, in Smart Launcher\'s order. '
          'Sorting is now Custom.',
      if (result.otherProfile.isNotEmpty)
        'From a profile Drawer cannot see: ${list(result.otherProfile)}. They keep their '
            'place, in case it comes back.',
      if (result.shortcuts.isNotEmpty)
        'Not shown: ${result.shortcuts.toSet().length} shortcuts (${list(result.shortcuts)}). '
            'Drawer has no shortcuts yet.',
      if (result.notInstalled.isNotEmpty)
        'Not installed here (or archived): ${list(result.notInstalled)}. They keep their place, '
            'in case you install them again.',
    ].join('\n\n'),
  );
}

/// Forgets the versions known for a package (it was updated or removed).
void forgetAppVersions(String package) => _AppVersionState.forget(package);

/// The package name and, on the next line, the version, under an app's name in its popup. The
/// version is asked of Android when the popup opens.
class _AppVersion extends StatefulWidget {
  const _AppVersion(this.app);
  final AppInfo app;

  @override
  State<_AppVersion> createState() => _AppVersionState();
}

class _AppVersionState extends State<_AppVersion> {
  /// Versions asked of Android, by app: asked once, so the popup drawn while the finger is
  /// down and the one that takes over share it, and the second shows it at once.
  static final _asked = <String, Future<String?>>{};
  static final _known = <String, String?>{};

  static void forget(String package) {
    _asked.removeWhere((k, _) => k.startsWith('$package/'));
    _known.removeWhere((k, _) => k.startsWith('$package/'));
  }

  late final Future<String?> _version = _asked[widget.app.component] ??= Native.appVersion(
    widget.app.component,
  ).catchError((_) => null).then((v) => _known[widget.app.component] = v);

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontSize: 12, color: Palette.of(context).dim);
    return FutureBuilder<String?>(
      future: _version,
      initialData: _known[widget.app.component],
      builder: (context, snap) {
        final version = snap.data;
        // The package, then the version on its own line. Each is one line, and the version's
        // is there before the version comes in, so the popup does not change size.
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.app.package, style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(
              version == null ? ' ' : 'Version $version',
              style: style,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        );
      },
    );
  }
}

// ---- Quick menu ----------------------------------------------------------------------------

/// The popup menu that tapping the category title opens: Add (folder, category), Sorting,
/// Category bar, Hidden apps and Settings. It is a glass popup next to the title; a row with
/// more under it (Add, Sorting, Category bar) shows those in its place, as iOS's submenus.
class QuickMenu extends StatelessWidget {
  const QuickMenu({
    super.key,
    required this.store,
    required this.currentCategory,
    required this.openCategory,
    required this.trigger,
  });

  final DrawerStore store;
  final String? currentCategory;
  final void Function(String id) openCategory;

  /// What opens the menu when tapped (the title).
  final Widget trigger;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Quick menu',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          final box = context.findRenderObject() as RenderBox?;
          showPopup(
            context,
            anchor: box == null ? Rect.zero : box.localToGlobal(Offset.zero) & box.size,
            children: (popup) => [
              _QuickMenuRows(
                store: store,
                popup: popup,
                root: _stable(context),
                currentCategory: currentCategory,
                openCategory: openCategory,
              ),
            ],
          );
        },
        child: trigger,
      ),
    );
  }
}

class _QuickMenuRows extends StatefulWidget {
  const _QuickMenuRows({
    required this.store,
    required this.popup,
    required this.root,
    required this.currentCategory,
    required this.openCategory,
  });
  final DrawerStore store;

  /// The popup's context, to close it; and one that outlives it, for what a row opens.
  final BuildContext popup;
  final BuildContext root;
  final String? currentCategory;
  final void Function(String id) openCategory;

  @override
  State<_QuickMenuRows> createState() => _QuickMenuRowsState();
}

class _QuickMenuRowsState extends State<_QuickMenuRows> {
  /// The row whose submenu shows, or null for the menu itself.
  String? _open;

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final root = widget.root;
    final palette = Palette.of(context);

    Widget row(String label, {IconData? icon, VoidCallback? onTap, bool heading = false}) => InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        child: Row(
          children: [
            if (heading) ...[
              Icon(CupertinoIcons.chevron_back, size: 18, color: palette.dim),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: heading ? FontWeight.w600 : FontWeight.w400,
                  color: onTap == null ? palette.dim : palette.text,
                ),
              ),
            ),
            if (icon != null) ...[
              const SizedBox(width: 12),
              Icon(icon, size: 20, color: onTap == null ? palette.dim : palette.text),
            ],
          ],
        ),
      ),
    );
    // A row that closes the menu, then does something.
    Widget action(String label, IconData? icon, VoidCallback? run) => row(
      label,
      icon: icon,
      onTap: run == null
          ? null
          : () {
              Navigator.pop(widget.popup);
              run();
            },
    );
    Widget more(String label) =>
        row(label, icon: CupertinoIcons.chevron_forward, onTap: () => setState(() => _open = label));
    IconData? check(bool on) => on ? CupertinoIcons.checkmark : null;

    final category = widget.currentCategory;
    final rows = switch (_open) {
      null => [
        more('Add'),
        more('Sorting'),
        more('Category bar'),
        popupGap(context),
        action('Hidden apps', CupertinoIcons.eye_slash, () => showHiddenApps(root, store)),
        action('Settings', CupertinoIcons.gear, () => openSettings(root, store)),
      ],
      final open => [
        row(open, heading: true, onTap: () => setState(() => _open = null)),
        popupGap(context),
        ...switch (open) {
          'Add' => [
            action(
              'Folder',
              CupertinoIcons.folder_badge_plus,
              category == null ? null : () => openFolder(root, store, store.createFolder(category).id),
            ),
            action('Category', CupertinoIcons.square_grid_2x2, () async {
              final id = await addCategory(root, store);
              if (id != null) widget.openCategory(id);
            }),
          ],
          'Sorting' => [
            for (final m in SortMode.values) action(m.label, check(store.sort == m), () => store.setSort(m)),
          ],
          _ => [
            for (final p in BarPosition.values)
              action(p.label, check(store.barPosition == p), () => store.setBarPosition(p)),
          ],
        },
      ],
    };
    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      alignment: Alignment.bottomCenter,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: rows,
      ),
    );
  }
}
