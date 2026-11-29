import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
// Only to check the default icon against Material's own (the plugin itself
// can't import Material).
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as material show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:secure_screen_privacy/secure_screen_privacy.dart';
import 'package:secure_screen_privacy/secure_screen_privacy_platform_interface.dart';
import 'package:secure_screen_privacy/src/capture_placeholder_controller.dart';
import 'package:secure_screen_privacy/src/capture_placeholder_renderer.dart';

class _PlaceholderPlatform extends SecureScreenPrivacyPlatform
    with MockPlatformInterfaceMixin {
  final List<String> calls = [];
  Uint8List? lastImage;

  @override
  Future<bool> setCapturePlaceholder({
    required Uint8List image,
    required double scale,
    required int backgroundColor,
  }) async {
    lastImage = image;
    calls.add('set(0x${backgroundColor.toRadixString(16).toUpperCase()})');
    return true;
  }

  @override
  Future<bool> clearCapturePlaceholder() async {
    calls.add('clear');
    return true;
  }

  @override
  Future<bool> enableCaptureProtection() async {
    calls.add('enable');
    return true;
  }

  @override
  Future<bool> disableCaptureProtection() async {
    calls.add('disable');
    return true;
  }

  @override
  Future<bool> enableAppSwitcherProtection(
    AppSwitcherProtectionMode mode, {
    BlurIntensity blurIntensity = BlurIntensity.ultraLight,
    int color = 0xFF000000,
    int imageBackgroundColor = 0xFF000000,
  }) async {
    calls.add('switcher(${mode.name})');
    return true;
  }

  @override
  Future<bool> disableAppSwitcherProtection() async => true;
}

// An image that never finishes loading, like a server that never answers.
class _NeverLoadingImage extends ImageProvider<_NeverLoadingImage> {
  @override
  Future<_NeverLoadingImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_NeverLoadingImage>(this);

  @override
  ImageStreamCompleter loadImage(
    _NeverLoadingImage key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(Completer<ImageInfo>().future);
}

// A one-pixel-per-unit fake picture, named so tests can tell which
// placeholder (and brightness) it was drawn for.
class _FakeRenderer {
  final List<String> drawn = [];

  Future<RenderedCapturePlaceholder> call(
    CapturePlaceholder placeholder,
    Brightness brightness,
  ) async {
    drawn.add('${placeholder.text ?? 'custom'}/${brightness.name}');
    return RenderedCapturePlaceholder(Uint8List.fromList([1, 2, 3]), 3);
  }
}

Route<void> _page(String name) => PageRouteBuilder<void>(
  settings: RouteSettings(name: name),
  pageBuilder: (_, _, _) => const SizedBox(),
);

const _lock = CapturePlaceholder(
  text: 'Nothing to see here',
  backgroundColor: Color(0xFF000000),
);
const _pay = CapturePlaceholder(
  text: 'Payment hidden',
  backgroundColor: Color(0xFF102030),
);

// App strings, as an app's generated AppLocalizations would give them.
class _Strings {
  const _Strings(this.locked);
  final String locked;
}

class _StringsDelegate extends LocalizationsDelegate<_Strings> {
  const _StringsDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<_Strings> load(Locale locale) =>
      SynchronousFuture(_Strings('locked (${locale.languageCode})'));

  @override
  bool shouldReload(_StringsDelegate old) => false;
}

// Right-to-left widgets localizations, as GlobalWidgetsLocalizations gives
// for Arabic.
class _RtlWidgetsDelegate extends LocalizationsDelegate<WidgetsLocalizations> {
  const _RtlWidgetsDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<WidgetsLocalizations> load(Locale locale) =>
      SynchronousFuture(const _RtlWidgetsLocalizations());

  @override
  bool shouldReload(_RtlWidgetsDelegate old) => false;
}

class _RtlWidgetsLocalizations extends DefaultWidgetsLocalizations {
  const _RtlWidgetsLocalizations();

  @override
  TextDirection get textDirection => TextDirection.rtl;
}

Widget _app({required Widget home, Color? iconColor}) => WidgetsApp(
  color: const Color(0xFF000000),
  locale: const Locale('ar'),
  supportedLocales: const [Locale('ar')],
  localizationsDelegates: const [_StringsDelegate(), _RtlWidgetsDelegate()],
  builder: iconColor == null
      ? null
      : (context, child) => IconTheme(
          data: IconThemeData(color: iconColor),
          child: child!,
        ),
  onGenerateRoute: (settings) =>
      PageRouteBuilder<void>(pageBuilder: (_, _, _) => home),
);

// An app that switches its own language and icon colour, as an app with
// its own language picker or dark mode setting does.
Widget _switchingApp(ValueNotifier<(Locale, Color)> settings) =>
    ValueListenableBuilder<(Locale, Color)>(
      valueListenable: settings,
      builder: (context, value, _) => WidgetsApp(
        color: const Color(0xFF000000),
        locale: value.$1,
        supportedLocales: const [Locale('en'), Locale('ar')],
        localizationsDelegates: const [_StringsDelegate()],
        builder: (context, child) => IconTheme(
          data: IconThemeData(color: value.$2),
          child: child!,
        ),
        onGenerateRoute: (settings) =>
            PageRouteBuilder<void>(pageBuilder: (_, _, _) => const SizedBox()),
      ),
    );

// An icon theme of a subclass, as Cupertino's `CupertinoIconThemeData`.
class _AccentIconThemeData extends IconThemeData {
  const _AccentIconThemeData(Color color) : super(color: color);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _PlaceholderPlatform platform;
  late SecureScreenPrivacyPlatform original;
  late _FakeRenderer renderer;

