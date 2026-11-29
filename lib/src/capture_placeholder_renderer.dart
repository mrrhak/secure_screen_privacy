import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../capture_placeholder.dart';

/// The centred content of a [CapturePlaceholder], drawn as a PNG.
@immutable
class RenderedCapturePlaceholder {
  const RenderedCapturePlaceholder(this.png, this.scale);

  /// PNG bytes, `scale` device pixels per logical pixel.
  final Uint8List png;
  final double scale;
}

/// Draws [placeholder]'s content (not its background) into a PNG, off
/// screen, the way it would look in [view] with [brightness].
///
/// [appContext], a context inside the app (below its `MaterialApp` or
/// `WidgetsApp`), gives the content the app's localizations (and so its
/// text direction) and themes. Without one, the text direction follows the
/// device's language.
Future<RenderedCapturePlaceholder> renderCapturePlaceholder(
  CapturePlaceholder placeholder, {
  required ui.FlutterView view,
  required Brightness brightness,
  BuildContext? appContext,
}) async {
  final pixelRatio = view.devicePixelRatio > 0 ? view.devicePixelRatio : 3.0;
  final screen = view.physicalSize / pixelRatio;
  // The shorter side, so the same picture fits when the phone turns. Before
  // the first frame the size can still be zero.
  final side = screen.isEmpty ? 360.0 : math.min(screen.width, screen.height);
  final box = Size.square(side);

  // Read now, before the image load below, while appContext is in the tree.
  final inApp = _inApp(appContext, locale: view.platformDispatcher.locale);
  final colors = placeholderColors(
    placeholder,
    brightness: brightness,
    appColor: appContext == null ? null : appContentColor(appContext),
  );

  ui.Image? loadedImage;
  final imageProvider = placeholder.image;
  if (imageProvider != null) {
    loadedImage = await _load(
      imageProvider,
      ImageConfiguration(devicePixelRatio: pixelRatio),
    );
  }

  try {
    final mediaQuery = MediaQueryData.fromView(view).copyWith(
      size: box,
      platformBrightness: brightness,
      padding: EdgeInsets.zero,
    );
    final content = MediaQuery(
      data: mediaQuery,
      child: inApp(
        DefaultTextStyle(
          style: TextStyle(
            color: colors.foreground,
            fontSize: 14,
            height: 1.5,
          ).merge(placeholder.textStyle),
          textAlign: TextAlign.center,
          child: IconTheme(
            data: IconThemeData(
              color: colors.foreground,
              size: placeholder.iconSize,
            ),
            child: _content(placeholder, loadedImage, colors.card),
          ),
        ),
      ),
    );
    return await _draw(content, view: view, box: box, pixelRatio: pixelRatio);
  } finally {
    loadedImage?.dispose();
  }
}

// Before, the content was always drawn left to right and outside the app's
// Localizations, so a custom widget that looked up the app's own strings
// (`AppLocalizations.of(context)`) failed to draw, and Arabic or Hebrew text
// put its punctuation on the wrong side.
Widget Function(Widget child) _inApp(
  BuildContext? appContext, {
  required ui.Locale locale,
}) {
  if (appContext != null && Localizations.maybeLocaleOf(appContext) != null) {
    // Localizations also sets the text direction from the app's own
    // WidgetsLocalizations, as the app does on screen.
    final themes = InheritedTheme.capture(from: appContext, to: null);
    final localizations = Localizations.override(context: appContext);
    return (child) => Localizations(
      locale: localizations.locale,
      delegates: localizations.delegates,
      child: themes.wrap(child),
    );
  }
  final direction = textDirectionOf(locale);
  return (child) => Directionality(textDirection: direction, child: child);
}

const _rtlLanguages = {
  'ar', 'ckb', 'dv', 'fa', 'he', 'iw', 'ks', 'ku', 'ps', 'sd', 'ug', 'ur', //
  'yi',
};

/// The text direction of [locale]'s language.
@visibleForTesting
TextDirection textDirectionOf(ui.Locale locale) =>
    _rtlLanguages.contains(locale.languageCode)
    ? TextDirection.rtl
    : TextDirection.ltr;

/// The colour [context]'s app draws its plain icons or text in: from the
/// nearest app-wide `IconTheme` (Material's `Theme` sets one) or root
/// `DefaultTextStyle` (`CupertinoApp` sets one, with its label colour).
/// Null when the app sets neither.
///
/// Before, it was the nearest `IconTheme` of any kind. In a `CupertinoApp`
/// that is Cupertino's own, which holds the accent colour (system blue) in
/// both modes, so a card that follows the app's theme was light with blue
/// text even in dark mode. Cupertino's icon theme is now skipped (the plugin
/// can't import Cupertino, so it is told apart by its data's type).
@visibleForTesting
Color? appContentColor(BuildContext context) {
  Color? found;
  context.visitAncestorElements((ancestor) {
    final widget = ancestor.widget;
    if (widget is IconTheme && widget.data.runtimeType == IconThemeData) {
      found = widget.data.color;
    } else if (widget is DefaultTextStyle && !widget.style.inherit) {
      found = widget.style.color;
    }
    return found == null;
  });
  return found;
}

