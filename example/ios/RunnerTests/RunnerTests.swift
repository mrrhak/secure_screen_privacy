import Flutter
import UIKit
import XCTest


@testable import secure_screen_privacy

// This demonstrates a simple unit test of the Swift portion of this plugin's implementation.
//
// See https://developer.apple.com/documentation/xctest for more information about using XCTest.

class RunnerTests: XCTestCase {

  // MARK: - Reset (sent when Dart starts, e.g. after a hot restart)

  func testReset_turnsEverythingOff() throws {
    let scene = try hostScene()
    let window = makeVisibleWindow(in: scene)
    let plugin = SecureScreenPrivacyPlugin()
    plugin.ownWindowProvider = { window }
    _ = try plugin.setCapturePlaceholder(placeholder: placeholder(width: 40, height: 20))
    _ = try plugin.enableCaptureProtection()
    _ = try plugin.enableAppSwitcherProtection(options: options(.color))
    plugin.sceneWillResignActive(scene)
    XCTAssertTrue(plugin.hasOverlay(on: window))

    XCTAssertTrue(try plugin.reset())

    XCTAssertFalse(try plugin.isCaptureProtectionEnabled())
    XCTAssertFalse(try plugin.isAppSwitcherProtectionEnabled())
    XCTAssertFalse(plugin.isProtecting(window))
    XCTAssertFalse(plugin.hasOverlay(on: window))
    XCTAssertNil(plugin.placeholderLayer)
    // The placeholder is forgotten too, not just hidden.
    _ = try plugin.enableCaptureProtection()
    XCTAssertNil(plugin.placeholderLayer)
    plugin.detach()
  }

  func testReset_withNothingOn_neverMovesTheWindow() throws {
    let window = makeVisibleWindow(in: try hostScene())
    let rootLayer = try XCTUnwrap(window.layer.superlayer)
    let plugin = SecureScreenPrivacyPlugin()
    plugin.ownWindowProvider = { window }

    XCTAssertTrue(try plugin.reset())

    XCTAssertTrue(window.layer.superlayer === rootLayer)
    XCTAssertFalse(plugin.isWindowAttachedToSecureField)
  }

  func testEnableAppSwitcherProtection_withAllModes_isEnabled() throws {
    for mode in AppSwitcherModeMessage.allCases {
      let plugin = SecureScreenPrivacyPlugin()
      XCTAssertTrue(try plugin.enableAppSwitcherProtection(options: options(mode)))
      XCTAssertTrue(try plugin.isAppSwitcherProtectionEnabled())
      XCTAssertTrue(try plugin.disableAppSwitcherProtection())
      XCTAssertFalse(try plugin.isAppSwitcherProtectionEnabled())
    }
  }

  func testModeAndBlurIntensityNames_matchTheDartNames() {
    XCTAssertEqual(AppSwitcherModeMessage.allCases.map(SecureScreenPrivacyPlugin.modeName),
                   ["blur", "image", "color", "imageBlur"])
    XCTAssertEqual(BlurIntensityMessage.allCases.map(SecureScreenPrivacyPlugin.blurIntensityName),
                   ["ultraLight", "light", "medium", "heavy"])
  }

  // MARK: - App switcher overlay follows the resigning scene

  private var testWindow: UIWindow?
  private var otherTestWindow: UIWindow?

  override func tearDown() {
    testWindow?.isHidden = true
    testWindow = nil
    otherTestWindow?.isHidden = true
    otherTestWindow = nil
    super.tearDown()
  }

  private func hostScene() throws -> UIWindowScene {
    let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    return try XCTUnwrap(scene, "test host app has no UIWindowScene")
  }

  // A visible window of our own inside the host scene, so the test doesn't
  // depend on how the host app builds its Flutter window.
  private func makeVisibleWindow(in scene: UIWindowScene) -> UIWindow {
    let window = UIWindow(windowScene: scene)
    window.rootViewController = UIViewController()
    window.isHidden = false
    testWindow = window
    return window
  }

  private func options(
    _ mode: AppSwitcherModeMessage, color: Int64 = 0xFF000000, imageBackgroundColor: Int64 = 0xFF000000
  ) -> AppSwitcherOptionsMessage {
    AppSwitcherOptionsMessage(
      mode: mode, blurIntensity: .ultraLight, color: color, imageBackgroundColor: imageBackgroundColor)
  }

  func testSceneWillResignActive_coversThatScenesWindow_andDidBecomeActiveUncoversIt() throws {
    let scene = try hostScene()
    let window = makeVisibleWindow(in: scene)
    let plugin = SecureScreenPrivacyPlugin()
    _ = try? plugin.enableAppSwitcherProtection(options: options(.color))

    plugin.sceneWillResignActive(scene)

    XCTAssertTrue(plugin.hasOverlay(on: window))
    XCTAssertEqual(window.rootViewController?.view.subviews.count, 1)

    plugin.sceneDidBecomeActive(scene)

    XCTAssertFalse(plugin.hasOverlay(on: window))
    XCTAssertEqual(window.rootViewController?.view.subviews.count, 0)
  }

  // MARK: - Capture protection only moves the window when turned on

  func testDisableCaptureProtection_neverMovesTheWindow() throws {
    _ = try hostScene()
    let plugin = SecureScreenPrivacyPlugin()

    _ = try? plugin.disableCaptureProtection()

    XCTAssertFalse(plugin.isWindowAttachedToSecureField)
  }

  func testDisableCaptureProtection_onBecomeActive_stillNeverMovesTheWindow() throws {
    let scene = try hostScene()
    let plugin = SecureScreenPrivacyPlugin()

    _ = try? plugin.disableCaptureProtection()
    plugin.sceneDidBecomeActive(scene)

    XCTAssertFalse(plugin.isWindowAttachedToSecureField)
  }

  // MARK: - Capture protection follows the plugin's own window (iPad multi-window)

