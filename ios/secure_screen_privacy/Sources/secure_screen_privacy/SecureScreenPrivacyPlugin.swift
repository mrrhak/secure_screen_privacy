import Flutter
import UIKit

public class SecureScreenPrivacyPlugin: NSObject, FlutterPlugin, FlutterSceneLifeCycleDelegate,
  SecureScreenPrivacyPluginApi
{
  /// The secure text field holding the protected window (see
  /// SecureWindowShield), shared with every other engine protecting the
  /// same window.
  private var shield: SecureWindowShield?
  private weak var attachedWindow: UIWindow?
  // The window showing this plugin's own Flutter view. On iPad multi-window
  // each window runs its own engine with its own plugin instance, so
  // capture protection must follow this window, not whichever scene happens
  // to be active (that can be another window of the same app). A property so
  // tests can stand in for the registrar. nil falls back to activeWindow().
  var ownWindowProvider: () -> UIWindow? = { nil }
  // This plugin's own Flutter view (the registrar's view controller's view),
  // or nil when there is none. When it exists but is in no window (add-to-app:
  // the Flutter screen was dismissed while its engine lives on), protection
  // lets go of the window instead of falling back to the active one, which
  // is then the host app's native screen. A property so tests can stand in.
  var ownViewProvider: () -> UIView? = { nil }
  private var ownWindowWatcher: OwnWindowWatcher?
  private var captureProtectionOn = false

  // Capture placeholder: what screenshots and recordings show instead of
  // black while capture protection is on (see installPlaceholder()).
  private var placeholderImage: UIImage?
  private var placeholderBackground: UIColor = .black
  private var placeholderView: CapturePlaceholderView?
  private var placeholderProbe: PlaceholderLayoutProbe?

  // App switcher protection state.
  private var appSwitcherMode: String?
  // Where image/imageBlur modes get their picture. A property (not a direct
  // UIImage(named:) call) so tests can simulate a host app without the asset.
  var appSwitcherImageProvider: () -> UIImage? = { UIImage(named: "SecureScreenPrivacyImage") }
  private var appSwitcherBlurIntensity: String = "ultraLight"
  private var appSwitcherColor: UIColor = .black
  private var appSwitcherImageBackgroundColor: UIColor = .black
  private var appSwitcherProtectionOn = false
  // The overlay views covering each window (one per overlay host, see
  // overlayHosts(in:)), keyed weakly by the window: on iPad multi-window
  // each UIWindowScene resigns/activates independently, so a single shared
  // overlay slot could cover the wrong window or be removed from a window
  // that is still in the App Switcher.
  private let overlays = NSMapTable<UIWindow, NSArray>.weakToStrongObjects()
  private var screenshotEventSink: ((ScreenshotEventMessage) -> Void)?
  // Collapses the duplicate screenshot notifications iOS posts for a single
  // screenshot (see handleScreenshotTaken()).
  var screenshotDeduper = ScreenshotEventDeduper()
  // Whether the app is on screen right now (see isAppOnScreen()); a
  // variable so tests can simulate a backgrounded app.
  var appOnScreenProvider: () -> Bool = { SecureScreenPrivacyPlugin.isAppOnScreen() }
  private var screenRecordingEventSink: ((ScreenRecordingEventMessage) -> Void)?
  private var isRecordingListening = false
  // Bumped on every listen and cancel. An event is sent from an async block
  // on the main queue; one queued before a quick cancel and listen again
  // reached the new listener as if it were its own (an old screenshot, or a
  // recording state ahead of the new listener's first one). Each block keeps
  // the subscription it was made for and sends nothing once that has ended.
  private var screenshotSubscription = 0
  private var recordingSubscription = 0
  // Drops a recording state equal to the last one sent (see
  // emitScreenRecordingEvent).
  var screenRecordingStateDeduper = ScreenRecordingStateDeduper()
  // Strong references: FlutterEventChannel.setStreamHandler does not
  // document that it retains the handler, so this plugin holds them
  // explicitly rather than relying on undocumented retention behavior.
  private var screenshotStreamHandler: ScreenshotStreamHandler?
  private var screenRecordingStreamHandler: ScreenRecordingStreamHandler?

  public static func register(with registrar: FlutterPluginRegistrar) {
    let messenger = registrar.messenger()
    let instance = SecureScreenPrivacyPlugin()
    instance.ownWindowProvider = { [weak registrar] in registrar?.viewController?.view.window }
    instance.ownViewProvider = { [weak registrar] in registrar?.viewController?.view }
    instance.watchOwnViewIfNeeded()
    SecureScreenPrivacyPluginApiSetup.setUp(binaryMessenger: messenger, api: instance)
    // Register both delegate styles so re-attachment fires regardless of
    // whether the host app is UIApplicationDelegate-only or UIScene-based
    // (legacy app-delegate lifecycle callbacks stop firing for scene-based
    // apps on newer iOS versions).
    registrar.addApplicationDelegate(instance)
    registrar.addSceneDelegate(instance)

    // One handler object per stream: a single handler registered against
    // two channels can't tell which channel's onListen/onCancel it's being
    // called for, so sharing one would arm one stream's native side effects
    // whenever the other is subscribed to.
    let screenshotHandler = ScreenshotStreamHandler(plugin: instance)
    instance.screenshotStreamHandler = screenshotHandler
    ScreenshotEventsStreamHandler.register(with: messenger, streamHandler: screenshotHandler)
    let recordingHandler = ScreenRecordingStreamHandler(plugin: instance)
    instance.screenRecordingStreamHandler = recordingHandler
    ScreenRecordingEventsStreamHandler.register(with: messenger, streamHandler: recordingHandler)
  }

  // Called when this plugin's engine goes away (add-to-app apps that create
  // and drop engines). Before, nothing was undone: the window stayed moved
  // under a secure field nobody controlled any more, so it could stay hidden
  // from screenshots for good, and the observers, placeholder and overlays
  // stayed behind.
  public func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    detach()
    SecureScreenPrivacyPluginApiSetup.setUp(binaryMessenger: registrar.messenger(), api: nil)
  }

  // Undoes everything this instance did, so a dropped engine leaves the
  // window as it found it. Another engine protecting the same window keeps
  // its protection (see SecureWindowShield).
  func detach() {
    handleScreenshotCancel()
    handleRecordingCancel()
    removeAllOverlays()
    removePlaceholder()
    placeholderImage = nil
    shield?.release(by: self)
    shield = nil
    attachedWindow = nil
    removeOwnWindowWatcher()
    captureProtectionOn = false
    appSwitcherProtectionOn = false
    appSwitcherMode = nil
  }

  // MARK: - SecureScreenPrivacyPluginApi (Pigeon host API)

  func enableCaptureProtection() throws -> Bool {
    setCaptureProtection(true)
  }

  func disableCaptureProtection() throws -> Bool {
    setCaptureProtection(false)
  }

  func isCaptureProtectionEnabled() throws -> Bool {
    captureProtectionOn
  }

  func setCapturePlaceholder(placeholder: CapturePlaceholderMessage) throws -> Bool {
    guard
      let image = UIImage(
        data: placeholder.image.data, scale: CGFloat(max(placeholder.scale, 1)))
    else {
      throw PigeonError(
        code: "invalid-placeholder", message: "The capture placeholder image is not a valid PNG.",
        details: nil)
    }
    placeholderImage = image
    placeholderBackground = SecureScreenPrivacyPlugin.color(
      fromARGB: NSNumber(value: placeholder.backgroundColor))
    installPlaceholder()
    return true
  }

  func clearCapturePlaceholder() throws -> Bool {
    placeholderImage = nil
    removePlaceholder()
    return true
  }

  func enableAppSwitcherProtection(options: AppSwitcherOptionsMessage) throws -> Bool {
    setAppSwitcherProtection(options)
  }

  func disableAppSwitcherProtection() throws -> Bool {
    clearAppSwitcherProtection()
  }

  func isAppSwitcherProtectionEnabled() throws -> Bool {
    appSwitcherProtectionOn
  }

  // Sent once when Dart starts. A hot restart restarts Dart but keeps this
  // plugin, so protection and the placeholder stayed on while the restarted
  // app thought they were off. Like disable, it never moves the window.
  func reset() throws -> Bool {
    placeholderImage = nil
    removePlaceholder()
    if appSwitcherProtectionOn { clearAppSwitcherProtection() }
    if captureProtectionOn { setCaptureProtection(false) }
    return true
  }

  // MARK: - Screenshot detection
  //
  // Subscribing to the Dart stream (onListen) starts observing
  // UIApplication.userDidTakeScreenshotNotification; cancelling (onCancel)
  // stops it. There is no separate start/stop method - the subscription is
  // the toggle. This notification is UIApplication-level (posted once per
  // screenshot regardless of how many UIScenes exist), unlike
  // applicationWillResignActive/sceneWillResignActive above, so it needs no
  // scene-specific dual-hook. It can still arrive more than once for a
  // single screenshot, though - see handleScreenshotTaken().

  func handleScreenshotListen(_ sink: @escaping (ScreenshotEventMessage) -> Void) {
    screenshotEventSink = sink
    screenshotSubscription += 1
    screenshotDeduper.reset()
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleScreenshotTaken),
      name: UIApplication.userDidTakeScreenshotNotification,
      object: nil
    )
  }

  func handleScreenshotCancel() {
    NotificationCenter.default.removeObserver(self, name: UIApplication.userDidTakeScreenshotNotification, object: nil)
    screenshotSubscription += 1
    screenshotEventSink = nil
  }

  // Apple's documentation does not explicitly guarantee
  // userDidTakeScreenshotNotification is posted on the main thread. It's
  // commonly observed to be main-thread in practice, but the event sink
  // must only be invoked on the platform (main) thread, so the dispatch
  // below is a cheap, unconditional safety net rather than an assumption.
  //
  // One screenshot can post the notification twice: on an iPhone 17 Pro
  // (iOS 27.2.1) a single screenshot posted it twice, 3 ms apart, to the
  // one observer this plugin registers - so every screenshot was reported
  // twice. The deduper drops any repeat that arrives within its window of
  // the last reported screenshot.
  //
  // iOS tells every running app about a screenshot, also an app that keeps
  // running in the background (audio, location, ...), so a screenshot of
  // another app would be reported. Like Android 14+'s ScreenCaptureCallback,
  // only a screenshot taken while this app is on screen is reported.
  //
  // The on-screen check reads UIApplication, which is main-thread only, and
  // the deduper is shared state, so both run inside the main-thread block.
  // The time is taken when the notification arrives.
  @objc func handleScreenshotTaken() {
    let uptime = ProcessInfo.processInfo.systemUptime
    let millis = Int64(Date().timeIntervalSince1970 * 1000)
    let subscription = screenshotSubscription
    DispatchQueue.main.async { [weak self] in
      guard let self = self, self.screenshotSubscription == subscription else { return }
      guard self.appOnScreenProvider() else { return }
      guard self.screenshotDeduper.shouldEmit(at: uptime) else { return }
      self.screenshotEventSink?(ScreenshotEventMessage(timestampMillis: millis))
    }
  }

  // On screen = at least one app window scene is in the foreground, active
  // or inactive: an inactive scene is still visible (Control Center or a
  // system alert over it, or the other app focused in iPad Split View), so
  // it is in the screenshot. Without any app window scene, the app-wide
  // state decides.
  static func isAppOnScreen() -> Bool {
    let appScenes = UIApplication.shared.connectedScenes
      .filter { $0.session.role == .windowApplication }
    if appScenes.isEmpty {
      return UIApplication.shared.applicationState != .background
    }
    return appScenes.contains {
      $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive
    }
  }

  // MARK: - Screen recording detection
  //
  // Subscribing to the Dart stream (onListen, forwarded via
  // ScreenRecordingStreamHandler below) starts observing
  // UIScreen.capturedDidChangeNotification; cancelling (onCancel) stops it -
  // same subscribe-is-the-toggle model as screenshot detection above.
  // Because `.isCaptured` is a live boolean re-read on every notification
  // firing (not a directional start/stop event), one observer naturally
  // reports both start and stop transitions correctly - unlike Android 14,
  // there's no "stuck true" problem here.

  private var isScreenCaptured: Bool { screenCapturedProvider() }

  // Whether this app's screen is being recorded or mirrored; replaced in tests.
  lazy var screenCapturedProvider: () -> Bool = { [unowned self] in
    guard let scene = self.recordingCheckScene() else { return false }
    return SecureScreenPrivacyPlugin.isCaptured(scene)
  }

  // UIScreen.isCaptured is marked to be deprecated in favour of the scene's
  // own capture state (iOS 17+), so that is read where it exists.
  // capturedDidChangeNotification still fires for both.
  static func isCaptured(_ scene: UIWindowScene) -> Bool {
    if #available(iOS 17.0, *) {
      switch scene.traitCollection.sceneCaptureState {
      case .active: return true
      case .inactive: return false
      default: break  // unspecified: not known yet, so ask the screen
      }
    }
    return scene.screen.isCaptured
  }

  // The scene whose screen says whether this app is being recorded or
  // mirrored: the scene of this engine's own window first, like capture
  // protection (protectionTargetWindow()). Before, it was the active scene's
  // key window, which on iPad multi-window can be another window of the app,
  // on another screen with Stage Manager and an external display, and is
  // nil while the app is inactive (e.g. Control Center open to start a
  // recording); the fallback then took any connected scene, which could be
  // an external-display scene instead of an app window. Without an own
  // window: the active window's scene, then an app-window scene (active,
  // then inactive, then any), then any scene. A false negative would drop a
  // real recording, so a scene is always picked when one exists.
  func recordingCheckScene() -> UIWindowScene? {
    if let scene = ownWindowProvider()?.windowScene { return scene }
    if let scene = activeWindow()?.windowScene { return scene }
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let appScenes = scenes.filter { $0.session.role == .windowApplication }
    return appScenes.first(where: { $0.activationState == .foregroundActive })
      ?? appScenes.first(where: { $0.activationState == .foregroundInactive })
      ?? appScenes.first
      ?? scenes.first
  }

  func handleRecordingListen(_ sink: @escaping (ScreenRecordingEventMessage) -> Void) {
    screenRecordingEventSink = sink
    isRecordingListening = true
    recordingSubscription += 1
    // A new subscriber always gets the current state first.
    screenRecordingStateDeduper.reset()
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(handleScreenCapturedChange),
      name: UIScreen.capturedDidChangeNotification,
      object: nil
    )
    // Emitted immediately so a late subscriber sees an already-in-progress
    // recording rather than waiting for the next transition.
    emitScreenRecordingEvent(isScreenCaptured)
  }

  func handleRecordingCancel() {
    NotificationCenter.default.removeObserver(self, name: UIScreen.capturedDidChangeNotification, object: nil)
    isRecordingListening = false
    recordingSubscription += 1
    screenRecordingEventSink = nil
  }

  @objc private func handleScreenCapturedChange() {
    emitScreenRecordingEvent(isScreenCaptured)
  }

  // Apple doesn't document capturedDidChangeNotification as guaranteed
  // main-thread, same reasoning as handleScreenshotTaken's dispatch above.
  //
  // Only a change of state is sent: subscribing reports the current state,
  // and capturedDidChangeNotification is not promised to post only when
  // isCaptured changes, so the same state could reach Dart twice in a row.
  // Checked on the main queue, where the deduper is reset, so it is never
  // touched from two threads.
  private func emitScreenRecordingEvent(_ isRecording: Bool) {
    let millis = Int64(Date().timeIntervalSince1970 * 1000)
    let subscription = recordingSubscription
    DispatchQueue.main.async { [weak self] in
      guard let self = self, self.recordingSubscription == subscription,
        self.screenRecordingStateDeduper.shouldEmit(isRecording)
      else { return }
      self.screenRecordingEventSink?(
        ScreenRecordingEventMessage(isRecording: isRecording, timestampMillis: millis))
    }
  }

  // MARK: - Choosing the window to protect
  //
  // The secure field itself lives in SecureWindowShield (bottom of the file).

  private func activeWindow() -> UIWindow? {
    if let windowScene = UIApplication.shared.connectedScenes
      .first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene {
      return windowScene.keyWindow
    }
    return nil
  }

  // This engine's own window first; the active scene's key window only when
  // there is no own view controller to go by. Re-run on every enable and
  // become-active, so a fallback pick moves to the own window as soon as
  // that window exists. When the own view exists but is in no window, there
  // is nothing of this engine on screen to protect: nil. Before, that fell
  // back to the active window too, so in add-to-app the host app's native
  // screens stayed protected after the Flutter screen was dismissed.
  private func protectionTargetWindow() -> UIWindow? {
    watchOwnViewIfNeeded()
    if let own = ownWindowProvider() { return own }
    if ownViewProvider() != nil { return nil }
    return activeWindow()
  }

  // A hidden view inside the own Flutter view tells us when that view moves
  // to another window or out of every window (a Flutter screen presented and
  // dismissed in add-to-app), which no app or scene lifecycle event reports.
  func watchOwnViewIfNeeded() {
    guard let view = ownViewProvider() else { return }
    if let watcher = ownWindowWatcher, watcher.superview === view { return }
    removeOwnWindowWatcher()
    let watcher = OwnWindowWatcher(frame: .zero)
    ownWindowWatcher = watcher
    view.insertSubview(watcher, at: 0)
    // Set after inserting: only later moves matter, and reacting to the
    // insertion itself would re-enter this from attachWindowIfNeeded.
    watcher.onWindowChange = { [weak self] in self?.ownWindowDidChange() }
  }

  // Silenced first: its own removal moves it out of the window, which would
  // otherwise report a change and install a new watcher right away.
  private func removeOwnWindowWatcher() {
    ownWindowWatcher?.onWindowChange = nil
    ownWindowWatcher?.removeFromSuperview()
    ownWindowWatcher = nil
  }

  private func ownWindowDidChange() {
    guard ownWindowProvider() != nil else {
      releaseAttachedWindow()
      return
    }
    guard captureProtectionOn else { return }
    attachWindowIfNeeded()
    if let attached = attachedWindow, overlays.object(forKey: attached) != nil { return }
    setSecure(true)
  }

  // Lets go of the protected window (the protection state is kept, and
  // applied again when the own view is back in a window).
  private func releaseAttachedWindow() {
    removePlaceholder()
    shield?.release(by: self)
    shield = nil
    attachedWindow = nil
  }

  private func attachWindowIfNeeded() {
    guard let window = protectionTargetWindow() else {
      if ownViewProvider() != nil { releaseAttachedWindow() }
      return
    }
    guard window !== attachedWindow else {
      retryShieldInstall()
      return
    }

    // Leave the previous window (its layer goes back where it was once no
    // other engine protects it) and join, or set up, the new one's shield.
    removePlaceholder()
    shield?.release(by: self)
    shield = SecureWindowShield.acquire(for: window, by: self)
    attachedWindow = window
    installPlaceholder()
  }

  // The shield could not move the window under the secure field when it was
  // made (the window had no parent layer yet, e.g. not shown). Before, it was
  // never tried again: the same window returned early above, so the screen
  // could still be captured while protection reported on. Each attach (become
  // active, the own window moving, enabling again) tries again.
  private func retryShieldInstall() {
    guard let shield = shield, !shield.isInstalled else { return }
    shield.installIfNeeded()
    if shield.isInstalled { installPlaceholder() }
  }

  // MARK: - Capture placeholder
  //
  // The placeholder goes in the window's parent layer, just under the secure
  // field (which holds the window). On screen the opaque window covers it.
  // Screenshots and recordings leave out everything inside the secure field,
  // so they show the placeholder instead of black. Checked on a real iPhone
  // for screenshots, recordings and rotation.
  //
  // Its layer is not in any view hierarchy, so nothing tells it when the
  // window turns or resizes. A hidden probe view inside the window does:
  // it resizes with the window and reports layout and safe area changes.

  private func installPlaceholder() {
    removePlaceholder()
    guard let image = placeholderImage, let window = attachedWindow, let shield = shield,
      let rootLayer = shield.field.layer.superlayer
    else { return }

    let view = CapturePlaceholderView(image: image, background: placeholderBackground)
    rootLayer.insertSublayer(view.layer, below: shield.field.layer)
    placeholderView = view

    let probe = PlaceholderLayoutProbe(frame: window.bounds)
    probe.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    probe.isUserInteractionEnabled = false
    probe.isHidden = true
    probe.onLayout = { [weak self] in self?.layoutPlaceholder() }
    window.insertSubview(probe, at: 0)
    placeholderProbe = probe

    layoutPlaceholder()
  }

  private func removePlaceholder() {
    placeholderView?.layer.removeFromSuperlayer()
    placeholderView = nil
    placeholderProbe?.removeFromSuperview()
    placeholderProbe = nil
  }

  private func layoutPlaceholder() {
    guard let view = placeholderView, let window = attachedWindow,
      let rootLayer = view.layer.superlayer
    else { return }
    view.layout(
      frame: window.layer.convert(window.layer.bounds, to: rootLayer),
      safeArea: window.bounds.inset(by: window.safeAreaInsets))
  }

  // The requested state is always recorded, even when no window can be
  // attached yet (e.g. a call made during cold launch, before any scene is
  // foregroundActive): handleDidBecomeActive() attaches the window and
  // applies it once the app becomes active. Dropping the request instead
  // would leave the screen unprotected with no later retry.
  //
  // Only enabling moves the window under the secure field. Disabling used to
  // do it too, so every app using SecureScreenPrivacyNavigatorObserver had
  // its window moved at startup (the first route disables protection) even
  // if no route ever turned it on.
  // This engine's wish for its window's secure field. The field stays on
  // while any engine sharing the window wants it on.
  private func setSecure(_ on: Bool) {
    shield?.setSecure(on, for: self)
  }

  @discardableResult
  private func setCaptureProtection(_ enabled: Bool) -> Bool {
    captureProtectionOn = enabled
    if enabled {
      attachWindowIfNeeded()
    }
    setSecure(enabled)
    return true
  }

  // MARK: - App switcher protection
  //
  // Shows a blur/image/color overlay over the window while the app is
  // resigning active, so the interactive App Switcher snapshot (captured at
  // that moment, per Apple's guidance on preventing sensitive content in the
  // task switcher - `didEnterBackground` fires too late for this) shows the
  // overlay instead of live content. If capture protection is on, the secure
  // text field trick would otherwise force a blank snapshot regardless of
  // the overlay's content, so showOverlay() disables it - but only once
  // the overlay is actually attached, immediately for every mode (all four
  // attach synchronously), so there's no gap where the field is off and
  // nothing has replaced it yet. It's restored by
  // clearAppSwitcherProtection() and handleDidBecomeActive().
  //
  // Note this hook also fires on transient interruptions (incoming call,
  // Siri, Control Center, share sheet) - the overlay will briefly flash in
  // those cases too, which is inherent to the technique.

  private func setAppSwitcherProtection(_ options: AppSwitcherOptionsMessage) -> Bool {
    let mode = SecureScreenPrivacyPlugin.modeName(options.mode)
    // A missing SecureScreenPrivacyImage asset no longer refuses the call:
    // returning false left the App Switcher showing live content, and the
    // route observer (which ignores the result) never noticed. The overlay
    // falls back instead (see makeOverlayView), so the screen stays hidden.
    if (mode == "image" || mode == "imageBlur"), appSwitcherImageProvider() == nil {
      NSLog(
        "secure_screen_privacy: no \"SecureScreenPrivacyImage\" in the app's asset catalog; "
          + "\(mode) mode falls back to \(mode == "image" ? "imageBackgroundColor" : "blur") in the App Switcher.")
    }

    appSwitcherMode = mode
    appSwitcherBlurIntensity = SecureScreenPrivacyPlugin.blurIntensityName(options.blurIntensity)
    appSwitcherColor = SecureScreenPrivacyPlugin.color(fromARGB: NSNumber(value: options.color))
    appSwitcherImageBackgroundColor = SecureScreenPrivacyPlugin.color(
      fromARGB: NSNumber(value: options.imageBackgroundColor))
    appSwitcherProtectionOn = true
    return true
  }

  @discardableResult
  private func clearAppSwitcherProtection() -> Bool {
    appSwitcherProtectionOn = false
    appSwitcherMode = nil
    removeAllOverlays()
    // Restores what showOverlay() turned off, in case this is called
    // while the overlay is already attached (e.g. app switcher protection
    // explicitly disabled while backgrounded) - without this, capture
    // protection would report enabled but the underlying secure field
    // would stay off until the next foreground transition.
    if captureProtectionOn {
      setSecure(true)
    }
    return true
  }

  // Covers every overlay host in the window (see overlayHosts(in:)) with
  // its own overlay view, all attached synchronously in this one call.
  private func showOverlay(mode: String, in window: UIWindow) {
    var views: [UIView] = []
    for host in SecureScreenPrivacyPlugin.overlayHosts(in: window) {
      guard let view = makeOverlayView(mode: mode) else { continue }
      view.frame = host.bounds
      view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      host.addSubview(view)
      views.append(view)
    }
    guard !views.isEmpty else { return }
    overlays.setObject(views as NSArray, forKey: window)
    // Only safe to disable here: this is the one point the overlay is
    // guaranteed to already be covering the window, for every mode -
    // disabling it any earlier (e.g. in handleWillResignActive) would leave
    // a window where the secure field is off but nothing has replaced it
    // yet. Only for the window the secure field actually protects: on iPad
    // multi-window, covering some other scene's window must not switch off
    // capture protection for a window that may still be live.
    if captureProtectionOn, window === attachedWindow {
      setSecure(false)
    }
  }

  // The views to put an overlay on: the root view controller's view plus the
  // view of every view controller presented on top of it (share sheet,
  // image picker, alert, a full-screen or sheet modal...). Covering only the
  // root view left any presented screen above the overlay, so its live
  // content showed in the App Switcher. A sheet that doesn't fill the window
  // gets its own overlay sized to it, and the root's overlay covers the rest.
  //
  // Root view controller's view rather than the window itself: under test,
  // a blur/imageBlur overlay attached straight to the window never showed
  // any real backdrop content in the App Switcher snapshot regardless of
  // blurIntensity/style, suggesting that snapshot mechanism walks from
  // rootViewController.view as "the app's content" rather than arbitrary
  // window subviews.
  static func overlayHosts(in window: UIWindow) -> [UIView] {
    var hosts: [UIView] = []
    var controller = window.rootViewController
    if let rootView = controller?.viewIfLoaded { hosts.append(rootView) }
    while let presented = controller?.presentedViewController {
      if let view = presented.viewIfLoaded { hosts.append(view) }
      controller = presented
    }
    return hosts.isEmpty ? [window] : hosts
  }

  private func makeOverlayView(mode: String) -> UIView? {
    switch mode {
    case "blur":
      return UIVisualEffectView(
        effect: UIBlurEffect(style: SecureScreenPrivacyPlugin.blurStyle(forIntensity: appSwitcherBlurIntensity)))
    case "image":
      // No image asset: a plain imageBackgroundColor cover, so the screen
      // is still hidden.
      guard let image = appSwitcherImageProvider() else {
        let colorView = UIView()
        colorView.backgroundColor = appSwitcherImageBackgroundColor
        return colorView
      }
      let imageView = UIImageView(image: image)
      // .scaleAspectFit (not .scaleAspectFill) so the whole image is visible
      // rather than cropped when its aspect ratio doesn't match the window's -
      // a square placeholder image, for instance, would otherwise have most
      // of its height cropped off on a tall phone screen. The opaque
      // background covers the resulting letterbox/pillarbox bars so they
      // don't reveal live content underneath.
      imageView.contentMode = .scaleAspectFit
      imageView.clipsToBounds = true
      imageView.backgroundColor = appSwitcherImageBackgroundColor
      return imageView
    case "imageBlur":
      // Same sharp image as "image" mode, over a live UIVisualEffectView
      // blur of whatever's behind the window. Both the blur and the sharp
      // image attach in one synchronous step, so there's never a frame
      // where one is visible without the other. No image asset: just the
      // blur, so the screen is still hidden.
      guard let image = appSwitcherImageProvider() else {
        return UIVisualEffectView(
          effect: UIBlurEffect(style: SecureScreenPrivacyPlugin.blurStyle(forIntensity: appSwitcherBlurIntensity)))
      }
      let container = UIView()

      let blurView = UIVisualEffectView(
        effect: UIBlurEffect(style: SecureScreenPrivacyPlugin.blurStyle(forIntensity: appSwitcherBlurIntensity)))
      blurView.frame = container.bounds
      blurView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      container.addSubview(blurView)

      let imageView = UIImageView(image: image)
      imageView.frame = container.bounds
      imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      imageView.contentMode = .scaleAspectFit
      imageView.clipsToBounds = true
      imageView.backgroundColor = .clear
      container.addSubview(imageView)
      return container
    case "color":
      let colorView = UIView()
      colorView.backgroundColor = appSwitcherColor
      return colorView
    default:
      return nil
    }
  }

  private func removeOverlay(from window: UIWindow) {
    (overlays.object(forKey: window) as? [UIView])?.forEach { $0.removeFromSuperview() }
    overlays.removeObject(forKey: window)
  }

  private func removeAllOverlays() {
    for case let views as [UIView] in overlays.objectEnumerator()?.allObjects ?? [] {
      views.forEach { $0.removeFromSuperview() }
    }
    overlays.removeAllObjects()
  }

  // The window(s) to cover for a resigning/activating UIScene, taken from
  // that scene itself rather than from activeWindow(): by the time
  // sceneWillResignActive runs, the scene may already have left
  // .foregroundActive, so activeWindow() can return nil (no overlay at all,
  // live content in the App Switcher) or, on iPad multi-window, another
  // still-active scene's window (wrong window covered).
  static func windows(in scene: UIScene) -> [UIWindow] {
    guard let windowScene = scene as? UIWindowScene else { return [] }
    let windows = windowScene.windows.filter { !$0.isHidden }
    return windows.isEmpty ? windowScene.windows : windows
  }

  // App-delegate path (apps without a UIScene lifecycle): the app delegate's
  // own window, falling back to the key window of any foreground scene -
  // again without requiring .foregroundActive, for the same reason as above.
  private func appDelegateWindow(_ application: UIApplication) -> UIWindow? {
    if let window = application.delegate?.window ?? nil { return window }
    let scenes = application.connectedScenes.compactMap { $0 as? UIWindowScene }
      .filter { $0.activationState == .foregroundActive || $0.activationState == .foregroundInactive }
    for scene in scenes {
      if let key = scene.windows.first(where: { $0.isKeyWindow }) { return key }
    }
    return scenes.first?.windows.first
  }

  // The mode and intensity names the rest of this file works with, the same
  // names as the Dart AppSwitcherProtectionMode and BlurIntensity values.
  static func modeName(_ mode: AppSwitcherModeMessage) -> String {
    switch mode {
    case .blur: return "blur"
    case .image: return "image"
    case .color: return "color"
    case .imageBlur: return "imageBlur"
    }
  }

  static func blurIntensityName(_ intensity: BlurIntensityMessage) -> String {
    switch intensity {
    case .ultraLight: return "ultraLight"
    case .light: return "light"
    case .medium: return "medium"
    case .heavy: return "heavy"
    }
  }

  // Four explicit, developer-chosen tiers - not a continuous value bucketed
  // into styles, so .systemThickMaterial (Apple's most opaque/legible
  // translucent material) is a legitimate top tier a developer opts into
  // here, rather than an ambiguous point on an auto-scaled continuum that
  // could look no more blurred than the step before it. Falls back to the
  // lightest tier (matching the Dart-side default) for any unrecognized
  // name, e.g. a version skew between an older native build and a newer
  // Dart client that added a fifth tier.
  private static func blurStyle(forIntensity intensity: String) -> UIBlurEffect.Style {
    switch intensity {
    case "ultraLight": return .systemUltraThinMaterial
    case "light": return .systemThinMaterial
    case "medium": return .systemMaterial
    case "heavy": return .systemThickMaterial
    default: return .systemUltraThinMaterial
    }
  }

  private static func color(fromARGB value: NSNumber) -> UIColor {
    let bits = UInt32(truncatingIfNeeded: value.int64Value)
    let alpha = CGFloat((bits >> 24) & 0xFF) / 255.0
    let red = CGFloat((bits >> 16) & 0xFF) / 255.0
    let green = CGFloat((bits >> 8) & 0xFF) / 255.0
    let blue = CGFloat(bits & 0xFF) / 255.0
    return UIColor(red: red, green: green, blue: blue, alpha: alpha)
  }

  // MARK: - App lifecycle
  //
  // Scene-based apps get sceneWillResignActive/sceneDidBecomeActive per
  // UIScene; apps without a scene lifecycle get the app-delegate variants.
  // Both resolve the window(s) to act on from the callback's own scene or
  // application, never from whichever scene is foregroundActive right now.
  private func handleWillResignActive(windows: [UIWindow]) {
    guard appSwitcherProtectionOn, let mode = appSwitcherMode else { return }
    // Both the app-delegate and scene-delegate variants can fire for the
    // same transition - skip a window that is already covered.
    for window in windows where overlays.object(forKey: window) == nil {
      // showOverlay attaches synchronously for every mode, so by the time
      // this call returns (the point at which the OS can capture the App
      // Switcher snapshot) the overlay is already covering the window.
      showOverlay(mode: mode, in: window)
    }
  }

  private func handleDidBecomeActive(windows: [UIWindow]?) {
    if let windows = windows {
      windows.forEach { removeOverlay(from: $0) }
    } else {
      removeAllOverlays()
    }
    guard captureProtectionOn else { return }
    attachWindowIfNeeded()
    // Leave the secure field off while the protected window is still
    // covered (another scene became active, not this one): showOverlay()
    // turned it off so the overlay, not a blank frame, is what's captured.
    if let attached = attachedWindow, overlays.object(forKey: attached) != nil { return }
    setSecure(true)
  }

  // The snapshot iOS saves when the app enters the background (shown in the
  // App Switcher afterwards) treats the secure layer like any other capture,
  // so with capture protection on and app switcher protection off it came out
  // all black. The live App Switcher (opened straight from the app) was fine.
  // So the secure field is switched off once the window is in the background,
  // where nothing of it is on screen to capture, and back on before it
  // returns. With app switcher protection on, the overlay already handles the
  // snapshot (see showOverlay()), and the field stays as it is.
  // `scene` is nil for the app-delegate variants (the whole app).
  private func handleDidEnterBackground(scene: UIScene?) {
    guard captureProtectionOn, !appSwitcherProtectionOn,
      let attached = attachedWindow
    else { return }
    if let scene = scene, attached.windowScene !== scene { return }
    setSecure(false)
  }

  private func handleWillEnterForeground(scene: UIScene?) {
    guard captureProtectionOn, let attached = attachedWindow else { return }
    if let scene = scene, attached.windowScene !== scene { return }
    // Still covered by the app switcher overlay: showOverlay() keeps the
    // field off until handleDidBecomeActive() removes the overlay.
    if overlays.object(forKey: attached) != nil { return }
    setSecure(true)
  }

  public func applicationDidEnterBackground(_ application: UIApplication) {
    handleDidEnterBackground(scene: nil)
  }

  public func sceneDidEnterBackground(_ scene: UIScene) {
    handleDidEnterBackground(scene: scene)
  }

  public func applicationWillEnterForeground(_ application: UIApplication) {
    handleWillEnterForeground(scene: nil)
  }

  public func sceneWillEnterForeground(_ scene: UIScene) {
    handleWillEnterForeground(scene: scene)
  }

  public func applicationWillResignActive(_ application: UIApplication) {
    handleWillResignActive(windows: appDelegateWindow(application).map { [$0] } ?? [])
  }

  public func sceneWillResignActive(_ scene: UIScene) {
    handleWillResignActive(windows: SecureScreenPrivacyPlugin.windows(in: scene))
  }

  public func applicationDidBecomeActive(_ application: UIApplication) {
    // The whole app is active again - nothing should stay covered.
    handleDidBecomeActive(windows: nil)
  }

  public func sceneDidBecomeActive(_ scene: UIScene) {
    // All of the scene's windows, hidden ones too: a window covered on
    // resign and hidden before this kept its overlay (only visible windows
    // were uncovered), which showed again when the window did.
    handleDidBecomeActive(windows: (scene as? UIWindowScene)?.windows ?? [])
  }

  // Test-only: whether a window is attached for capture protection.
  var isWindowAttachedToSecureField: Bool {
    attachedWindow != nil
  }

  // Test-only: whether that window's layer is under the secure field.
  var isShieldInstalled: Bool { shield?.isInstalled == true }

  // Test-only view of which windows currently carry an overlay.
  func isProtecting(_ window: UIWindow) -> Bool {
    window === attachedWindow && shield?.field.isSecureTextEntry == true
  }

  func hasOverlay(on window: UIWindow) -> Bool {
    overlays.object(forKey: window) != nil
  }

  // Test-only views of the capture placeholder.
  var placeholderLayer: CALayer? { placeholderView?.layer }
  var placeholderImageFrame: CGRect? { placeholderView?.imageView.frame }
  var secureFieldLayer: CALayer { shield?.field.layer ?? CALayer() }
}

