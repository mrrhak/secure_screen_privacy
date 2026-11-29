package com.mrrhak.secure_screen_privacy

import android.app.Activity
import android.app.ActivityManager
import android.app.Application
import android.content.ComponentCallbacks
import android.content.ContentResolver
import android.content.Context
import android.content.res.Configuration
import android.database.ContentObserver
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.provider.MediaStore
import android.util.TypedValue
import android.view.Window
import android.view.WindowManager
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import java.util.Collections
import java.util.WeakHashMap
import java.util.function.Consumer

/** SecureScreenPrivacyPlugin */
class SecureScreenPrivacyPlugin :
    FlutterPlugin,
    SecureScreenPrivacyPluginApi,
    ActivityAware {
    private lateinit var appContext: Context
    private var activity: Activity? = null
    private var captureProtectionOn = false

    // App switcher protection state. Android has no custom overlay - see the
    // "App switcher protection" section below for why FLAG_SECURE alone is
    // the whole implementation here, unlike iOS which keeps a full set of
    // custom overlay modes.
    private var appSwitcherProtectionOn = false
    private var appSwitcherMode: String? = null
    private var appSwitcherColor: Int? = null
    private var appSwitcherImageBackgroundColor: Int? = null

    // App Switcher card colour (Android 13+ only). While FLAG_SECURE is on,
    // Android shows a blank card filled with the task's background colour,
    // which by default is the theme's android:colorBackground read once at
    // Activity start - so it ignores AppSwitcherProtectionMode.color and
    // keeps the old colour after a dark/light switch until the app restarts.
    // The plugin sets that colour itself via setTaskDescription: the chosen
    // colour for color/image mode, otherwise the theme's current
    // colorBackground, re-applied on every pause and configuration change.
    // See appSwitcherCardColor below.
    private var hasSetTaskBackgroundColor = false
    private var lifecycleCallbacks: Application.ActivityLifecycleCallbacks? = null
    private var configurationCallbacks: ComponentCallbacks? = null

    // Screenshot event stream. Two detection paths, picked by
    // screenshotDetectionPathForSdkInt: on API 34+ the OS's own
    // Activity.ScreenCaptureCallback (exact, once per screenshot of this
    // app's visible Activity - Activity-scoped, so wired through the
    // ActivityAware callbacks via isScreenshotListening, like screen
    // recording below); below API 34 a MediaStore ContentObserver registered
    // against the engine-scoped appContext, de-duplicated by
    // screenshotDeduper.
    private var screenshotEventChannel: ScreenshotEventsEventChannel? = null
    private var screenshotEventSink: PigeonEventSink<ScreenshotEventMessage>? = null
    private var isScreenshotListening = false
    private var screenshotCaptureCallback: Activity.ScreenCaptureCallback? = null // API 34+ only
    private var screenshotContentObserver: ContentObserver? = null
    private val screenshotDeduper = ScreenshotEventDeduper()
    // Which MediaStore observer is the live one (see ScreenshotObserverSessions).
    private val screenshotSessions = ScreenshotObserverSessions()

    // Dedicated background thread so the MediaStore query in
    // handleMediaStoreChange() never runs on the main thread (disk IO);
    // only the final EventSink.success() call is hopped back to main, since
    // EventSink must be invoked on the platform thread. Its lifecycle
    // matches the ContentObserver's 1:1 (started in onListen, stopped in
    // onCancel).
    private var screenshotObserverThread: HandlerThread? = null

    // Below API 34 the MediaStore observer only runs while this plugin's
    // Activity is started (on screen), like the API 34+ callback and iOS.
    // Before, it ran while the app was in the background too, so a
    // screenshot of another app (or any new image) was reported as one of
    // this app. Filtering on delivery wasn't enough: Android freezes a
    // cached app and hands it the queued changes when it comes back to the
    // front, so they arrived looking like on-screen screenshots. Volatile:
    // also read on screenshotObserverThread.
    @Volatile private var isActivityStarted = false
    private var activityVisibilityCallbacks: Application.ActivityLifecycleCallbacks? = null

    // Screen recording event stream. Unlike the screenshot ContentObserver
    // above, both Android detection APIs are Activity-scoped
    // (act.windowManager / act.mainExecutor need a live Activity), so this
    // needs its own isRecordingListening flag wired through the ActivityAware
    // callbacks below rather than being set up once at engine-attach time.
    private var screenRecordingEventChannel: ScreenRecordingEventsEventChannel? = null
    private var screenRecordingEventSink: PigeonEventSink<ScreenRecordingEventMessage>? = null
    private var isRecordingListening = false
    private var screenRecordingCallback: Consumer<Int>? = null // API 35+ only
    private val screenRecordingStateDeduper = ScreenRecordingStateDeduper()

    override fun onAttachedToEngine(flutterPluginBinding: FlutterPlugin.FlutterPluginBinding) {
        appContext = flutterPluginBinding.applicationContext
        val messenger = flutterPluginBinding.binaryMessenger
        SecureScreenPrivacyPluginApi.setUp(messenger, this)

        // Each stream has its own handler object: one handler registered
        // against two channels couldn't tell which channel's onListen /
        // onCancel it's being called for, and would arm one stream's native
        // side effects whenever the other is subscribed to.
        screenshotEventChannel = ScreenshotEventsStreamHandler.register(messenger, screenshotStreamHandler)
        screenRecordingEventChannel =
            ScreenRecordingEventsStreamHandler.register(messenger, screenRecordingStreamHandler)
    }

    // SecureScreenPrivacyPluginApi (Pigeon host API)

    override fun enableCaptureProtection(): Boolean = setCaptureProtection(true)

    override fun disableCaptureProtection(): Boolean = setCaptureProtection(false)

    override fun isCaptureProtectionEnabled(): Boolean = captureProtectionOn

    // Android has no way to show custom content in a screenshot or recording
    // of a FLAG_SECURE window: screenshots are refused (or saved black) and
    // recordings show black. The placeholder is accepted so the same Dart
    // code runs on both platforms, and nothing changes.
    override fun setCapturePlaceholder(placeholder: CapturePlaceholderMessage): Boolean = true

    override fun clearCapturePlaceholder(): Boolean = true

    override fun enableAppSwitcherProtection(options: AppSwitcherOptionsMessage): Boolean =
        setAppSwitcherProtection(
            appSwitcherModeName(options.mode),
            options.color.toInt(),
            options.imageBackgroundColor.toInt(),
        )

    override fun disableAppSwitcherProtection(): Boolean = clearAppSwitcherProtection()

    override fun isAppSwitcherProtectionEnabled(): Boolean = appSwitcherProtectionOn

    // Sent once when Dart starts. A hot restart restarts Dart but keeps this
    // plugin, so protection stayed on while the restarted app thought it was
    // off. Only undoes what this plugin turned on, so a FLAG_SECURE the app
    // set itself survives a cold start. App switcher first, so the flag goes
    // only once neither needs it.
    override fun reset(): Boolean {
        if (appSwitcherProtectionOn) clearAppSwitcherProtection()
        if (captureProtectionOn) setCaptureProtection(false)
        return true
    }

    private val screenRecordingStreamHandler = object : ScreenRecordingEventsStreamHandler() {
        override fun onListen(p0: Any?, sink: PigeonEventSink<ScreenRecordingEventMessage>) {
            screenRecordingEventSink = sink
            isRecordingListening = true
            // A new subscriber always gets the current state first.
            screenRecordingStateDeduper.reset()
            // Below API 35 there's nothing to register, so tell the
            // subscriber once that the state is unknown instead of
            // sending nothing. Sent here, not on Activity attach, so it
            // isn't repeated on every Activity recreation.
            if (screenRecordingRegistrationPathForSdkInt(Build.VERSION.SDK_INT) ==
                ScreenRecordingRegistrationPath.UNSUPPORTED
            ) {
                emitScreenRecordingEvent(null)
            }
            registerScreenRecordingCallbacksIfNeeded()
        }

        override fun onCancel(p0: Any?) {
            isRecordingListening = false
            unregisterScreenRecordingCallbacks()
            screenRecordingEventSink = null
        }
    }

    // Screenshot detection
    //
    // Subscribing to the Dart stream (onListen) starts detection; cancelling
    // (onCancel) stops it. There is no separate start/stop method - the
    // subscription is the toggle. API 34+ registers the Activity's
    // ScreenCaptureCallback. Below API 34 a ContentObserver on the images
    // MediaStore runs while the plugin's Activity is started (see
    // updateScreenshotObserver); see shouldEmitScreenshotEvent for its
    // filtering heuristic and documented tradeoffs.

    private val screenshotStreamHandler = object : ScreenshotEventsStreamHandler() {
        override fun onListen(p0: Any?, sink: PigeonEventSink<ScreenshotEventMessage>) {
            screenshotEventSink = sink
            isScreenshotListening = true
            when (screenshotDetectionPathForSdkInt(Build.VERSION.SDK_INT)) {
                ScreenshotDetectionPath.ACTIVITY_SCREEN_CAPTURE_CALLBACK -> registerScreenshotCaptureCallbackIfNeeded()
                ScreenshotDetectionPath.MEDIA_STORE_OBSERVER -> updateScreenshotObserver()
            }
        }

        override fun onCancel(p0: Any?) {
            isScreenshotListening = false
            unregisterScreenshotCaptureCallback()
            unregisterScreenshotObserver()
            screenshotEventSink = null
        }
    }

    // Starts the MediaStore observer while subscribed and on screen, and
    // stops it otherwise. Only used below API 34.
    private fun updateScreenshotObserver() {
        if (screenshotDetectionPathForSdkInt(Build.VERSION.SDK_INT) !=
            ScreenshotDetectionPath.MEDIA_STORE_OBSERVER
        ) return
        if (isScreenshotListening && isActivityStarted) {
            registerScreenshotObserver()
        } else {
            unregisterScreenshotObserver()
        }
    }

    // Tracks whether this plugin's Activity is started. Registered on the
    // Application (works on every API level) and filtered to that Activity.
    private fun registerActivityVisibilityCallbacks(act: Activity) {
        unregisterActivityVisibilityCallbacks(act)
        val callbacks = object : Application.ActivityLifecycleCallbacks {
            override fun onActivityStarted(a: Activity) {
                if (a !== activity) return
                isActivityStarted = true
                updateScreenshotObserver()
            }

            override fun onActivityStopped(a: Activity) {
                if (a !== activity) return
                isActivityStarted = false
                updateScreenshotObserver()
            }

            override fun onActivityCreated(a: Activity, b: Bundle?) {}
            override fun onActivityResumed(a: Activity) {}
            override fun onActivityPaused(a: Activity) {}
            override fun onActivitySaveInstanceState(a: Activity, b: Bundle) {}
            override fun onActivityDestroyed(a: Activity) {}
        }
        val app = act.application ?: return
        app.registerActivityLifecycleCallbacks(callbacks)
        activityVisibilityCallbacks = callbacks
    }

    private fun unregisterActivityVisibilityCallbacks(act: Activity?) {
        activityVisibilityCallbacks?.let { act?.application?.unregisterActivityLifecycleCallbacks(it) }
        activityVisibilityCallbacks = null
    }

    // An Activity attached after it already started (rarely, e.g. an engine
    // attached late) gets no onActivityStarted, so its start state is taken
    // from the process: on screen when an Activity is in front or visible.
    // Normally the plugin attaches during onCreate and the callback follows.
    private fun isProcessOnScreen(): Boolean =
        try {
            val info = ActivityManager.RunningAppProcessInfo()
            ActivityManager.getMyMemoryState(info)
            isOnScreenImportance(info.importance)
        } catch (e: RuntimeException) {
            false
        }

    private fun attachActivityVisibility(act: Activity) {
        if (screenshotDetectionPathForSdkInt(Build.VERSION.SDK_INT) !=
            ScreenshotDetectionPath.MEDIA_STORE_OBSERVER
        ) return
        isActivityStarted = isProcessOnScreen()
        registerActivityVisibilityCallbacks(act)
        updateScreenshotObserver()
    }

    private fun detachActivityVisibility() {
        unregisterActivityVisibilityCallbacks(activity)
        isActivityStarted = false
        updateScreenshotObserver()
    }

    // API 34+: Activity.ScreenCaptureCallback fires exactly once per
    // screenshot, only while this app's Activity is visible. It still fires
    // when the window has FLAG_SECURE (the saved image is black), as seen on
    // API 34 and 37 emulators. Needs
    // the install-time DETECT_SCREEN_CAPTURE permission declared in this
    // plugin's AndroidManifest.xml - not a storage/media permission.
    @Suppress("NewApi")
    private fun registerScreenshotCaptureCallbackIfNeeded() {
        if (!isScreenshotListening || screenshotCaptureCallback != null) return
        if (screenshotDetectionPathForSdkInt(Build.VERSION.SDK_INT) !=
            ScreenshotDetectionPath.ACTIVITY_SCREEN_CAPTURE_CALLBACK
        ) return
        val act = activity ?: return
        val callback = Activity.ScreenCaptureCallback {
            screenshotEventSink?.success(ScreenshotEventMessage(System.currentTimeMillis()))
        }
        try {
            act.registerScreenCaptureCallback(act.mainExecutor, callback)
            screenshotCaptureCallback = callback
        } catch (e: SecurityException) {
            // Only if a host app strips DETECT_SCREEN_CAPTURE from the merged
            // manifest - degrade to no detection instead of crashing.
        }
    }

    @Suppress("NewApi")
    private fun unregisterScreenshotCaptureCallback() {
        val callback = screenshotCaptureCallback ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            activity?.unregisterScreenCaptureCallback(callback)
        }
        screenshotCaptureCallback = null
    }

    private fun registerScreenshotObserver() {
        if (screenshotContentObserver != null) return
        val session = screenshotSessions.start { screenshotDeduper.reset() }
        val thread = HandlerThread("secure_screen_privacy-screenshot-observer").apply { start() }
        screenshotObserverThread = thread
        val observer = object : ContentObserver(Handler(thread.looper)) {
            override fun onChange(selfChange: Boolean, uri: Uri?) {
                handleMediaStoreChange(uri, session)
            }

            // API 30+ delivers change flags; a delete is never a new
            // screenshot. (The framework's default implementation of this
            // overload just calls onChange(selfChange, uri) per URI.)
            override fun onChange(selfChange: Boolean, uris: Collection<Uri>, flags: Int) {
                if (!isMediaStoreChangeWorthChecking(flags)) return
                uris.forEach { handleMediaStoreChange(it, session) }
            }
        }
        try {
            appContext.contentResolver.registerContentObserver(
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                true, // notifyForDescendants: needed to receive the specific changed item's URI
                observer
            )
            screenshotContentObserver = observer
        } catch (e: SecurityException) {
            // No known device/OEM this has been observed on, but
            // registration is guarded defensively rather than crashing the
            // host app.
            screenshotSessions.stop()
            thread.quitSafely()
            screenshotObserverThread = null
        }
    }

    private fun unregisterScreenshotObserver() {
        screenshotSessions.stop()
        screenshotContentObserver?.let { appContext.contentResolver.unregisterContentObserver(it) }
        screenshotContentObserver = null
        screenshotObserverThread?.quitSafely()
        screenshotObserverThread = null
    }

    // Runs on the observer thread of [session], not main. quitSafely() lets
    // that thread finish what it already queued, so after a quick stop and
    // start (the app leaving and coming back) an old thread could still be
    // running this next to the new one: both used the deduper at once, and
    // a change from before the stop was reported after the start. Only the
    // live session gets through now.
    private fun handleMediaStoreChange(uri: Uri?, session: Long) {
        if (uri == null) return
        var displayName: String? = null
        var relativePathOrData: String? = null
        var dateAddedMillis: Long? = null
        try {
            val projection = mutableListOf(
                MediaStore.Images.Media.DISPLAY_NAME,
                MediaStore.Images.Media.DATE_ADDED
            )
            val pathColumn =
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    MediaStore.Images.Media.RELATIVE_PATH
                } else {
                    MediaStore.Images.Media.DATA
                }
            projection.add(pathColumn)
            appContext.contentResolver.query(uri, projection.toTypedArray(), null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val nameIdx = cursor.getColumnIndex(MediaStore.Images.Media.DISPLAY_NAME)
                    if (nameIdx >= 0 && !cursor.isNull(nameIdx)) displayName = cursor.getString(nameIdx)

                    val dateIdx = cursor.getColumnIndex(MediaStore.Images.Media.DATE_ADDED)
                    if (dateIdx >= 0 && !cursor.isNull(dateIdx)) dateAddedMillis = cursor.getLong(dateIdx) * 1000L

                    val pathIdx = cursor.getColumnIndex(pathColumn)
                    if (pathIdx >= 0 && !cursor.isNull(pathIdx)) relativePathOrData = cursor.getString(pathIdx)
                }
            }
        } catch (e: Exception) {
            // Query failed (permission denied, row not visible to this app
            // under scoped storage, transient provider error, ...) - fall
            // through with nulls; shouldEmitScreenshotEvent() fails open in
            // that case.
        }

        val now = System.currentTimeMillis()
        // A change queued just before the observer was stopped can still
        // run here; drop it, before the deduper so it doesn't open its window.
        // One screenshot produces several MediaStore notifications (Android
        // 10+ inserts the row as pending, then updates it once written), and
        // without a media permission the query above usually returns nothing,
        // so each of them would pass the fail-open filter - the deduper
        // collapses that burst into a single event.
        val emit = screenshotSessions.ifLive(session) {
            isActivityStarted &&
                shouldEmitScreenshotEvent(displayName, relativePathOrData, dateAddedMillis, now) &&
                screenshotDeduper.shouldEmit(now, mediaItemKey(uri))
        } == true
        if (emit) {
            // Detection time, like the API 34+ path and iOS. DATE_ADDED is
            // only whole seconds, so it would read up to a second early.
            val payload = ScreenshotEventMessage(now)
            Handler(Looper.getMainLooper()).post {
                if (screenshotSessions.isLive(session)) screenshotEventSink?.success(payload)
            }
        }
    }

    // Screen recording detection
    //
    // Subscribing to the Dart stream (onListen) starts detection; cancelling
    // (onCancel) stops it - same subscribe-is-the-toggle model as screenshot
    // detection above. isRecordingListening additionally gates re-
    // registration across Activity attach/reattach (see ActivityAware
    // section below), since - unlike the engine-scoped screenshot
    // ContentObserver - both detection APIs here require a live Activity.
    //
    // API 35+: WindowManager.addScreenRecordingCallback gives true start AND
    // stop detection (needs the install-time DETECT_SCREEN_RECORDING
    // permission declared in this plugin's AndroidManifest.xml). Below API 35:
    // one "unknown" event (isRecording null) on subscribe, then nothing. Android 14 has no screen-recording signal at all:
    // Activity.ScreenCaptureCallback, which an earlier version used here,
    // fires for screenshots, not recordings, so it reported every screenshot
    // as "recording started" and never saw a real recording.

    private fun registerScreenRecordingCallbacksIfNeeded() {
        if (!isRecordingListening) return
        val act = activity ?: return
        when (screenRecordingRegistrationPathForSdkInt(Build.VERSION.SDK_INT)) {
            ScreenRecordingRegistrationPath.WINDOW_MANAGER_CALLBACK -> registerWindowManagerRecordingCallback(act)
            ScreenRecordingRegistrationPath.UNSUPPORTED -> {}
        }
    }

    // @Suppress("NewApi"): the SDK_INT guard lives in
    // screenRecordingRegistrationPathForSdkInt/registerScreenRecordingCallbacksIfNeeded,
    // a different method than this API call - Lint's NewApi check only
    // recognizes a guard inline in the same method as the call it protects.
    @Suppress("NewApi")
    private fun registerWindowManagerRecordingCallback(act: Activity) {
        if (screenRecordingCallback != null) return
        val callback = Consumer<Int> { state -> emitScreenRecordingEvent(isRecordingStateVisible(state)) }
        // addScreenRecordingCallback also returns the current state
        // synchronously, so a late subscriber sees an already-in-progress
        // recording immediately rather than waiting for the next transition.
        val initialState = try {
            act.windowManager.addScreenRecordingCallback(act.mainExecutor, callback)
        } catch (e: SecurityException) {
            // Only if a host app strips DETECT_SCREEN_RECORDING from the
            // merged manifest - degrade to no detection instead of failing,
            // and report "unknown" rather than staying silent.
            emitScreenRecordingEvent(null)
            return
        }
        screenRecordingCallback = callback
        emitScreenRecordingEvent(isRecordingStateVisible(initialState))
    }

    private fun unregisterScreenRecordingCallbacks() {
        val act = activity
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.VANILLA_ICE_CREAM) {
            screenRecordingCallback?.let { act?.windowManager?.removeScreenRecordingCallback(it) }
            screenRecordingCallback = null
        }
    }

    // act.mainExecutor already delivers these callbacks on the main thread,
    // unlike handleMediaStoreChange's ContentObserver (which genuinely runs
    // off-main) - no Handler(Looper.getMainLooper()).post() hop needed here.
    // null means "can't tell" (Dart maps it to ScreenRecordingState.unknown).
    //
    // Only a change of state is sent: re-registering on Activity recreation
    // (rotation, dark mode...) reports the current state again, which used
    // to reach Dart as a repeat of the state it already had.
    private fun emitScreenRecordingEvent(isRecording: Boolean?) {
        if (!screenRecordingStateDeduper.shouldEmit(isRecording)) return
        screenRecordingEventSink?.success(
            ScreenRecordingEventMessage(isRecording, System.currentTimeMillis())
        )
    }

    // FLAG_SECURE blocks both screenshots and screen recording of the
    // Activity's window, and (unlike iOS) also blanks its app-switcher/
    // recents thumbnail for free - no separate app-switcher handling needed
    // on Android.
    //
    // The requested state is always recorded, even when no Activity/Window
    // is attached yet (add-to-app or background engines, or a call landing
    // between onDetachedFromActivityForConfigChanges and
    // onReattachedToActivityForConfigChanges): reapplyFlagSecureIfNeeded()
    // applies it as soon as an Activity attaches. Dropping the request
    // instead would leave the screen unprotected with no later retry.
    private fun setCaptureProtection(enabled: Boolean): Boolean {
        captureProtectionOn = enabled
        // The flag stays on while app switcher protection also relies on it
        // (see applyFlagSecure) - otherwise disabling capture protection
        // alone would silently turn app switcher protection off too.
        applyFlagSecure()
        updateTaskBackgroundColor()
        return true
    }

    private val wantsFlagSecure: Boolean
        get() = captureProtectionOn || appSwitcherProtectionOn

    // Sets FLAG_SECURE on the attached window while this plugin or any other
    // plugin instance on the same window (one per engine: add-to-app with
    // several engines in one Activity) wants it, and clears it only when none
    // does. Before, each instance set and cleared the flag on its own, so one
    // engine turning protection off removed another engine's protection.
    //
    // A FLAG_SECURE the app set itself (in MainActivity.onCreate, say) is
    // left alone. Before, turning protection off cleared the flag even when
    // this plugin never set it, and the navigator observer turns it off for
    // every unprotected route, starting with the first: an app with its own
    // FLAG_SECURE lost it at startup.
    private fun applyFlagSecure() {
        val window = activity?.window ?: return
        when (secureWindowOwners.update(window, this, wantsFlagSecure) { hasFlagSecure(window) }) {
            SecureFlagChange.ADD -> window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
            SecureFlagChange.CLEAR -> window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
            SecureFlagChange.KEEP, SecureFlagChange.LEAVE_TO_APP -> Unit
        }
    }

    private fun hasFlagSecure(window: Window): Boolean =
        ((window.attributes?.flags ?: 0) and WindowManager.LayoutParams.FLAG_SECURE) != 0

    // Called when the Activity is let go for good (onDetachedFromActivity,
    // e.g. a FlutterFragment removed from a native Activity in add-to-app):
    // the Activity lives on with native screens, so the flag and the card
    // colour this plugin set must go with it unless another engine on the
    // same window still wants them. Before, screenshots of the native screens
    // stayed blocked after Flutter was gone. The protection state is kept
    // and applied again if an Activity attaches later.
    private fun releaseActivityProtection() {
        val window = activity?.window ?: return
        val change = secureWindowOwners.update(window, this, false) { hasFlagSecure(window) }
        if (!wantsFlagSecure) return
        if (change == SecureFlagChange.CLEAR) {
            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
        if (change != SecureFlagChange.KEEP) updateTaskBackgroundColor(forceUnprotected = true)
    }

    // App switcher protection
    //
    // Android has no custom overlay rendering - FLAG_SECURE alone is applied
    // for the entire time protection is enabled (not toggled reactively
    // around pause/resume/focus), because it's the only mechanism that has
    // any effect during the live gesture-nav "swipe up and hold" recents
    // peek. That peek composites the app's actual on-screen window directly
    // (a real-time mirror of FlutterSurfaceView's own SurfaceFlinger layer),
    // not a capture/cast/recording - confirmed on a real device (Samsung
    // SM-J810Y, Android 10/API 29, gesture nav) that neither a rendered
    // overlay view, RenderEffect, PixelCopy-based capture, nor even
    // FLAG_SECURE itself blocks content during the hold itself. Releasing
    // the gesture into a settled, genuinely-backgrounded task IS correctly
    // protected by FLAG_SECURE alone, verified via adb across full
    // backgrounding, a direct app-switch peek, and revisiting a cached
    // thumbnail after switching to a different app - the same cases a custom
    // overlay used to handle, at far greater implementation cost, with no
    // additional coverage. iOS is unaffected by this gap (its secure-window
    // mechanism has no equivalent live-compositor bypass) and keeps its full
    // set of custom overlay AppSwitcherProtectionMode renderings.
    //
    // There is no blur or image on Android. On Android 13+ the blank card's
    // colour follows the mode instead (see appSwitcherCardColor): color mode
    // uses `color`, image mode uses `imageBackgroundColor`, and blur/imageBlur
    // use the theme's current background colour. blurIntensity is ignored.

    // Like setCaptureProtection, recorded even with no Activity attached yet
    // and applied by reapplyFlagSecureIfNeeded() on attach.
    private fun setAppSwitcherProtection(
        mode: String,
        color: Int?,
        imageBackgroundColor: Int?,
    ): Boolean {
        appSwitcherProtectionOn = true
        appSwitcherMode = mode
        appSwitcherColor = color
        appSwitcherImageBackgroundColor = imageBackgroundColor
        applyFlagSecure()
        updateTaskBackgroundColor()
        return true
    }

    private fun clearAppSwitcherProtection(): Boolean {
        appSwitcherProtectionOn = false
        appSwitcherMode = null
        appSwitcherColor = null
        appSwitcherImageBackgroundColor = null
        applyFlagSecure() // stays on while capture protection relies on it
        updateTaskBackgroundColor()
        return true
    }

    // Sets (or, once protection is off, resets) the background colour of the
    // App Switcher card. Keeps the task's current label and colours, which
    // Flutter itself sets from MaterialApp.title/color, and only swaps the
    // background colour. Flutter resets the whole description whenever the
    // Title widget rebuilds, which is why this also runs on every pause.
    private fun updateTaskBackgroundColor(forceUnprotected: Boolean = false) {
        if (!isTaskBackgroundColorSupported(Build.VERSION.SDK_INT)) return
        val act = activity ?: return
        val isProtected = wantsFlagSecure && !forceUnprotected
        if (!isProtected && !hasSetTaskBackgroundColor) return
        val background = if (isProtected) {
            appSwitcherCardColor(
                if (appSwitcherProtectionOn) appSwitcherMode else null,
                appSwitcherColor,
                appSwitcherImageBackgroundColor,
                themeBackgroundColor(act),
            )
        } else {
            0 // 0 = no override: back to the theme's own colour
        }
        try {
            val current = currentTaskDescription(act)
            val builder = ActivityManager.TaskDescription.Builder()
            if (current != null) {
                current.label?.let { builder.setLabel(it) }
                builder.setPrimaryColor(current.primaryColor)
                builder.setStatusBarColor(current.statusBarColor)
                builder.setNavigationBarColor(current.navigationBarColor)
            }
            builder.setBackgroundColor(background)
            act.setTaskDescription(builder.build())
            hasSetTaskBackgroundColor = isProtected
        } catch (e: RuntimeException) {
            // Never let a cosmetic colour break protection itself.
        }
    }

    private fun currentTaskDescription(act: Activity): ActivityManager.TaskDescription? =
        try {
            act.getSystemService(ActivityManager::class.java)
                ?.appTasks
                ?.firstOrNull { it.taskInfo.taskId == act.taskId }
                ?.taskInfo
                ?.taskDescription
        } catch (e: RuntimeException) {
            null
        }

    // The theme's android:colorBackground for the current dark/light mode,
    // or 0 (no override) if it isn't a plain colour.
    private fun themeBackgroundColor(act: Activity): Int {
        val value = TypedValue()
        if (!act.theme.resolveAttribute(android.R.attr.colorBackground, value, true)) return 0
        return if (value.type in TypedValue.TYPE_FIRST_COLOR_INT..TypedValue.TYPE_LAST_COLOR_INT) {
            value.data
        } else {
            0
        }
    }

    private fun registerTaskColorCallbacks(act: Activity) {
        if (!isTaskBackgroundColorSupported(Build.VERSION.SDK_INT)) return
        unregisterTaskColorCallbacks(act)
        val lifecycle = object : Application.ActivityLifecycleCallbacks {
            override fun onActivityPaused(a: Activity) = updateTaskBackgroundColor()
            override fun onActivityCreated(a: Activity, b: Bundle?) {}
            override fun onActivityStarted(a: Activity) {}
            override fun onActivityResumed(a: Activity) {}
            override fun onActivityStopped(a: Activity) {}
            override fun onActivitySaveInstanceState(a: Activity, b: Bundle) {}
            override fun onActivityDestroyed(a: Activity) {}
        }
        act.registerActivityLifecycleCallbacks(lifecycle)
        lifecycleCallbacks = lifecycle
        val config = object : ComponentCallbacks {
            override fun onConfigurationChanged(newConfig: Configuration) = updateTaskBackgroundColor()
            @Deprecated("Deprecated in Java")
            override fun onLowMemory() {}
        }
        act.registerComponentCallbacks(config)
        configurationCallbacks = config
    }

    private fun unregisterTaskColorCallbacks(act: Activity?) {
        lifecycleCallbacks?.let { act?.unregisterActivityLifecycleCallbacks(it) }
        configurationCallbacks?.let { act?.unregisterComponentCallbacks(it) }
        lifecycleCallbacks = null
        configurationCallbacks = null
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        // Safety net if onDetachedFromActivity never fired: let go of
        // everything registered on the Activity, as onDetachedFromActivity
        // does. These need the Activity, so they run before activity = null
        // below; before, they ran after it and left the Activity's callbacks
        // registered.
        releaseActivityProtection()
        isScreenshotListening = false
        isRecordingListening = false
        unregisterScreenshotCaptureCallback() // safety net if onCancel never fired
        unregisterScreenRecordingCallbacks() // safety net if onCancel never fired
        unregisterTaskColorCallbacks(activity)
        detachActivityVisibility()
        activity = null
        SecureScreenPrivacyPluginApi.setUp(binding.binaryMessenger, null)
        screenshotEventChannel?.setStreamHandler(null)
        screenshotEventChannel = null
        unregisterScreenshotObserver() // safety net if onCancel never fired
        screenshotEventSink = null
        screenRecordingEventChannel?.setStreamHandler(null)
        screenRecordingEventChannel = null
        screenRecordingEventSink = null
    }

    // ActivityAware
    //
    // FLAG_SECURE is set on the Activity's Window, so the plugin tracks the
    // current Activity and re-applies the flag whenever attached to a new
    // one (e.g. after a config change recreates the Activity) - window flags
    // don't survive Activity recreation.

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        attachActivityVisibility(binding.activity)
        reapplyFlagSecureIfNeeded()
        registerTaskColorCallbacks(binding.activity)
        updateTaskBackgroundColor()
        registerScreenRecordingCallbacksIfNeeded()
        registerScreenshotCaptureCallbackIfNeeded()
    }

    override fun onDetachedFromActivityForConfigChanges() {
        // The Activity is being recreated: drop this plugin's claim on the old
        // window without clearing its flag, so its last frame stays protected.
        activity?.window?.let { secureWindowOwners.update(it, this, false) }
        unregisterScreenshotCaptureCallback() // must run before activity = null below
        unregisterScreenRecordingCallbacks() // must run before activity = null below
        unregisterTaskColorCallbacks(activity)
        detachActivityVisibility() // must run before activity = null below
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activity = binding.activity
        attachActivityVisibility(binding.activity)
        reapplyFlagSecureIfNeeded()
        registerTaskColorCallbacks(binding.activity)
        updateTaskBackgroundColor()
        registerScreenRecordingCallbacksIfNeeded()
        registerScreenshotCaptureCallbackIfNeeded()
    }

    override fun onDetachedFromActivity() {
        releaseActivityProtection() // must run before activity = null below
        unregisterScreenshotCaptureCallback() // must run before activity = null below
        unregisterScreenRecordingCallbacks() // must run before activity = null below
        unregisterTaskColorCallbacks(activity)
        detachActivityVisibility() // must run before activity = null below
        activity = null
    }

    private fun reapplyFlagSecureIfNeeded() {
        if (wantsFlagSecure) applyFlagSecure()
    }
}

