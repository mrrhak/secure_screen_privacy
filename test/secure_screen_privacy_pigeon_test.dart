import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:secure_screen_privacy/secure_screen_privacy.dart';
import 'package:secure_screen_privacy/secure_screen_privacy_pigeon.dart';
import 'package:secure_screen_privacy/src/messages.g.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const screenshotEventChannel = EventChannel(
    'dev.flutter.pigeon.secure_screen_privacy.SecureScreenPrivacyEventApi.screenshotEvents',
    pigeonMethodCodec,
  );
  const screenRecordingEventChannel = EventChannel(
    'dev.flutter.pigeon.secure_screen_privacy.SecureScreenPrivacyEventApi.screenRecordingEvents',
    pigeonMethodCodec,
  );

  late FakeSecureScreenPrivacyPluginApi api;
  late PigeonSecureScreenPrivacy platform;

  setUp(() {
    api = FakeSecureScreenPrivacyPluginApi();
    platform = PigeonSecureScreenPrivacy(api: api);
  });

  tearDown(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockStreamHandler(screenshotEventChannel, null);
    messenger.setMockStreamHandler(screenRecordingEventChannel, null);
  });

  void sendOnListen(EventChannel channel, Object event) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(
          channel,
          MockStreamHandler.inline(
            onListen: (arguments, events) => events.success(event),
          ),
        );
  }

  test('native state is reset once when Dart starts', () async {
    // As left behind by the app before a hot restart.
    final leftOver = FakeSecureScreenPrivacyPluginApi()
      ..captureProtection = true
      ..appSwitcherProtection = true;

    final restarted = PigeonSecureScreenPrivacy(api: leftOver);

    expect(leftOver.resets, 1);
    expect(await restarted.isCaptureProtectionEnabled(), isFalse);
    expect(await restarted.isAppSwitcherProtectionEnabled(), isFalse);
    await restarted.enableCaptureProtection();
    expect(leftOver.resets, 1);
  });

  test('a failed reset is ignored', () async {
    final failing = FakeSecureScreenPrivacyPluginApi()..resetThrows = true;

    final platform = PigeonSecureScreenPrivacy(api: failing);
    await Future<void>.delayed(Duration.zero);

    expect(failing.resets, 1);
    expect(await platform.enableCaptureProtection(), isTrue);
  });

  test('capture protection calls reach the host API', () async {
    expect(await platform.enableCaptureProtection(), true);
    expect(await platform.isCaptureProtectionEnabled(), true);
    expect(await platform.disableCaptureProtection(), true);
    expect(await platform.isCaptureProtectionEnabled(), false);
  });

  test('capture placeholder calls reach the host API', () async {
    final png = Uint8List.fromList([1, 2, 3]);
    expect(
      await platform.setCapturePlaceholder(
        image: png,
        scale: 3,
        backgroundColor: 0xFF101010,
      ),
      true,
    );
    expect(api.lastPlaceholder?.image, png);
    expect(api.lastPlaceholder?.scale, 3);
    expect(api.lastPlaceholder?.backgroundColor, 0xFF101010);

    expect(await platform.clearCapturePlaceholder(), true);
    expect(api.lastPlaceholder, isNull);
  });

  test('App Switcher protection calls reach the host API', () async {
    expect(
      await platform.enableAppSwitcherProtection(
        AppSwitcherProtectionMode.blur,
      ),
      true,
    );
    expect(await platform.isAppSwitcherProtectionEnabled(), true);
    expect(await platform.disableAppSwitcherProtection(), true);
    expect(await platform.isAppSwitcherProtectionEnabled(), false);
  });

  test('enableAppSwitcherProtection sends the defaults', () async {
    await platform.enableAppSwitcherProtection(AppSwitcherProtectionMode.blur);

    final options = api.lastOptions!;
    expect(options.mode, AppSwitcherModeMessage.blur);
    expect(options.blurIntensity, BlurIntensityMessage.ultraLight);
    expect(options.color, 0xFF000000);
    expect(options.imageBackgroundColor, 0xFF000000);
  });

  test('enableAppSwitcherProtection maps every mode', () async {
    const expected = {
      AppSwitcherProtectionMode.blur: AppSwitcherModeMessage.blur,
      AppSwitcherProtectionMode.image: AppSwitcherModeMessage.image,
      AppSwitcherProtectionMode.color: AppSwitcherModeMessage.color,
      AppSwitcherProtectionMode.imageBlur: AppSwitcherModeMessage.imageBlur,
    };
    expect(expected.keys, containsAll(AppSwitcherProtectionMode.values));
    for (final entry in expected.entries) {
      await platform.enableAppSwitcherProtection(entry.key);
      expect(api.lastOptions!.mode, entry.value);
    }
  });

  test('enableAppSwitcherProtection maps every blur intensity', () async {
    const expected = {
      BlurIntensity.ultraLight: BlurIntensityMessage.ultraLight,
      BlurIntensity.light: BlurIntensityMessage.light,
      BlurIntensity.medium: BlurIntensityMessage.medium,
      BlurIntensity.heavy: BlurIntensityMessage.heavy,
    };
    expect(expected.keys, containsAll(BlurIntensity.values));
    for (final entry in expected.entries) {
      await platform.enableAppSwitcherProtection(
        AppSwitcherProtectionMode.imageBlur,
        blurIntensity: entry.key,
      );
      expect(api.lastOptions!.blurIntensity, entry.value);
    }
  });

  test('enableAppSwitcherProtection sends the colours', () async {
    await platform.enableAppSwitcherProtection(
      AppSwitcherProtectionMode.image,
      color: 0xFF112233,
      imageBackgroundColor: 0xFF445566,
    );

    expect(api.lastOptions!.color, 0xFF112233);
    expect(api.lastOptions!.imageBackgroundColor, 0xFF445566);
  });

  test('without a native plugin, calls throw a channel-error', () async {
    final unconnected = PigeonSecureScreenPrivacy();

    await expectLater(
      unconnected.enableCaptureProtection(),
      throwsA(
        isA<PlatformException>().having((e) => e.code, 'code', 'channel-error'),
      ),
    );
  });

  test('screenshotEvents maps the native event', () async {
    sendOnListen(
      screenshotEventChannel,
      ScreenshotEventMessage(timestampMillis: 1752150000000),
    );

    final event = await platform.screenshotEvents.first;

    expect(event.timestamp, DateTime.fromMillisecondsSinceEpoch(1752150000000));
  });

  test('screenshotEvents is the same stream on every read', () {
    expect(
      identical(platform.screenshotEvents, platform.screenshotEvents),
      true,
    );
    expect(
      identical(platform.screenRecordingEvents, platform.screenRecordingEvents),
      true,
    );
  });

  for (final (isRecording, state) in [
    (true, ScreenRecordingState.recording),
    (false, ScreenRecordingState.notRecording),
    (null, ScreenRecordingState.unknown),
  ]) {
    test('screenRecordingEvents maps isRecording $isRecording to '
        '${state.name}', () async {
      sendOnListen(
        screenRecordingEventChannel,
        ScreenRecordingEventMessage(
          isRecording: isRecording,
          timestampMillis: 1752150000000,
        ),
      );

      final event = await platform.screenRecordingEvents.first;

      expect(event.state, state);
      expect(event.isRecording, isRecording == true);
      expect(
        event.timestamp,
        DateTime.fromMillisecondsSinceEpoch(1752150000000),
      );
    });
  }

  group('screenRecordingEvents for more than one listener', () {
    // Native sends the current state once, when the first Dart listener
    // subscribes (the stream is broadcast), and then only changes.
    late List<MockStreamHandlerEventSink> sinks;
    late int listens;

    setUp(() {
      sinks = [];
      listens = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockStreamHandler(
            screenRecordingEventChannel,
            MockStreamHandler.inline(
              onListen: (arguments, events) {
                listens++;
                sinks.add(events);
                events.success(
                  ScreenRecordingEventMessage(
                    isRecording: listens.isOdd,
                    timestampMillis: listens,
                  ),
                );
              },
            ),
          );
    });

    Future<void> settle() => Future<void>.delayed(Duration.zero);

    test('a second listener gets the current state first', () async {
      final first = <ScreenRecordingState>[];
      final second = <ScreenRecordingState>[];
      final a = platform.screenRecordingEvents.listen(
        (e) => first.add(e.state),
      );
      await settle();
      final b = platform.screenRecordingEvents.listen(
        (e) => second.add(e.state),
      );
      await settle();

      expect(listens, 1);
      expect(first, [ScreenRecordingState.recording]);
      expect(second, [ScreenRecordingState.recording]);

      // A change reaches both, and is what the next listener starts with.
      sinks.single.success(
        ScreenRecordingEventMessage(isRecording: false, timestampMillis: 9),
      );
      await settle();
      final third = <ScreenRecordingState>[];
      final c = platform.screenRecordingEvents.listen(
        (e) => third.add(e.state),
      );
      await settle();

      expect(first, [
        ScreenRecordingState.recording,
        ScreenRecordingState.notRecording,
      ]);
      expect(second, first);
      expect(third, [ScreenRecordingState.notRecording]);
      await Future.wait([a.cancel(), b.cancel(), c.cancel()]);
    });

    test(
      'after every listener left, a new one gets only the fresh state',
      () async {
        final sub = platform.screenRecordingEvents.listen((_) {});
        await settle();
        await sub.cancel();
        await settle();

        final later = <ScreenRecordingState>[];
        final again = platform.screenRecordingEvents.listen(
          (e) => later.add(e.state),
        );
        await settle();

        expect(listens, 2);
        expect(later, [ScreenRecordingState.notRecording]);
        await again.cancel();
      },
    );

    // A stream that ends cancels its subscription, so the listener is
    // counted out as when it cancels itself.
    test('a stream native ended is not replayed to a later listener', () async {
      final done = Completer<void>();
      final sub = platform.screenRecordingEvents.listen(
        (_) {},
        onDone: done.complete,
      );
      await settle();
      sinks.single.endOfStream();
      await done.future;

      final later = <ScreenRecordingState>[];
      final again = platform.screenRecordingEvents.listen(
        (e) => later.add(e.state),
      );
      await settle();

      // The ended stream's "recording" isn't replayed as if it were current.
      expect(later, isEmpty);
      await Future.wait([sub.cancel(), again.cancel()]);
    });

    test('errors from native reach every listener', () async {
      final errors = <Object>[];
      final a = platform.screenRecordingEvents.listen(
        (_) {},
        onError: errors.add,
      );
      await settle();
      sinks.single.error(code: 'boom');
      await settle();

      expect(errors.single, isA<PlatformException>());
      await a.cancel();
    });
  });
}