// MARK: - Secure layer technique
//
// Reparents a window's layer as a sublayer of a UITextField's internal
// secure layer. Toggling isSecureTextEntry then makes the OS treat the whole
// window as secure content, blocking both screenshots and screen recording
// capture of it.
//
// One shield per window, shared by every plugin instance (one per Flutter
// engine) protecting it. Before, each instance moved the window under its
// own field: a second engine in the same window (add-to-app) put its field
// inside the first one's, and when either let go, it pulled the window out
// from under the other, which then believed it was still protecting it.
// The field is secure while any instance wants it, and the window's layer
// goes back where it was when the last instance leaves.
final class SecureWindowShield {
  private static let shields = NSMapTable<UIWindow, SecureWindowShield>.weakToStrongObjects()

  /// Fresh for every window, so no stale layer state carries over.
  let field = UITextField()
  private weak var window: UIWindow?
  private let users = NSHashTable<AnyObject>.weakObjects()
  private let secureUsers = NSHashTable<AnyObject>.weakObjects()

  static func acquire(for window: UIWindow, by user: AnyObject) -> SecureWindowShield {
    let shield = shields.object(forKey: window) ?? {
      let created = SecureWindowShield(window: window)
      shields.setObject(created, forKey: window)
      return created
    }()
    shield.users.add(user)
    return shield
  }

