// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import ModifiedCopy
import Redux

struct HomepageState: ScreenState, Equatable {
    var windowUUID: WindowUUID

    // Homepage sections state in the order they appear on the collection view
    let headerState: HeaderState
    let privacyNoticeState: PrivacyNoticeState
    let notificationCardState: NotificationCardState
    let messageState: MessageCardState
    let topSitesState: TopSitesSectionState
    let webWidgetState: WebWidgetState
    let searchBarState: SearchBarState
    let jumpBackInState: JumpBackInSectionState
    let trackerBlockerModuleState: TrackerBlockerModuleState
    let bookmarkState: BookmarksSectionState
    let merinoState: MerinoState
    let wallpaperState: WallpaperState
    let telemetryState: HomepageTelemetryState

    init(appState: AppState, uuid: WindowUUID) {
        guard let homepageState = appState.componentState(
            HomepageState.self,
            for: .homepage,
            window: uuid
        ) else {
            self.init(windowUUID: uuid)
            return
        }

        self.init(
            windowUUID: homepageState.windowUUID,
            headerState: homepageState.headerState,
            privacyNoticeState: homepageState.privacyNoticeState,
            notificationCardState: homepageState.notificationCardState,
            messageState: homepageState.messageState,
            topSitesState: homepageState.topSitesState,
            webWidgetState: homepageState.webWidgetState,
            searchBarState: homepageState.searchBarState,
            jumpBackInState: homepageState.jumpBackInState,
            trackerBlockerModuleState: homepageState.trackerBlockerModuleState,
            bookmarkState: homepageState.bookmarkState,
            merinoState: homepageState.merinoState,
            wallpaperState: homepageState.wallpaperState,
            telemetryState: homepageState.telemetryState
        )
    }

    init(windowUUID: WindowUUID) {
        self.init(
            windowUUID: windowUUID,
            headerState: HeaderState(windowUUID: windowUUID),
            privacyNoticeState: PrivacyNoticeState(windowUUID: windowUUID),
            notificationCardState: NotificationCardState(windowUUID: windowUUID),
            messageState: MessageCardState(windowUUID: windowUUID),
            topSitesState: TopSitesSectionState(windowUUID: windowUUID),
            webWidgetState: WebWidgetState(windowUUID: windowUUID),
            searchBarState: SearchBarState(windowUUID: windowUUID),
            jumpBackInState: JumpBackInSectionState(windowUUID: windowUUID),
            trackerBlockerModuleState: TrackerBlockerModuleState(windowUUID: windowUUID),
            bookmarkState: BookmarksSectionState(windowUUID: windowUUID),
            merinoState: MerinoState(windowUUID: windowUUID),
            wallpaperState: WallpaperState(windowUUID: windowUUID),
            telemetryState: HomepageTelemetryState(windowUUID: windowUUID)
        )
    }

    init(
        windowUUID: WindowUUID,
        headerState: HeaderState,
        privacyNoticeState: PrivacyNoticeState,
        notificationCardState: NotificationCardState,
        messageState: MessageCardState,
        topSitesState: TopSitesSectionState,
        webWidgetState: WebWidgetState,
        searchBarState: SearchBarState,
        jumpBackInState: JumpBackInSectionState,
        trackerBlockerModuleState: TrackerBlockerModuleState,
        bookmarkState: BookmarksSectionState,
        merinoState: MerinoState,
        wallpaperState: WallpaperState,
        telemetryState: HomepageTelemetryState
    ) {
        self.windowUUID = windowUUID
        self.headerState = headerState
        self.privacyNoticeState = privacyNoticeState
        self.notificationCardState = notificationCardState
        self.messageState = messageState
        self.topSitesState = topSitesState
        self.webWidgetState = webWidgetState
        self.searchBarState = searchBarState
        self.jumpBackInState = jumpBackInState
        self.trackerBlockerModuleState = trackerBlockerModuleState
        self.bookmarkState = bookmarkState
        self.merinoState = merinoState
        self.wallpaperState = wallpaperState
        self.telemetryState = telemetryState
    }

    static let reducer: Reducer<Self> = (legacyReducer, modernReducer)

    static let modernReducer: ReducerMethod<Self> = { state, action, actionWindowUUID in
        return passthroughState(from: state, action: action, forWindowUUID: actionWindowUUID)
    }

    static let legacyReducer: LegacyReducerMethod<Self> = { state, action in
        return passthroughState(from: state, action: action)
    }

