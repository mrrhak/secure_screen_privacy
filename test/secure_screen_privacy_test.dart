import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:secure_screen_privacy/secure_screen_privacy.dart';
import 'package:secure_screen_privacy/secure_screen_privacy_platform_interface.dart';
import 'package:secure_screen_privacy/secure_screen_privacy_pigeon.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class MockSecureScreenPrivacyPlatform
    with MockPlatformInterfaceMixin
    implements SecureScreenPrivacyPlatform {
  @override
  Future<String?> getPlatformVersion() => Future.value('42');

  @override
  Future<bool> enableCaptureProtection() => Future.value(true);

  @override
  Future<bool> disableCaptureProtection() => Future.value(true);

  @override
  Future<bool> isCaptureProtectionEnabled() => Future.value(true);

  @override
  Future<bool> setCapturePlaceholder({
    required Uint8List image,
    required double scale,
    required int backgroundColor,
  }) => Future.value(true);

  @override
  Future<bool> clearCapturePlaceholder() => Future.value(true);

  @override
  Future<bool> enableAppSwitcherProtection(
    AppSwitcherProtectionMode mode, {
    BlurIntensity blurIntensity = BlurIntensity.ultraLight,
    int color = 0xFF000000,
    int imageBackgroundColor = 0xFF000000,
  }) => Future.value(true);

  @override
  Future<bool> disableAppSwitcherProtection() => Future.value(true);

  @override
  Future<bool> isAppSwitcherProtectionEnabled() => Future.value(true);

  @override
  Stream<ScreenshotEvent> get screenshotEvents =>
      Stream.value(ScreenshotEvent(DateTime.fromMillisecondsSinceEpoch(0)));

  @override
  Stream<ScreenRecordingEvent> get screenRecordingEvents => Stream.value(
    ScreenRecordingEvent(
      ScreenRecordingState.recording,
      DateTime.fromMillisecondsSinceEpoch(0),
    ),
  );
}

void main() {
  final SecureScreenPrivacyPlatform initialPlatform =
      SecureScreenPrivacyPlatform.instance;

  test('$PigeonSecureScreenPrivacy is the default instance', () {
    expect(initialPlatform, isInstanceOf<PigeonSecureScreenPrivacy>());
  });

  test('getPlatformVersion', () async {
    SecureScreenPrivacy secureScreenPrivacyPlugin = SecureScreenPrivacy();
    MockSecureScreenPrivacyPlatform fakePlatform =
        MockSecureScreenPrivacyPlatform();
    SecureScreenPrivacyPlatform.instance = fakePlatform;

    expect(await secureScreenPrivacyPlugin.getPlatformVersion(), '42');
  });

  test('enableCaptureProtection', () async {
    SecureScreenPrivacy secureScreenPrivacyPlugin = SecureScreenPrivacy();
    SecureScreenPrivacyPlatform.instance = MockSecureScreenPrivacyPlatform();

    expect(await secureScreenPrivacyPlugin.enableCaptureProtection(), true);
  });

  test('disableCaptureProtection', () async {
    SecureScreenPrivacy secureScreenPrivacyPlugin = SecureScreenPrivacy();
    SecureScreenPrivacyPlatform.instance = MockSecureScreenPrivacyPlatform();

    expect(await secureScreenPrivacyPlugin.disableCaptureProtection(), true);
  });

  test('isCaptureProtectionEnabled', () async {
    SecureScreenPrivacy secureScreenPrivacyPlugin = SecureScreenPrivacy();
    SecureScreenPrivacyPlatform.instance = MockSecureScreenPrivacyPlatform();

    expect(await secureScreenPrivacyPlugin.isCaptureProtectionEnabled(), true);
  });

  test('enableAppSwitcherProtection', () async {
    SecureScreenPrivacy secureScreenPrivacyPlugin = SecureScreenPrivacy();
    SecureScreenPrivacyPlatform.instance = MockSecureScreenPrivacyPlatform();

    expect(
      await secureScreenPrivacyPlugin.enableAppSwitcherProtection(
        AppSwitcherProtectionMode.blur,
      ),
      true,
    );
  });

  test(
    'enableAppSwitcherProtection with a non-default blurIntensity',
    () async {
      SecureScreenPrivacy secureScreenPrivacyPlugin = SecureScreenPrivacy();
      SecureScreenPrivacyPlatform.instance = MockSecureScreenPrivacyPlatform();

      expect(
        await secureScreenPrivacyPlugin.enableAppSwitcherProtection(
          AppSwitcherProtectionMode.blur,
          blurIntensity: BlurIntensity.heavy,
        ),
        true,
      );
    },
  );

  test('disableAppSwitcherProtection', () async {
    SecureScreenPrivacy secureScreenPrivacyPlugin = SecureScreenPrivacy();
    SecureScreenPrivacyPlatform.instance = MockSecureScreenPrivacyPlatform();

    expect(
      await secureScreenPrivacyPlugin.disableAppSwitcherProtection(),
      true,
    );
  });

  test('isAppSwitcherProtectionEnabled', () async {
    SecureScreenPrivacy secureScreenPrivacyPlugin = SecureScreenPrivacy();
    SecureScreenPrivacyPlatform.instance = MockSecureScreenPrivacyPlatform();

    expect(
      await secureScreenPrivacyPlugin.isAppSwitcherProtectionEnabled(),
      true,
    );
  });

  test('screenshotEvents', () async {
    SecureScreenPrivacy secureScreenPrivacyPlugin = SecureScreenPrivacy();
    SecureScreenPrivacyPlatform.instance = MockSecureScreenPrivacyPlatform();

    expect(
      await secureScreenPrivacyPlugin.screenshotEvents.first,
      isA<ScreenshotEvent>(),
    );
  });

  test('screenRecordingEvents', () async {
    SecureScreenPrivacy secureScreenPrivacyPlugin = SecureScreenPrivacy();
    SecureScreenPrivacyPlatform.instance = MockSecureScreenPrivacyPlatform();

    expect(
      await secureScreenPrivacyPlugin.screenRecordingEvents.first,
      isA<ScreenRecordingEvent>(),
    );
  });

  group('a platform that overrides nothing', () {
    final platform = _EmptyPlatform();

    test('throws UnimplementedError for every method', () {
      expect(platform.getPlatformVersion, throwsUnimplementedError);
      expect(platform.enableCaptureProtection, throwsUnimplementedError);
      expect(platform.disableCaptureProtection, throwsUnimplementedError);
      expect(platform.isCaptureProtectionEnabled, throwsUnimplementedError);
      expect(
        () => platform.setCapturePlaceholder(
          image: Uint8List(0),
          scale: 1,
          backgroundColor: 0xFF000000,
        ),
        throwsUnimplementedError,
      );
      expect(platform.clearCapturePlaceholder, throwsUnimplementedError);
      expect(
        () => platform.enableAppSwitcherProtection(
          AppSwitcherProtectionMode.blur,
        ),
        throwsUnimplementedError,
      );
      expect(platform.disableAppSwitcherProtection, throwsUnimplementedError);
      expect(platform.isAppSwitcherProtectionEnabled, throwsUnimplementedError);
      expect(() => platform.screenshotEvents, throwsUnimplementedError);
      expect(() => platform.screenRecordingEvents, throwsUnimplementedError);
    });
  });
}

class _EmptyPlatform extends SecureScreenPrivacyPlatform {}