  /// How many instances share this window's shield (tests only).
  static func userCount(for window: UIWindow) -> Int {
    shields.object(forKey: window)?.users.allObjects.count ?? 0
  }

  /// Whether the window's layer sits under the secure field. False while
  /// the window has no parent layer yet (not shown) or the field has no
  /// secure sublayer; installIfNeeded() tries again.
  private(set) var isInstalled = false
  private static var loggedMissingSecureLayer = false

  private init(window: UIWindow) {
    self.window = window
    installIfNeeded()
  }

  func installIfNeeded() {
    guard !isInstalled, let window = window, let rootLayer = window.layer.superlayer else { return }

    field.semanticContentAttribute = .forceLeftToRight
    field.textAlignment = .left

    // Briefly attach to build the internal sublayer hierarchy, then detach
    // immediately to avoid a circular view hierarchy (EXC_BAD_ACCESS on
    // iOS 26+ if left attached).
    window.addSubview(field)
    field.layoutIfNeeded()
    field.removeFromSuperview()

    let secureLayer: CALayer?
    if #available(iOS 17.0, *) {
      secureLayer = field.layer.sublayers?.last
    } else {
      secureLayer = field.layer.sublayers?.first
    }
    // UITextField's layer tree is private: a future iOS may build it
    // differently. Before, that failed silently; now it shows in the logs.
    guard let secureLayer = secureLayer else {
      if !SecureWindowShield.loggedMissingSecureLayer {
        SecureWindowShield.loggedMissingSecureLayer = true
        NSLog(
          "secure_screen_privacy: UITextField has no secure sublayer on this iOS version; "
            + "capture protection can't hide the window.")
      }
      return
    }

