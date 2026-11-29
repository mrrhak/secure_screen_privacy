import 'package:flutter/widgets.dart';

/// What screenshots and screen recordings of the app show instead of plain
/// black while capture protection is on. **iOS only**: Android can't show
/// custom content there, so it accepts the placeholder and keeps blocking
/// screenshots and recording as before.
///
/// Set it once with `SecureScreenPrivacy.setCapturePlaceholder`, or per
/// route with `SecureRouteConfig.capturePlaceholder`.
///
/// The simple form shows an [icon] or [image] above a line of [text]:
///
/// ```dart
/// const CapturePlaceholder(
///   icon: Icons.phonelink_erase,
///   text: 'Nothing to see here',
///   backgroundColor: Colors.black,
///   foregroundColor: Colors.grey,
/// )
/// ```
///
/// Give it a [cardColor] to put the icon and text on a rounded card:
///
/// ```dart
/// const CapturePlaceholder(
///   icon: Icons.videocam_off_outlined,
///   iconSize: 32,
///   text: 'Due to security policy, the screenshot '
///       'or screen recording is restricted.',
///   backgroundColor: Colors.black,
///   foregroundColor: Colors.white,
///   cardColor: Color(0xFF1C1C1E),
/// )
/// ```
///
/// [CapturePlaceholder.custom] shows any widget you build. The plugin draws
/// it into a picture once (and again when the system switches between light
/// and dark mode, so `MediaQuery.platformBrightnessOf(context)` works), then
/// iOS shows that picture centred in the safe area on [backgroundColor].
/// It is a still picture: animations and later state changes don't show.
@immutable
class CapturePlaceholder {
  /// An [icon] or [image] (not both) above [text], all optional.
  const CapturePlaceholder({
    this.icon,
    this.image,
    this.text,
    this.backgroundColor = const Color(0xFF000000),
    this.foregroundColor = const Color(0xFF9E9E9E),
    this.textStyle,
    this.iconSize = 64,
    this.spacing = 16,
    this.cardColor,
    this.cardBorderRadius = 24,
    this.cardPadding = const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
  }) : assert(icon == null || image == null, 'Give an icon or an image.'),
       builder = null;

  /// Any widget, from [builder], centred on [backgroundColor].
  ///
  /// The widget gets loose constraints up to the screen's shorter side, so
  /// it fits in both portrait and landscape. Images in it are given up to
  /// two seconds to load before the picture is drawn.
  const CapturePlaceholder.custom({
    required WidgetBuilder this.builder,
    this.backgroundColor = const Color(0xFF000000),
  }) : icon = null,
       image = null,
       text = null,
       foregroundColor = const Color(0xFF9E9E9E),
       textStyle = null,
       iconSize = 64,
       spacing = 16,
       cardColor = null,
       cardBorderRadius = 24,
       cardPadding = const EdgeInsets.symmetric(horizontal: 24, vertical: 28);

  /// An icon shown above [text], for example `Icons.phonelink_erase`.
  final IconData? icon;

  /// A picture shown above [text], for example `AssetImage('assets/logo.png')`.
  /// It fits in an [iconSize] square.
  final ImageProvider? image;

  /// A line (or a few) of text, centred.
  final String? text;

  /// Fills the whole screen behind the content.
  final Color backgroundColor;

  /// Colour of [icon] and [text].
  final Color foregroundColor;

  /// Changes to the text style (size, weight, font...). Its colour, when set,
  /// wins over [foregroundColor].
  final TextStyle? textStyle;

  /// Size of [icon], or of the square [image] fits in.
  final double iconSize;

  /// Space between the icon or image and the text.
  final double spacing;

  /// When set, the icon or image and the text sit on a rounded card of this
  /// colour, as wide as the screen allows less a margin. No card when null.
  final Color? cardColor;

  /// Corner radius of the card (see [cardColor]).
  final double cardBorderRadius;

  /// Space between the card's edge and its icon and text (see [cardColor]).
  final EdgeInsetsGeometry cardPadding;

  /// Builds the content for [CapturePlaceholder.custom].
  final WidgetBuilder? builder;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CapturePlaceholder &&
          other.icon == icon &&
          other.image == image &&
          other.text == text &&
          other.backgroundColor == backgroundColor &&
          other.foregroundColor == foregroundColor &&
          other.textStyle == textStyle &&
          other.iconSize == iconSize &&
          other.spacing == spacing &&
          other.cardColor == cardColor &&
          other.cardBorderRadius == cardBorderRadius &&
          other.cardPadding == cardPadding &&
          other.builder == builder;

  @override
  int get hashCode => Object.hash(
    icon,
    image,
    text,
    backgroundColor,
    foregroundColor,
    textStyle,
    iconSize,
    spacing,
    cardColor,
    cardBorderRadius,
    cardPadding,
    builder,
  );

  @override
  String toString() => builder != null
      ? 'CapturePlaceholder.custom(backgroundColor: $backgroundColor)'
      : 'CapturePlaceholder(icon: $icon, image: $image, text: $text, '
            'backgroundColor: $backgroundColor, '
            'foregroundColor: $foregroundColor)';
}