// What to do with a window's FLAG_SECURE after SecureWindowOwners.update.
internal enum class SecureFlagChange {
    ADD, // an owner wants it: set it
    KEEP, // another owner still wants it, or no plugin instance set it: leave it
    CLEAR, // the last owner let go and the flag was off before: clear it
    LEAVE_TO_APP, // the last owner let go, but the app had set it itself: leave it on
}

// Which plugin instances (one per engine) want FLAG_SECURE on each window,
// and whether the window already had the flag (set by the app itself) when
// the first of them took it. Weak on both sides, so a gone window or plugin
// never stays alive here.
internal class SecureWindowOwners<W : Any> {
    private class Claim(val appHadFlag: Boolean) {
        val owners: MutableSet<Any> = Collections.newSetFromMap(WeakHashMap())
    }

    private val claims = WeakHashMap<W, Claim>()

    // Records whether [owner] wants the flag on [window] and returns what to
    // do with it. [flagIsOn] is read only when the first owner takes it.
    @Synchronized
    fun update(window: W, owner: Any, wants: Boolean, flagIsOn: () -> Boolean = { false }): SecureFlagChange {
        val claim = claims[window]
        if (wants) {
            (claim ?: Claim(flagIsOn()).also { claims[window] = it }).owners.add(owner)
            return SecureFlagChange.ADD
        }
        if (claim == null || !claim.owners.remove(owner) || claim.owners.isNotEmpty()) {
            return SecureFlagChange.KEEP
        }
        claims.remove(window)
        return if (claim.appHadFlag) SecureFlagChange.LEAVE_TO_APP else SecureFlagChange.CLEAR
    }
}