  setUp(() {
    original = SecureScreenPrivacyPlatform.instance;
    platform = _PlaceholderPlatform();
    SecureScreenPrivacyPlatform.instance = platform;
    renderer = _FakeRenderer();
    CapturePlaceholderController.reset(
      renderer: renderer.call,
      platform: TargetPlatform.iOS,
    );
  });

  tearDown(() {
    CapturePlaceholderController.reset();
    SecureScreenPrivacyPlatform.instance = original;
  });

  group('CapturePlaceholder', () {
    test('equal when every field is equal', () {
      expect(
        const CapturePlaceholder(text: 'a', iconSize: 40),
        const CapturePlaceholder(text: 'a', iconSize: 40),
      );
      expect(
        const CapturePlaceholder(text: 'a').hashCode,
        const CapturePlaceholder(text: 'a').hashCode,
      );
      expect(
        const CapturePlaceholder(text: 'a'),
        isNot(const CapturePlaceholder(text: 'b')),
      );
      expect(
        const CapturePlaceholder(text: 'a'),
        isNot(
          const CapturePlaceholder(
            text: 'a',
            backgroundColor: Color(0xFFFFFFFF),
          ),
        ),
      );
    });

    test('the card fields take part in equality', () {
      const card = CapturePlaceholder(text: 'a', cardColor: Color(0xFF1C1C1E));
      expect(
        card,
        const CapturePlaceholder(text: 'a', cardColor: Color(0xFF1C1C1E)),
      );
      expect(
        card.hashCode,
        const CapturePlaceholder(
          text: 'a',
          cardColor: Color(0xFF1C1C1E),
        ).hashCode,
      );
      expect(card, isNot(const CapturePlaceholder(text: 'a', cardColor: null)));
      expect(
        card,
        isNot(
          const CapturePlaceholder(
            text: 'a',
            cardColor: Color(0xFF1C1C1E),
            cardBorderRadius: 8,
          ),
        ),
      );
      expect(
        card,
        isNot(
          const CapturePlaceholder(
            text: 'a',
            cardColor: Color(0xFF1C1C1E),
            cardPadding: EdgeInsets.all(8),
          ),
        ),
      );
    });

    test('custom placeholders are equal only with the same builder', () {
      Widget build(BuildContext context) => const SizedBox();
      expect(
        CapturePlaceholder.custom(builder: build),
        CapturePlaceholder.custom(builder: build),
      );
      expect(
        CapturePlaceholder.custom(builder: build),
        isNot(CapturePlaceholder.custom(builder: (_) => const SizedBox())),
      );
    });

    test('toString names the kind and its main fields', () {
      expect(
        _lock.toString(),
        'CapturePlaceholder(icon: ${CapturePlaceholder.defaultIcon}, '
        'image: null, text: Nothing to see here, '
        'backgroundColor: ${_lock.backgroundColor}, '
        'foregroundColor: null, '
        'cardColor: ${CapturePlaceholder.defaultCardColor})',
      );
      expect(
        CapturePlaceholder.custom(builder: (_) => const SizedBox()).toString(),
        startsWith('CapturePlaceholder.custom(backgroundColor: '),
      );
    });

    test('by default: the security policy message on a dark card', () {
      const placeholder = CapturePlaceholder();
      expect(
        placeholder.icon,
        const IconData(0xf48b, fontFamily: 'MaterialIcons'),
      );
      // The hard-coded code point is still Material's videocam_off_outlined,
      // so an icon font update can't quietly show another glyph.
      expect(
        CapturePlaceholder.defaultIcon.codePoint,
        material.Icons.videocam_off_outlined.codePoint,
      );
      expect(
        CapturePlaceholder.defaultIcon.fontFamily,
        material.Icons.videocam_off_outlined.fontFamily,
      );
      expect(
        placeholder.text,
        'Due to security policy, the screenshot\nor screen recording is restricted.',
      );
      expect(placeholder.backgroundColor, const Color(0xFF000000));
      expect(placeholder.foregroundColor, isNull);
      expect(placeholder.cardColor, const Color(0xFF1C1C1E));
      expect(placeholder.iconSize, 40);
      // Each part can be left out.
      const bare = CapturePlaceholder(icon: null, text: null);
      expect(bare.icon, isNull);
      expect(bare.text, isNull);
    });
  });