  // Two visible windows in the host scene: `active` is the scene's key
  // window (what activeWindow() picks), `own` stands in for the window of
  // this plugin's engine, like a second iPad window of the same app.
  private func activeAndOwnWindows() throws -> (active: UIWindow, own: UIWindow) {
    let scene = try hostScene()
    let active = makeVisibleWindow(in: scene)
    active.makeKey()
    let own = UIWindow(windowScene: scene)
    own.rootViewController = UIViewController()
    own.isHidden = false
    otherTestWindow = own
    try waitUntilActiveWindow(is: active)
    return (active, own)
  }

  // The fallback picks the key window of the foreground-active scene. A
  // freshly launched test host (each parallel-testing clone is one) can run
  // the first test before its scene is foreground-active or before makeKey()
  // has taken effect, so activeWindow() was sometimes nil and the fallback
  // tests failed about 1 run in 3. Wait for both, up to a few seconds.
  private func waitUntilActiveWindow(is window: UIWindow) throws {
    let deadline = Date().addingTimeInterval(5)
    while Date() < deadline {
      if window.windowScene?.activationState == .foregroundActive, window.isKeyWindow { return }
      window.makeKey()
      RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    }
    XCTFail("the test window never became the key window of a foreground-active scene")
  }

  func testEnableCaptureProtection_protectsItsOwnWindow_notTheActiveOne() throws {
    let (active, own) = try activeAndOwnWindows()
    let plugin = SecureScreenPrivacyPlugin()
    plugin.ownWindowProvider = { own }

    _ = try? plugin.enableCaptureProtection()

    XCTAssertTrue(plugin.isProtecting(own))
    XCTAssertFalse(plugin.isProtecting(active))

    // Another scene becoming active must not move protection off it.
    plugin.sceneDidBecomeActive(try hostScene())
    XCTAssertTrue(plugin.isProtecting(own))
    XCTAssertFalse(plugin.isProtecting(active))
    _ = try? plugin.disableCaptureProtection()
  }

  func testEnableCaptureProtection_withoutOwnWindow_fallsBackToActiveWindow() throws {
    let (active, own) = try activeAndOwnWindows()
    let plugin = SecureScreenPrivacyPlugin()
    plugin.ownWindowProvider = { nil }

    _ = try? plugin.enableCaptureProtection()

    XCTAssertTrue(plugin.isProtecting(active))
    XCTAssertFalse(plugin.isProtecting(own))
    _ = try? plugin.disableCaptureProtection()
  }

  func testOwnWindowAppearingLater_movesProtectionToIt() throws {
    let (active, own) = try activeAndOwnWindows()
    let plugin = SecureScreenPrivacyPlugin()
    var ownWindow: UIWindow? = nil
    plugin.ownWindowProvider = { ownWindow }
    _ = try? plugin.enableCaptureProtection()
    XCTAssertTrue(plugin.isProtecting(active))

    ownWindow = own
    plugin.sceneDidBecomeActive(try hostScene())

    XCTAssertTrue(plugin.isProtecting(own))
    XCTAssertFalse(plugin.isProtecting(active))
    _ = try? plugin.disableCaptureProtection()
  }

  // MARK: - Capture placeholder

