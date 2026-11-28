import 'package:pigeon/pigeon.dart';

// The interface between Dart and the Android (Kotlin) and iOS (Swift) code.
// After editing this file, regenerate and format the outputs:
//   dart run pigeon --input pigeon/messages.dart
//   dart format lib/src/messages.g.dart
// CI fails when the generated files don't match this file.

@ConfigurePigeon(
  PigeonOptions(
    dartPackageName: 'secure_screen_privacy',
    dartOut: 'lib/src/messages.g.dart',
    kotlinOut:
        'android/src/main/kotlin/com/mrrhak/secure_screen_privacy/Messages.g.kt',
    kotlinOptions: KotlinOptions(package: 'com.mrrhak.secure_screen_privacy'),
    swiftOut:
        'ios/secure_screen_privacy/Sources/secure_screen_privacy/Messages.g.swift',
  ),
)
/// How the App Switcher hides the app (see `AppSwitcherProtectionMode`).
enum AppSwitcherModeMessage { blur, image, color, imageBlur }

/// Blur strength for the blur modes (see `BlurIntensity`).
enum BlurIntensityMessage { ultraLight, light, medium, heavy }

/// The settings passed to `enableAppSwitcherProtection`.
class AppSwitcherOptionsMessage {
  AppSwitcherOptionsMessage({
    required this.mode,
    required this.blurIntensity,
    required this.color,
    required this.imageBackgroundColor,
  });

  AppSwitcherModeMessage mode;
  BlurIntensityMessage blurIntensity;

  /// ARGB colour for `color` mode.
  int color;

  /// ARGB colour behind the image for `image` mode.
  int imageBackgroundColor;
}

/// The picture shown in screenshots and screen recordings while capture
/// protection is on (iOS only), drawn by Dart from a `CapturePlaceholder`.
class CapturePlaceholderMessage {
  CapturePlaceholderMessage({
    required this.image,
    required this.scale,
    required this.backgroundColor,
  });

  /// PNG bytes of the centred content (icon, image and text).
  Uint8List image;

  /// Device pixels per point the PNG was drawn at.
  double scale;

  /// ARGB colour filling the rest of the screen.
  int backgroundColor;
}

/// One screenshot, reported when it happens.
class ScreenshotEventMessage {
  ScreenshotEventMessage({required this.timestampMillis});

  /// When it was detected, in milliseconds since the epoch.
  int timestampMillis;
}

/// A screen recording state change.
class ScreenRecordingEventMessage {
  ScreenRecordingEventMessage({
    this.isRecording,
    required this.timestampMillis,
  });

  /// Null when the platform can't tell (Android 14 and below).
  bool? isRecording;

  /// When it was detected, in milliseconds since the epoch.
  int timestampMillis;
}

/// Calls from Dart to the native plugin.
@HostApi()
abstract class SecureScreenPrivacyPluginApi {
  /// Returns the system version of the host platform.
  String getPlatformVersion();

  bool enableCaptureProtection();

  bool disableCaptureProtection();

  bool isCaptureProtectionEnabled();

  /// Shows [placeholder] instead of black in screenshots and recordings.
  /// Android accepts it and does nothing.
  bool setCapturePlaceholder(CapturePlaceholderMessage placeholder);

  /// Goes back to plain black in screenshots and recordings.
  bool clearCapturePlaceholder();

  bool enableAppSwitcherProtection(AppSwitcherOptionsMessage options);

  bool disableAppSwitcherProtection();

  bool isAppSwitcherProtectionEnabled();

  /// Turns off everything this plugin turned on: capture protection, app
  /// switcher protection and the capture placeholder. Sent once when Dart
  /// starts, so a hot restart doesn't leave native protection on while Dart
  /// thinks it is off. Leaves alone what the app set itself.
  bool reset();
}

/// Event streams from the native plugin. Each gets its own event channel and
/// its own stream handler on Android and iOS.
@EventChannelApi()
abstract class SecureScreenPrivacyEventApi {
  /// Starts screenshot detection while listened to.
  ScreenshotEventMessage screenshotEvents();

  /// Starts screen recording detection while listened to.
  ScreenRecordingEventMessage screenRecordingEvents();
}
