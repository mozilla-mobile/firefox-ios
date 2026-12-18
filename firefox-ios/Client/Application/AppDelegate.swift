// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Shared
import CoreSpotlight
import UIKit
import Common
import Glean
import TabDataStore
import TipKit

import class Account.Autopush
import class Account.RustFirefoxAccounts
import class MozillaAppServices.Viaduct

class AppDelegate: UIResponder,
                   UIApplicationDelegate,
                   FeatureFlaggable {
    let logger = DefaultLogger.shared
    var notificationCenter: NotificationProtocol = NotificationCenter.default
    var orientationLock = UIInterfaceOrientationMask.all

    lazy var profile: Profile = BrowserProfile(
        localName: "profile",
        fxaCommandsDelegate: UIApplication.shared.fxaCommandsDelegate)

    lazy var searchEnginesManager = SearchEnginesManager(
        prefs: profile.prefs,
        files: profile.files
    )

    lazy var themeManager: ThemeManager = DefaultThemeManager(
        sharedContainerIdentifier: AppInfo.sharedContainerIdentifier,
        isNovaDesignOnClosure: { self.featureFlagsProvider.isEnabled(.novaDesign) },
        isPrivateThemeOverrideEnabledClosure: {
            self.featureFlagsProvider.isEnabled(.novaDesign) &&
            self.featureFlagsProvider.isEnabled(.novaPrivateThemeOverride)
        }
    )
    lazy var documentLogger = DocumentLogger(logger: logger)
    lazy var appSessionManager: AppSessionProvider = AppSessionManager()
    lazy var notificationSurfaceManager = NotificationSurfaceManager()
    lazy var tabDataStore = DefaultTabDataStore()
    lazy var windowManager = WindowManagerImplementation()
    lazy var relayController: RelayControllerProtocol = RelayController()
    lazy var backgroundTabLoader: BackgroundTabLoader = {
        return DefaultBackgroundTabLoader(tabQueue: (AppContainer.shared.resolve() as Profile).queue)
    }()
    lazy var shareTelemetry = ShareTelemetry()
    lazy var gleanUsageReportingMetricsService = GleanUsageReportingMetricsService(profile: profile)
    lazy var installationTelemetryService = InstallationTelemetryService(profilePrefs: profile.prefs)
    private var isLoadingBackgroundTabs = false

    private var shutdownWebServer: DispatchSourceTimer?
    private var webServerUtil: WebServerUtil?
    private var appLaunchUtil: AppLaunchUtil?
    private var backgroundWorkUtility: BackgroundFetchAndProcessingUtility?
    private var suggestBackgroundUtility: BackgroundFirefoxSuggestIngestUtility?
    private var suggestBackgroundTaskID: UIBackgroundTaskIdentifier = .invalid
    private static let suggestBackgroundTaskName = "SuggestIngest"
    private var webServerShutdownTaskID: UIBackgroundTaskIdentifier = .invalid
    private static let webServerShutdownTaskName = "WebServerShutdown"
    private var widgetManager: TopSitesWidgetManager?
    private var menuBuilderHelper: MenuBuilderHelper?
    private lazy var editMenuHelper: MenuHelper = DefaultMenuHelper(
        webViewModel: MenuHelperWebViewModel(searchTitle: .MenuHelperSearchWithFirefox,
                                             findInPageTitle: .MenuHelperFindInPage),
        loginModel: MenuHelperLoginModel(revealPasswordTitle: .MenuHelperReveal,
                                         hidePasswordTitle: .MenuHelperHide,
                                         copyItemTitle: .MenuHelperCopy,
                                         openAndFillTitle: .MenuHelperOpenAndFill),
        urlBarModel: MenuHelperURLBarModel(pasteAndGoTitle: .MenuHelperPasteAndGo)
    )
    private lazy var metricKitWrapper = MetricKitWrapper()
    private let wallpaperMetadataQueue = DispatchQueue(label: "com.moz.wallpaperVerification.queue")

    func application(
        _ application: UIApplication,
        willFinishLaunchingWithOptions
        launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        shareTelemetry.recordOpenDeeplinkTime()
        // Configure app information for BrowserKit, needed for logger
        BrowserKitInformation.shared.configure(buildChannel: AppConstants.buildChannel,
                                               nightlyAppVersion: AppConstants.nightlyAppVersion,
                                               sharedContainerIdentifier: AppInfo.sharedContainerIdentifier)

        // Set-up Rust network stack. Note that this has to be called
        // before any Application Services component gets used.
        Viaduct.shared.initialize(userAgent: UserAgent.fxaUserAgent)

        logger.log("willFinishLaunchingWithOptions begin",
                   level: .info,
                   category: .lifecycle)

        // Establish event dependencies for startup flow
        AppEventQueue.establishDependencies(for: .startupFlowComplete, against: [
            .profileInitialized,
            .preLaunchDependenciesComplete,
            .postLaunchDependenciesComplete,
            .accountManagerInitialized,
            .browserIsReady
        ])

        // Then setup dependency container as it's needed for everything else
        DependencyHelper().bootstrapDependencies()

        appLaunchUtil = AppLaunchUtil(profile: profile)
        appLaunchUtil?.setUpPreLaunchDependencies()

        // FXIOS-17319 Temporary, needs to run after telemetry setup. Remove along with the extension below
        // once we have enough telemetry data.
        AppDelegate.clearStaleSkipSessionRestoreSetting()

        // Set up a web server that serves us static content.
        // Do this early so that it is ready when the UI is presented.
        webServerUtil = WebServerUtil(readerModeHandler: ReaderModeHandlers(), profile: profile)
        webServerUtil?.setUpWebServer()

        menuBuilderHelper = MenuBuilderHelper()

        logger.log("willFinishLaunchingWithOptions end",
                   level: .info,
                   category: .lifecycle)

        // Perform migration of changed UA file
        Tab.ChangeUserAgent.performMigration()

        return true
    }

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions
        launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        logger.log("didFinishLaunchingWithOptions start",
                   level: .info,
                   category: .lifecycle)

        // Fix iOS simulator builds for Fennec after running unit tests locally [FXIOS-10712]
        fixSimulatorDevBuild(application)

        pushNotificationSetup()
        appLaunchUtil?.setUpPostLaunchDependencies()
        backgroundWorkUtility = BackgroundFetchAndProcessingUtility()
        backgroundWorkUtility?.registerUtility(BackgroundSyncUtility(profile: profile, application: application))
        backgroundWorkUtility?.registerUtility(BackgroundNotificationSurfaceUtility())
        suggestBackgroundUtility = BackgroundFirefoxSuggestIngestUtility(firefoxSuggest: profile.firefoxSuggest)

        metricKitWrapper.beginObservingMXPayloads()

        let topSitesProvider = TopSitesProviderImplementation(
            placesFetcher: profile.places,
            pinnedSiteFetcher: profile.pinnedSites,
            prefs: profile.prefs
        )

        widgetManager = TopSitesWidgetManager(topSitesProvider: topSitesProvider)

        if featureFlagsProvider.isEnabled(.backgroundAudio) {
            BackgroundAudioHelper.shared.configure(prefs: profile.prefs)
        }

        addObservers()

        /// Prewarm translation resources off the main thread
        /// This will fetch the translator WASM and model attachments for the device language.
        /// Running this on a utility QoS to avoid impacting app launch time.
        if featureFlagsProvider.isEnabled(.translation) {
            Task(priority: .utility) {
                await ASTranslationModelsFetcher().prewarmResourcesForStartup()
            }
        }

        startVPNAtLaunch()

        ResetTipsSetting.resetDatastoreIfNeeded(prefs: profile.prefs)
        do {
            try Tips.configure()
        } catch {
            logger.log("Failed to configure TipKit: \(error.localizedDescription)",
                       level: .warning,
                       category: .lifecycle)
        }

        logger.log("didFinishLaunchingWithOptions end",
                   level: .info,
                   category: .lifecycle)

        return true
    }

    // We sync in the foreground only, to avoid the possibility of runaway resource usage.
    // Eventually we'll sync in response to notifications.
    func applicationDidBecomeActive(_ application: UIApplication) {
        logger.log("applicationDidBecomeActive start",
                   level: .info,
                   category: .lifecycle)

        shutdownWebServer?.cancel()
        shutdownWebServer = nil

        profile.reopen()

        if profile.prefs.boolForKey(PendingAccountDisconnectedKey) ?? false {
            profile.removeAccount()
        }

        installationTelemetryService.update()

        profile.syncManager?.applicationDidBecomeActive()
        webServerUtil?.setUpWebServer()
        dispatchVPNAction(.appDidBecomeActive)

        // Process any pending app extension telemetry events (e.g., from Share Extension)
        TelemetryWrapper.shared.processPendingAppExtensionTelemetry(profile: profile)

        TelemetryWrapper.recordEvent(category: .action, method: .foreground, object: .app)

        refreshVPNUsageIfResetDue()

        ConversionActivityLogger().recordActiveToday()
        ConversionEventTracker().recordActivityEvents()

        // update top sites widget
        updateTopSitesWidget()

        // Cleanup can be a heavy operation, take it out of the startup path. Instead check after a few seconds.
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) { [weak self] in
            self?.profile.cleanupHistoryIfNeeded()
        }

        DispatchQueue.global().async { [weak profile] in
            profile?.pollCommands(forcePoll: false)
        }

        verifyAutopushSubscriptions()
        prefetchMerinoStories()
        updateWallpaperMetadata()
        loadBackgroundTabs()
        ingestFirefoxSuggestions(in: application)

        logger.log("applicationDidBecomeActive end",
                   level: .info,
                   category: .lifecycle)
    }

    func applicationWillResignActive(_ application: UIApplication) {
        updateTopSitesWidget()

        UserDefaults.standard.setValue(Date(), forKey: "LastActiveTimestamp")
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        logger.log("applicationDidEnterBackground start", level: .info, category: .lifecycle)

        TelemetryWrapper.recordEvent(category: .action, method: .background, object: .app)

        profile.syncManager?.applicationDidEnterBackground()
        dispatchVPNAction(.appDidEnterBackground)

        let singleShotTimer = DispatchSource.makeTimerSource(queue: DispatchQueue.main)
        // 2 seconds is ample for a localhost request to be completed by GCDWebServer.
        // <500ms is expected on newer devices.
        singleShotTimer.schedule(deadline: .now() + 2.0, repeating: .never)
        singleShotTimer.setEventHandler { [weak self] in
            guard let self else { return }
            self.shutdownWebServer = nil
            // Stop the server off the main thread so a slow shutdown can't trip the watchdog.
            // Hold a background task so iOS lets the stop finish while we're backgrounded, and
            // end it both when the stop completes and if the OS deadline expires first.
            // End any task still outstanding from a previous, slow shutdown so we don't clobber
            // and leak its identifier.
            self.endWebServerShutdownTask()
            self.webServerShutdownTaskID = application.beginBackgroundTask(
                withName: Self.webServerShutdownTaskName) { [weak self] in
                self?.endWebServerShutdownTask()
            }
            WebServer.sharedInstance.stop { [weak self] in
                Task { @MainActor in self?.endWebServerShutdownTask() }
            }
        }
        singleShotTimer.resume()
        shutdownWebServer = singleShotTimer
        backgroundWorkUtility?.scheduleOnAppBackground()

        logger.log("applicationDidEnterBackground end", level: .info, category: .lifecycle)
    }

    @MainActor
    private func endWebServerShutdownTask() {
        guard webServerShutdownTaskID != .invalid else { return }
        UIApplication.shared.endBackgroundTask(webServerShutdownTaskID)
        webServerShutdownTaskID = .invalid
    }

    func applicationWillTerminate(_ application: UIApplication) {
        // We have only five seconds here, so let's hope this doesn't take too long.
        logger.log("applicationWillTerminate", level: .info, category: .lifecycle)
        profile.shutdown()
        documentLogger.logPendingDownloads()
    }

    func applicationDidReceiveMemoryWarning(_ application: UIApplication) {
        logger.log("Received memory warning", level: .info, category: .lifecycle)
        Task {
            for uuid in windowManager.allWindowUUIDs(includingReserved: false) {
                await windowManager.tabManager(for: uuid)?.offloadBackgroundWebViews()
            }
        }
    }

    private func updateTopSitesWidget() {
        // Since we only need the topSites data in the archiver, let's write it
        widgetManager?.writeWidgetKitTopSites()
    }

    private func loadBackgroundTabs() {
        guard !isLoadingBackgroundTabs else { return }

        // We want to ensure that both the startup flow as well as all window tab restorations
        // are completed before we attempt to load a background tab. Reminder: we currently do
        // not know which window will actually open the tab, that is determined by iOS because
        // the tab is opened via `applicationHelper.open()`.
        var requiredEvents: [AppEvent] = [.startupFlowComplete]
        requiredEvents += windowManager.allWindowUUIDs(includingReserved: true).map { .tabRestoration($0) }
        isLoadingBackgroundTabs = true
        AppEventQueue.wait(for: requiredEvents) { [weak self] in
            ensureMainThread { [weak self] in
                self?.isLoadingBackgroundTabs = false
                self?.backgroundTabLoader.loadBackgroundTabs()
            }
        }
    }

    private func verifyAutopushSubscriptions() {
        guard Autopush.shouldVerifySubscriptions(prefs: profile.prefs) else { return }

        Task { [profile] in
            do {
                let autopush = try await Autopush(files: profile.files)
                let newSubscriptions = try await autopush.verifyActiveSubscriptions(prefs: profile.prefs)
                if let fxaSubscription = newSubscriptions[RustFirefoxAccounts.pushScope] {
                    RustFirefoxAccounts.shared.pushNotifications.updatePushRegistration(
                        subscriptionResponse: fxaSubscription
                    )
                }
            } catch let error {
                logger.log(
                    "Failed to verify push subscriptions",
                    level: .warning,
                    category: .setup,
                    description: error.localizedDescription
                )
            }
        }
    }

    private func prefetchMerinoStories() {
        Task(priority: .utility) {
            let merinoManager: MerinoManagerProvider = AppContainer.shared.resolve()
            await merinoManager.prefetchStories()
        }
    }

    private func ingestFirefoxSuggestions(in application: UIApplication) {
        /// Start a background task so that the ingest task doesn't get killed
        /// immediately if the app goes to the background before ingest finishes. iOS will kill
        /// our process as soon as we hit background if we don't have a background task running.
        suggestBackgroundTaskID = application.beginBackgroundTask(
            withName: Self.suggestBackgroundTaskName) { [weak self, application] in
            guard let self = self else { return }
            self.profile.firefoxSuggest?.interruptEverything()
            application.endBackgroundTask(self.suggestBackgroundTaskID)
            self.suggestBackgroundTaskID = .invalid
        }

        /// On first run (when suggest‑data.db is empty) this populates the db; later calls are no‑ops due to `emptyOnly`.
        /// For details, see:
        ///     https://github.com/mozilla/application-services/blob/5aade8c09653ad2a2ec02746dc6bcf80dc8434c2/components/suggest/src/store.rs#L597-L599
        /// Actual periodic refreshing happens in the background in `BackgroundFirefoxSuggestIngestUtility.swift`.
        /// `.utility` priority is used here because this blocks on network calls and would otherwise trigger a
        /// priority‑inversion warning if run at user‑initiated QoS.
        Task(priority: .utility) { [profile] in
            do {
                try await profile.firefoxSuggest?.ingest(emptyOnly: true)
            } catch {
                self.logger.log("Suggest ingest failed: \(error)", level: .warning, category: .storage)
            }
            /// Only schedule the periodic BGProcessingTask after the
            /// initial on-launch ingest completes, to avoid double scheduling
            /// or racing against our own background task.
            self.suggestBackgroundUtility?.scheduleTaskOnAppBackground()
            if self.suggestBackgroundTaskID != .invalid {
                application.endBackgroundTask(self.suggestBackgroundTaskID)
                self.suggestBackgroundTaskID = .invalid
            }
        }
    }

    private func updateWallpaperMetadata() {
        wallpaperMetadataQueue.async {
            let wallpaperManager = WallpaperManager()
            wallpaperManager.checkForUpdates()
        }
    }

    /// Reconnects the VPN if it was on when the app was closed, otherwise makes sure it doesn't connect.
    /// `.vpnReconnect` is only started when reconnecting, so tab restore and deeplinks wait on it only then.
    private func startVPNAtLaunch() {
        let userPreferences: UserFeaturePreferring = AppContainer.shared.resolve()

        guard featureFlagsProvider.isEnabled(.vpnFeature),
              featureFlagsProvider.isEnabled(.vpnReconnectAtLaunch),
              userPreferences.getPreferenceFor(.vpnFeature) else {
            dispatchVPNAction(.resetVPNAtLaunch)
            return
        }
        AppEventQueue.started(.vpnReconnect)
        dispatchVPNAction(.reconnectAtLaunch)
    }

    private func dispatchVPNAction(_ action: VPNModernAction) {
        guard featureFlagsProvider.isEnabled(.vpnFeature) else { return }
        store.dispatch(action, forWindowUUID: .unavailable)
    }

    private func refreshVPNUsageIfResetDue() {
        guard featureFlagsProvider.isEnabled(.vpnFeature) else { return }
        store.dispatch(VPNModernAction.refreshUsageIfResetDue, forWindowUUID: .unavailable)
    }

    private func fixSimulatorDevBuild(_ application: UIApplication) {
        // Corrects an issue for development when running Fennec target in
        // the simulator after having run unit tests locally.
        #if targetEnvironment(simulator) && MOZ_CHANNEL_developer
        let key = "_FennecLaunchedUnitTestDelegate"
        guard let flagSet = UserDefaults.standard.value(forKey: key) as? Bool, flagSet else { return }
        // Private API. This code is not present in release builds.
        application.openSessions.forEach {
            application.perform(Selector(("_removeSessionFromSessionSet:")), with: $0)
        }
        UserDefaults.standard.removeObject(forKey: key)
        #endif
    }
}