/// Fake host API that keeps the protection state and the last options sent.
class FakeSecureScreenPrivacyPluginApi implements SecureScreenPrivacyPluginApi {
  bool captureProtection = false;
  bool appSwitcherProtection = false;
  AppSwitcherOptionsMessage? lastOptions;
  CapturePlaceholderMessage? lastPlaceholder;

  @override
  Future<bool> enableCaptureProtection() async => captureProtection = true;

  @override
  Future<bool> disableCaptureProtection() async {
    captureProtection = false;
    return true;
  }

  @override
  Future<bool> isCaptureProtectionEnabled() async => captureProtection;

  @override
  Future<bool> setCapturePlaceholder(
    CapturePlaceholderMessage placeholder,
  ) async {
    lastPlaceholder = placeholder;
    return true;
  }

  @override
  Future<bool> clearCapturePlaceholder() async {
    lastPlaceholder = null;
    return true;
  }

  @override
  Future<bool> enableAppSwitcherProtection(
    AppSwitcherOptionsMessage options,
  ) async {
    lastOptions = options;
    return appSwitcherProtection = true;
  }

  @override
  Future<bool> disableAppSwitcherProtection() async {
    appSwitcherProtection = false;
    return true;
  }

  @override
  Future<bool> isAppSwitcherProtectionEnabled() async => appSwitcherProtection;

  int resets = 0;
  bool resetThrows = false;

  @override
  Future<bool> reset() async {
    resets++;
    if (resetThrows) throw PlatformException(code: 'channel-error');
    captureProtection = false;
    appSwitcherProtection = false;
    lastPlaceholder = null;
    return true;
  }

  @override
  // ignore: non_constant_identifier_names
  BinaryMessenger? get pigeonVar_binaryMessenger => null;

  @override
  // ignore: non_constant_identifier_names
  String get pigeonVar_messageChannelSuffix => '';
}