/// The card and the icon-and-text colours [placeholder] is drawn with.
///
/// A null [CapturePlaceholder.cardColor] follows the app's light or dark
/// theme: dark when the app's own icon or text colour ([appColor], see
/// [appContentColor]) is light, else from [brightness] when the app has
/// none. A null [CapturePlaceholder.foregroundColor] is that app colour on
/// such a card, else white or near-black, whichever reads best.
@visibleForTesting
({Color? card, Color foreground}) placeholderColors(
  CapturePlaceholder placeholder, {
  required Brightness brightness,
  Color? appColor,
}) {
  Color? card;
  if (placeholder.builder == null) {
    final dark = appColor != null
        ? appColor.computeLuminance() > 0.5
        : brightness == Brightness.dark;
    card = placeholder.cardColor ?? (dark ? _darkCard : _lightCard);
  }
  final themed = placeholder.builder == null && placeholder.cardColor == null;
  final under = card == null
      ? placeholder.backgroundColor
      : Color.alphaBlend(card, placeholder.backgroundColor);
  final foreground =
      placeholder.foregroundColor ??
      (themed && appColor != null
          ? appColor
          : under.computeLuminance() > 0.4
          ? _darkText
          : _lightText);
  return (card: card, foreground: foreground);
}

const _darkCard = CapturePlaceholder.defaultCardColor;
const _lightCard = Color(0xFFF2F2F7);
const _darkText = Color(0xFF1C1C1E);
const _lightText = Color(0xFFFFFFFF);

Widget _content(CapturePlaceholder placeholder, ui.Image? image, Color? card) {
  final builder = placeholder.builder;
  if (builder != null) return Builder(builder: builder);
  final picture = image != null
      ? RawImage(
          image: image,
          width: placeholder.iconSize,
          height: placeholder.iconSize,
          fit: BoxFit.contain,
        )
      : placeholder.icon != null
      ? Icon(placeholder.icon)
      : null;
  final text = placeholder.text;
  final column = Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      ?picture,
      if (picture != null && text != null)
        SizedBox(height: placeholder.spacing),
      if (text != null) Text(text),
    ],
  );
  return Padding(
    padding: const EdgeInsets.all(32),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(placeholder.cardBorderRadius),
      ),
      child: Padding(
        padding: placeholder.cardPadding,
        // The card takes the full width, as a message box does, instead of
        // shrinking to a short text.
        child: SizedBox(width: double.infinity, child: column),
      ),
    ),
  );
}

// How long a placeholder image may take to load. Before, there was no limit,
// so an image that never loaded (a server that never answers) kept every
// later placeholder change waiting behind it.
@visibleForTesting
Duration placeholderImageTimeout = const Duration(seconds: 10);

Future<ui.Image> _load(ImageProvider provider, ImageConfiguration config) {
  final completer = Completer<ui.Image>();
  final stream = provider.resolve(config);
  late final ImageStreamListener listener;
  late final Timer timer;
  void finish(void Function() complete) {
    timer.cancel();
    stream.removeListener(listener);
    if (!completer.isCompleted) complete();
  }

  listener = ImageStreamListener(
    (info, _) => finish(() => completer.complete(info.image)),
    onError: (error, stackTrace) =>
        finish(() => completer.completeError(error, stackTrace)),
  );
  timer = Timer(
    placeholderImageTimeout,
    () => finish(
      () => completer.completeError(
        TimeoutException(
          'The capture placeholder image did not load.',
          placeholderImageTimeout,
        ),
      ),
    ),
  );
  stream.addListener(listener);
  return completer.future;
}

// Lays out and paints [content] in its own render tree, never shown on
// screen, inside a [box]-sized area, and returns just the content's pixels.
Future<RenderedCapturePlaceholder> _draw(
  Widget content, {
  required ui.FlutterView view,
  required Size box,
  required double pixelRatio,
}) async {
  final boundary = RenderRepaintBoundary();
  final renderView = RenderView(
    view: view,
    child: RenderPositionedBox(child: boundary),
    configuration: ViewConfiguration(
      logicalConstraints: BoxConstraints.tight(box),
      physicalConstraints: BoxConstraints.tight(box * pixelRatio),
      devicePixelRatio: pixelRatio,
    ),
  );
  final pipelineOwner = PipelineOwner()..rootNode = renderView;
  renderView.prepareInitialFrame();

  var dirty = false;
  // Disposed below. Before, a new one was left behind on every drawing.
  final focusManager = FocusManager();
  final buildOwner = BuildOwner(
    focusManager: focusManager,
    onBuildScheduled: () => dirty = true,
  );
  final root = RenderObjectToWidgetAdapter<RenderBox>(
    container: boundary,
    child: content,
  ).attachToRenderTree(buildOwner);

  try {
    buildOwner
      ..buildScope(root)
      ..finalizeTree();

    // Give images inside a custom widget a moment to load, then rebuild so
    // they are in the picture.
    final imageCache = PaintingBinding.instance.imageCache;
    final deadline = DateTime.now().add(const Duration(seconds: 2));
    await Future<void>.delayed(Duration.zero);
    while (imageCache.pendingImageCount > 0 &&
        DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 16));
    }
    if (dirty) {
      buildOwner
        ..buildScope(root)
        ..finalizeTree();
    }

    pipelineOwner
      ..flushLayout()
      ..flushCompositingBits()
      ..flushPaint();

    final image = await boundary.toImage(pixelRatio: pixelRatio);
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      // The engine only fails to encode a picture it just drew when it runs
      // out of memory, which no test can bring about.
      // coverage:ignore-start
      if (data == null) {
        throw StateError('Could not encode the capture placeholder as PNG.');
      }
      // coverage:ignore-end
      return RenderedCapturePlaceholder(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        pixelRatio,
      );
    } finally {
      image.dispose();
    }
  } finally {
    // Unmount the widgets so their state (image streams, listeners) is freed.
    RenderObjectToWidgetAdapter<RenderBox>(
      container: boundary,
    ).attachToRenderTree(buildOwner, root);
    buildOwner.finalizeTree();
    focusManager.dispose();
    renderView.child = null;
    pipelineOwner.rootNode = null;
    pipelineOwner.dispose();
  }
}