internal val secureWindowOwners = SecureWindowOwners<Window>()

// Extracted as a pure, Android-framework-free function so it's directly
// unit-testable without mocking ContentResolver/Cursor/HandlerThread for
// every branch.
//
// Filters MediaStore.Images changes down to ones that look like screenshots,
// to reduce false positives from ordinary saved/downloaded/camera images -
// but fails OPEN (returns true) whenever the available metadata is
// inconclusive, rather than silently dropping a real screenshot: a missed
// screenshot defeats the entire point of this feature, while an occasional
// false positive (e.g. the user saved a photo from a messaging app) does
// not. This is a deliberate improvement over the sibling no_screenshot
// plugin, which treats any MediaStore.Images change as a screenshot with no
// filtering at all. No storage/media permission is requested for this
// (AndroidManifest.xml only declares the install-time
// DETECT_SCREEN_CAPTURE and DETECT_SCREEN_RECORDING), so the filter is inherently
// best-effort: it can both under- and over-report depending on locale/OEM
// (see relativePathOrData/displayName comments below) and is not confirmed
// across real hardware/OEM variance.
internal fun shouldEmitScreenshotEvent(
    displayName: String?,
    relativePathOrData: String?,
    dateAddedMillis: Long?,
    nowMillis: Long,
    staleThresholdMillis: Long = 10_000L
): Boolean {
    // Can't determine recency at all - can't rule this out, fail open.
    if (dateAddedMillis == null) return true
    // Row is old relative to "now" - likely a metadata update/edit on an
    // existing file, not a fresh insert triggered by taking a screenshot.
    if (nowMillis - dateAddedMillis > staleThresholdMillis) return false

    // Path is checked first/preferentially: the OS/OEM typically creates a
    // literal "Screenshots" folder even on non-English locales, so it's less
    // likely to be localized than the display name (which may be, e.g.
    // "Bildschirmfoto", "Capture d'écran" - a real, undocumented,
    // OEM/locale-dependent gap in this heuristic).
    if (relativePathOrData?.contains("screenshot", ignoreCase = true) == true) return true
    if (displayName?.contains("screenshot", ignoreCase = true) == true) return true

    // Both values were available and neither matched - fail closed.
    if (displayName != null || relativePathOrData != null) return false

    // Neither value was available (e.g. columns not returned) - can't
    // determine, fail open.
    return true
}

