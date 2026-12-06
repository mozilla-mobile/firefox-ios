// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import TabDataStore
import WebKit
import XCTest
@testable import Client

final class TabManagerTests: TabManagerTestsBase {
    @MainActor
    func testAddTab_withGroupID_preservesNormalBrowsing() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        let subject: any TabManager = createSubject(groupManager: groups)
        try await groups.restore()
        let groupID = try groups.createGroup(title: "Group")

        let tab = subject.addTab(zombie: true, groupID: groupID)

        XCTAssertEqual(tab.groupID, groupID)
        XCTAssertFalse(tab.isPrivate)
        XCTAssertEqual(subject.normalTabs, [tab])
        XCTAssertTrue(subject.privateTabs.isEmpty)
        try await groups.savePendingChanges()
    }

    @MainActor
    func testAddTab_withGroupID_preservesPrivateBrowsing() async throws {
        let groups = TabGroupManager(storage: mockGroupStorage)
        let subject: any TabManager = createSubject(groupManager: groups)
        try await groups.restore()
        let groupID = try groups.createGroup(title: "Group")

        let tab = subject.addTab(zombie: true, isPrivate: true, groupID: groupID)

        XCTAssertNil(tab.groupID)
        XCTAssertTrue(tab.isPrivate)
        XCTAssertTrue(subject.normalTabs.isEmpty)
        XCTAssertEqual(subject.privateTabs, [tab])
        try await groups.savePendingChanges()
    }

    @MainActor
    func testAddTab_withoutGroupID_createsUngroupedTab() {
        let subject: any TabManager = createSubject()

        let tab = subject.addTab(zombie: true)

        XCTAssertNil(tab.groupID)
        XCTAssertEqual(subject.normalTabs, [tab])
        XCTAssertTrue(subject.privateTabs.isEmpty)
    }

    @MainActor
    func testAddPopupForParentTab_withNormalParent_inheritsPrivacyAndGroupID() async throws {
        let manager = TabGroupManager(storage: mockGroupStorage)
        try await manager.restore()
        let groupID = try manager.createGroup(title: "Popup")
        let parent = Tab(profile: mockProfile, groupID: groupID, windowUUID: tabWindowUUID)
        let subject = createSubject(tabs: [parent], groupManager: manager)

        let popup = subject.addPopupForParentTab(profile: mockProfile,
                                                 parentTab: parent,
                                                 configuration: WKWebViewConfiguration())

        XCTAssertEqual(popup.groupID, groupID)
        XCTAssertFalse(popup.isPrivate)
        XCTAssertEqual(subject.tabs, [parent, popup])
        XCTAssertEqual(subject.normalTabs, [parent, popup])
        XCTAssertTrue(subject.privateTabs.isEmpty)
        try await manager.savePendingChanges()
    }

    @MainActor
    func testAddPopupForParentTab_withPrivateParent_inheritsPrivacyAndGroupID() async throws {
        let manager = TabGroupManager(storage: mockGroupStorage)
        try await manager.restore()
        let groupID = try manager.createGroup(title: "Popup")
        let parent = Tab(profile: mockProfile, isPrivate: true, groupID: groupID, windowUUID: tabWindowUUID)
        let subject = createSubject(tabs: [parent], groupManager: manager)

        let popup = subject.addPopupForParentTab(profile: mockProfile,
                                                 parentTab: parent,
                                                 configuration: WKWebViewConfiguration())

        XCTAssertNil(popup.groupID)
        XCTAssertTrue(popup.isPrivate)
        XCTAssertEqual(subject.tabs, [parent, popup])
        XCTAssertTrue(subject.normalTabs.isEmpty)
        XCTAssertEqual(subject.privateTabs, [parent, popup])
        try await manager.savePendingChanges()
    }

    @MainActor
    func testRecentlyAccessedNormalTabs() {
        setupNimbusTabTrayUIExperimentTesting(isEnabled: false)
        var tabs = generateTabs(count: 5)
        tabs.append(contentsOf: generateTabs(ofType: .normalOlderLastMonth, count: 2))
        tabs.append(contentsOf: generateTabs(ofType: .privateAny, count: 2))
        let subject = createSubject(tabs: tabs)
        let normalTabs = subject.recentlyAccessedNormalTabs
        XCTAssertEqual(normalTabs.count, 7)
    }

    @MainActor
    func testGetTabsAndChangeLastExecutedTime() {
        setupNimbusTabTrayUIExperimentTesting(isEnabled: false)
        let totalTabCount = 3
        let subject = createSubject(tabs: generateTabs(count: totalTabCount))

        // Preconditions
        XCTAssertEqual(subject.tabs.count, totalTabCount, "Expected 3 newly added tabs.")
        XCTAssertEqual(subject.normalTabs.count, totalTabCount, "All tabs should be normal on initialization")

        // Override lastExecutedTime of 1st tab to be recent (i.e. normal)
        // and lastExecutedTime of other 2 to be distant past (i.e. older tabs)
        let lastExecutedDate = Calendar.current.add(numberOfDays: 1, to: Date())!
        subject.tabs[0].lastExecutedTime = lastExecutedDate.toTimestamp()
        subject.tabs[1].lastExecutedTime = 0
        subject.tabs[2].lastExecutedTime = 0

        // Test
        XCTAssertEqual(subject.normalTabs.count, totalTabCount, "The total tab count should not have changed")
    }

    // MARK: Add tabs

    @MainActor
    func test_addTabsForURLs() {
        let subject = createSubject()

        subject.addTabsForURLs([URL(string: "https://www.mozilla.org/privacy/firefox")!], zombie: false, shouldSelectTab: false)

        XCTAssertEqual(subject.tabs.count, 1)
        XCTAssertEqual(subject.tabs.first?.url?.absoluteString, "https://www.mozilla.org/privacy/firefox")
        XCTAssertEqual(subject.tabs.first?.isPrivate, false)
    }

    @MainActor
    func test_addTabsForURLs_forPrivateMode() {
        let subject = createSubject()

        subject.addTabsForURLs([URL(string: "https://www.mozilla.org/privacy/firefox")!], zombie: false, shouldSelectTab: false, isPrivate: true)

        XCTAssertEqual(subject.tabs.count, 1)
        XCTAssertEqual(subject.tabs.first?.url?.absoluteString, "https://www.mozilla.org/privacy/firefox")
        XCTAssertEqual(subject.tabs.first?.isPrivate, true)
    }

    @MainActor
    func test_addTabsFromWindowMergeData_notifiesWithRestoredTitleURLAndFavicon() {
        let subject = createSubject(tabs: generateTabs(count: 2))
        let observer = MergeTabStateObserver()
        subject.addDelegate(observer)
        let sourceTabs = (0..<4).map { index in
            TabData(id: UUID(),
                    title: "Wikipedia article \(index)",
                    siteUrl: "https://en.wikipedia.org/wiki/Article_\(index)",
                    faviconURL: "https://en.wikipedia.org/favicon.ico",
                    isPrivate: false,
                    lastUsedTime: testDate,
                    createdAtTime: testDate,
                    temporaryDocumentSession: [:])
        }

        subject.addTabs(fromWindowMergeData: sourceTabs)

        XCTAssertEqual(subject.tabs.count, 6)
        XCTAssertEqual(observer.observedStates.count, 4)
        for (index, state) in observer.observedStates.enumerated() {
            XCTAssertEqual(state.url, sourceTabs[index].siteUrl)
            XCTAssertEqual(state.title, sourceTabs[index].title)
            XCTAssertEqual(state.faviconURL, sourceTabs[index].faviconURL)
        }
        XCTAssertTrue(subject.tabs.suffix(4).allSatisfy { $0.webView == nil })
    }

    // MARK: - normalTabs / privateTabs cache tests

    @MainActor
    func testNormalAndPrivateTabs_sumEqualsAllTabs() {
        var tabs = generateTabs(ofType: .normal, count: 5)
        tabs.append(contentsOf: generateTabs(ofType: .privateAny, count: 3))
        let subject = createSubject(tabs: tabs)

        XCTAssertEqual(subject.normalTabs.count + subject.privateTabs.count, subject.tabs.count)
        XCTAssertEqual(subject.normalTabs.count, 5)
        XCTAssertEqual(subject.privateTabs.count, 3)
    }

    @MainActor
    func testNormalTabs_cacheInvalidatedAfterTabAdded() {
        // Cache must be cleared when `tabs` grows, otherwise the new tab is invisible.
        let subject = createSubject(tabs: generateTabs(count: 3))
        XCTAssertEqual(subject.normalTabs.count, 3)

        subject.addTabsForURLs([URL(string: "https://example.com")!], zombie: false)
        XCTAssertEqual(
            subject.normalTabs.count,
            4,
            "normalTabs should reflect the newly added tab after cache invalidation."
        )
    }

    @MainActor
    func testPrivateTabs_cacheInvalidatedAfterTabAdded() {
        let subject = createSubject(tabs: generateTabs(ofType: .privateAny, count: 2))
        XCTAssertEqual(subject.privateTabs.count, 2)

        subject.addTabsForURLs([URL(string: "https://example.com")!], zombie: false, isPrivate: true)
        XCTAssertEqual(
            subject.privateTabs.count,
            3,
            "privateTabs should reflect the newly added tab after cache invalidation."
        )
    }

    @MainActor
    func testNormalTabs_cacheInvalidatedAfterTabRemoved() {
        let tabs = generateTabs(count: 3)
        let subject = createSubject(tabs: tabs)
        XCTAssertEqual(subject.normalTabs.count, 3)

        subject.removeTab(tabs[0].tabUUID)
        XCTAssertEqual(
            subject.normalTabs.count,
            2,
            "normalTabs should reflect the removal after cache invalidation."
        )
    }

    @MainActor
    func testNormalAndPrivateTabs_consistentAfterMutation() {
        // Both computed properties read from the same cached split.
        // They must agree on the total after a mutation.
        var tabs = generateTabs(count: 4)
        tabs.append(contentsOf: generateTabs(ofType: .privateAny, count: 2))
        let subject = createSubject(tabs: tabs)

        _ = subject.normalTabs
        _ = subject.privateTabs // Should hit the same cache, does not recompute.

        subject.removeTab(tabs[0].tabUUID) // Invalidates the internal cache.

        let normalTabs = subject.normalTabs
        let privateTabs = subject.privateTabs
        XCTAssertEqual(
            normalTabs.count + privateTabs.count,
            subject.tabs.count,
            "normalTabs and privateTabs must be consistent with each other after mutation."
        )
    }

    @MainActor
    func testNormalAndPrivateTabs_emptyWhenNoTabs() {
        let subject = createSubject()
        XCTAssertTrue(subject.normalTabs.isEmpty)
        XCTAssertTrue(subject.privateTabs.isEmpty)
    }

    // MARK: - Session reads on selection

    @MainActor
    func testSelectTab_withLiveWebView_skipsFetchAndSavesPreviousSession() {
        let tabs = generateTabs(count: 2)
        let previousWebView = MockTabWebView(tab: tabs[0])
        let previousSession = Data([1, 2, 3])
        previousWebView.mockInteractionState = previousSession
        tabs[0].webView = previousWebView
        let selectedWebView = MockTabWebView(tab: tabs[1])
        tabs[1].webView = selectedWebView
        let subject = createSubject(tabs: tabs)
        subject.selectTab(tabs[0])
        mockSessionStore.fetchedTabIDs = []
        mockSessionStore.saveTabSessionCallCount = 0
        tabs[1].lastExecutedTime = 0

        subject.selectTab(tabs[1])

        XCTAssertTrue(mockSessionStore.fetchedTabIDs.isEmpty)
        XCTAssertTrue(subject.selectedTab === tabs[1])
        XCTAssertTrue(tabs[1].webView === selectedWebView)
        XCTAssertNotEqual(tabs[1].lastExecutedTime, 0)
        XCTAssertEqual(mockSessionStore.saveTabSessionCallCount, 1)
        XCTAssertEqual(mockSessionStore.tabID, UUID(uuidString: tabs[0].tabUUID))
        XCTAssertEqual(mockSessionStore.sessionData, previousSession)
    }

    @MainActor
    func testSelectTab_withLivePrivateWebView_skipsFetch() {
        let tabs = generateTabs(ofType: .privateAny, count: 1)
        let webView = MockTabWebView(tab: tabs[0])
        tabs[0].webView = webView
        let subject = createSubject(tabs: tabs)

        subject.selectTab(tabs[0])

        XCTAssertTrue(mockSessionStore.fetchedTabIDs.isEmpty)
        XCTAssertTrue(subject.selectedTab === tabs[0])
        XCTAssertTrue(tabs[0].webView === webView)
    }

    @MainActor
    func testSelectTab_reselectingLiveTab_skipsFetch() {
        let tabs = generateTabs(count: 1)
        let webView = MockTabWebView(tab: tabs[0])
        tabs[0].webView = webView
        let subject = createSubject(tabs: tabs)
        subject.selectTab(tabs[0])
        mockSessionStore.fetchedTabIDs = []

        subject.selectTab(tabs[0])

        XCTAssertTrue(mockSessionStore.fetchedTabIDs.isEmpty)
        XCTAssertTrue(tabs[0].webView === webView)
    }

    @MainActor
    func testSelectTab_withZombieTab_passesFetchedSessionToRestore() throws {
        let tab = SessionRestoringTab(profile: mockProfile, windowUUID: tabWindowUUID)
        let subject = createSubject(tabs: [tab])
        let session = Data([4, 5, 6])
        mockSessionStore.fetchedSessionData = session
        XCTAssertNil(tab.webView)

        subject.selectTab(tab)

        XCTAssertEqual(mockSessionStore.fetchedTabIDs, [try XCTUnwrap(UUID(uuidString: tab.tabUUID))])
        XCTAssertEqual(tab.restoredSessionData, session)
        XCTAssertTrue(subject.selectedTab === tab)
        XCTAssertNotNil(tab.webView)
    }

    @MainActor
    func testSelectTab_afterOffloadingWebView_fetchesSessionAgain() async throws {
        let tab = SessionRestoringTab(profile: mockProfile, windowUUID: tabWindowUUID)
        let otherTab = generateTabs(count: 1)[0]
        let subject = createSubject(tabs: [tab, otherTab])
        subject.selectTab(tab)
        subject.selectTab(otherTab)
        await subject.offloadBackgroundWebViews()
        XCTAssertNil(tab.webView)
        mockSessionStore.fetchedTabIDs = []
        let session = Data([7, 8, 9])
        mockSessionStore.fetchedSessionData = session

        subject.selectTab(tab)

        XCTAssertEqual(mockSessionStore.fetchedTabIDs, [try XCTUnwrap(UUID(uuidString: tab.tabUUID))])
        XCTAssertEqual(tab.restoredSessionData, session)
        XCTAssertTrue(subject.selectedTab === tab)
        XCTAssertNotNil(tab.webView)
    }

    @MainActor
    func testSelectTab_withLiveTabOutsideManager_keepsFetchFallback() throws {
        let tab = generateTabs(count: 1)[0]
        tab.webView = MockTabWebView(tab: tab)
        let subject = createSubject()

        subject.selectTab(tab)

        XCTAssertEqual(mockSessionStore.fetchedTabIDs, [try XCTUnwrap(UUID(uuidString: tab.tabUUID))])
        XCTAssertNil(subject.selectedTab)
    }

    // MARK: - Document pause - restore

    @MainActor
    func testSelectTab_pauseCurrentDocumentDownload() throws {
        let tabs = generateTabs(count: 2)
        let document = MockTemporaryDocument(withFileURL: URL(string: "https://www.example.com")!)
        let subject = createSubject(tabs: tabs)

        let tab = try XCTUnwrap(tabs.first)
        tab.enqueueDocument(document)

        subject.selectTab(tabs[1], previous: tab)

        XCTAssertEqual(document.pauseDownloadCalled, 1)
    }

    // MARK: - Test findRightOrLeftTab helper

    @MainActor
    func testFindRightOrLeftTab_forEmptyArray() {
        // Set up a tab array as follows:
        // [] Empty
        // Will pretend to delete a normal tab at index 0.
        // Expect no tab to be returned.
        let tabManager = createSubject()

        let deletedIndex = 0 // Pretend the only tab in the array was just deleted
        let removedTab = Tab(profile: mockProfile, windowUUID: tabWindowUUID) // Normal tab

        let rightOrLeftTab = tabManager.findRightOrLeftTab(forRemovedTab: removedTab, withDeletedIndex: deletedIndex)

        // Subarray: []
        XCTAssertNil(rightOrLeftTab, "Cannot return a tab when the array is empty")
    }

    @MainActor
    func testFindRightOrLeftTab_forSingleTabInArray_ofSameType() {
        // Set up a tab array as follows:
        // [N1]
        // Will pretend to delete a normal tab at index 0.
        // Expect N1 tab to be returned.
        let numberTabs = 1
        let tabManager = createSubject(tabs: generateTabs(ofType: .normal, count: numberTabs))

        let deletedIndex = 0
        let removedTab = Tab(profile: mockProfile, windowUUID: tabWindowUUID) // Normal tab

        let rightOrLeftTab = tabManager.findRightOrLeftTab(forRemovedTab: removedTab, withDeletedIndex: deletedIndex)

        XCTAssertNotNil(rightOrLeftTab)
        XCTAssertEqual(rightOrLeftTab, tabManager.tabs[safe: 0], "Should return neighbour of same type, as one exists")
    }

    @MainActor
    func testFindRightOrLeftTab_forSingleTabInArray_ofDifferentType() {
        // Set up a tab array as follows:
        // [N1]
        // Will pretend to delete a private tab at index 0.
        // Expect no tab to be returned (no other private tabs).
        let numberTabs = 1
        let tabManager = createSubject(tabs: generateTabs(ofType: .normal, count: numberTabs))

        let deletedIndex = 0
        let removedTab = Tab(profile: mockProfile, isPrivate: true, windowUUID: tabWindowUUID) // Private tab

        let rightOrLeftTab = tabManager.findRightOrLeftTab(forRemovedTab: removedTab, withDeletedIndex: deletedIndex)

        XCTAssertNil(rightOrLeftTab, "Cannot return neighbour tab of same type, as no other private tabs exist")
    }

    @MainActor
    func testFindRightOrLeftTab_forDeletedIndexInMiddle_uniformTabTypes() {
        // Set up a tab array as follows:
        // [N1, N2, N3, N4, N5, N6, N7]
        //   0   1   2   3   4   5   6
        // Will pretend to delete a normal tab at index 3.
        // Expect N4 tab to be returned.
        let numberTabs = 7
        let tabManager = createSubject(tabs: generateTabs(ofType: .normal, count: numberTabs))

        let deletedIndex = 3
        let removedTab = Tab(profile: mockProfile, windowUUID: tabWindowUUID) // Normal tab

        let rightOrLeftTab = tabManager.findRightOrLeftTab(forRemovedTab: removedTab, withDeletedIndex: deletedIndex)

        XCTAssertNotNil(rightOrLeftTab)
        XCTAssertEqual(rightOrLeftTab, tabManager.tabs[safe: 3], "Should pick tab N4 at the same position as deletedIndex")
    }

    @MainActor
    func testFindRightOrLeftTab_forDeletedIndexInMiddle_mixedTabTypes() {
        // Set up a tab array as follows:
        // [N1, P1, P2, P3, N2, N3, N4, N5, P4]
        //   0   1   2   3   4   5   6   7   8
        // Will pretend to delete a normal tab at index 5.
        // Expect to return N2 (nearest normal tab on left).
        let tabManager = setupForFindRightOrLeftTab_mixedTypes()

        let deletedIndex = 5 // Pretend a normal tab between N2 and N4 was just deleted
        let removedTab = Tab(profile: mockProfile, windowUUID: tabWindowUUID) // Normal tab

        let rightOrLeftTab = tabManager.findRightOrLeftTab(forRemovedTab: removedTab, withDeletedIndex: deletedIndex)

        // Subarray: [N1, N2, N3, N4, N5]
        // For "deleted" index 5 in the main array, that should be mapped down to index 2 in the subarray.
        // Thus, `findRightOrLeftTab` should return the tab on the right first, in this case, N4 (third normal tab)
        XCTAssertNotNil(rightOrLeftTab)
        XCTAssertEqual(
            rightOrLeftTab,
            tabManager.normalTabs[safe: 2],
            "Should choose the third normal tab as the nearest neighbour on the right"
        )
    }

    @MainActor
    func testFindRightOrLeftTab_forDeletedIndexAtStart() {
        setupNimbusTabTrayUIExperimentTesting(isEnabled: false)
        // Set up a tab array as follows:
        // [N1, P1, P2, P3, N2, N3, N4, N5, P4]
        //   0   1   2   3   4   5   6   7   8
        // Will pretend to delete a normal tab at index 0.
        // Expect to return N2 (nearest normal tab on right).
        let tabManager = setupForFindRightOrLeftTab_mixedTypes()
        let deletedIndex = 0 // Pretend a normal tab at the start of the array was just deleted
        let removedTab = Tab(profile: mockProfile, windowUUID: tabWindowUUID) // Normal tab

        let rightOrLeftTab = tabManager.findRightOrLeftTab(forRemovedTab: removedTab, withDeletedIndex: deletedIndex)

        // Subarray: [N1, N2, N3, N4, N5]
        // For "deleted" index 0 in the main array, that should be mapped down to index 0 in the subarray.
        // Thus, `findRightOrLeftTab` should return the tab on the right first, in this case, N2 (first normal tab)
        XCTAssertNotNil(rightOrLeftTab)
        XCTAssertEqual(
            rightOrLeftTab,
            tabManager.normalTabs[safe: 0],
            "Should choose the second normal tab as the nearest neighbour on the right"
        )
    }

    @MainActor
    func testFindRightOrLeftTab_forDeletedIndexAtEnd() {
        setupNimbusTabTrayUIExperimentTesting(isEnabled: false)
        // Set up a tab array as follows:
        // [N1, P1, P2, P3, N2, N3, N4, N5, P4]
        //   0   1   2   3   4   5   6   7   8
        // Will pretend to delete a normal tab at index 9.
        // Expect to return N5 (nearest normal tab on left, since there is no right tab available).
        let tabManager = setupForFindRightOrLeftTab_mixedTypes()

        let deletedIndex = 9 // Pretend a normal tab at the end of the array was just deleted
        let removedTab = Tab(profile: mockProfile, windowUUID: tabWindowUUID) // Normal tab

        let rightOrLeftTab = tabManager.findRightOrLeftTab(forRemovedTab: removedTab, withDeletedIndex: deletedIndex)

        // Subarray: [N1, N2, N3, N4, N5]
        // For "deleted" index 9 in the main array, that should be mapped down to index 6 in the subarray.
        // Thus, `findRightOrLeftTab` should return the tab on the left (since no right tab exists), in this case, N6
        XCTAssertNotNil(rightOrLeftTab)
        XCTAssertEqual(
            rightOrLeftTab,
            tabManager.normalTabs[safe: 4],
            "Should choose the second normal tab as the nearest neighbour on the right"
        )
    }

    @MainActor
    func testFindRightOrLeftTab_prefersRightTabOverLeftTab() {
        setupNimbusTabTrayUIExperimentTesting(isEnabled: false)
        // Set up a tab array as follows:
        // [N1, P1, P2, P3, N2, N3, N4, N5, P4]
        //   0   1   2   3   4   5   6   7   8
        // Will pretend to delete a private tab at index 2.
        // Expect to return P3 (nearest private tab on the right, as right is given preference to left).
        let tabManager = setupForFindRightOrLeftTab_mixedTypes()

        let deletedIndex = 2 // Pretend a private tab was just deleted
        let removedTab = Tab(profile: mockProfile, isPrivate: true, windowUUID: tabWindowUUID)

        let rightOrLeftTab = tabManager.findRightOrLeftTab(forRemovedTab: removedTab, withDeletedIndex: deletedIndex)

        // Subarray: [P1, P2, P3]
        // For "deleted" index 1 in the main array, that should be mapped down to index 0 in the subarray.
        // Thus, `findRightOrLeftTab` should return the tab on the right, in this case, P2
        XCTAssertNotNil(rightOrLeftTab)
        XCTAssertEqual(
            rightOrLeftTab,
            tabManager.privateTabs[safe: 1],
            "Should choose the second private tab as the nearest neighbour on the right"
        )
    }

    // MARK: - Offload Background WebViews

    @MainActor
    func testOffloadBackgroundWebViews_tabCountUnchanged() async throws {
        let subject = createSubject()
        let tab1 = subject.addTab(URLRequest(url: URL(string: "https://mozilla.com")!), afterTab: nil, isPrivate: false)
        _ = subject.addTab(URLRequest(url: URL(string: "https://example.com")!), afterTab: nil, isPrivate: false)
        _ = subject.addTab(URLRequest(url: URL(string: "https://firefox.com")!), afterTab: nil, isPrivate: false)
        subject.selectTab(tab1)

        await subject.offloadBackgroundWebViews()

        XCTAssertEqual(subject.tabs.count, 3)
    }

    @MainActor
    func testOffloadBackgroundWebViews_backgroundTabWebViewsAreNil() async throws {
        let subject = createSubject()
        let tab1 = subject.addTab(URLRequest(url: URL(string: "https://mozilla.com")!), afterTab: nil, isPrivate: false)
        let tab2 = subject.addTab(URLRequest(url: URL(string: "https://example.com")!), afterTab: nil, isPrivate: false)
        let tab3 = subject.addTab(URLRequest(url: URL(string: "https://firefox.com")!), afterTab: nil, isPrivate: false)
        subject.selectTab(tab2)
        subject.selectTab(tab3)
        subject.selectTab(tab1)

        await subject.offloadBackgroundWebViews()

        XCTAssertNil(tab2.webView)
        XCTAssertNil(tab3.webView)
    }

    @MainActor
    func testOffloadBackgroundWebViews_selectedTabWebViewPreserved() async throws {
        let subject = createSubject()
        let tab1 = subject.addTab(URLRequest(url: URL(string: "https://mozilla.com")!), afterTab: nil, isPrivate: false)
        _ = subject.addTab(URLRequest(url: URL(string: "https://example.com")!), afterTab: nil, isPrivate: false)
        subject.selectTab(tab1)

        XCTAssertNotNil(tab1.webView)

        await subject.offloadBackgroundWebViews()

        XCTAssertNotNil(tab1.webView, "The selected tab's WebView should not be offloaded")
    }

    @MainActor
    func testOffloadBackgroundWebViews_zombieTabsUnaffected() async throws {
        let tabs = generateTabs(count: 3)
        let subject = createSubject(tabs: tabs)
        subject.selectTab(tabs[0])

        XCTAssertNil(tabs[1].webView)
        XCTAssertNil(tabs[2].webView)

        await subject.offloadBackgroundWebViews()

        XCTAssertNil(tabs[1].webView)
        XCTAssertNil(tabs[2].webView)
        XCTAssertEqual(subject.tabs.count, 3)
    }

    @MainActor
    func testOffloadBackgroundWebViews_emptyTabList_doesNotCrash() async {
        let subject = createSubject()
        await subject.offloadBackgroundWebViews()
        XCTAssertEqual(subject.tabs.count, 0)
    }

    // MARK: - Proxy change

    @MainActor
    func testTearDownWebViewsForProxyChange_allWebViewsAreNil() async {
        let subject = createSubject()
        let tab1 = subject.addTab(URLRequest(url: URL(string: "https://mozilla.com")!), afterTab: nil, isPrivate: false)
        let tab2 = subject.addTab(URLRequest(url: URL(string: "https://example.com")!), afterTab: nil, isPrivate: false)
        subject.selectTab(tab2)
        subject.selectTab(tab1)

        await subject.tearDownWebViewsForProxyChange()

        XCTAssertNil(tab1.webView, "The selected tab's WebView should also be torn down")
        XCTAssertNil(tab2.webView)
    }

    @MainActor
    func testTearDownWebViewsForProxyChange_savesSelectedTabSession() async throws {
        let subject = createSubject()
        let tab = subject.addTab(URLRequest(url: URL(string: "https://mozilla.com")!), afterTab: nil, isPrivate: false)
        subject.selectTab(tab)
        mockSessionStore.saveTabSessionCallCount = 0

        await subject.tearDownWebViewsForProxyChange()

        XCTAssertEqual(mockSessionStore.saveTabSessionCallCount, 1)
        XCTAssertEqual(mockSessionStore.tabID, try XCTUnwrap(UUID(uuidString: tab.tabUUID)))
    }

    @MainActor
    func testTearDownWebViewsForProxyChange_keepsTabsAndSelection() async {
        let subject = createSubject()
        let tab1 = subject.addTab(URLRequest(url: URL(string: "https://mozilla.com")!), afterTab: nil, isPrivate: false)
        _ = subject.addTab(URLRequest(url: URL(string: "https://example.com")!), afterTab: nil, isPrivate: false)
        subject.selectTab(tab1)

        await subject.tearDownWebViewsForProxyChange()

        XCTAssertEqual(subject.tabs.count, 2)
        XCTAssertTrue(subject.selectedTab === tab1)
    }

    @MainActor
    func testTearDownWebViewsForProxyChange_zombieTabsUnaffected() async {
        let tabs = generateTabs(count: 3)
        let subject = createSubject(tabs: tabs)
        subject.selectTab(tabs[0])

        await subject.tearDownWebViewsForProxyChange()

        XCTAssertNil(tabs[1].webView)
        XCTAssertNil(tabs[2].webView)
        XCTAssertEqual(subject.tabs.count, 3)
    }

    @MainActor
    func testTearDownWebViewsForProxyChange_emptyTabList_doesNotCrash() async {
        let subject = createSubject()

        await subject.tearDownWebViewsForProxyChange()

        XCTAssertEqual(subject.tabs.count, 0)
        XCTAssertEqual(mockSessionStore.saveTabSessionCallCount, 0)
    }

    @MainActor
    func testRestoreSelectedTabForProxyChange_recreatesSelectedTabWebView() async {
        let subject = createSubject()
        let tab1 = subject.addTab(URLRequest(url: URL(string: "https://mozilla.com")!), afterTab: nil, isPrivate: false)
        let tab2 = subject.addTab(URLRequest(url: URL(string: "https://example.com")!), afterTab: nil, isPrivate: false)
        subject.selectTab(tab2)
        subject.selectTab(tab1)
        await subject.tearDownWebViewsForProxyChange()

        subject.restoreSelectedTabForProxyChange()

        XCTAssertNotNil(tab1.webView)
        XCTAssertNil(tab2.webView, "Background tabs should stay offloaded until selected")
    }

    @MainActor
    func testRestoreSelectedTabForProxyChange_fetchesSelectedTabSession() async throws {
        let subject = createSubject()
        let tab = subject.addTab(URLRequest(url: URL(string: "https://mozilla.com")!), afterTab: nil, isPrivate: false)
        subject.selectTab(tab)
        await subject.tearDownWebViewsForProxyChange()
        mockSessionStore.fetchTabSessionCalls = []

        subject.restoreSelectedTabForProxyChange()

        XCTAssertEqual(mockSessionStore.fetchTabSessionCalls, [try XCTUnwrap(UUID(uuidString: tab.tabUUID))])
    }

    @MainActor
    func testRestoreSelectedTabForProxyChange_noSelectedTab_doesNothing() {
        let subject = createSubject()

        subject.restoreSelectedTabForProxyChange()

        XCTAssertNil(subject.selectedTab)
        XCTAssertTrue(mockSessionStore.fetchTabSessionCalls.isEmpty)
    }

    // MARK: - selectTab neighbour screenshot preloading (ADR 0008)

    @MainActor
    func testSelectTab_lazyMode_preloadsSelectedAndOneNeighbourEachSide() {
        setIsDeeplinkOptimizationRefactorEnabled(true)
        let tabs = generateTabs(count: 5)
        let subject = createSubject(tabs: tabs)
        let expectation = expectImageStoreCalls(count: 3)

        subject.selectTab(tabs[2])

        wait(for: [expectation], timeout: 1.0)
        XCTAssertEqual(
            Set(mockDiskImageStore.getImageForKeyCalls),
            Set([tabs[1].tabUUID, tabs[2].tabUUID, tabs[3].tabUUID])
        )
    }

    @MainActor
    func testSelectTab_lazyMode_atFirstIndex_preloadsSelectedAndRightNeighbourOnly() {
        setIsDeeplinkOptimizationRefactorEnabled(true)
        let tabs = generateTabs(count: 5)
        let subject = createSubject(tabs: tabs)
        let expectation = expectImageStoreCalls(count: 2)

        subject.selectTab(tabs[0])

        wait(for: [expectation], timeout: 1.0)
        XCTAssertEqual(
            Set(mockDiskImageStore.getImageForKeyCalls),
            Set([tabs[0].tabUUID, tabs[1].tabUUID])
        )
    }

    @MainActor
    func testSelectTab_lazyMode_atLastIndex_preloadsSelectedAndLeftNeighbourOnly() {
        setIsDeeplinkOptimizationRefactorEnabled(true)
        let tabs = generateTabs(count: 5)
        let subject = createSubject(tabs: tabs)
        let expectation = expectImageStoreCalls(count: 2)

        subject.selectTab(tabs[4])

        wait(for: [expectation], timeout: 1.0)
        XCTAssertEqual(
            Set(mockDiskImageStore.getImageForKeyCalls),
            Set([tabs[3].tabUUID, tabs[4].tabUUID])
        )
    }

    @MainActor
    func testSelectTab_legacyMode_doesNotPreloadNeighbours() async {
        setIsDeeplinkOptimizationRefactorEnabled(false)
        let tabs = generateTabs(count: 5)
        let subject = createSubject(tabs: tabs)

        subject.selectTab(tabs[2])

        // Drain any pending screenshot Tasks so a stray call would be observed before we assert.
        try? await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertTrue(mockDiskImageStore.getImageForKeyCalls.isEmpty)
    }

    @MainActor
    private func expectImageStoreCalls(count: Int) -> XCTestExpectation {
        let expectation = XCTestExpectation(description: "MockDiskImageStore.getImageForKey called \(count) time(s)")
        expectation.expectedFulfillmentCount = count
        mockDiskImageStore.onGetImageForKey = { expectation.fulfill() }
        return expectation
    }
}

@MainActor
private final class MergeTabStateObserver: TabManagerDelegate {
    struct State {
        let url: String?
        let title: String
        let faviconURL: String?
    }

    private(set) var observedStates: [State] = []

    func tabManager(_ tabManager: TabManager,
                    didAddTab tab: Tab,
                    placeNextToParentTab: Bool,
                    isRestoring: Bool) {
        observedStates.append(State(url: tab.url?.absoluteString,
                                    title: tab.getTabTrayTitle(),
                                    faviconURL: tab.faviconURL))
    }
}

@MainActor
private final class SessionRestoringTab: Tab {
    var restoredSessionData: Data?

    override func restore(_ webView: WKWebView, interactionState: Data? = nil) {
        restoredSessionData = interactionState
    }
}
