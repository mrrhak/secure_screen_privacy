import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../capture_placeholder.dart';
import '../secure_screen_privacy_platform_interface.dart';
import 'capture_placeholder_renderer.dart';

/// Draws a placeholder for the current view and brightness.
typedef CapturePlaceholderRenderer =
    Future<RenderedCapturePlaceholder> Function(
      CapturePlaceholder placeholder,
      Brightness brightness,
    );

/// Keeps the native side showing the right capture placeholder: the one a
/// route asks for ([setRoutePlaceholder]) or else the app-wide one
/// ([setAppPlaceholder]). Only sends something when that changes, and draws
/// each placeholder once (per light/dark mode), so route changes stay cheap.
class CapturePlaceholderController with WidgetsBindingObserver {
  CapturePlaceholderController._();

  static CapturePlaceholderController instance =
      CapturePlaceholderController._();

  /// A fresh controller, so tests don't share state.
  @visibleForTesting
  static void reset({
    CapturePlaceholderRenderer? renderer,
    TargetPlatform? platform,
  }) {
    instance._stopWatchingLook();
    instance = CapturePlaceholderController._()
      .._renderer = renderer ?? _renderForView
      .._platform = platform;
  }

  CapturePlaceholderRenderer _renderer = _renderForView;
  // The platform to act for; null for the one the app runs on.
  TargetPlatform? _platform;

  // Android can't show anything custom in a capture of a secure window, and
  // its native side ignores the picture. Before, the placeholder was still
  // drawn there (an off-screen render and a PNG, again on every dark/light
  // switch for a custom one) and sent for nothing, and a failed drawing was
  // reported as an error. Now Android skips all of it.
  bool get _skipsDrawing =>
      (_platform ?? defaultTargetPlatform) == TargetPlatform.android;

  CapturePlaceholder? _app;
  CapturePlaceholder? _route;
  // What the native side shows now (null: plain black, the native default).
  CapturePlaceholder? _shown;
  _Look? _shownLook;

  // Calls run one after another, so the last request always wins. A new
  // chain starts in the caller's zone when nothing is queued (as in the
  // navigator observer), so a finished chain from another zone is never
  // waited on.
  Future<bool> _pending = Future<bool>.value(true);
  int _queued = 0;

  final _cache = <(CapturePlaceholder, _Look), RenderedCapturePlaceholder>{};

  bool _watchingLook = false;

  /// The placeholder used everywhere a route doesn't set its own.
  Future<bool> setAppPlaceholder(CapturePlaceholder? placeholder) {
    _app = placeholder;
    return _skipsDrawing ? SynchronousFuture<bool>(true) : _sync();
  }

  /// The current route's own placeholder, or null to use the app-wide one.
  Future<bool> setRoutePlaceholder(CapturePlaceholder? placeholder) {
    _route = placeholder;
    return _skipsDrawing ? SynchronousFuture<bool>(true) : _sync();
  }

  CapturePlaceholder? get _wanted => _route ?? _app;

  Future<bool> _sync() {
    if (_queued == 0 &&
        _wanted == _shown &&
        _currentLook(_wanted) == _shownLook) {
      return SynchronousFuture<bool>(true);
    }
    final previous = _queued == 0 ? Future<bool>.value(true) : _pending;
    _queued++;
    final next = previous
        .catchError((Object _) => false)
        .then((_) => _apply())
        .whenComplete(() => _queued--);
    _pending = next;
    return next;
  }

  Future<bool> _apply() async {
    final wanted = _wanted;
    final look = _currentLook(wanted);
    if (wanted == _shown && look == _shownLook) return true;
    final platform = SecureScreenPrivacyPlatform.instance;
    final bool result;
    if (wanted == null) {
      result = await platform.clearCapturePlaceholder();
    } else {
      final rendered = await _rendered(wanted, look!);
      result = await platform.setCapturePlaceholder(
        image: rendered.png,
        scale: rendered.scale,
        backgroundColor: wanted.backgroundColor.toARGB32(),
      );
    }
    _shown = wanted;
    _shownLook = look;
    if (wanted != null) {
      _watchLook();
    } else {
      _stopWatchingLook();
    }
    return result;
  }