// Whether a process importance (ActivityManager.RunningAppProcessInfo)
// means the app is on screen: FOREGROUND (an Activity in front) or VISIBLE
// (an Activity visible but not in front, e.g. in split screen). A foreground
// service alone (FOREGROUND_SERVICE), a cached app and a screen that is off
// (TOP_SLEEPING) are not. The constants are compile-time ints, inlined.
internal fun isOnScreenImportance(importance: Int): Boolean =
    importance == ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND ||
        importance == ActivityManager.RunningAppProcessInfo.IMPORTANCE_VISIBLE

// Which Android screenshot detection mechanism to use at a given SDK level.
// Pure (same reasoning as shouldEmitScreenshotEvent) so it's unit-testable.
internal enum class ScreenshotDetectionPath {
    ACTIVITY_SCREEN_CAPTURE_CALLBACK, // API 34+: exact OS signal, this app's visible Activity only
    MEDIA_STORE_OBSERVER // < API 34: heuristic MediaStore ContentObserver
}

internal fun screenshotDetectionPathForSdkInt(sdkInt: Int): ScreenshotDetectionPath =
    if (sdkInt >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
        ScreenshotDetectionPath.ACTIVITY_SCREEN_CAPTURE_CALLBACK
    } else {
        ScreenshotDetectionPath.MEDIA_STORE_OBSERVER
    }

