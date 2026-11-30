<div align="center">
  <h1 align="center" style="font-size: 50px;">🔒 Secure Screen Privacy 🔒</h1>
  <p align="center">
  Keep sensitive screens private on Android and iOS. Block screenshots and screen recording, hide your app in the App Switcher, and know when the screen is captured.
 </p>
  <p align="center">
  <b>One plugin. Every privacy screen. No permissions to ask for.</b>
 </p>
</div>

<div align="center">
   <!--  Donations -->
  <a href="https://ko-fi.com/mrrhak">
    <img width="300" src="https://user-images.githubusercontent.com/26390946/161375567-9e14cd0e-1675-4896-a576-a449b0bcd293.png">
  </a>
  <div align="center">
    <a href="https://www.buymeacoffee.com/mrrhak">
      <img width="150" alt="buymeacoffee" src="https://user-images.githubusercontent.com/26390946/161375563-69c634fd-89d2-45ac-addd-931b03996b34.png">
    </a>
    <a href="https://ko-fi.com/mrrhak">
      <img width="150" alt="Ko-fi" src="https://user-images.githubusercontent.com/26390946/161375565-e7d64410-bbcf-4a28-896b-7514e106478e.png">
    </a>
  </div>
  <!--  Donations -->
</div>

<div align="center">
  <a href="https://pub.dev/packages/secure_screen_privacy">
    <img src="https://img.shields.io/pub/v/secure_screen_privacy?label=Pub&logo=dart"
      alt="Pub Package" />
  </a>
  <a href="https://pub.dev/packages/secure_screen_privacy">
    <img src="https://img.shields.io/pub/likes/secure_screen_privacy?style=flat&logo=dart&label=Likes" alt="Pub Likes"/>
  </a>
  <a href="https://pub.dev/packages/secure_screen_privacy/score">
    <img src="https://img.shields.io/pub/points/secure_screen_privacy?label=Score&logo=dart"
      alt="Pub Score" />
  </a>
  <a href="https://pub.dev/packages/secure_screen_privacy">
    <img alt="Pub Monthly Downloads" src="https://img.shields.io/pub/dm/secure_screen_privacy?style=flat&color=blue&logo=dart&label=Downloads">
  </a>
  <a href="https://github.com/mrrhak/secure_screen_privacy"><img src="https://img.shields.io/github/stars/mrrhak/secure_screen_privacy.svg?style=flat&logo=github&colorB=deeppink&label=Stars" alt="Star on Github"></a>
  <a href="https://github.com/mrrhak/secure_screen_privacy"><img src="https://img.shields.io/github/forks/mrrhak/secure_screen_privacy?color=orange&label=Forks&logo=github" alt="Forks on Github"></a>
  <a href="https://github.com/mrrhak/secure_screen_privacy/graphs/contributors">
    <img src="https://img.shields.io/github/contributors/mrrhak/secure_screen_privacy.svg?style=flat&logo=github&colorB=yellow&label=Contributors"
      alt="Contributors" />
  </a>
  <a href="https://github.com/mrrhak/secure_screen_privacy/actions/workflows/format-analyze-test.yml">
    <img src="https://github.com/mrrhak/secure_screen_privacy/actions/workflows/format-analyze-test.yml/badge.svg"
      alt="Build Status" />
  </a>
  <a href="https://codecov.io/gh/mrrhak/secure_screen_privacy">
    <img src="https://codecov.io/gh/mrrhak/secure_screen_privacy/graph/badge.svg"
      alt="Coverage" />
  </a>
  <a href="https://github.com/mrrhak/secure_screen_privacy">
    <img src="https://img.shields.io/github/languages/code-size/mrrhak/secure_screen_privacy?logo=github&color=blue&label=Size"
      alt="Code size" />
  </a>
  <a href="https://opensource.org/licenses/MIT">
    <img src="https://img.shields.io/github/license/mrrhak/secure_screen_privacy?label=License&color=red&logo=Leanpub"
      alt="License: MIT" />
  </a>
  <a href="https://pub.dev/packages/secure_screen_privacy">
    <img src="https://img.shields.io/badge/Platform-Android%20|%20iOS-blue.svg?logo=flutter"
      alt="Platform" />
  </a>