  Future<RenderedCapturePlaceholder> _rendered(
    CapturePlaceholder placeholder,
    _Look look,
  ) async {
    final key = (placeholder, look);
    final cached = _cache.remove(key);
    if (cached != null) return _cache[key] = cached;
    final rendered = await _renderer(
      placeholder,
      look.brightness ??
          WidgetsBinding.instance.platformDispatcher.platformBrightness,
    );
    _cache[key] = rendered;
    while (_cache.length > 8) {
      _cache.remove(_cache.keys.first);
    }
    return rendered;
  }

  // What the picture depends on besides the placeholder itself. Before, only
  // dark/light mode was watched (for a custom widget), so a placeholder kept
  // the old language, text direction or font size until the app restarted.
  static _Look? _currentLook(CapturePlaceholder? placeholder) {
    if (placeholder == null) return null;
    final dispatcher = WidgetsBinding.instance.platformDispatcher;
    return (
      // Only a custom widget can look different in dark mode.
      brightness: placeholder.builder != null
          ? dispatcher.platformBrightness
          : null,
      locale: dispatcher.locale,
      textScale: dispatcher.textScaleFactor,
    );
  }

  void _watchLook() {
    if (_watchingLook) return;
    WidgetsBinding.instance.addObserver(this);
    _watchingLook = true;
  }

  void _stopWatchingLook() {
    if (!_watchingLook) return;
    WidgetsBinding.instance.removeObserver(this);
    _watchingLook = false;
  }

  @override
  void didChangePlatformBrightness() => _redraw();

  @override
  void didChangeLocales(List<ui.Locale>? locales) => _redraw();

  @override
  void didChangeTextScaleFactor() => _redraw();

  // Redraws only when the picture would change ([_apply] compares the look).
  void _redraw() {
    _sync().catchError((Object error, StackTrace stack) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'secure_screen_privacy',
          context: ErrorDescription('redrawing the capture placeholder'),
        ),
      );
      return false;
    });
  }
}

Future<RenderedCapturePlaceholder> _renderForView(
  CapturePlaceholder placeholder,
  Brightness brightness,
) {
  final dispatcher = WidgetsBinding.instance.platformDispatcher;
  return renderCapturePlaceholder(
    placeholder,
    view: placeholderView(dispatcher.implicitView, dispatcher.views),
    brightness: brightness,
    appContext: placeholderAppContext(WidgetsBinding.instance.rootElement),
  );
}

/// A context inside the app for the placeholder to take the app's
/// localizations and themes from: the first [Navigator] under [root], which
/// sits below `MaterialApp`/`WidgetsApp` (also with a router). Null before
/// the app is built or when it has no Navigator.
@visibleForTesting
BuildContext? placeholderAppContext(Element? root) {
  BuildContext? found;
  void visit(Element element) {
    if (found != null) return;
    if (element is StatefulElement && element.state is NavigatorState) {
      found = element;
      return;
    }
    element.visitChildElements(visit);
  }

  if (root != null) visit(root);
  return found;
}

/// The view to draw the placeholder for: the app's own view, else the first
/// one. Throws when there is none yet.
@visibleForTesting
ui.FlutterView placeholderView(
  ui.FlutterView? implicitView,
  Iterable<ui.FlutterView> views,
) {
  final view = implicitView ?? (views.isEmpty ? null : views.first);
  if (view == null) {
    throw StateError('No Flutter view to draw the capture placeholder for.');
  }
  return view;
}

// What a drawn placeholder depends on besides its own fields. brightness is
// null for a placeholder that looks the same in dark and light mode.
typedef _Look = ({Brightness? brightness, ui.Locale locale, double textScale});