    field.layer.frame = .zero
    rootLayer.addSublayer(field.layer)
    secureLayer.addSublayer(window.layer)
    isInstalled = true
  }

  func setSecure(_ on: Bool, for user: AnyObject) {
    if on {
      secureUsers.add(user)
    } else {
      secureUsers.remove(user)
    }
    field.isSecureTextEntry = !secureUsers.allObjects.isEmpty
  }

  func release(by user: AnyObject) {
    setSecure(false, for: user)
    users.remove(user)
    guard users.allObjects.isEmpty else { return }
    if let window = window {
      if let rootLayer = field.layer.superlayer {
        rootLayer.addSublayer(window.layer)
      }
      SecureWindowShield.shields.removeObject(forKey: window)
    }
    field.layer.removeFromSuperlayer()
  }
}

// What screenshots and recordings show while capture protection is on: the
// background colour with the picture Dart drew centred in the safe area,
// shrunk to fit when it is bigger than that area (never enlarged).
final class CapturePlaceholderView: UIView {
  let imageView = UIImageView()

  init(image: UIImage, background: UIColor) {
    super.init(frame: .zero)
    backgroundColor = background
    imageView.image = image
    imageView.contentMode = .scaleAspectFit
    addSubview(imageView)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { nil }

  /// [frame] is where the window sits in the parent layer; [safeArea] is the
  /// window's safe area in window coordinates.
  func layout(frame newFrame: CGRect, safeArea: CGRect) {
    frame = newFrame
    let area = safeArea.isEmpty ? bounds : safeArea
    var size = imageView.image?.size ?? .zero
    if size.width > 0, size.height > 0, area.width > 0, area.height > 0 {
      let shrink = min(1, area.width / size.width, area.height / size.height)
      size = CGSize(width: size.width * shrink, height: size.height * shrink)
    }
    imageView.frame = CGRect(
      x: area.midX - size.width / 2, y: area.midY - size.height / 2,
      width: size.width, height: size.height)
  }
}

// A hidden view inside the own Flutter view that reports when that view
// moves to another window or out of every window (see watchOwnViewIfNeeded).
final class OwnWindowWatcher: UIView {
  var onWindowChange: (() -> Void)?

