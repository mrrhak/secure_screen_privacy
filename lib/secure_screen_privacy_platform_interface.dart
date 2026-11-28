import 'dart:typed_data';

import 'package:plugin_platform_interface/plugin_platform_interface.dart';

import 'app_switcher_protection_mode.dart';
import 'blur_intensity.dart';
import 'screen_recording_event.dart';
import 'screenshot_event.dart';
import 'secure_screen_privacy_pigeon.dart';

/// The interface that platform implementations of this plugin extend.
///
/// Apps use `SecureScreenPrivacy` instead.
abstract class SecureScreenPrivacyPlatform extends PlatformInterface {
  /// Constructs a SecureScreenPrivacyPlatform.
  SecureScreenPrivacyPlatform() : super(token: _token);

  static final Object _token = Object();

  static SecureScreenPrivacyPlatform _instance = PigeonSecureScreenPrivacy();

  /// The default instance of [SecureScreenPrivacyPlatform] to use.
  ///
  /// Defaults to [PigeonSecureScreenPrivacy].
  static SecureScreenPrivacyPlatform get instance => _instance;

  /// Platform-specific implementations should set this with their own
  /// platform-specific class that extends [SecureScreenPrivacyPlatform] when
  /// they register themselves.
  static set instance(SecureScreenPrivacyPlatform instance) {
    PlatformInterface.verifyToken(instance, _token);
    _instance = instance;
  }

  /// The OS name and version. See `SecureScreenPrivacy.getPlatformVersion`.
  Future<String?> getPlatformVersion() {
    throw UnimplementedError('platformVersion() has not been implemented.');
  }

  /// Blocks screenshots and screen recording. See
  /// `SecureScreenPrivacy.enableCaptureProtection`.
  Future<bool> enableCaptureProtection() {
    throw UnimplementedError(
      'enableCaptureProtection() has not been implemented.',
    );
  }

  /// Allows screenshots and screen recording again. See
  /// `SecureScreenPrivacy.disableCaptureProtection`.
  Future<bool> disableCaptureProtection() {
    throw UnimplementedError(
      'disableCaptureProtection() has not been implemented.',
    );
  }

  /// Whether capture protection is on.
  Future<bool> isCaptureProtectionEnabled() {
    throw UnimplementedError(
      'isCaptureProtectionEnabled() has not been implemented.',
    );
  }

  /// Shows [image] (PNG, drawn at [scale] pixels per point) centred on
  /// [backgroundColor] (ARGB) instead of black in screenshots and
  /// recordings. See `SecureScreenPrivacy.setCapturePlaceholder`.
  Future<bool> setCapturePlaceholder({
    required Uint8List image,
    required double scale,
    required int backgroundColor,
  }) {
    throw UnimplementedError(
      'setCapturePlaceholder() has not been implemented.',
    );
  }

  /// Goes back to plain black in screenshots and recordings.
  Future<bool> clearCapturePlaceholder() {
    throw UnimplementedError(
      'clearCapturePlaceholder() has not been implemented.',
    );
  }

  /// Hides the app in the App Switcher. See
  /// `SecureScreenPrivacy.enableAppSwitcherProtection`.
  Future<bool> enableAppSwitcherProtection(
    AppSwitcherProtectionMode mode, {
    BlurIntensity blurIntensity = BlurIntensity.ultraLight,
    int color = 0xFF000000,
    int imageBackgroundColor = 0xFF000000,
  }) {
    throw UnimplementedError(
      'enableAppSwitcherProtection() has not been implemented.',
    );
  }

  /// Shows the live app in the App Switcher again.
  Future<bool> disableAppSwitcherProtection() {
    throw UnimplementedError(
      'disableAppSwitcherProtection() has not been implemented.',
    );
  }

  /// Whether App Switcher protection is on.
  Future<bool> isAppSwitcherProtectionEnabled() {
    throw UnimplementedError(
      'isAppSwitcherProtectionEnabled() has not been implemented.',
    );
  }

  /// A broadcast stream of screenshot detections.
  ///
  /// Subscribing starts native screenshot detection; cancelling the last
  /// subscription stops it. There is no separate start/stop method.
  Stream<ScreenshotEvent> get screenshotEvents {
    throw UnimplementedError('screenshotEvents has not been implemented.');
  }

  /// A broadcast stream of screen recording state transitions.
  ///
  /// Subscribing starts native screen recording detection; cancelling the
  /// last subscription stops it. There is no separate start/stop method.
  Stream<ScreenRecordingEvent> get screenRecordingEvents {
    throw UnimplementedError('screenRecordingEvents has not been implemented.');
  }
}