</div>

<p align="center">
  <a href="#-installation">Install</a> ·
  <a href="#-usage">Usage</a> ·
  <a href="#-features">Features</a> ·
  <a href="#-platform-support">Platforms</a> ·
  <a href="#-notes">Notes</a> ·
  <a href="https://pub.dev/documentation/secure_screen_privacy/latest/">API docs</a> ·
  <a href="https://github.com/mrrhak/secure_screen_privacy/tree/master/example">Example</a>
</p>

<p align="center">
  <img src="https://raw.githubusercontent.com/mrrhak/secure_screen_privacy/master/doc/screenshots/02_capture.png" width="720" alt="With enableCaptureProtection on, screenshots and screen recordings of the app come out blank">
  <img src="https://raw.githubusercontent.com/mrrhak/secure_screen_privacy/master/doc/screenshots/03_app_switcher.png" width="720" alt="App Switcher modes: blur, color, image and imageBlur on iOS, and a plain card on Android">
  <img src="https://raw.githubusercontent.com/mrrhak/secure_screen_privacy/master/doc/screenshots/04_events.png" width="720" alt="screenshotEvents and screenRecordingEvents in code, with a screenshot detected and a recording started event">
</p>

---

## ✨ Why secure_screen_privacy?

- **Everything in one place.** Screenshot blocking, App Switcher privacy,
  and screenshot and recording alerts, with one API on Android and iOS.
- **Protect only the screens that need it.** Add one navigator observer and
  list your sensitive routes. It works with `Navigator`, go_router and
  auto_route.
- **No permission prompts.** It never asks for storage, photos or media
  access. The only permissions it uses are granted at install time, and the
  user never sees them.
- **Safe by default.** If something is missing, such as the App Switcher
  image, your screen stays covered instead of showing.

## 🧩 Features

- Block screenshots and screen recording of your app
- Show your own message (an icon or image, text, or any widget) instead of
  black in screenshots and recordings (iOS)
- Hide your app in the App Switcher with a blur, a solid color, an image, or
  an image over a blur (iOS), or a plain card in your color (Android)
- Turn protection on and off per route, including dialogs, bottom sheets,
  nested navigators, go_router and auto_route
- A stream of screenshot events
- A stream of screen recording and mirroring start and stop events
- Works with iPad multi-window: each window protects itself

## 📱 Platform support