  override init(frame: CGRect) {
    super.init(frame: frame)
    isHidden = true
    isUserInteractionEnabled = false
    isAccessibilityElement = false
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { nil }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    onWindowChange?()
  }
}

// A hidden view inside the window that resizes with it and reports every
// layout and safe area change, so the placeholder can follow rotation and
// iPad resizing without polling.
final class PlaceholderLayoutProbe: UIView {
  var onLayout: (() -> Void)?

  override func layoutSubviews() {
    super.layoutSubviews()
    onLayout?()
  }

  override func safeAreaInsetsDidChange() {
    super.safeAreaInsetsDidChange()
    onLayout?()
  }
}

// Decides whether a screenshot notification is a new screenshot or a repeat
// of the one just reported. Times are monotonic seconds (systemUptime), so a
// wall-clock change can't swallow or duplicate an event. The window is
// measured from the last *reported* screenshot and is far shorter than two
// real screenshots can be taken apart, yet far longer than the few
// milliseconds between duplicate notifications.
struct ScreenshotEventDeduper {
  static let window: TimeInterval = 0.5
  private var lastEmittedAt: TimeInterval?

  mutating func shouldEmit(at now: TimeInterval) -> Bool {
    if let last = lastEmittedAt, now - last >= 0, now - last < ScreenshotEventDeduper.window {
      return false
    }
    lastEmittedAt = now
    return true
  }