  group('setCapturePlaceholder', () {
    test('sends the drawn picture and the background colour', () async {
      expect(await SecureScreenPrivacy().setCapturePlaceholder(_pay), true);

      expect(platform.calls, ['set(0xFF102030)']);
      expect(platform.lastImage, [1, 2, 3]);
    });

    test('the same placeholder again sends nothing', () async {
      await SecureScreenPrivacy().setCapturePlaceholder(_lock);
      await SecureScreenPrivacy().setCapturePlaceholder(_lock);

      expect(platform.calls, ['set(0xFF000000)']);
      expect(renderer.drawn, ['Nothing to see here/light']);
    });

    test('null goes back to black', () async {
      await SecureScreenPrivacy().setCapturePlaceholder(_lock);
      await SecureScreenPrivacy().setCapturePlaceholder(null);

      expect(platform.calls, ['set(0xFF000000)', 'clear']);
    });

    test('null with nothing set sends nothing', () async {
      await SecureScreenPrivacy().setCapturePlaceholder(null);

      expect(platform.calls, isEmpty);
    });

    test('quick calls: the last one wins', () async {
      final plugin = SecureScreenPrivacy();
      final first = plugin.setCapturePlaceholder(_lock);
      final second = plugin.setCapturePlaceholder(_pay);
      await Future.wait([first, second]);

      // The first call already sees the newer request, so the older one is
      // never drawn or sent.
      expect(platform.calls, ['set(0xFF102030)']);
      expect(renderer.drawn, ['Payment hidden/light']);
    });

    test('a failed call does not block later ones', () async {
      CapturePlaceholderController.reset(
        platform: TargetPlatform.iOS,
        renderer: (placeholder, brightness) async =>
            throw StateError('no view'),
      );
      await expectLater(
        SecureScreenPrivacy().setCapturePlaceholder(_lock),
        throwsStateError,
      );

      CapturePlaceholderController.reset(
        renderer: renderer.call,
        platform: TargetPlatform.iOS,
      );
      await SecureScreenPrivacy().setCapturePlaceholder(_pay);
      expect(platform.calls, ['set(0xFF102030)']);
    });

    testWidgets('a custom placeholder is drawn again in dark mode', (
      tester,
    ) async {
      final custom = CapturePlaceholder.custom(
        builder: (_) => const SizedBox(),
      );
      await SecureScreenPrivacy().setCapturePlaceholder(custom);
      expect(renderer.drawn, ['custom/light']);

      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await tester.pump();

      expect(renderer.drawn, ['custom/light', 'custom/dark']);
      expect(platform.calls, ['set(0xFF000000)', 'set(0xFF000000)']);
    });

    testWidgets('a simple placeholder is not drawn again in dark mode', (
      tester,
    ) async {
      await SecureScreenPrivacy().setCapturePlaceholder(_lock);

      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await tester.pump();

      expect(renderer.drawn, ['Nothing to see here/light']);
      expect(platform.calls, ['set(0xFF000000)']);
    });

    testWidgets('a placeholder is drawn again when the language changes', (
      tester,
    ) async {
      await SecureScreenPrivacy().setCapturePlaceholder(_lock);

      tester.platformDispatcher.localeTestValue = const Locale('ar');
      addTearDown(tester.platformDispatcher.clearLocaleTestValue);
      await tester.pump();

      // Before, it kept the old language until the app restarted.
      expect(renderer.drawn, [
        'Nothing to see here/light',
        'Nothing to see here/light',
      ]);
      expect(platform.calls, ['set(0xFF000000)', 'set(0xFF000000)']);
    });

    testWidgets('a placeholder is drawn again when the font size changes', (
      tester,
    ) async {
      await SecureScreenPrivacy().setCapturePlaceholder(_lock);

      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pump();

      expect(renderer.drawn, hasLength(2));
      expect(platform.calls, ['set(0xFF000000)', 'set(0xFF000000)']);
    });

    testWidgets('a placeholder is drawn again when the app switches its '
        'own language', (tester) async {
      final settings = ValueNotifier((
        const Locale('en'),
        const Color(0xFF000000),
      ));
      addTearDown(settings.dispose);
      await tester.pumpWidget(_switchingApp(settings));
      await SecureScreenPrivacy().setCapturePlaceholder(_lock);
      await tester.pump();
      expect(renderer.drawn, hasLength(1));

      settings.value = (const Locale('ar'), settings.value.$2);
      await tester.pump();
      await tester.pump();

      // Before, only a device language change drew it again.
      expect(renderer.drawn, hasLength(2));
      expect(platform.calls, ['set(0xFF000000)', 'set(0xFF000000)']);
    });

    testWidgets('a custom placeholder is drawn again when the app switches '
        'its own theme', (tester) async {
      final settings = ValueNotifier((
        const Locale('en'),
        const Color(0xFF000000),
      ));
      addTearDown(settings.dispose);
      await tester.pumpWidget(_switchingApp(settings));
      await SecureScreenPrivacy().setCapturePlaceholder(
        CapturePlaceholder.custom(builder: (_) => const SizedBox()),
      );
      await tester.pump();

      // A rebuild with the same theme is not a change.
      settings.value = (settings.value.$1, const Color(0xFF000000));
      await tester.pump();
      await tester.pump();
      expect(renderer.drawn, ['custom/light']);

      settings.value = (settings.value.$1, const Color(0xFFFFFFFF));
      await tester.pump();
      await tester.pump();
      expect(renderer.drawn, ['custom/light', 'custom/light']);
    });

    testWidgets('a card that follows the theme is drawn again for an app '
        'theme and for dark mode', (tester) async {
      final settings = ValueNotifier((
        const Locale('en'),
        const Color(0xFF000000),
      ));
      addTearDown(settings.dispose);
      await tester.pumpWidget(_switchingApp(settings));
      await SecureScreenPrivacy().setCapturePlaceholder(
        const CapturePlaceholder(cardColor: null),
      );
      await tester.pump();

      settings.value = (settings.value.$1, const Color(0xFFFFFFFF));
      await tester.pump();
      await tester.pump();
      expect(renderer.drawn, hasLength(2));

      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await tester.pump();
      expect(renderer.drawn, hasLength(3));
      expect(renderer.drawn.last, endsWith('/dark'));
    });

    testWidgets('a simple placeholder is not drawn again for an app theme', (
      tester,
    ) async {
      final settings = ValueNotifier((
        const Locale('en'),
        const Color(0xFF000000),
      ));
      addTearDown(settings.dispose);
      await tester.pumpWidget(_switchingApp(settings));
      await SecureScreenPrivacy().setCapturePlaceholder(_lock);
      await tester.pump();

      settings.value = (settings.value.$1, const Color(0xFFFFFFFF));
      await tester.pump();
      await tester.pump();

      // Its own colours and text style replace the app's themes.
      expect(renderer.drawn, hasLength(1));
    });

    testWidgets('app themes are equal only when no theme changed', (
      tester,
    ) async {
      Future<AppThemes> themesUnder(Widget Function(Widget) wrap) async {
        late BuildContext inside;
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: wrap(
              Builder(
                builder: (context) {
                  inside = context;
                  return const SizedBox();
                },
              ),
            ),
          ),
        );
        return AppThemes.of(inside);
      }

      Widget icons(double size, Widget child) => IconTheme(
        data: IconThemeData(size: size),
        child: child,
      );

      final themes = await themesUnder((child) => icons(1, child));
      expect(themes, themes);
      final same = await themesUnder((child) => icons(1, child));
      expect(themes, same);
      expect(themes.hashCode, same.hashCode);
      expect(themes, isNot(await themesUnder((child) => icons(2, child))));
      expect(
        themes,
        isNot(
          await themesUnder(
            (child) => DefaultTextStyle(style: const TextStyle(), child: child),
          ),
        ),
      );
      expect(themes, isNot(await themesUnder((child) => child)));
      expect(themes, isNot(Object()));
    });