extension AppDelegate: Notifiable {
    private func addObservers() {
        startObservingNotifications(
            withNotificationCenter: notificationCenter,
            forObserver: self,
            observing: [UIApplication.didBecomeActiveNotification,
                        UIApplication.willResignActiveNotification,
                        UIApplication.didEnterBackgroundNotification]
        )
    }

    /// When migrated to Scenes, these methods aren't called.
    /// Consider this a temporary solution to calling into those methods.
    func handleNotifications(_ notification: Notification) {
        let name = notification.name
        ensureMainThread {
            switch name {
            case UIApplication.didBecomeActiveNotification:
                self.applicationDidBecomeActive(UIApplication.shared)
            case UIApplication.willResignActiveNotification:
                self.applicationWillResignActive(UIApplication.shared)
            case UIApplication.didEnterBackgroundNotification:
                self.applicationDidEnterBackground(UIApplication.shared)

            default: break
            }
        }
    }
}

// This functionality will need to be moved to the SceneDelegate when the time comes
extension AppDelegate {
    // Orientation lock for views that use new modal presenter
    func application(
        _ application: UIApplication,
        supportedInterfaceOrientationsFor window: UIWindow?
    ) -> UIInterfaceOrientationMask {
        return self.orientationLock
    }
}

// MARK: - Key Commands