  mutating func reset() {
    lastEmittedAt = nil
  }
}

// Lets a screen recording state through only when it differs from the last
// one sent. Only touched from the main queue.
struct ScreenRecordingStateDeduper {
  private var lastState: Bool?

  mutating func shouldEmit(_ state: Bool) -> Bool {
    if lastState == state { return false }
    lastState = state
    return true
  }

  mutating func reset() {
    lastState = nil
  }
}

// Pigeon stream handlers, one per event channel, forwarding to the plugin.
private final class ScreenshotStreamHandler: ScreenshotEventsStreamHandler {
  weak var plugin: SecureScreenPrivacyPlugin?

  init(plugin: SecureScreenPrivacyPlugin) {
    self.plugin = plugin
  }

  override func onListen(withArguments arguments: Any?, sink: PigeonEventSink<ScreenshotEventMessage>) {
    plugin?.handleScreenshotListen { sink.success($0) }
  }

  override func onCancel(withArguments arguments: Any?) {
    plugin?.handleScreenshotCancel()
  }
}

private final class ScreenRecordingStreamHandler: ScreenRecordingEventsStreamHandler {
  weak var plugin: SecureScreenPrivacyPlugin?

  init(plugin: SecureScreenPrivacyPlugin) {
    self.plugin = plugin
  }

  override func onListen(withArguments arguments: Any?, sink: PigeonEventSink<ScreenRecordingEventMessage>) {
    plugin?.handleRecordingListen { sink.success($0) }
  }

  override func onCancel(withArguments arguments: Any?) {
    plugin?.handleRecordingCancel()
  }
}