// Collapses the burst of MediaStore notifications a single screenshot
// produces (pending insert, then update once written, sometimes more) into
// one event: after an emit, anything within windowMillis is dropped. Two
// genuine screenshots inside that window are reported once - an accepted
// trade-off, since the OS itself can't take them much faster.
//
// A notification for the same image row ([itemKey], the row's URI) as the
// last event is also dropped for sameItemMillis. Before, only the time
// window applied, so on a slow device whose burst took longer than 1.5 s
// the same screenshot was reported twice. Framework-free so it's
// unit-testable; only touched from the observer's HandlerThread.
internal class ScreenshotEventDeduper(
    private val windowMillis: Long = 1_500L,
    private val sameItemMillis: Long = 10_000L,
) {
    private var lastEmittedMillis: Long? = null
    private var lastItemKey: String? = null

    fun shouldEmit(nowMillis: Long, itemKey: String? = null): Boolean {
        val last = lastEmittedMillis
        if (last != null && nowMillis >= last) {
            val elapsed = nowMillis - last
            if (elapsed < windowMillis) return false
            if (itemKey != null && itemKey == lastItemKey && elapsed < sameItemMillis) return false
        }
        lastEmittedMillis = nowMillis
        lastItemKey = itemKey
        return true
    }

    fun reset() {
        lastEmittedMillis = null
        lastItemKey = null
    }
}