extension AppDelegate {
    override func buildMenu(with builder: UIMenuBuilder) {
        super.buildMenu(with: builder)

        switch builder.system {
        case .main:
            menuBuilderHelper?.mainMenu(for: builder)
        case .context:
            editMenuHelper.buildMenu(with: builder)
        default:
            break
        }
    }
}

// MARK: - Scenes related methods
extension AppDelegate {
    /// UIKit is responsible for creating & vending Scene instances. This method is especially useful when there
    /// are multiple scene configurations to choose from.  With this method, we can select a configuration
    /// to create a new scene with dynamically (outside of what's in the pList).
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(
            name: connectingSceneSession.configuration.name,
            sessionRole: connectingSceneSession.role
        )

        configuration.sceneClass = connectingSceneSession.configuration.sceneClass
        configuration.delegateClass = connectingSceneSession.configuration.delegateClass

        return configuration
    }
}

// MARK: - Stale skip session restore setting

// FXIOS-17319 Temporary: this whole extension, its call in `willFinishLaunchingWithOptions`, its tests and the
// `stale_tab_skip_session_restore_cleared` metric will be removed once we have enough telemetry data.
extension AppDelegate {
    /// Key once set by the "Skip Session Restore" toggle of the debug settings bundle. App Store builds briefly
    /// exposed that toggle, and a stale `true` made every launch skip restoring the user's tabs.
    nonisolated static let staleSkipSessionRestoreKey = "SettingsBundleSkipSessionRestore"