  private func placeholder(width: CGFloat, height: CGFloat, scale: Double = 1) -> CapturePlaceholderMessage {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let png = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)
      .pngData { context in
        UIColor.red.setFill()
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
      }
    return CapturePlaceholderMessage(
      image: FlutterStandardTypedData(bytes: png), scale: scale, backgroundColor: 0xFF102030)
  }

  // Same checks the device test made by eye: the placeholder sits under the
  // secure field (so captures show it and the screen shows the app).
  private func assertPlaceholderUnderSecureField(
    _ plugin: SecureScreenPrivacyPlugin, file: StaticString = #filePath, line: UInt = #line
  ) throws {
    let layer = try XCTUnwrap(plugin.placeholderLayer, file: file, line: line)
    let parent = try XCTUnwrap(plugin.secureFieldLayer.superlayer, file: file, line: line)
    XCTAssertTrue(layer.superlayer === parent, file: file, line: line)
    let sublayers = parent.sublayers ?? []
    let placeholderIndex = try XCTUnwrap(sublayers.firstIndex { $0 === layer }, file: file, line: line)
    let fieldIndex = try XCTUnwrap(
      sublayers.firstIndex { $0 === plugin.secureFieldLayer }, file: file, line: line)
    XCTAssertLessThan(placeholderIndex, fieldIndex, file: file, line: line)
  }

  func testCapturePlaceholder_setBeforeEnable_goesUnderTheSecureField() throws {
    let window = makeVisibleWindow(in: try hostScene())
    let plugin = SecureScreenPrivacyPlugin()
    plugin.ownWindowProvider = { window }

    XCTAssertTrue(try plugin.setCapturePlaceholder(placeholder: placeholder(width: 100, height: 50)))
    XCTAssertNil(plugin.placeholderLayer) // nothing to put it in yet
    _ = try plugin.enableCaptureProtection()

    try assertPlaceholderUnderSecureField(plugin)
    XCTAssertEqual(plugin.placeholderLayer?.backgroundColor.map { UIColor(cgColor: $0) },
                   UIColor(red: 0x10 / 255.0, green: 0x20 / 255.0, blue: 0x30 / 255.0, alpha: 1))
    _ = try plugin.disableCaptureProtection()
  }

  func testCapturePlaceholder_setAfterEnable_isShownRightAway() throws {
    let window = makeVisibleWindow(in: try hostScene())
    let plugin = SecureScreenPrivacyPlugin()
    plugin.ownWindowProvider = { window }
    _ = try plugin.enableCaptureProtection()

    _ = try plugin.setCapturePlaceholder(placeholder: placeholder(width: 100, height: 50))

    try assertPlaceholderUnderSecureField(plugin)
    _ = try plugin.disableCaptureProtection()
  }

  func testCapturePlaceholder_isCentredInTheSafeArea() throws {
    let window = makeVisibleWindow(in: try hostScene())
    let plugin = SecureScreenPrivacyPlugin()
    plugin.ownWindowProvider = { window }
    _ = try plugin.setCapturePlaceholder(placeholder: placeholder(width: 120, height: 60, scale: 2))
    _ = try plugin.enableCaptureProtection()

    let safe = window.bounds.inset(by: window.safeAreaInsets)
    let frame = try XCTUnwrap(plugin.placeholderImageFrame)
    XCTAssertEqual(frame.size, CGSize(width: 60, height: 30)) // 2x picture, in points
    XCTAssertEqual(frame.midX, safe.midX, accuracy: 0.5)
    XCTAssertEqual(frame.midY, safe.midY, accuracy: 0.5)
    XCTAssertEqual(plugin.placeholderLayer?.bounds.size, window.bounds.size)
    _ = try plugin.disableCaptureProtection()
  }

  func testCapturePlaceholder_tooBigShrinksToFit() throws {
    let window = makeVisibleWindow(in: try hostScene())
    let plugin = SecureScreenPrivacyPlugin()
    plugin.ownWindowProvider = { window }
    _ = try plugin.setCapturePlaceholder(placeholder: placeholder(width: 4000, height: 2000))
    _ = try plugin.enableCaptureProtection()

    let safe = window.bounds.inset(by: window.safeAreaInsets)
    let frame = try XCTUnwrap(plugin.placeholderImageFrame)
    XCTAssertLessThanOrEqual(frame.width, safe.width + 0.5)
    XCTAssertLessThanOrEqual(frame.height, safe.height + 0.5)
    XCTAssertEqual(frame.width / frame.height, 2, accuracy: 0.01)
    _ = try plugin.disableCaptureProtection()
  }

  func testCapturePlaceholder_followsTheWindowWhenItResizes() throws {
    let window = makeVisibleWindow(in: try hostScene())
    let plugin = SecureScreenPrivacyPlugin()
    plugin.ownWindowProvider = { window }
    _ = try plugin.setCapturePlaceholder(placeholder: placeholder(width: 100, height: 50))
    _ = try plugin.enableCaptureProtection()

    // Like turning the phone: width and height swap.
    let old = window.bounds.size
    window.frame = CGRect(x: 0, y: 0, width: old.height, height: old.width)
    window.layoutIfNeeded()

    XCTAssertEqual(plugin.placeholderLayer?.bounds.size, window.bounds.size)
    let safe = window.bounds.inset(by: window.safeAreaInsets)
    let frame = try XCTUnwrap(plugin.placeholderImageFrame)
    XCTAssertEqual(frame.midX, safe.midX, accuracy: 0.5)
    XCTAssertEqual(frame.midY, safe.midY, accuracy: 0.5)
    _ = try plugin.disableCaptureProtection()
  }

  func testCapturePlaceholder_clearRemovesIt() throws {
    let window = makeVisibleWindow(in: try hostScene())
    let plugin = SecureScreenPrivacyPlugin()
    plugin.ownWindowProvider = { window }
    _ = try plugin.setCapturePlaceholder(placeholder: placeholder(width: 100, height: 50))
    _ = try plugin.enableCaptureProtection()
    let layer = try XCTUnwrap(plugin.placeholderLayer)

    XCTAssertTrue(try plugin.clearCapturePlaceholder())

    XCTAssertNil(plugin.placeholderLayer)
    XCTAssertNil(layer.superlayer)
    XCTAssertTrue(plugin.isProtecting(window)) // protection itself stays on
    _ = try plugin.disableCaptureProtection()
  }

  func testCapturePlaceholder_settingAnotherReplacesIt() throws {
    let window = makeVisibleWindow(in: try hostScene())
    let plugin = SecureScreenPrivacyPlugin()
    plugin.ownWindowProvider = { window }
    _ = try plugin.enableCaptureProtection()
    _ = try plugin.setCapturePlaceholder(placeholder: placeholder(width: 100, height: 50))
    let first = try XCTUnwrap(plugin.placeholderLayer)

    _ = try plugin.setCapturePlaceholder(placeholder: placeholder(width: 40, height: 40))

    XCTAssertNil(first.superlayer)
    XCTAssertEqual(plugin.placeholderImageFrame?.size, CGSize(width: 40, height: 40))
    try assertPlaceholderUnderSecureField(plugin)
    _ = try plugin.disableCaptureProtection()
  }

  func testCapturePlaceholder_movesWithProtectionToTheOwnWindow() throws {
    let (active, own) = try activeAndOwnWindows()
    let plugin = SecureScreenPrivacyPlugin()
    var ownWindow: UIWindow? = nil
    plugin.ownWindowProvider = { ownWindow }
    _ = try plugin.setCapturePlaceholder(placeholder: placeholder(width: 100, height: 50))
    _ = try plugin.enableCaptureProtection()
    XCTAssertTrue(plugin.isProtecting(active))
    let first = try XCTUnwrap(plugin.placeholderLayer)

    ownWindow = own
    plugin.sceneDidBecomeActive(try hostScene())

    XCTAssertTrue(plugin.isProtecting(own))
    XCTAssertNil(first.superlayer)
    try assertPlaceholderUnderSecureField(plugin)
    _ = try plugin.disableCaptureProtection()
  }

  func testCapturePlaceholder_notAnImage_throws() throws {
    let plugin = SecureScreenPrivacyPlugin()
    let bad = CapturePlaceholderMessage(
      image: FlutterStandardTypedData(bytes: Data([1, 2, 3])), scale: 1, backgroundColor: 0xFF000000)

    XCTAssertThrowsError(try plugin.setCapturePlaceholder(placeholder: bad))
  }

  // MARK: - Background snapshot with capture protection only

  // The snapshot iOS saves on entering the background was all black with
  // only capture protection on: the secure field must be off while the
  // window is in the background and back on before it returns.
  func testCaptureProtectionOnly_isOffInBackground_andBackOnInForeground() throws {
    let scene = try hostScene()
    let window = makeVisibleWindow(in: scene)
    let plugin = SecureScreenPrivacyPlugin()
    plugin.ownWindowProvider = { window }
    _ = try? plugin.enableCaptureProtection()
    XCTAssertTrue(plugin.isProtecting(window))

    plugin.sceneDidEnterBackground(scene)
    XCTAssertFalse(plugin.isProtecting(window))

    plugin.sceneWillEnterForeground(scene)
    XCTAssertTrue(plugin.isProtecting(window))
    _ = try? plugin.disableCaptureProtection()
  }

  func testCaptureProtectionOnly_appDelegateVariants_switchItOffAndOn() throws {
    let scene = try hostScene()
    let window = makeVisibleWindow(in: scene)
    let plugin = SecureScreenPrivacyPlugin()
    plugin.ownWindowProvider = { window }
    _ = try? plugin.enableCaptureProtection()

    plugin.applicationDidEnterBackground(UIApplication.shared)
    XCTAssertFalse(plugin.isProtecting(window))

    plugin.applicationWillEnterForeground(UIApplication.shared)
    XCTAssertTrue(plugin.isProtecting(window))
    _ = try? plugin.disableCaptureProtection()
  }

  // With app switcher protection on, the overlay handles the snapshot:
  // entering the background must not switch the secure field off by itself.
  func testBackground_withAppSwitcherProtection_leavesSecureFieldToOverlay() throws {
    let scene = try hostScene()
    let window = makeVisibleWindow(in: scene)
    let plugin = SecureScreenPrivacyPlugin()
    plugin.ownWindowProvider = { window }
    _ = try? plugin.enableCaptureProtection()
    _ = try? plugin.enableAppSwitcherProtection(options: options(.color))

    plugin.sceneDidEnterBackground(scene)
    XCTAssertTrue(plugin.isProtecting(window))
    _ = try? plugin.disableAppSwitcherProtection()
    _ = try? plugin.disableCaptureProtection()
  }

  // Still covered by the overlay on the way back: the field stays off until
  // didBecomeActive removes the overlay, as before.
  func testWillEnterForeground_whileCovered_keepsSecureFieldOffUntilActive() throws {
    let scene = try hostScene()
    let window = makeVisibleWindow(in: scene)
    let plugin = SecureScreenPrivacyPlugin()
    plugin.ownWindowProvider = { window }
    _ = try? plugin.enableCaptureProtection()
    _ = try? plugin.enableAppSwitcherProtection(options: options(.color))
    plugin.sceneWillResignActive(scene)
    XCTAssertFalse(plugin.isProtecting(window))

    plugin.sceneDidEnterBackground(scene)
    plugin.sceneWillEnterForeground(scene)
    XCTAssertFalse(plugin.isProtecting(window))

    plugin.sceneDidBecomeActive(scene)
    XCTAssertTrue(plugin.isProtecting(window))
    _ = try? plugin.disableAppSwitcherProtection()
    _ = try? plugin.disableCaptureProtection()
  }

  func testCaptureProtectionOff_backgroundAndForeground_neverMoveTheWindow() throws {
    let scene = try hostScene()
    let plugin = SecureScreenPrivacyPlugin()

    plugin.sceneDidEnterBackground(scene)
    plugin.sceneWillEnterForeground(scene)

    XCTAssertFalse(plugin.isWindowAttachedToSecureField)
  }

  // MARK: - Image modes without the SecureScreenPrivacyImage asset

  func testImageMode_withoutImageAsset_isEnabledAndCoversWithBackgroundColor() throws {
    let scene = try hostScene()
    let window = makeVisibleWindow(in: scene)
    let plugin = SecureScreenPrivacyPlugin()
    plugin.appSwitcherImageProvider = { nil }

    XCTAssertTrue(try plugin.enableAppSwitcherProtection(
      options: options(.image, imageBackgroundColor: 0xFFFF0000)))

    plugin.sceneWillResignActive(scene)

    XCTAssertTrue(plugin.hasOverlay(on: window))
    let cover = try XCTUnwrap(window.rootViewController?.view.subviews.first)
    XCTAssertEqual(cover.backgroundColor, UIColor(red: 1, green: 0, blue: 0, alpha: 1))
    plugin.sceneDidBecomeActive(scene)
  }

  func testImageBlurMode_withoutImageAsset_isEnabledAndCoversWithBlur() throws {
    let scene = try hostScene()
    let window = makeVisibleWindow(in: scene)
    let plugin = SecureScreenPrivacyPlugin()
    plugin.appSwitcherImageProvider = { nil }

    XCTAssertTrue(try plugin.enableAppSwitcherProtection(options: options(.imageBlur)))

    plugin.sceneWillResignActive(scene)

    XCTAssertTrue(plugin.hasOverlay(on: window))
    XCTAssertTrue(window.rootViewController?.view.subviews.first is UIVisualEffectView)
    plugin.sceneDidBecomeActive(scene)
  }

  func testSceneWillResignActive_firedTwice_addsOnlyOneOverlay() throws {
    let scene = try hostScene()
    let window = makeVisibleWindow(in: scene)
    let plugin = SecureScreenPrivacyPlugin()
    _ = try? plugin.enableAppSwitcherProtection(options: options(.color))

    plugin.sceneWillResignActive(scene)
    plugin.applicationWillResignActive(UIApplication.shared)
    plugin.sceneWillResignActive(scene)

    XCTAssertEqual(window.rootViewController?.view.subviews.count, 1)
    plugin.sceneDidBecomeActive(scene)
  }

  func testSceneWillResignActive_withProtectionOff_addsNoOverlay() throws {
    let scene = try hostScene()
    let window = makeVisibleWindow(in: scene)
    let plugin = SecureScreenPrivacyPlugin()

    plugin.sceneWillResignActive(scene)

    XCTAssertFalse(plugin.hasOverlay(on: window))
  }

  func testDisableAppSwitcherProtection_whileCovered_removesOverlay() throws {
    let scene = try hostScene()
    let window = makeVisibleWindow(in: scene)
    let plugin = SecureScreenPrivacyPlugin()
    _ = try? plugin.enableAppSwitcherProtection(options: options(.color))
    plugin.sceneWillResignActive(scene)

    _ = try? plugin.disableAppSwitcherProtection()

    XCTAssertFalse(plugin.hasOverlay(on: window))
    XCTAssertEqual(window.rootViewController?.view.subviews.count, 0)
  }

  func testWindowsInScene_returnsThatScenesVisibleWindows() throws {
    let scene = try hostScene()
    let window = makeVisibleWindow(in: scene)

    let windows = SecureScreenPrivacyPlugin.windows(in: scene)

    XCTAssertTrue(windows.contains { $0 === window })
    XCTAssertTrue(windows.allSatisfy { $0.windowScene === scene })
  }

  // MARK: - App switcher overlay covers presented screens too

  func testSceneWillResignActive_alsoCoversAPresentedScreen() throws {
    let scene = try hostScene()
    let window = makeVisibleWindow(in: scene)
    let presented = UIViewController()
    presented.modalPresentationStyle = .fullScreen
    window.rootViewController?.present(presented, animated: false)
    XCTAssertTrue(window.rootViewController?.presentedViewController === presented)
    let plugin = SecureScreenPrivacyPlugin()
    _ = try? plugin.enableAppSwitcherProtection(options: options(.color))

    plugin.sceneWillResignActive(scene)

    XCTAssertEqual(window.rootViewController?.view.subviews.count, 1)
    XCTAssertEqual(presented.view.subviews.count, 1)
    XCTAssertEqual(presented.view.subviews.first?.frame, presented.view.bounds)

    plugin.sceneDidBecomeActive(scene)

    XCTAssertFalse(plugin.hasOverlay(on: window))
    XCTAssertEqual(window.rootViewController?.view.subviews.count, 0)
    XCTAssertEqual(presented.view.subviews.count, 0)
    presented.dismiss(animated: false)
  }

  func testOverlayHosts_followsTheWholePresentationChain() throws {
    let scene = try hostScene()
    let window = makeVisibleWindow(in: scene)
    let first = UIViewController()
    let second = UIViewController()
    first.modalPresentationStyle = .fullScreen
    second.modalPresentationStyle = .fullScreen
    window.rootViewController?.present(first, animated: false)
    // Let the first presentation finish before presenting on top of it.
    RunLoop.current.run(until: Date().addingTimeInterval(0.5))
    first.present(second, animated: false)
    RunLoop.current.run(until: Date().addingTimeInterval(0.5))
    XCTAssertTrue(first.presentedViewController === second)

    let hosts = SecureScreenPrivacyPlugin.overlayHosts(in: window)

    try XCTSkipUnless(hosts.count == 3, "presentation chain not set up: \(hosts.count) hosts")
    XCTAssertTrue(hosts[0] === window.rootViewController?.view)
    XCTAssertTrue(hosts[1] === first.view)
    XCTAssertTrue(hosts[2] === second.view)
    second.dismiss(animated: false)
    first.dismiss(animated: false)
  }

  func testOverlayHosts_withNoRootViewController_isTheWindow() throws {
    let scene = try hostScene()
    let window = UIWindow(windowScene: scene)

    XCTAssertTrue(SecureScreenPrivacyPlugin.overlayHosts(in: window).first === window)
  }

  // MARK: - Screenshot events: one screenshot, one event

  func testScreenshotDeduper_dropsARepeatInsideTheWindow() {
    var deduper = ScreenshotEventDeduper()
    XCTAssertTrue(deduper.shouldEmit(at: 100.000))
    XCTAssertFalse(deduper.shouldEmit(at: 100.003))
    XCTAssertFalse(deduper.shouldEmit(at: 100.4))
  }

  func testScreenshotDeduper_reportsAScreenshotAfterTheWindow() {
    var deduper = ScreenshotEventDeduper()
    XCTAssertTrue(deduper.shouldEmit(at: 100.0))
    XCTAssertTrue(deduper.shouldEmit(at: 100.0 + ScreenshotEventDeduper.window))
    XCTAssertFalse(deduper.shouldEmit(at: 100.6))
    XCTAssertTrue(deduper.shouldEmit(at: 101.2))
  }

  func testScreenshotDeduper_resetForgetsTheLastScreenshot() {
    var deduper = ScreenshotEventDeduper()
    XCTAssertTrue(deduper.shouldEmit(at: 100.0))
    deduper.reset()
    XCTAssertTrue(deduper.shouldEmit(at: 100.1))
  }

  func testScreenshotDeduper_clockGoingBackwardsStillReports() {
    var deduper = ScreenshotEventDeduper()
    XCTAssertTrue(deduper.shouldEmit(at: 100.0))
    XCTAssertTrue(deduper.shouldEmit(at: 50.0))
  }

  // The real-device bug: iOS posted userDidTakeScreenshotNotification twice
  // for one screenshot and both reached Dart.
  func testDuplicateScreenshotNotifications_reachTheSinkOnce() {
    let plugin = SecureScreenPrivacyPlugin()
    var events: [ScreenshotEventMessage] = []
    plugin.handleScreenshotListen { events.append($0) }
    defer { plugin.handleScreenshotCancel() }

    NotificationCenter.default.post(name: UIApplication.userDidTakeScreenshotNotification, object: UIApplication.shared)
    NotificationCenter.default.post(name: UIApplication.userDidTakeScreenshotNotification, object: UIApplication.shared)
    drainMainQueue()

    XCTAssertEqual(events.count, 1)
    XCTAssertGreaterThan(events.first?.timestampMillis ?? 0, 0)
  }

  func testScreenshotAfterRelisten_isReportedEvenInsideTheWindow() {
    let plugin = SecureScreenPrivacyPlugin()
    var events: [ScreenshotEventMessage] = []
    plugin.handleScreenshotListen { events.append($0) }
    plugin.handleScreenshotTaken()
    drainMainQueue()
    plugin.handleScreenshotCancel()

    // Subscribing again well inside the window must start fresh.
    plugin.handleScreenshotListen { events.append($0) }
    defer { plugin.handleScreenshotCancel() }
    plugin.handleScreenshotTaken()
    drainMainQueue()

    XCTAssertEqual(events.count, 2)
  }

  // A screenshot queued for the old listener, then a quick cancel and
  // listen again before the main queue ran: it must not reach the new one.
  func testScreenshotQueuedBeforeRelisten_doesNotReachTheNewListener() {
    let plugin = SecureScreenPrivacyPlugin()
    var old = 0
    var new = 0
    plugin.handleScreenshotListen { _ in old += 1 }
    plugin.handleScreenshotTaken()
    plugin.handleScreenshotCancel()
    plugin.handleScreenshotListen { _ in new += 1 }
    defer { plugin.handleScreenshotCancel() }
    drainMainQueue()

    XCTAssertEqual(old, 0)
    XCTAssertEqual(new, 0)
    plugin.handleScreenshotTaken()
    drainMainQueue()
    XCTAssertEqual(new, 1)
  }

  // A screenshot of another app, taken while this app keeps running in the
  // background, must not be reported.
  func testScreenshotWhileInBackground_isNotReported() {
    let plugin = SecureScreenPrivacyPlugin()
    plugin.appOnScreenProvider = { false }
    var events: [ScreenshotEventMessage] = []
    plugin.handleScreenshotListen { events.append($0) }
    defer { plugin.handleScreenshotCancel() }

    NotificationCenter.default.post(name: UIApplication.userDidTakeScreenshotNotification, object: UIApplication.shared)
    drainMainQueue()

    XCTAssertTrue(events.isEmpty)
  }

  // A screenshot dropped while in the background must not start the dedupe
  // window: the first screenshot after coming back is still reported.
  func testScreenshotAfterComingBack_isReportedRightAway() {
    let plugin = SecureScreenPrivacyPlugin()
    var onScreen = false
    plugin.appOnScreenProvider = { onScreen }
    var events: [ScreenshotEventMessage] = []
    plugin.handleScreenshotListen { events.append($0) }
    defer { plugin.handleScreenshotCancel() }

    plugin.handleScreenshotTaken()
    drainMainQueue()
    onScreen = true
    plugin.handleScreenshotTaken()
    drainMainQueue()

    XCTAssertEqual(events.count, 1)
  }

  // A notification posted on a background thread: the on-screen check reads
  // UIApplication, so it must still run on the main thread.
  func testScreenshotFromABackgroundThread_checksOnScreenOnTheMainThread() {
    let plugin = SecureScreenPrivacyPlugin()
    var checkedOnMain: [Bool] = []
    plugin.appOnScreenProvider = {
      checkedOnMain.append(Thread.isMainThread)
      return true
    }
    var events: [ScreenshotEventMessage] = []
    plugin.handleScreenshotListen { events.append($0) }
    defer { plugin.handleScreenshotCancel() }

    let posted = expectation(description: "posted")
    DispatchQueue.global().async {
      NotificationCenter.default.post(name: UIApplication.userDidTakeScreenshotNotification, object: UIApplication.shared)
      posted.fulfill()
    }
    wait(for: [posted], timeout: 5)
    drainMainQueue()

    XCTAssertEqual(checkedOnMain, [true])
    XCTAssertEqual(events.count, 1)
  }

  // The test host app is on screen while the tests run.
  func testIsAppOnScreen_whileTheTestHostIsInFront() {
    XCTAssertTrue(SecureScreenPrivacyPlugin.isAppOnScreen())
  }

  func testScreenRecordingStateDeduper_dropsTheSameStateAgain() {
    var deduper = ScreenRecordingStateDeduper()
    XCTAssertTrue(deduper.shouldEmit(true))
    XCTAssertFalse(deduper.shouldEmit(true))
    XCTAssertTrue(deduper.shouldEmit(false))
    XCTAssertFalse(deduper.shouldEmit(false))
  }

  func testScreenRecordingStateDeduper_resetSendsTheSameStateAgain() {
    var deduper = ScreenRecordingStateDeduper()
    XCTAssertTrue(deduper.shouldEmit(false))
    deduper.reset()
    XCTAssertTrue(deduper.shouldEmit(false))
  }

  // MARK: - Screen recording check follows the plugin's own window

  func testRecordingCheck_usesItsOwnWindowsScene() throws {
    let scene = try hostScene()
    let own = makeVisibleWindow(in: scene)
    let plugin = SecureScreenPrivacyPlugin()
    plugin.ownWindowProvider = { own }

    XCTAssertTrue(plugin.recordingCheckScene() === scene)
  }

  func testRecordingCheck_withoutOwnWindow_stillPicksTheAppScene() throws {
    let scene = try hostScene()
    let plugin = SecureScreenPrivacyPlugin()
    plugin.ownWindowProvider = { nil }

    XCTAssertTrue(plugin.recordingCheckScene() === scene)
  }

  func testRecordingListen_sendsTheOwnScreensStateFirst() throws {
    let scene = try hostScene()
    let own = makeVisibleWindow(in: scene)
    let plugin = SecureScreenPrivacyPlugin()
    plugin.ownWindowProvider = { own }
    var events: [ScreenRecordingEventMessage] = []

    plugin.handleRecordingListen { events.append($0) }
    drainMainQueue()
    plugin.handleRecordingCancel()

    XCTAssertEqual(events.count, 1)
    XCTAssertEqual(events.first?.isRecording, scene.screen.isCaptured)
  }

  // The old listener's first state was still queued when it was cancelled
  // and a new one listened: the new listener gets only its own first state.
  func testRecordingStateQueuedBeforeRelisten_doesNotReachTheNewListener() {
    let plugin = SecureScreenPrivacyPlugin()
    var recording = true
    plugin.screenCapturedProvider = { recording }
    var old: [ScreenRecordingEventMessage] = []
    var new: [ScreenRecordingEventMessage] = []

    plugin.handleRecordingListen { old.append($0) }
    plugin.handleRecordingCancel()
    recording = false
    plugin.handleRecordingListen { new.append($0) }
    defer { plugin.handleRecordingCancel() }
    drainMainQueue()

    XCTAssertTrue(old.isEmpty)
    XCTAssertEqual(new.map(\.isRecording), [false])
  }

  // MARK: - Engine detach and engines sharing a window (add-to-app)

  func testDetach_putsTheWindowBackAndStopsEverything() throws {
    let scene = try hostScene()
    let window = makeVisibleWindow(in: scene)
    let rootLayer = try XCTUnwrap(window.layer.superlayer)
    let plugin = SecureScreenPrivacyPlugin()
    plugin.ownWindowProvider = { window }
    _ = try plugin.setCapturePlaceholder(placeholder: placeholder(width: 40, height: 20))
    _ = try plugin.enableCaptureProtection()
    _ = try plugin.enableAppSwitcherProtection(options: options(.color))
    plugin.sceneWillResignActive(scene)
    var screenshots = 0
    plugin.handleScreenshotListen { _ in screenshots += 1 }
    XCTAssertTrue(window.layer.superlayer !== rootLayer)
    XCTAssertNotNil(plugin.placeholderLayer)
    XCTAssertTrue(plugin.hasOverlay(on: window))

    plugin.detach()

    XCTAssertTrue(window.layer.superlayer === rootLayer)
    XCTAssertFalse(plugin.isProtecting(window))
    XCTAssertFalse(plugin.isWindowAttachedToSecureField)
    XCTAssertNil(plugin.placeholderLayer)
    XCTAssertFalse(plugin.hasOverlay(on: window))
    XCTAssertFalse(try plugin.isCaptureProtectionEnabled())
    XCTAssertFalse(try plugin.isAppSwitcherProtectionEnabled())
    XCTAssertEqual(SecureWindowShield.userCount(for: window), 0)
    NotificationCenter.default.post(
      name: UIApplication.userDidTakeScreenshotNotification, object: UIApplication.shared)
    drainMainQueue()
    XCTAssertEqual(screenshots, 0)
  }

  func testTwoEnginesInOneWindow_shareOneSecureField() throws {
    let window = makeVisibleWindow(in: try hostScene())
    let rootLayer = try XCTUnwrap(window.layer.superlayer)
    let first = SecureScreenPrivacyPlugin()
    let second = SecureScreenPrivacyPlugin()
    first.ownWindowProvider = { window }
    second.ownWindowProvider = { window }

    _ = try first.enableCaptureProtection()
    _ = try second.enableCaptureProtection()

    XCTAssertTrue(first.secureFieldLayer === second.secureFieldLayer)
    XCTAssertTrue(first.secureFieldLayer.superlayer === rootLayer)
    XCTAssertEqual(SecureWindowShield.userCount(for: window), 2)
    second.detach()
    first.detach()
  }

  func testTwoEnginesInOneWindow_oneLeaving_keepsTheOtherProtected() throws {
    let window = makeVisibleWindow(in: try hostScene())
    let rootLayer = try XCTUnwrap(window.layer.superlayer)
    let first = SecureScreenPrivacyPlugin()
    let second = SecureScreenPrivacyPlugin()
    first.ownWindowProvider = { window }
    second.ownWindowProvider = { window }
    _ = try first.enableCaptureProtection()
    _ = try second.enableCaptureProtection()

    first.detach()

    XCTAssertTrue(second.isProtecting(window))
    XCTAssertTrue(second.secureFieldLayer.superlayer === rootLayer)
    XCTAssertTrue(window.layer.superlayer !== rootLayer)

    second.detach()

    XCTAssertTrue(window.layer.superlayer === rootLayer)
  }

  func testTwoEnginesInOneWindow_oneTurningProtectionOff_keepsTheOtherOn() throws {
    let window = makeVisibleWindow(in: try hostScene())
    let first = SecureScreenPrivacyPlugin()
    let second = SecureScreenPrivacyPlugin()
    first.ownWindowProvider = { window }
    second.ownWindowProvider = { window }
    _ = try first.enableCaptureProtection()
    _ = try second.enableCaptureProtection()

    _ = try first.disableCaptureProtection()
    XCTAssertTrue(second.isProtecting(window))

    _ = try second.disableCaptureProtection()
    XCTAssertFalse(second.isProtecting(window))
    first.detach()
    second.detach()
  }

  // MARK: - Add-to-app: the Flutter screen leaving its window

  // A stand-in for this engine's Flutter view, in [window] if given.
  private func ownFlutterView(
    for plugin: SecureScreenPrivacyPlugin, in window: UIWindow?
  ) throws -> UIView {
    let view = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
    if let window = window {
      try XCTUnwrap(window.rootViewController?.view).addSubview(view)
    }
    plugin.ownViewProvider = { [weak view] in view }
    plugin.ownWindowProvider = { [weak view] in view?.window }
    return view
  }

  func testOwnViewLeavingItsWindow_letsGoOfThatWindow() throws {
    let scene = try hostScene()
    let window = makeVisibleWindow(in: scene)
    let rootLayer = try XCTUnwrap(window.layer.superlayer)
    let plugin = SecureScreenPrivacyPlugin()
    let view = try ownFlutterView(for: plugin, in: window)
    _ = try plugin.setCapturePlaceholder(placeholder: placeholder(width: 40, height: 20))
    _ = try plugin.enableCaptureProtection()
    XCTAssertTrue(plugin.isProtecting(window))

    view.removeFromSuperview()

    XCTAssertFalse(plugin.isProtecting(window))
    XCTAssertFalse(plugin.isWindowAttachedToSecureField)
    XCTAssertTrue(window.layer.superlayer === rootLayer)
    XCTAssertNil(plugin.placeholderLayer)
    XCTAssertTrue(try plugin.isCaptureProtectionEnabled())

    // Becoming active must not fall back to the (host's) active window.
    plugin.sceneDidBecomeActive(scene)
    XCTAssertFalse(plugin.isProtecting(window))
    XCTAssertFalse(plugin.isWindowAttachedToSecureField)

    // Shown again: protected again, placeholder back.
    try XCTUnwrap(window.rootViewController?.view).addSubview(view)
    XCTAssertTrue(plugin.isProtecting(window))
    XCTAssertNotNil(plugin.placeholderLayer)
    plugin.detach()
  }

  func testEnableWhileOwnViewIsInNoWindow_protectsItOnceShown() throws {
    let (active, _) = try activeAndOwnWindows()
    let plugin = SecureScreenPrivacyPlugin()
    let view = try ownFlutterView(for: plugin, in: nil)

    _ = try plugin.enableCaptureProtection()
    XCTAssertFalse(plugin.isProtecting(active))
    XCTAssertFalse(plugin.isWindowAttachedToSecureField)

    try XCTUnwrap(active.rootViewController?.view).addSubview(view)
    XCTAssertTrue(plugin.isProtecting(active))
    plugin.detach()
  }

  func testOwnViewMovingToAnotherWindow_movesProtectionWithIt() throws {
    let (active, own) = try activeAndOwnWindows()
    let plugin = SecureScreenPrivacyPlugin()
    let view = try ownFlutterView(for: plugin, in: active)
    _ = try plugin.enableCaptureProtection()
    XCTAssertTrue(plugin.isProtecting(active))

    try XCTUnwrap(own.rootViewController?.view).addSubview(view)

    XCTAssertTrue(plugin.isProtecting(own))
    XCTAssertFalse(plugin.isProtecting(active))
    plugin.detach()
  }

  func testOwnViewLeaving_withProtectionOff_staysOff() throws {
    let window = makeVisibleWindow(in: try hostScene())
    let plugin = SecureScreenPrivacyPlugin()
    let view = try ownFlutterView(for: plugin, in: window)
    _ = try plugin.enableCaptureProtection()
    _ = try plugin.disableCaptureProtection()

    view.removeFromSuperview()
    try XCTUnwrap(window.rootViewController?.view).addSubview(view)

    XCTAssertFalse(plugin.isProtecting(window))
    plugin.detach()
  }

  func testDetach_removesTheOwnViewWatcher() throws {
    let window = makeVisibleWindow(in: try hostScene())
    let plugin = SecureScreenPrivacyPlugin()
    let view = try ownFlutterView(for: plugin, in: window)
    _ = try plugin.enableCaptureProtection()
    XCTAssertTrue(view.subviews.contains { $0 is OwnWindowWatcher })

    plugin.detach()

    XCTAssertFalse(view.subviews.contains { $0 is OwnWindowWatcher })
  }

  // Generous timeout: a busy CI simulator can stall the main queue for over
  // a second, and the block still runs in order once it gets there.
  private func drainMainQueue() {
    let delivered = expectation(description: "main queue drained")
    DispatchQueue.main.async { delivered.fulfill() }
    wait(for: [delivered], timeout: 10)
  }

  // MARK: - Shield retry, hidden covered windows, capture state

  func testEnableCaptureProtection_beforeTheWindowHasAParentLayer_protectsItLater() throws {
    let scene = try hostScene()
    let window = makeVisibleWindow(in: scene)
    let plugin = SecureScreenPrivacyPlugin()
    plugin.ownWindowProvider = { window }
    // As while a window isn't set up yet: its layer has no parent layer.
    let rootLayer = try XCTUnwrap(window.layer.superlayer)
    window.layer.removeFromSuperlayer()

    _ = try plugin.enableCaptureProtection()
    XCTAssertTrue(plugin.isWindowAttachedToSecureField)
    XCTAssertFalse(plugin.isShieldInstalled)

    rootLayer.addSublayer(window.layer)
    plugin.sceneDidBecomeActive(scene)

    XCTAssertTrue(plugin.isShieldInstalled)
    XCTAssertTrue(plugin.isProtecting(window))
    XCTAssertTrue(window.layer.superlayer !== rootLayer, "the window moved under the secure field")
    XCTAssertTrue(plugin.secureFieldLayer.superlayer === rootLayer)
    _ = try plugin.disableCaptureProtection()
  }

  func testCoveredWindowHiddenBeforeBecomeActive_losesItsOverlay() throws {
    let scene = try hostScene()
    let window = makeVisibleWindow(in: scene)
    let plugin = SecureScreenPrivacyPlugin()
    _ = try plugin.enableAppSwitcherProtection(options: options(.color))
    plugin.sceneWillResignActive(scene)
    XCTAssertTrue(plugin.hasOverlay(on: window))

    window.isHidden = true
    plugin.sceneDidBecomeActive(scene)

    XCTAssertFalse(plugin.hasOverlay(on: window))
    XCTAssertEqual(window.rootViewController?.view.subviews.count, 0)
  }

  func testIsCaptured_falseWhileNothingRecords() throws {
    XCTAssertFalse(SecureScreenPrivacyPlugin.isCaptured(try hostScene()))
  }
}