// The changed image row's URI, when the notification names one row (it ends
// in the row's id); null for a whole-collection change, which says nothing
// about which image it was.
internal fun mediaItemKey(uri: Uri): String? =
    uri.takeIf { it.lastPathSegment?.toLongOrNull() != null }?.toString()

// Numbers each start of the MediaStore observer, so work left over from a
// stopped one (its thread finishes its queue after quitSafely) can tell it
// is stale and drop itself. ifLive runs its block under a lock, so the
// deduper is never used by two observer threads at once. Framework-free so
// it's unit-testable.
internal class ScreenshotObserverSessions {
    private var live: Long = 0
    private var last: Long = 0

    /** Starts a new session (running [onStart] under the lock) and returns its id. */
    @Synchronized
    fun start(onStart: () -> Unit = {}): Long {
        last += 1
        live = last
        onStart()
        return live
    }

    /** No session is live until the next [start]. */
    @Synchronized
    fun stop() {
        live = 0
    }

    @Synchronized
    fun isLive(session: Long): Boolean = session != 0L && session == live

    /** Runs [block] under the lock if [session] is still live, else returns null. */
    @Synchronized
    fun <T> ifLive(session: Long, block: () -> T): T? = if (isLive(session)) block() else null
}

// ContentObserver change flags (API 30+): a delete is never a new
// screenshot, so skip it. flags == 0 (older APIs / unknown) is checked.
// ContentResolver.NOTIFY_DELETE is a compile-time Int constant, inlined.
@Suppress("NewApi", "InlinedApi")
internal fun isMediaStoreChangeWorthChecking(flags: Int): Boolean =
    (flags and ContentResolver.NOTIFY_DELETE) == 0