    // Modern actions passthrough
    @MainActor
    private static func passthroughState(
        from state: HomepageState,
        action: ModernAction,
        forWindowUUID windowUUID: WindowUUID
    ) -> HomepageState {
        return HomepageState(
            windowUUID: state.windowUUID,
            headerState: HeaderState.reducer.modernReducer(state.headerState, action, windowUUID),
            privacyNoticeState: PrivacyNoticeState.reducer.modernReducer(state.privacyNoticeState, action, windowUUID),
            notificationCardState: NotificationCardState.reducer
                .modernReducer(state.notificationCardState, action, windowUUID),
            messageState: MessageCardState.reducer.modernReducer(state.messageState, action, windowUUID),
            topSitesState: TopSitesSectionState.reducer.modernReducer(state.topSitesState, action, windowUUID),
            webWidgetState: WebWidgetState.reducer.modernReducer(state.webWidgetState, action, windowUUID),
            searchBarState: SearchBarState.reducer.modernReducer(state.searchBarState, action, windowUUID),
            jumpBackInState: JumpBackInSectionState.reducer.modernReducer(state.jumpBackInState, action, windowUUID),
            trackerBlockerModuleState: TrackerBlockerModuleState.reducer
                .modernReducer(state.trackerBlockerModuleState, action, windowUUID),
            bookmarkState: BookmarksSectionState.reducer.modernReducer(state.bookmarkState, action, windowUUID),
            merinoState: MerinoState.reducer.modernReducer(state.merinoState, action, windowUUID),
            wallpaperState: WallpaperState.reducer.modernReducer(state.wallpaperState, action, windowUUID),
            telemetryState: HomepageTelemetryState.reducer.modernReducer(state.telemetryState, action, windowUUID)
        )
    }

    // Legacy actions passthrough
    @MainActor
    private static func passthroughState(from state: HomepageState, action: Action) -> HomepageState {
        return HomepageState(
            windowUUID: state.windowUUID,
            headerState: HeaderState.reducer.legacyReducer(state.headerState, action),
            privacyNoticeState: PrivacyNoticeState.reducer.legacyReducer(state.privacyNoticeState, action),
            notificationCardState: NotificationCardState.reducer.legacyReducer(state.notificationCardState, action),
            messageState: MessageCardState.reducer.legacyReducer(state.messageState, action),
            topSitesState: TopSitesSectionState.reducer.legacyReducer(state.topSitesState, action),
            webWidgetState: WebWidgetState.reducer.legacyReducer(state.webWidgetState, action),
            searchBarState: SearchBarState.reducer.legacyReducer(state.searchBarState, action),
            jumpBackInState: JumpBackInSectionState.reducer.legacyReducer(state.jumpBackInState, action),
            trackerBlockerModuleState: TrackerBlockerModuleState.reducer
                .legacyReducer(state.trackerBlockerModuleState, action),
            bookmarkState: BookmarksSectionState.reducer.legacyReducer(state.bookmarkState, action),
            merinoState: MerinoState.reducer.legacyReducer(state.merinoState, action),
            wallpaperState: WallpaperState.reducer.legacyReducer(state.wallpaperState, action),
            telemetryState: HomepageTelemetryState.reducer.legacyReducer(state.telemetryState, action)
        )
    }

    static func defaultState(from state: HomepageState) -> HomepageState {
        return HomepageState(
            windowUUID: state.windowUUID,
            headerState: HeaderState.defaultState(from: state.headerState),
            privacyNoticeState: PrivacyNoticeState.defaultState(from: state.privacyNoticeState),
            notificationCardState: NotificationCardState.defaultState(from: state.notificationCardState),
            messageState: MessageCardState.defaultState(from: state.messageState),
            topSitesState: TopSitesSectionState.defaultState(from: state.topSitesState),
            webWidgetState: WebWidgetState.defaultState(from: state.webWidgetState),
            searchBarState: SearchBarState.defaultState(from: state.searchBarState),
            jumpBackInState: JumpBackInSectionState.defaultState(from: state.jumpBackInState),
            trackerBlockerModuleState: TrackerBlockerModuleState.defaultState(from: state.trackerBlockerModuleState),
            bookmarkState: BookmarksSectionState.defaultState(from: state.bookmarkState),
            merinoState: MerinoState.defaultState(from: state.merinoState),
            wallpaperState: WallpaperState.defaultState(from: state.wallpaperState),
            telemetryState: HomepageTelemetryState.defaultState(from: state.telemetryState)
        )
    }
}
