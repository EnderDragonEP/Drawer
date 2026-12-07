import 'package:flutter/widgets.dart';

/// Watches what comes over the App page (a sheet, a menu, a dialog, a folder, a Settings
/// page), and says while any of it is on its way in or out ([moving]), and while a menu, a
/// sheet, a dialog or a folder is over it at all ([covered]).
///
/// The App page draws itself as one picture meanwhile (see `_DrawerPageState._frozen`): it
/// is glass over a picture of the wallpaper, drawn in many passes of the GPU, and would be
/// drawn so again on every frame of a sheet sliding in over it, though nothing in it changes.
///
/// Except a page (Settings) on its way out. A page slides the App page a third of the way
/// off to the left as it comes in, and back as it goes (iOS's page transition). Coming in,
/// the App page is still in its place when its picture is taken. Going out, it is already
/// off to the side, and its glass, which places itself by where it is on the screen and not
/// in the picture, would land that far off in the picture: missing over most of the bar,
/// until the picture is dropped at the end. So the App page is drawn as it is then.
class CoverObserver extends NavigatorObserver {
  /// Whether a route over the first one is in its transition, in or out (but see above).
  final ValueNotifier<bool> moving = ValueNotifier(false);

  /// Whether a menu, a sheet, a dialog or a folder (a [PopupRoute]) is on screen over the App
  /// page: from when it is pushed until it has gone out again, moving or at rest.
  ///
  /// Not a page: in place, it hides the App page, which is then not drawn at all, and on its
  /// way out it has the App page drawn as it is (see above). Nor a folder that has closed
  /// for an app dragged out of it: it stays on the navigator, out of sight, until the app
  /// is let go of (see `FolderRoute`), and the App page under the app is to be seen as it is.
  final ValueNotifier<bool> covered = ValueNotifier(false);

  final _listeners = <Route<Object?>, AnimationStatusListener>{};
  final _moving = <Route<Object?>>{};
  final _over = <Route<Object?>>{};

  void _watch(Route<Object?> route) {
    if (route is! TransitionRoute || _listeners.containsKey(route)) return;
    final animation = route.animation;
    if (animation == null) return;
    void listener(AnimationStatus status) {
      _set(_moving, route, status.isAnimating && !(route is PageRoute && status == AnimationStatus.reverse));
      _set(_over, route, route is PopupRoute && !status.isDismissed);
    }

    _listeners[route] = listener;
    animation.addStatusListener(listener);
    listener(animation.status);
  }

  void _forget(Route<Object?> route) {
    final listener = _listeners.remove(route);
    if (listener != null && route is TransitionRoute) route.animation?.removeStatusListener(listener);
    _set(_moving, route, false);
    _set(_over, route, false);
  }

  void _set(Set<Route<Object?>> routes, Route<Object?> route, bool on) {
    on ? routes.add(route) : routes.remove(route);
    moving.value = _moving.isNotEmpty;
    covered.value = _over.isNotEmpty;
  }

  @override
  void didPush(Route<Object?> route, Route<Object?>? previousRoute) {
    // Not the first route: that one is the App page's own.
    if (previousRoute != null) _watch(route);
  }

  @override
  void didReplace({Route<Object?>? newRoute, Route<Object?>? oldRoute}) {
    if (oldRoute != null) _forget(oldRoute);
    if (newRoute != null && !newRoute.isFirst) _watch(newRoute);
  }

  @override
  void didPop(Route<Object?> route, Route<Object?>? previousRoute) {
    // It goes out now, and is forgotten once it is gone from the screen.
    if (route is TransitionRoute) {
      route.completed.whenComplete(() => _forget(route));
    } else {
      _forget(route);
    }
  }

  @override
  void didRemove(Route<Object?> route, Route<Object?>? previousRoute) => _forget(route);
}