    testWidgets('without a placeholder, a language change sends nothing', (
      tester,
    ) async {
      await SecureScreenPrivacy().setCapturePlaceholder(_lock);
      await SecureScreenPrivacy().setCapturePlaceholder(null);

      tester.platformDispatcher.localeTestValue = const Locale('ar');
      addTearDown(tester.platformDispatcher.clearLocaleTestValue);
      await tester.pump();

      expect(renderer.drawn, hasLength(1));
      expect(platform.calls, ['set(0xFF000000)', 'clear']);
    });
  });

  group('on Android', () {
    setUp(() {
      CapturePlaceholderController.reset(
        renderer: renderer.call,
        platform: TargetPlatform.android,
      );
    });

    test('nothing is drawn or sent, and the call succeeds', () async {
      expect(await SecureScreenPrivacy().setCapturePlaceholder(_lock), isTrue);
      expect(await SecureScreenPrivacy().setCapturePlaceholder(null), isTrue);

      expect(renderer.drawn, isEmpty);
      expect(platform.calls, isEmpty);
    });

    test(
      'a route placeholder is not drawn, protection still goes on',
      () async {
        final observer = SecureScreenPrivacyNavigatorObserver(
          policies: {
            '/pay': const SecureRouteConfig(
              captureProtection: true,
              capturePlaceholder: _pay,
            ),
          },
        );
        observer.didPush(_page('/pay'), null);
        await Future<void>.delayed(Duration.zero);

        expect(renderer.drawn, isEmpty);
        expect(platform.calls, ['enable']);
      },
    );
  });

  group('controller details', () {
    test('keeps the last eight pictures, oldest dropped first', () async {
      final plugin = SecureScreenPrivacy();
      final many = [
        for (var i = 0; i < 9; i++)
          CapturePlaceholder(
            text: 'p$i',
            backgroundColor: const Color(0xFF000000),
          ),
      ];
      for (final placeholder in many) {
        await plugin.setCapturePlaceholder(placeholder);
      }
      // The newest is still kept, the first one was dropped.
      await plugin.setCapturePlaceholder(many.last);
      await plugin.setCapturePlaceholder(many[1]);
      expect(renderer.drawn.length, 9);
      await plugin.setCapturePlaceholder(many.first);
      expect(renderer.drawn.length, 10);
      expect(renderer.drawn.last, 'p0/light');
    });

    testWidgets('a failed redraw in dark mode is reported, not thrown', (
      tester,
    ) async {
      CapturePlaceholderController.reset(
        platform: TargetPlatform.iOS,
        renderer: (placeholder, brightness) async {
          if (brightness == Brightness.dark) throw StateError('no view');
          return renderer(placeholder, brightness);
        },
      );
      await SecureScreenPrivacy().setCapturePlaceholder(
        CapturePlaceholder.custom(builder: (_) => const SizedBox()),
      );

      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await tester.pump();
      // Later frames don't try the failed drawing again.
      await tester.pump();
      await tester.pump();

      final error = tester.takeException();
      expect(error, isStateError);
      expect(platform.calls, ['set(0xFF000000)']);
    });

    testWidgets('by default it draws for the app view', (tester) async {
      CapturePlaceholderController.reset(platform: TargetPlatform.iOS);
      await tester.runAsync(
        () => SecureScreenPrivacy().setCapturePlaceholder(_lock),
      );
      expect(platform.calls, ['set(0xFF000000)']);
      expect(platform.lastImage, isNotEmpty);
    });

    testWidgets('by default a custom widget gets the app\'s strings', (
      tester,
    ) async {
      CapturePlaceholderController.reset(platform: TargetPlatform.iOS);
      String? seen;
      await tester.pumpWidget(_app(home: const SizedBox()));
      await tester.runAsync(
        () => SecureScreenPrivacy().setCapturePlaceholder(
          CapturePlaceholder.custom(
            builder: (context) {
              seen = Localizations.of<_Strings>(context, _Strings)?.locked;
              return const SizedBox(width: 10, height: 10);
            },
          ),
        ),
      );
      expect(seen, 'locked (ar)');
      expect(platform.calls, ['set(0xFF000000)']);
      // Otherwise the app leaving the tree at the end draws it again.
      await tester.runAsync(
        () => SecureScreenPrivacy().setCapturePlaceholder(null),
      );
    });

    testWidgets('the app context is the first Navigator, if any', (
      tester,
    ) async {
      expect(placeholderAppContext(null), isNull);
      await tester.pumpWidget(const SizedBox());
      expect(placeholderAppContext(tester.binding.rootElement), isNull);

      await tester.pumpWidget(_app(home: const SizedBox()));
      final context = placeholderAppContext(tester.binding.rootElement);
      expect(context, isA<StatefulElement>());
      expect((context! as StatefulElement).state, isA<NavigatorState>());
    });

    testWidgets('the view: the app view, else the first, else an error', (
      tester,
    ) async {
      final view = tester.view;
      expect(placeholderView(view, const []), same(view));
      expect(placeholderView(null, [view]), same(view));
      expect(() => placeholderView(null, const []), throwsStateError);
    });
  });

  group('per-route placeholders', () {
    test('set after protection turns on, and undone after', () async {
      await SecureScreenPrivacy().setCapturePlaceholder(_lock);
      platform.calls.clear();
      final observer = SecureScreenPrivacyNavigatorObserver(
        policies: {
          '/pay': const SecureRouteConfig(
            captureProtection: true,
            capturePlaceholder: _pay,
          ),
          '/pin': const SecureRouteConfig(captureProtection: true),
        },
      );
      final home = _page('/home');
      final pay = _page('/pay');
      final pin = _page('/pin');

      observer.didPush(home, null);
      observer.didPush(pay, home);
      await Future<void>.delayed(Duration.zero);
      expect(platform.calls, ['disable', 'enable', 'set(0xFF102030)']);

      platform.calls.clear();
      observer.didPush(pin, pay);
      await Future<void>.delayed(Duration.zero);
      // Back to the app-wide one, drawn earlier and reused.
      expect(platform.calls, ['enable', 'set(0xFF000000)']);
      expect(renderer.drawn, [
        'Nothing to see here/light',
        'Payment hidden/light',
      ]);
    });

    test('protection goes on without waiting for the drawing', () async {
      final drawing = Completer<RenderedCapturePlaceholder>();
      CapturePlaceholderController.reset(
        platform: TargetPlatform.iOS,
        renderer: (placeholder, brightness) => drawing.future,
      );
      final observer = SecureScreenPrivacyNavigatorObserver(
        policies: {
          '/pay': const SecureRouteConfig(
            captureProtection: true,
            capturePlaceholder: _pay,
          ),
        },
      );

      observer.didPush(_page('/pay'), null);
      await Future<void>.delayed(Duration.zero);
      // Before, nothing was sent until the drawing was done.
      expect(platform.calls, ['enable']);

      drawing.complete(RenderedCapturePlaceholder(Uint8List(1), 1));
      await Future<void>.delayed(Duration.zero);
      expect(platform.calls, ['enable', 'set(0xFF102030)']);
    });

    test(
      'App Switcher protection goes on without waiting for the drawing',
      () async {
        final drawing = Completer<RenderedCapturePlaceholder>();
        CapturePlaceholderController.reset(
          platform: TargetPlatform.iOS,
          renderer: (placeholder, brightness) => drawing.future,
        );
        final observer = SecureScreenPrivacyNavigatorObserver(
          policies: {
            '/pay': const SecureRouteConfig(
              captureProtection: true,
              appSwitcherMode: AppSwitcherProtectionMode.blur,
              capturePlaceholder: _pay,
            ),
          },
        );

        observer.didPush(_page('/pay'), null);
        await Future<void>.delayed(Duration.zero);
        // Before, the App Switcher cover only went on after the drawing, so
        // leaving the app right away showed the page live.
        expect(platform.calls, ['enable', 'switcher(blur)']);

        drawing.complete(RenderedCapturePlaceholder(Uint8List(1), 1));
        await Future<void>.delayed(Duration.zero);
        expect(platform.calls, ['enable', 'switcher(blur)', 'set(0xFF102030)']);
      },
    );

    test('a drawing that never ends does not hold up later routes', () async {
      CapturePlaceholderController.reset(
        platform: TargetPlatform.iOS,
        renderer: (placeholder, brightness) =>
            Completer<RenderedCapturePlaceholder>().future,
      );
      final observer = SecureScreenPrivacyNavigatorObserver(
        policies: {
          '/pay': const SecureRouteConfig(
            captureProtection: true,
            capturePlaceholder: _pay,
          ),
          '/pin': const SecureRouteConfig(
            appSwitcherMode: AppSwitcherProtectionMode.color,
          ),
        },
      );

      final pay = _page('/pay');
      observer.didPush(pay, null);
      observer.didPush(_page('/pin'), pay);
      await Future<void>.delayed(Duration.zero);

      // Before, '/pin' waited for '/pay''s drawing, here forever.
      expect(platform.calls, ['enable', 'disable', 'switcher(color)']);
    });

    test(
      'a route placeholder that fails to draw still turns protection on',
      () async {
        final errors = <FlutterErrorDetails>[];
        final onError = FlutterError.onError;
        FlutterError.onError = errors.add;
        addTearDown(() => FlutterError.onError = onError);
        CapturePlaceholderController.reset(
          platform: TargetPlatform.iOS,
          renderer: (placeholder, brightness) async =>
              throw StateError('bad image'),
        );
        final observer = SecureScreenPrivacyNavigatorObserver(
          policies: {
            '/pay': const SecureRouteConfig(
              captureProtection: true,
              capturePlaceholder: _pay,
            ),
          },
        );

        observer.didPush(_page('/pay'), null);
        await Future<void>.delayed(Duration.zero);

        expect(platform.calls, ['enable']);
        expect(errors, hasLength(1));
        expect(errors.single.exception, isStateError);
        expect(errors.single.library, 'secure_screen_privacy');
        expect(
          errors.single.context.toString(),
          contains('the capture placeholder'),
        );
      },
    );

    test(
      'an app-wide placeholder that fails to draw still turns protection on',
      () async {
        final errors = <FlutterErrorDetails>[];
        final onError = FlutterError.onError;
        FlutterError.onError = errors.add;
        addTearDown(() => FlutterError.onError = onError);
        CapturePlaceholderController.reset(
          platform: TargetPlatform.iOS,
          renderer: (placeholder, brightness) async =>
              throw StateError('bad image'),
        );
        await expectLater(
          SecureScreenPrivacy().setCapturePlaceholder(_lock),
          throwsStateError,
        );
        final observer = SecureScreenPrivacyNavigatorObserver(
          policies: {'/pin': const SecureRouteConfig(captureProtection: true)},
        );

        observer.didPush(_page('/pin'), null);
        await Future<void>.delayed(Duration.zero);

        expect(platform.calls, ['enable']);
        expect(errors, hasLength(1));
      },
    );

    test('without any placeholder nothing extra is sent', () async {
      final observer = SecureScreenPrivacyNavigatorObserver(
        policies: {'/pay': const SecureRouteConfig(captureProtection: true)},
      );
      observer.didPush(_page('/pay'), null);
      await Future<void>.delayed(Duration.zero);

      expect(platform.calls, ['enable']);
    });

    testWidgets('nested navigators: the innermost protected route wins', (
      tester,
    ) async {
      final rootObserver = SecureScreenPrivacyNavigatorObserver(
        policies: {
          '/shell': const SecureRouteConfig(
            captureProtection: true,
            capturePlaceholder: _lock,
          ),
        },
      );
      final nestedObserver = SecureScreenPrivacyNavigatorObserver(
        policies: {
          '/pay': const SecureRouteConfig(
            captureProtection: true,
            capturePlaceholder: _pay,
          ),
        },
      );
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Navigator(
            observers: [rootObserver],
            onGenerateRoute: (_) => PageRouteBuilder<void>(
              settings: const RouteSettings(name: '/shell'),
              pageBuilder: (_, _, _) => Navigator(
                observers: [nestedObserver],
                onGenerateRoute: (_) => _page('/pay'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        platform.calls.where((call) => call.startsWith('set')).last,
        'set(0xFF102030)',
      );
    });

    test('a route placeholder takes part in equality', () {
      expect(
        const SecureRouteConfig(capturePlaceholder: _pay),
        isNot(const SecureRouteConfig(capturePlaceholder: _lock)),
      );
      expect(
        const SecureRouteConfig(capturePlaceholder: _pay),
        const SecureRouteConfig(capturePlaceholder: _pay),
      );
    });
  });

  group('drawing', () {
    Future<ui.Image> decode(Uint8List png) async {
      final codec = await ui.instantiateImageCodec(png);
      return (await codec.getNextFrame()).image;
    }

    testWidgets('an icon and text come out as a PNG of just the content', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final rendered = await renderCapturePlaceholder(
          const CapturePlaceholder(
            icon: IconData(0xe000),
            text: 'Nothing to see here',
          ),
          view: tester.view,
          brightness: Brightness.dark,
        );
        final image = await decode(rendered.png);
        final ratio = tester.view.devicePixelRatio;
        final screen = tester.view.physicalSize;

        expect(rendered.scale, ratio);
        // The card spans the shorter side; it is only as tall as its content,
        // not the whole background.
        expect(image.width, screen.shortestSide.round());
        expect(image.height, greaterThan(32 * ratio));
        expect(image.height, lessThan(screen.shortestSide));
        image.dispose();
      });
    });

    testWidgets('a card fills the width, with rounded see-through corners', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final rendered = await renderCapturePlaceholder(
          const CapturePlaceholder(
            icon: IconData(0xe000),
            iconSize: 32,
            text: 'Restricted',
            cardColor: Color(0xFF1C1C1E),
          ),
          view: tester.view,
          brightness: Brightness.dark,
        );
        final image = await decode(rendered.png);
        final ratio = tester.view.devicePixelRatio;
        final side = tester.view.physicalSize.shortestSide;
        final pixels = (await image.toByteData())!;
        int alphaAt(int x, int y) =>
            pixels.getUint8((y * image.width + x) * 4 + 3);
        final inset = (32 * ratio).round();

        // The whole shorter side: the card stretches to 32 of each edge.
        expect(image.width, side.round());
        // Its corner is rounded off (see-through), just inside it is the card.
        expect(alphaAt(inset, inset), 0);
        final mid = image.height ~/ 2;
        expect(alphaAt(inset + 1, mid), 255);
        expect(pixels.getUint8((mid * image.width + inset + 1) * 4), 0x1C);
        // Outside the card, the 32 margin is see-through too.
        expect(alphaAt(inset - 2, mid), 0);
        image.dispose();
      });
    });

    test('colours: the default dark card with white text', () {
      final colors = placeholderColors(
        const CapturePlaceholder(),
        brightness: Brightness.light,
        appColor: const Color(0xFF000000),
      );
      expect(colors.card, const Color(0xFF1C1C1E));
      expect(colors.foreground, const Color(0xFFFFFFFF));
    });

    test('colours: a card that follows the theme takes the app\'s mode', () {
      const themed = CapturePlaceholder(cardColor: null);
      // From the app's icon colour: dark icons mean a light app.
      final light = placeholderColors(
        themed,
        brightness: Brightness.dark,
        appColor: const Color(0xFF202020),
      );
      expect(light.card, const Color(0xFFF2F2F7));
      expect(light.foreground, const Color(0xFF202020));
      final dark = placeholderColors(
        themed,
        brightness: Brightness.light,
        appColor: const Color(0xFFE0E0E0),
      );
      expect(dark.card, const Color(0xFF1C1C1E));
      expect(dark.foreground, const Color(0xFFE0E0E0));
      // Without an app theme, from the mode it is drawn for.
      final device = placeholderColors(themed, brightness: Brightness.light);
      expect(device.card, const Color(0xFFF2F2F7));
      expect(device.foreground, const Color(0xFF1C1C1E));
      expect(
        placeholderColors(themed, brightness: Brightness.dark).card,
        const Color(0xFF1C1C1E),
      );
    });

    test(
      'colours: a set foreground wins, and text reads on what is under it',
      () {
        expect(
          placeholderColors(
            const CapturePlaceholder(
              cardColor: null,
              foregroundColor: Color(0xFFFF0000),
            ),
            brightness: Brightness.light,
            appColor: const Color(0xFF000000),
          ).foreground,
          const Color(0xFFFF0000),
        );
        // A see-through card on white: dark text.
        expect(
          placeholderColors(
            const CapturePlaceholder(
              cardColor: Color(0x00000000),
              backgroundColor: Color(0xFFFFFFFF),
            ),
            brightness: Brightness.dark,
          ).foreground,
          const Color(0xFF1C1C1E),
        );
        // A custom widget has no card; its default text reads on the
        // background.
        final custom = placeholderColors(
          CapturePlaceholder.custom(builder: (_) => const SizedBox()),
          brightness: Brightness.light,
        );
        expect(custom.card, isNull);
        expect(custom.foreground, const Color(0xFFFFFFFF));
      },
    );

    testWidgets('a card that follows the theme reads the app\'s theme', (
      tester,
    ) async {
      // A dark app (light icons) on a light device: a dark card.
      await tester.pumpWidget(
        _app(home: const SizedBox(), iconColor: const Color(0xFFFFFFFF)),
      );
      final context = placeholderAppContext(tester.binding.rootElement);
      await tester.runAsync(() async {
        final rendered = await renderCapturePlaceholder(
          const CapturePlaceholder(cardColor: null, icon: null),
          view: tester.view,
          brightness: Brightness.light,
          appContext: context,
        );
        final image = await decode(rendered.png);
        final pixels = (await image.toByteData())!;
        final inset = (32 * tester.view.devicePixelRatio).round();
        final mid = image.height ~/ 2;
        expect(pixels.getUint8((mid * image.width + inset + 1) * 4), 0x1C);
        image.dispose();
      });
    });

    testWidgets('a card that follows the theme reads a Cupertino-style app', (
      tester,
    ) async {
      // As CupertinoApp sets up: a root text style with the label colour,
      // and Cupertino's own icon theme holding the accent colour (system
      // blue) in both modes. Before, the blue icon colour was read, so the
      // card was light with blue text even in dark mode.
      Future<({Color? card, Color foreground})> colorsIn(Color label) async {
        await tester.pumpWidget(
          WidgetsApp(
            color: const Color(0xFF000000),
            textStyle: TextStyle(inherit: false, color: label),
            builder: (context, child) => IconTheme(
              data: const _AccentIconThemeData(Color(0xFF007AFF)),
              child: child!,
            ),
            onGenerateRoute: (settings) => PageRouteBuilder<void>(
              pageBuilder: (_, _, _) => const SizedBox(),
            ),
          ),
        );
        final context = placeholderAppContext(tester.binding.rootElement)!;
        // The device mode is light, to show the app's own mode wins.
        return placeholderColors(
          const CapturePlaceholder(cardColor: null),
          brightness: Brightness.light,
          appColor: appContentColor(context),
        );
      }

      final dark = await colorsIn(const Color(0xFFFFFFFF));
      expect(dark.card, const Color(0xFF1C1C1E));
      expect(dark.foreground, const Color(0xFFFFFFFF));
      final light = await colorsIn(const Color(0xFF000000));
      expect(light.card, const Color(0xFFF2F2F7));
      expect(light.foreground, const Color(0xFF000000));
    });

    testWidgets('an app with no icon or text colour of its own has none', (
      tester,
    ) async {
      await tester.pumpWidget(_app(home: const SizedBox()));
      final context = placeholderAppContext(tester.binding.rootElement)!;
      expect(appContentColor(context), isNull);
    });

    testWidgets('every helper made for a drawing is disposed', (tester) async {
      final created = <Object>{};
      final disposed = <Object>{};
      void track(ObjectEvent event) {
        if (event.object is! FocusManager) return;
        (event is ObjectCreated ? created : disposed).add(event.object);
      }

      FlutterMemoryAllocations.instance.addListener(track);
      addTearDown(
        () => FlutterMemoryAllocations.instance.removeListener(track),
      );
      await tester.runAsync(() async {
        await renderCapturePlaceholder(
          const CapturePlaceholder(text: 'Hidden'),
          view: tester.view,
          brightness: Brightness.dark,
        );
      });

      expect(created, isNotEmpty);
      expect(disposed, containsAll(created));
    });

    testWidgets('an image is loaded and fitted in iconSize', (tester) async {
      await tester.runAsync(() async {
        // A 10x10 PNG drawn here, shown in a 40x40 box.
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawRect(
          const Rect.fromLTWH(0, 0, 10, 10),
          Paint()..color = const Color(0xFFFF0000),
        );
        final source = await recorder.endRecording().toImage(10, 10);
        final bytes = await source.toByteData(format: ui.ImageByteFormat.png);
        source.dispose();

        final rendered = await renderCapturePlaceholder(
          CapturePlaceholder(
            image: MemoryImage(bytes!.buffer.asUint8List()),
            iconSize: 40,
            text: null,
          ),
          view: tester.view,
          brightness: Brightness.light,
        );
        final image = await decode(rendered.png);
        final ratio = tester.view.devicePixelRatio;

        // 40, plus the card's 28 padding and the 32 margin above and below.
        expect(image.height, (160 * ratio).round());
        image.dispose();
      });
    });

    testWidgets('a custom widget sees the brightness it is drawn for', (
      tester,
    ) async {
      await tester.runAsync(() async {
        Brightness? seen;
        final rendered = await renderCapturePlaceholder(
          CapturePlaceholder.custom(
            builder: (context) {
              seen = MediaQuery.platformBrightnessOf(context);
              return const SizedBox(width: 50, height: 20);
            },
          ),
          view: tester.view,
          brightness: Brightness.dark,
        );
        final image = await decode(rendered.png);
        final ratio = tester.view.devicePixelRatio;

        expect(seen, Brightness.dark);
        expect(image.width, (50 * ratio).round());
        expect(image.height, (20 * ratio).round());
        image.dispose();
      });
    });

    testWidgets('an image that cannot be decoded fails the drawing', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await expectLater(
          renderCapturePlaceholder(
            CapturePlaceholder(
              image: MemoryImage(Uint8List.fromList([0, 1, 2, 3])),
            ),
            view: tester.view,
            brightness: Brightness.light,
          ),
          throwsA(anything),
        );
      });
    });

    testWidgets('an image that never loads fails the drawing in time', (
      tester,
    ) async {
      final timeout = placeholderImageTimeout;
      placeholderImageTimeout = const Duration(milliseconds: 50);
      addTearDown(() => placeholderImageTimeout = timeout);
      await tester.runAsync(() async {
        await expectLater(
          renderCapturePlaceholder(
            CapturePlaceholder(image: _NeverLoadingImage()),
            view: tester.view,
            brightness: Brightness.light,
          ),
          throwsA(isA<TimeoutException>()),
        );
      });
    });

    testWidgets('a custom widget sees the app\'s strings and text direction', (
      tester,
    ) async {
      late BuildContext appContext;
      await tester.pumpWidget(
        _app(
          home: Builder(
            builder: (context) {
              appContext = context;
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.runAsync(() async {
        String? strings;
        TextDirection? direction;
        await renderCapturePlaceholder(
          CapturePlaceholder.custom(
            builder: (context) {
              strings = Localizations.of<_Strings>(context, _Strings)?.locked;
              direction = Directionality.of(context);
              return const SizedBox(width: 10, height: 10);
            },
          ),
          view: tester.view,
          brightness: Brightness.light,
          appContext: appContext,
        );
        // Before, there were no app strings and it was always left to right.
        expect(strings, 'locked (ar)');
        expect(direction, TextDirection.rtl);
      });
    });

    testWidgets('without the app, text follows the device language', (
      tester,
    ) async {
      tester.platformDispatcher.localeTestValue = const Locale('he');
      addTearDown(tester.platformDispatcher.clearLocaleTestValue);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        TextDirection? direction;
        await renderCapturePlaceholder(
          CapturePlaceholder.custom(
            builder: (context) {
              direction = Directionality.of(context);
              return const SizedBox(width: 10, height: 10);
            },
          ),
          view: tester.view,
          brightness: Brightness.light,
          appContext: tester.binding.rootElement,
        );
        expect(direction, TextDirection.rtl);
      });
    });

    test('text direction by language', () {
      expect(textDirectionOf(const Locale('ar', 'EG')), TextDirection.rtl);
      expect(textDirectionOf(const Locale('fa')), TextDirection.rtl);
      expect(textDirectionOf(const Locale('en', 'US')), TextDirection.ltr);
      expect(textDirectionOf(const Locale('km')), TextDirection.ltr);
    });

    testWidgets('images inside a custom widget are waited for', (tester) async {
      await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawRect(
          const Rect.fromLTWH(0, 0, 7, 7),
          Paint()..color = const Color(0xFF00FF00),
        );
        final source = await recorder.endRecording().toImage(7, 7);
        final bytes = await source.toByteData(format: ui.ImageByteFormat.png);
        source.dispose();
        final provider = MemoryImage(bytes!.buffer.asUint8List());

        var builds = 0;
        final rendered = await renderCapturePlaceholder(
          CapturePlaceholder.custom(
            builder: (context) {
              builds++;
              return Image(image: provider, width: 30, height: 30);
            },
          ),
          view: tester.view,
          brightness: Brightness.light,
        );
        final image = await decode(rendered.png);
        final ratio = tester.view.devicePixelRatio;

        expect(image.width, (30 * ratio).round());
        // The loaded image is drawn in.
        final pixels = await image.toByteData();
        final centre =
            ((image.height ~/ 2) * image.width + image.width ~/ 2) * 4;
        expect(pixels!.getUint8(centre + 1), 0xFF);
        expect(builds, 1);
        image.dispose();
      });
    });
  });
}