// Which Android screen-recording detection API is available at a given SDK
// level. Extracted as a pure function (same reasoning as
// shouldEmitScreenshotEvent above) so the SDK-level tiering is directly
// unit-testable.
internal enum class ScreenRecordingRegistrationPath {
    WINDOW_MANAGER_CALLBACK, // API 35+: true start/stop detection
    UNSUPPORTED // < API 35: one "unknown" event on subscribe (Android 14 has no recording signal)
}

internal fun screenRecordingRegistrationPathForSdkInt(sdkInt: Int): ScreenRecordingRegistrationPath =
    when {
        sdkInt >= Build.VERSION_CODES.VANILLA_ICE_CREAM -> ScreenRecordingRegistrationPath.WINDOW_MANAGER_CALLBACK
        else -> ScreenRecordingRegistrationPath.UNSUPPORTED
    }

// WindowManager.SCREEN_RECORDING_STATE_VISIBLE is a compile-time-constant
// Int field (added API 35), so referencing it here has no runtime effect on
// older devices - this comparison is inlined to a plain int equality check -
// but it's still an API-35 symbol from Lint's point of view.
@Suppress("NewApi")
internal fun isRecordingStateVisible(state: Int): Boolean =
    state == WindowManager.SCREEN_RECORDING_STATE_VISIBLE