| Feature | Android | iOS |
| --- | --- | --- |
| Block screenshots | ✅ | ✅ |
| Block screen recording | ✅ | ✅ |
| Your own message in screenshots and recordings | ❌ stays black | ✅ |
| App Switcher: hide content | ✅ | ✅ |
| App Switcher: blur and image | ❌ plain card ([details](#app-switcher-modes-on-ios-and-android)) | ✅ |
| App Switcher: card color | ✅ Android 13+ | — |
| Per-route protection | ✅ | ✅ |
| Dialog and bottom sheet protection | ✅ | ✅ |
| go_router and auto_route | ✅ | ✅ |
| Screenshot events | ✅ | ✅ |
| Screenshot events of your app only | ✅ Android 14+ | ✅ |
| Screen recording start and stop events | ✅ Android 15+ | ✅ |
| Multi-window (each window protected on its own) | — | ✅ iPad |
| Minimum version | Android 7.0 (API 24) | iOS 15 |

✅ supported · ❌ not supported · — not applicable

Only Android and iOS are supported. On web, Windows, macOS and Linux every
method throws a `PlatformException` with code `channel-error`, and the event
streams send no events (Flutter reports the failed subscription as a
`MissingPluginException` through `FlutterError`). If your app also runs there,
call the plugin only on Android and iOS (for example, check
`defaultTargetPlatform` and `kIsWeb` first).

### App Switcher modes on iOS and Android

| Mode | iOS shows | Android shows |
| --- | --- | --- |
| `blur` | a blur of the screen (`blurIntensity` sets how strong) | no blur: a plain card in your theme's background color |
| `color` | a solid `color` | a plain card in `color` |
| `image` | your image on `imageBackgroundColor` | no image: a plain card in `imageBackgroundColor` |
| `imageBlur` | your image over a blur of the screen | no image or blur: a plain card in your theme's background color |

On Android every mode works the same way: it turns on `FLAG_SECURE`, so
while App Switcher protection is on, screenshots and recordings of the app
are blank too. The card color needs Android 13 or newer; on Android 12 and
older every mode shows a plain card in your theme's background color.
`blurIntensity` is ignored on Android.

## 📦 Installation

```sh
flutter pub add secure_screen_privacy
```

It requires Flutter 3.41 or newer, Android 7.0 (API 24) or newer and iOS 15
or newer.

```dart
import 'package:secure_screen_privacy/secure_screen_privacy.dart';
```

## 🚀 Usage

All calls go through one object:

```dart
final privacy = SecureScreenPrivacy();
```

### Block screenshots and screen recording

```dart
await privacy.enableCaptureProtection();
await privacy.disableCaptureProtection();

final isOn = await privacy.isCaptureProtectionEnabled();
```

Screenshots and recordings of your app come out blank while it's on.

### Show a message instead of black (iOS)

Set a placeholder once, for example in `main()`. While capture protection is
on, screenshots and recordings show it instead of plain black. On screen your
app looks the same as before.

```dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // A dark card with a crossed-out camera and "Due to security policy, the
  // screenshot or screen recording is restricted." on black.
  await SecureScreenPrivacy().setCapturePlaceholder(const CapturePlaceholder());
  runApp(const MyApp());
}
```

Change any part of it; pass `null` to leave the icon or text out:

```dart
const CapturePlaceholder(
  icon: Icons.phonelink_erase, // or image: AssetImage('assets/logo.png')
  iconSize: 40,
  text: 'Nothing to see here',
  backgroundColor: Colors.black,
  foregroundColor: Colors.white, // icon and text; by default whatever reads best
  textStyle: TextStyle(fontSize: 14, height: 1.5),
  cardColor: Color(0xFF1C1C1E), // cardBorderRadius: 24, cardPadding: ...
)
```

- `cardColor: null` makes the card follow your app's own light or dark
  theme (it is drawn again when that changes); a see-through colour
  (`Colors.transparent`) shows no card.
- The default icon comes from the Material icon font, so keep
  `uses-material-design: true` in your pubspec (Flutter's default).

For full control, build any widget. It gets your app's localizations
(`AppLocalizations.of(context)` works), text direction and themes, and it
is drawn again when the system switches between light and dark mode or
the device language or font size changes:

```dart
await privacy.setCapturePlaceholder(
  CapturePlaceholder.custom(
    backgroundColor: Colors.black,
    builder: (context) => const MyLockedMessage(),
  ),
);
```

- The plugin draws the content into a picture once, and iOS shows it centred
  in the safe area on the background colour, also after the phone turns. It
  is a still picture: animations don't play in it.
- A route can show its own with `SecureRouteConfig(captureProtection: true,
  capturePlaceholder: ...)`; other routes use the one set here.
- Two placeholders are the same only when their `builder` is the same
  function. Use a top-level or static function (or a `const`
  placeholder), not an inline `(context) => ...` made inside `build()`:
  a new closure on each build counts as a new placeholder, so it is drawn
  again on every route change instead of once.
- Pass `null` to go back to black.
- **Android** can't show anything custom there: the call is accepted and
  returns `true`, screenshots stay blocked and recordings stay black.
- Your app's background must be opaque (Flutter's default), or the message
  shows through on screen too.

### Hide the app in the App Switcher

```dart
// A blur of the current screen.
await privacy.enableAppSwitcherProtection(
  AppSwitcherProtectionMode.blur,
  blurIntensity: BlurIntensity.medium,
);

// A solid color (ARGB).
await privacy.enableAppSwitcherProtection(
  AppSwitcherProtectionMode.color,
  color: 0xFF1E3A8A,
);

await privacy.disableAppSwitcherProtection();
final isOn = await privacy.isAppSwitcherProtectionEnabled();
```

What each mode shows on iOS and Android is in
[App Switcher modes on iOS and Android](#app-switcher-modes-on-ios-and-android).

`blurIntensity` is `ultraLight` (default), `light`, `medium` or `heavy`.

**Image modes:** `image` and `imageBlur` both use an image set named
`SecureScreenPrivacyImage` in your iOS app's `Assets.xcassets`. The name is
fixed: there's no Dart option to pick another image. It's shown at its own
aspect ratio, never cropped, with `imageBackgroundColor` filling the rest.
After adding or changing the image, do a full rebuild and reinstall: hot
reload doesn't pick up a new asset. The example app's image set is in
`example/ios/Runner/Assets.xcassets/SecureScreenPrivacyImage.imageset`.
Android needs no image.

**iOS apps that use scenes:** the cover needs your `SceneDelegate` to pass
scene events to plugins. Flutter's template does this: its `SceneDelegate`
subclasses `FlutterSceneDelegate`. If yours subclasses something else, adopt
`FlutterSceneLifeCycleProvider` and forward each scene event to its
`sceneLifeCycleDelegate`. Without either, the cover never shows, and with
`enableCaptureProtection()` on the App Switcher shows a black card.

### Protect only some screens

Add `SecureScreenPrivacyNavigatorObserver` and give each sensitive route a
`SecureRouteConfig`. Routes that aren't listed use `defaultConfig`, which is
everything off.

```dart
MaterialApp(
  navigatorObservers: [
    SecureScreenPrivacyNavigatorObserver(
      policies: {
        // Block screenshots only.
        '/payment': const SecureRouteConfig(captureProtection: true),
        // Hide in the App Switcher only.
        '/profile': const SecureRouteConfig(
          appSwitcherMode: AppSwitcherProtectionMode.blur,
        ),
        // Both.
        '/wallet': const SecureRouteConfig(
          captureProtection: true,
          appSwitcherMode: AppSwitcherProtectionMode.color,
        ),
      },
    ),
  ],
)
```

**Dialogs and bottom sheets** don't change protection unless you name them
and list the name:

```dart
showDialog(
  context: context,
  routeSettings: const RouteSettings(name: '/pin-dialog'),
  builder: (_) => const PinDialog(),
);
```

When it closes, the screen under it gets its own protection back.

**go_router:**

```dart
GoRouter(
  observers: [SecureScreenPrivacyNavigatorObserver(policies: policies)],
  routes: [...],
)
```

A page's name is the `GoRoute`'s `name`, or its `path` when it has none.

**auto_route:**

```dart
MaterialApp.router(
  routerConfig: router.config(
    navigatorObservers: () => [
      SecureScreenPrivacyNavigatorObserver(policies: policies),
    ],
  ),
)
```

A page's name is the route's name, such as `PaymentRoute`.

### Detect screenshots

```dart
final subscription = privacy.screenshotEvents.listen((event) {
  print('Screenshot at ${event.timestamp}');
});

// Stop listening:
await subscription.cancel();
```

Listening starts detection and cancelling stops it. An event carries only
the time, never the image. On Android 13 and older, any new image saved
while the app is on screen (a camera photo or a download, for example) can
be reported as a screenshot.

### Detect screen recording

```dart
final subscription = privacy.screenRecordingEvents.listen((event) {
  switch (event.state) {
    case ScreenRecordingState.recording:
      print('Recording started');
    case ScreenRecordingState.notRecording:
      print('Recording stopped');
    case ScreenRecordingState.unknown:
      print("This device can't detect recording");
  }
});
```

You get the current state as soon as you listen, then each change.

## 📝 Notes

<details>
<summary>Behavior details and tips (click to expand)</summary>

**Blocking screenshots**

- With only screenshot blocking on, the App Switcher differs per platform.
  On Android your app's card is blank: that's the operating system hiding
  the window, not a bug. On iOS the card shows your app as it was, because
  the protection is paused while the app is in the background. To hide your
  app in the App Switcher on iOS, turn on App Switcher protection, which
  also lets you choose what shows there on both platforms.
- iPad multi-window: each window runs its own Flutter engine, so protection
  applies to the window whose code turned it on. Turn it on in each window
  that needs it.

**App Switcher on iOS**

- The cover shows when the app stops being active. That also happens for a
  phone call, Siri, Control Center or a share sheet, so the cover flashes
  briefly then too.
- iPad Split View and Slide Over: when the user taps the other app, your
  app's window stops being the active one and gets covered, even though it
  is still on screen. The cover goes away when the user taps back into your
  app.
- While the cover shows, screenshot blocking is paused, so the cover itself
  can appear in the App Switcher. It comes back on as soon as the app is
  active again.
- Without the `SecureScreenPrivacyImage` asset, `image` shows just
  `imageBackgroundColor` and `imageBlur` just the blur, and a warning is
  logged in Xcode.

**App Switcher on Android**

- On Android 13 and newer the card's color follows the
  [mode table](#app-switcher-modes-on-ios-and-android), and changes right away when the device switches between
  dark and light mode. On Android 12 and older it uses your theme's
  background color from when the app started.
- The card color is set with `setTaskDescription`. The label and colors
  Flutter sets there are kept, but a custom task icon isn't while protection
  is on.
- Opening the App Switcher straight from the app, or the "swipe up and hold"
  gesture, still shows the live screen for that moment. Android draws the
  real window there, and no app can stop it. Once the app is in the
  background, its card is blank.

**Per-route protection**

- The observer sets both screenshot blocking and App Switcher protection on
  every route change, so it replaces anything you turned on yourself with
  `enableCaptureProtection` or `enableAppSwitcherProtection`. Use one or the
  other for a given setting, or put the protection you always want in
  `defaultConfig`.
- `showDialog` and `showModalBottomSheet` use the root `Navigator`, so put the
  observer on that one (as in `MaterialApp` above).
- Nested navigators (tabs, shell routes): give each `Navigator` its own
  observer. Protection is on when any showing navigator wants it, and the App
  Switcher mode comes from the innermost one that sets a mode. Tabs kept alive
  side by side all count, so a protected route on a hidden tab keeps
  protection on until that tab navigates.
- Pages added below the one showing (a deep link that opens several pages,
  auto_route's `insert`) don't change protection until they're on top.

**Screenshot events**

- Android 14 and newer: the system reports each screenshot of your app once,
  only while your app is on screen. This uses the `DETECT_SCREEN_CAPTURE`
  permission, which is granted at install time, is never shown to the user,
  and is added to your app for you.
- Android 13 and older: there's no screenshot signal, so the plugin watches
  for new images whose name contains "screenshot". Images from other apps
  can sometimes be reported, and screenshots with a translated file name
  (like "Bildschirmfoto") can be missed.
- Android 14 and newer report a screenshot even while blocking is on. The
  saved image is black, but you can still react to the attempt.
- Android 13 and older report it only if the phone still saves an image.
  Some phones (like Samsung) refuse the screenshot and save nothing, so no
  event comes.
- iOS: only screenshots taken while your app is on screen are reported,
  also when it's visible but not in front (behind Control Center, or in
  iPad Split View).
- On Android 13 and older, only screenshots taken while your app is on
  screen are reported, like on Android 14 and iOS. Detection pauses while
  your app is in the background.

**Screen recording events**

- Android 15 and newer report recording start and stop. This uses the
  `DETECT_SCREEN_RECORDING` permission, granted at install time and added
  for you.
- Android 14 and older can't detect recording: the stream sends one
  `unknown` event and nothing after. `event.isRecording` is false for both
  `notRecording` and `unknown`, so check `event.state` to tell them apart.
- On iOS, mirroring the screen (AirPlay) counts as recording.

</details>

## 🐞 Bugs or Requests

If you encounter any problems, feel free to open an [issue](https://github.com/mrrhak/secure_screen_privacy/issues/new?template=bug_report.md). If you feel the library is missing a feature, please raise a [ticket](https://github.com/mrrhak/secure_screen_privacy/issues/new?template=feature_request.md) on GitHub and I'll look into it. Pull requests are also welcome.

See [CONTRIBUTING.md](https://github.com/mrrhak/secure_screen_privacy/blob/master/CONTRIBUTING.md).

## 💖 Support

Don't forget to give it a like 👍 or a star ⭐

## 📈 Activities
![Alt](https://repobeats.axiom.co/api/embed/debe2c9d380fc8913a63170dc6e0448c69e2f133.svg "Repobeats analytics image")

## 📄 License

MIT. See [LICENSE](LICENSE).
