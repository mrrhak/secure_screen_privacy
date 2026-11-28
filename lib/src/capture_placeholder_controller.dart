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
    instance._stopWatchingBrightness();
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
  Brightness? _shownBrightness;

  // Calls run one after another, so the last request always wins. A new
  // chain starts in the caller's zone when nothing is queued (as in the
  // navigator observer), so a finished chain from another zone is never
  // waited on.
  Future<bool> _pending = Future<bool>.value(true);
  int _queued = 0;

  final _cache =
      <(CapturePlaceholder, Brightness), RenderedCapturePlaceholder>{};

  bool _watchingBrightness = false;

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

  Future<bool> _sync({bool force = false}) {
    if (!force && _queued == 0 && _wanted == _shown) {
      return SynchronousFuture<bool>(true);
    }
    final previous = _queued == 0 ? Future<bool>.value(true) : _pending;
    _queued++;
    final next = previous
        .catchError((Object _) => false)
        .then((_) => _apply(force: force))
        .whenComplete(() => _queued--);
    _pending = next;
    return next;
  }

  Future<bool> _apply({required bool force}) async {
    final wanted = _wanted;
    final brightness = _platformBrightness;
    if (wanted == _shown &&
        (wanted?.builder == null || brightness == _shownBrightness) &&
        !force) {
      return true;
    }
    final platform = SecureScreenPrivacyPlatform.instance;
    final bool result;
    if (wanted == null) {
      result = await platform.clearCapturePlaceholder();
    } else {
      final rendered = await _rendered(wanted, brightness);
      result = await platform.setCapturePlaceholder(
        image: rendered.png,
        scale: rendered.scale,
        backgroundColor: wanted.backgroundColor.toARGB32(),
      );
    }
    _shown = wanted;
    _shownBrightness = brightness;
    // Only a custom widget can look different in dark mode.
    if (wanted?.builder != null) {
      _watchBrightness();
    } else {
      _stopWatchingBrightness();
    }
    return result;
  }

  Future<RenderedCapturePlaceholder> _rendered(
    CapturePlaceholder placeholder,
    Brightness brightness,
  ) async {
    final key = (placeholder, brightness);
    final cached = _cache.remove(key);
    if (cached != null) return _cache[key] = cached;
    final rendered = await _renderer(placeholder, brightness);
    _cache[key] = rendered;
    while (_cache.length > 8) {
      _cache.remove(_cache.keys.first);
    }
    return rendered;
  }

  static Brightness get _platformBrightness =>
      WidgetsBinding.instance.platformDispatcher.platformBrightness;

  void _watchBrightness() {
    if (_watchingBrightness) return;
    WidgetsBinding.instance.addObserver(this);
    _watchingBrightness = true;
  }

  void _stopWatchingBrightness() {
    if (!_watchingBrightness) return;
    WidgetsBinding.instance.removeObserver(this);
    _watchingBrightness = false;
  }

  @override
  void didChangePlatformBrightness() {
    _sync(force: true).catchError((Object error, StackTrace stack) {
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
  );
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