    /// FXIOS-17319 Temporary: the setting no longer affects tab restore. This records how many users still have it
    /// enabled, to confirm it caused the skipped restore tab losses, and removes the leftover value.
    /// - Parameters:
    ///   - userDefaults: The defaults the value is read from and removed from.
    ///   - appDomain: The name of the app's persistent domain, normally the bundle identifier.
    ///   - tabLossTelemetry: Records the event when an enabled value is found.
    nonisolated static func clearStaleSkipSessionRestoreSetting(
        userDefaults: UserDefaults = .standard,
        appDomain: String? = Bundle.main.bundleIdentifier,
        tabLossTelemetry: TabLossTelemetryRecording = TabLossTelemetry()
    ) {
        guard userDefaults.object(forKey: staleSkipSessionRestoreKey) != nil else { return }

        if userDefaults.bool(forKey: staleSkipSessionRestoreKey) {
            tabLossTelemetry.recordStaleSkipSessionRestoreCleared(
                diagnostics: staleSkipSessionRestoreDiagnostics(userDefaults: userDefaults, appDomain: appDomain)
            )
        }
        userDefaults.removeObject(forKey: staleSkipSessionRestoreKey)
    }

    /// Describes the raw stored type and value of `staleSkipSessionRestoreKey`, and which `UserDefaults` domains
    /// contain it, e.g. "type: bool, val: 1, dom: app".
    nonisolated static func staleSkipSessionRestoreDiagnostics(
        userDefaults: UserDefaults,
        appDomain: String?
    ) -> String {
        let rawValue = userDefaults.object(forKey: staleSkipSessionRestoreKey)
        let candidateDomains: [(name: String, contents: [String: Any]?)] = [
            ("app", appDomain.flatMap { userDefaults.persistentDomain(forName: $0) }),
            ("argument", userDefaults.volatileDomain(forName: UserDefaults.argumentDomain)),
            ("global", userDefaults.persistentDomain(forName: UserDefaults.globalDomain)),
            ("registration", userDefaults.volatileDomain(forName: UserDefaults.registrationDomain))
        ]

        let domains = candidateDomains
            .filter { $0.contents?[staleSkipSessionRestoreKey] != nil }
            .map(\.name)
        let domainsDescription = domains.isEmpty ? "none" : domains.joined(separator: ",")

        return "type: \(typeDescription(of: rawValue)), val: \(rawValue.map { "\($0)" } ?? "nil"), "
            + "dom: \(domainsDescription)"
    }

    nonisolated private static func typeDescription(of value: Any?) -> String {
        switch value {
        case nil:
            return "nil"
        case let number as NSNumber where CFGetTypeID(number) == CFBooleanGetTypeID():
            return "bool"
        case is NSNumber:
            return "number"
        case is String:
            return "string"
        case is Data:
            return "data"
        case let other?:
            return String(describing: type(of: other))
        }
    }
}
