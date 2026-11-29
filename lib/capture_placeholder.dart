import 'package:flutter/widgets.dart';

/// What screenshots and screen recordings of the app show instead of plain
/// black while capture protection is on. **iOS only**: Android can't show
/// custom content there, so it accepts the placeholder and keeps blocking
/// screenshots and recording as before.
///
/// Set it once with `SecureScreenPrivacy.setCapturePlaceholder`, or per
/// route with `SecureRouteConfig.capturePlaceholder`.
///
/// The simple form shows an [icon] or [image] above [text] on a rounded
/// card. With nothing set, `const CapturePlaceholder()` is a dark card with a
/// crossed-out camera and "Due to security policy, the screenshot or screen
/// recording is restricted." on black. Change any part:
///
/// ```dart
/// const CapturePlaceholder(
///   icon: Icons.phonelink_erase, // or image: AssetImage('assets/logo.png')
///   text: 'Nothing to see here',
///   cardColor: Color(0xFF263238),
/// )
/// ```
///
/// Set [cardColor] to null for a card that follows the app's own light or
/// dark theme, or to a see-through colour (`Color(0x00000000)`) for no card.
/// The default icon comes from the Material icon font, so the app needs
/// `uses-material-design: true` in its pubspec, as Flutter apps have by
/// default.
///
/// [CapturePlaceholder.custom] shows any widget you build. The plugin draws
/// it into a picture once (and again when the system switches between light
/// and dark mode, so `MediaQuery.platformBrightnessOf(context)` works), then
/// iOS shows that picture centred in the safe area on [backgroundColor].
/// It is a still picture: animations and later state changes don't show.
@immutable
class CapturePlaceholder {
  /// An [icon] or [image] above [text], on a card. Pass null for any of
  /// them to leave it out; an [image] is shown instead of the [icon].
  const CapturePlaceholder({
    this.icon = defaultIcon,
    this.image,
    this.text = defaultText,
    this.backgroundColor = const Color(0xFF000000),
    this.foregroundColor,
    this.textStyle,
    this.iconSize = 40,
    this.spacing = 16,
    this.cardColor = defaultCardColor,
    this.cardBorderRadius = 24,
    this.cardPadding = const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
  }) : builder = null;

  /// The default [icon]: Material's `Icons.videocam_off_outlined`.
  static const IconData defaultIcon = IconData(
    0xf48b,
    fontFamily: 'MaterialIcons',
  );

  /// The default [text].
  static const String defaultText =
      'Due to security policy, the screenshot\nor screen recording is restricted.';

  /// The default [cardColor], a dark grey.
  static const Color defaultCardColor = Color(0xFF1C1C1E);

  /// Any widget, from [builder], centred on [backgroundColor].
  ///
  /// The widget gets loose constraints up to the screen's shorter side, so
  /// it fits in both portrait and landscape. Images in it are given up to
  /// two seconds to load before the picture is drawn.
  ///
  /// Two custom placeholders are equal only when [builder] is the same
  /// function, so make it a top-level or static function. An inline
  /// `(context) => ...` created in `build()` (say, in a route config map
  /// rebuilt there) is a new function each time: the drawing is never
  /// reused, and the placeholder is drawn again on every route change.
  const CapturePlaceholder.custom({
    required WidgetBuilder this.builder,
    this.backgroundColor = const Color(0xFF000000),
  }) : icon = null,
       image = null,
       text = null,
       foregroundColor = null,
       textStyle = null,
       iconSize = 64,
       spacing = 16,
       cardColor = null,
       cardBorderRadius = 24,
       cardPadding = const EdgeInsets.symmetric(horizontal: 24, vertical: 28);

  /// An icon shown above [text], for example `Icons.phonelink_erase`.
  /// Defaults to [defaultIcon]; null for none.
  final IconData? icon;

  /// A picture shown above [text], for example `AssetImage('assets/logo.png')`.
  /// It fits in an [iconSize] square, and is shown instead of [icon].
  final ImageProvider? image;

  /// A line (or a few) of text, centred. Defaults to [defaultText]; null
  /// for none.
  final String? text;

  /// Fills the whole screen behind the content.
  final Color backgroundColor;

  /// Colour of [icon] and [text]. When null: white or near-black, whichever
  /// reads best on the card (or on [backgroundColor] without one); on a
  /// card that follows the app's theme, the app's own icon or text colour.
  final Color? foregroundColor;

  /// Changes to the text style (size, weight, font...). Its colour, when set,
  /// wins over [foregroundColor].
  final TextStyle? textStyle;

  /// Size of [icon], or of the square [image] fits in.
  final double iconSize;

  /// Space between the icon or image and the text.
  final double spacing;

  /// Colour of the rounded card the icon or image and the text sit on, as
  /// wide as the screen allows less a 32 margin. Defaults to
  /// [defaultCardColor]. When null, the card follows the app's own light or
  /// dark theme (read from the app's icon or text colour, so it works in a
  /// `MaterialApp` and a `CupertinoApp`; else the device's mode).
  /// A see-through colour (`Color(0x00000000)`) shows no card.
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
            'foregroundColor: $foregroundColor, cardColor: $cardColor)';
}