// Lets a screen recording state through only when it differs from the last
// one sent (null, "unknown", counts as a state of its own). Framework-free
// so it's unit-testable; only touched from the main thread.
internal class ScreenRecordingStateDeduper {
    private var hasEmitted = false
    private var lastState: Boolean? = null

    fun shouldEmit(state: Boolean?): Boolean {
        if (hasEmitted && state == lastState) return false
        hasEmitted = true
        lastState = state
        return true
    }

    fun reset() {
        hasEmitted = false
        lastState = null
    }
}

// Android 13 (API 33) added TaskDescription.Builder.setBackgroundColor, the
// only public way to set the App Switcher card colour at runtime.
internal fun isTaskBackgroundColorSupported(sdkInt: Int): Boolean = sdkInt >= 33

// The colour of the blank App Switcher card while protection is on. `mode`
// is the AppSwitcherProtectionMode name, or null when only capture protection
// is on. color mode uses `color`, image mode `imageBackgroundColor`; every
// other case uses the theme's current background colour. Colours are made
// fully opaque, since TaskDescription rejects a translucent background.
// 0 means "no override" (Android falls back to the theme's own colour).
internal fun appSwitcherCardColor(
    mode: String?,
    color: Int?,
    imageBackgroundColor: Int?,
    themeColor: Int,
): Int {
    val chosen = when (mode) {
        "color" -> color
        "image" -> imageBackgroundColor
        else -> null
    } ?: themeColor
    return if (chosen == 0) 0 else chosen or 0xFF000000.toInt()
}

// The mode names the rest of this file (and appSwitcherCardColor) works with,
// the same names as the Dart AppSwitcherProtectionMode values.
internal fun appSwitcherModeName(mode: AppSwitcherModeMessage): String = when (mode) {
    AppSwitcherModeMessage.BLUR -> "blur"
    AppSwitcherModeMessage.IMAGE -> "image"
    AppSwitcherModeMessage.COLOR -> "color"
    AppSwitcherModeMessage.IMAGE_BLUR -> "imageBlur"
}
