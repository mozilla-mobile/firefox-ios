// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
import WebKit
import Common
import Shared
@testable import Client

@MainActor
class TabTests: XCTestCase {
    var mockProfile: MockProfile!
    private var tabDelegate: MockLegacyTabDelegate!
    let windowUUID: WindowUUID = .XCTestDefaultUUID
    private var mockFileManager: MockFileManager!
    private var mockTabWebView: MockTabWebView!
    private let url = URL(string: "file://test.pdf")!
    private var mockDispatchQueue: MockDispatchQueue!

    override func setUp() async throws {
        try await super.setUp()
        mockProfile = makeProfile()
        mockTabWebView = MockTabWebView(frame: .zero,
                                        configuration: .init(),
                                        windowUUID: windowUUID,
                                        certStore: mockProfile.certStore)
        mockTabWebView.loadedURL = url
        mockFileManager = MockFileManager()
        mockDispatchQueue = MockDispatchQueue()
        DependencyHelperMock().bootstrapDependencies()
    }

    override func tearDown() async throws {
        tabDelegate = nil
        mockProfile = nil
        mockTabWebView = nil
        mockFileManager = nil
        mockDispatchQueue = nil
        DependencyHelperMock().reset()
        try await super.tearDown()
    }

    func testGroupID_whenNormalTabCreated_defaultsToNil() {
        let tab = Tab(profile: mockProfile, windowUUID: windowUUID)

        XCTAssertNil(tab.groupID)
        XCTAssertFalse(tab.isPrivate)
    }

    func testGroupID_whenPrivateTabCreated_defaultsToNil() {
        let tab = Tab(profile: mockProfile, isPrivate: true, windowUUID: windowUUID)

        XCTAssertNil(tab.groupID)
        XCTAssertTrue(tab.isPrivate)
    }

    func testGroupID_whenNormalTabCreatedWithGroup_preservesPrivacy() {
        let groupID = UUID()
        let tab = Tab(profile: mockProfile, groupID: groupID, windowUUID: windowUUID)

        XCTAssertEqual(tab.groupID, groupID)
        XCTAssertFalse(tab.isPrivate)
        XCTAssertTrue(tab.isNormal)
    }

    func testGroupID_whenPrivateTabCreatedWithGroup_preservesPrivacyWithoutGroup() {
        let tab = Tab(profile: mockProfile, isPrivate: true, groupID: UUID(), windowUUID: windowUUID)

        XCTAssertNil(tab.groupID)
        XCTAssertTrue(tab.isPrivate)
        XCTAssertFalse(tab.isNormal)
    }

    func testGroupID_whenChangedOnNormalTab_preservesPrivacy() {
        let tab = Tab(profile: mockProfile, groupID: UUID(), windowUUID: windowUUID)
        let groupID = UUID()

        tab.groupID = groupID
        XCTAssertEqual(tab.groupID, groupID)
        XCTAssertFalse(tab.isPrivate)

        tab.groupID = nil
        XCTAssertNil(tab.groupID)
        XCTAssertFalse(tab.isPrivate)
    }

    func testGroupID_whenChangedOnPrivateTab_preservesPrivacy() {
        let tab = Tab(profile: mockProfile, isPrivate: true, groupID: UUID(), windowUUID: windowUUID)
        let groupID = UUID()

        tab.groupID = groupID
        XCTAssertEqual(tab.groupID, groupID)
        XCTAssertTrue(tab.isPrivate)

        tab.groupID = nil
        XCTAssertNil(tab.groupID)
        XCTAssertTrue(tab.isPrivate)
    }

    func testShareURL_RemovingReaderModeComponents() {
        let url = URL(string: "http://localhost:123/reader-mode/page?url=https://mozilla.org")!

        guard let newUrl = url.displayURL else {
            XCTFail("expected valid url without reader mode components")
            return
        }

        XCTAssertEqual(newUrl.host, "mozilla.org")
    }

    @MainActor
    func testDisplayTitle_ForHomepageURL() {
        let url = URL(string: "internal://local/about/home")!
        let tab = Tab(profile: mockProfile, windowUUID: windowUUID)
        tab.url = url
        let expectedDisplayTitle = String.LegacyAppMenu.AppMenuOpenHomePageTitleString
        XCTAssertEqual(tab.displayTitle, expectedDisplayTitle)
    }

    @MainActor
    func testTitle_WhenWebViewTitleIsNil_ThenShouldReturnNil() {
        let tab = Tab(profile: mockProfile, windowUUID: windowUUID)
        let mockTabWebView = MockTabWebView(tab: tab)
        tab.webView = mockTabWebView
        mockTabWebView.mockTitle = nil
        XCTAssertNil(tab.title, "Expected title to be nil when webView.title is nil")
    }

    @MainActor
    func testTitle_WhenWebViewTitleIsEmpty_ThenShouldReturnNil() {
        let tab = Tab(profile: mockProfile, windowUUID: windowUUID)
        let mockTabWebView = MockTabWebView(tab: tab)
        tab.webView = mockTabWebView
        mockTabWebView.mockTitle = ""
        XCTAssertNil(tab.title, "Expected title to be nil when webView.title is empty")
    }

    @MainActor
    func testTitle_WhenWebViewTitleIsValid_ThenShouldReturnTitle() {
        let tab = Tab(profile: mockProfile, windowUUID: windowUUID)
        let mockTabWebView = MockTabWebView(tab: tab)
        tab.webView = mockTabWebView
        mockTabWebView.mockTitle = "Test Page Title"
        XCTAssertEqual(tab.title, "Test Page Title", "Expected title to return the webView's title")
    }

    // MARK: - hasUncommittedNavigation

    func testHasUncommittedNavigation_whenWebViewIsNil_returnsFalse() {
        let tab = Tab(profile: mockProfile, windowUUID: windowUUID)
        tab.hasProvisionalNavigation = true

        XCTAssertFalse(tab.hasUncommittedNavigation)
    }

    func testHasUncommittedNavigation_whenWebViewIsNotLoading_returnsFalse() {
        let tab = Tab(profile: mockProfile, windowUUID: windowUUID)
        let mockTabWebView = MockTabWebView(tab: tab)
        tab.webView = mockTabWebView
        mockTabWebView.loadedURL = URL(string: "https://www.mozilla.org")
        mockTabWebView.mockIsLoading = false
        // Left behind by a navigation whose failure went to another navigation delegate.
        tab.hasProvisionalNavigation = true

        XCTAssertFalse(tab.hasUncommittedNavigation)
    }

    func testHasUncommittedNavigation_whenLoadingURLIsNotTheCurrentBackForwardItem_returnsTrue() {
        let tab = Tab(profile: mockProfile, windowUUID: windowUUID)
        let mockTabWebView = MockTabWebView(tab: tab)
        tab.webView = mockTabWebView
        mockTabWebView.loadedURL = URL(string: "https://www.mozilla.org")
        mockTabWebView.mockIsLoading = true

        XCTAssertTrue(tab.hasUncommittedNavigation)
    }

    func testHasUncommittedNavigation_whenProvisionalNavigationTargetsTheCurrentBackForwardItem_returnsTrue() {
        let tab = Tab(profile: mockProfile, windowUUID: windowUUID)
        let mockTabWebView = MockTabWebView(tab: tab)
        tab.webView = mockTabWebView
        // `url` matches the current back/forward item (both nil here), as during a back/forward navigation,
        // a restore, or a redirect back to the current URL.
        mockTabWebView.loadedURL = nil
        mockTabWebView.mockIsLoading = true
        tab.hasProvisionalNavigation = true

        XCTAssertTrue(tab.hasUncommittedNavigation)
    }

    func testHasUncommittedNavigation_whenCommittedPageIsLoadingSubresources_returnsFalse() {
        let tab = Tab(profile: mockProfile, windowUUID: windowUUID)
        let mockTabWebView = MockTabWebView(tab: tab)
        tab.webView = mockTabWebView
        mockTabWebView.loadedURL = nil
        mockTabWebView.mockIsLoading = true
        tab.hasProvisionalNavigation = false

        XCTAssertFalse(tab.hasUncommittedNavigation)
    }

    @MainActor
    func testTabDoesntLeak() {
        let tab = Tab(profile: mockProfile, windowUUID: windowUUID)
        tab.tabDelegate = tabDelegate
        trackForMemoryLeaks(tab)
    }

    @MainActor
    func testIsDownloadingDocument_whenDocumentIsNil_returnsFalse() {
        let tab = Tab(profile: mockProfile, windowUUID: windowUUID)

        XCTAssertFalse(tab.isDownloadingDocument())
    }

    @MainActor
    func testIsDownloadingDocument_whenDocumentIsDownloading_returnsTrue() {
        let tab = Tab(profile: mockProfile, windowUUID: windowUUID)
        let document = MockTemporaryDocument(withFileURL: URL(string: "https://www.example.com")!)
        document.isDownloading = true

        tab.enqueueDocument(document)

        XCTAssertTrue(tab.isDownloadingDocument())
    }

    func testGetTabTrayTitle_whenDisplayTitleIsNotEmpty_returnsDisplayTitle() {
        let tab = Tab(profile: mockProfile, windowUUID: windowUUID)
        let mockTabWebView = MockTabWebView(tab: tab)
        tab.webView = mockTabWebView
        mockTabWebView.mockTitle = "Test Page Title"

        let title = tab.getTabTrayTitle()

        XCTAssertEqual(title, "Test Page Title")
    }

    func testGetTabTrayTitle_whenDisplayTitleEmpty_andBaseDomainExists_returnsBaseDomain() {
        let tab = Tab(profile: mockProfile, windowUUID: windowUUID)
        let mockTabWebView = MockTabWebView(tab: tab)
        tab.webView = mockTabWebView
        tab.url = URL(string: "https://google.com")!
        mockTabWebView.mockTitle = ""

        let title = tab.getTabTrayTitle()

        XCTAssertEqual(title, "https://google.com")
    }

    func testGetTabTrayTitle_whenDisplayTitleEmpty_andBaseDomainContainsLocal_returnsLegacyHomeTitle() {
        let tab = Tab(profile: mockProfile, windowUUID: windowUUID)
        let mockTabWebView = MockTabWebView(tab: tab)
        tab.webView = mockTabWebView
        tab.url = URL(string: "internal://local/about/home")!
        mockTabWebView.mockTitle = ""

        let title = tab.getTabTrayTitle()

        XCTAssertEqual(title, .LegacyAppMenu.AppMenuOpenHomePageTitleString)
    }

    func testGetTabTrayTitle_whenDisplayTitleEmpty_andInternalAboutURL_returnsAboutComponent() {
        let tab = Tab(profile: mockProfile, windowUUID: windowUUID)
        let mockTabWebView = MockTabWebView(tab: tab)
        tab.webView = mockTabWebView
        tab.url = URL(string: "file:///about/test")!
        mockTabWebView.mockTitle = ""

        let title = tab.getTabTrayTitle()

        XCTAssertEqual(title, "test")
    }

    func testGetTabTrayTitle_whenDisplayTitleEmpty_andURLIsNil_returnsBlankTabsTitle() {
        let tab = Tab(profile: mockProfile, windowUUID: windowUUID)
        let mockTabWebView = MockTabWebView(tab: tab)
        tab.webView = mockTabWebView
        tab.url = nil
        mockTabWebView.mockTitle = ""

        let title = tab.getTabTrayTitle()

        XCTAssertEqual(title, .TabsTray.TabsSelectorBlankTabsTitle)
    }

    // MARK: - isSameTypeAs
    @MainActor
    func testIsSameTypeAs_trueForTwoPrivateTabs_oneNormal_oneOlder() {
        let lastMonthDate = Date().lastMonth

        let privateTab = Tab(
            profile: mockProfile,
            isPrivate: true,
            windowUUID: windowUUID
        )
        let privateOlderTab = Tab(
            profile: mockProfile,
            isPrivate: true,
            windowUUID: windowUUID,
            tabCreatedTime: lastMonthDate
        )

        // We do not want to differentiate between older and normal for private tabs. They are all grouped together.
        XCTAssertTrue(privateTab.isSameTypeAs(privateOlderTab))
        XCTAssertTrue(privateOlderTab.isSameTypeAs(privateTab))
    }

    @MainActor
    func testIsSameTypeAs_trueForTwoPrivateTabs_bothNormal() {
        let privateTab1 = Tab(
            profile: mockProfile,
            isPrivate: true,
            windowUUID: windowUUID
        )
        let privateTab2 = Tab(
            profile: mockProfile,
            isPrivate: true,
            windowUUID: windowUUID
        )

        XCTAssertTrue(privateTab1.isSameTypeAs(privateTab2))
        XCTAssertTrue(privateTab2.isSameTypeAs(privateTab1))
    }

    @MainActor
    func testIsSameTypeAs_trueForTwoPrivateTabs_bothOlder() {
        let lastMonthDate = Date().lastMonth

        let privateOlderTab1 = Tab(
            profile: mockProfile,
            isPrivate: true,
            windowUUID: windowUUID,
            tabCreatedTime: lastMonthDate
        )
        let privateOlderTab2 = Tab(
            profile: mockProfile,
            isPrivate: true,
            windowUUID: windowUUID,
            tabCreatedTime: lastMonthDate
        )

        XCTAssertTrue(privateOlderTab1.isSameTypeAs(privateOlderTab2))
        XCTAssertTrue(privateOlderTab2.isSameTypeAs(privateOlderTab1))
    }

    @MainActor
    func testIsSameTypeAs_falseForNormalTabAndPrivateTab() {
        let lastMonthDate = Date().lastMonth

        let privateTab = Tab(
            profile: mockProfile,
            isPrivate: true,
            windowUUID: windowUUID
        )
        let normalTab = Tab(
            profile: mockProfile,
            windowUUID: windowUUID
        )
        let normalOlderTab = Tab(
            profile: mockProfile,
            windowUUID: windowUUID,
            tabCreatedTime: lastMonthDate
        )

        // A normal tab and a private tab should never be the same.
        XCTAssertFalse(privateTab.isSameTypeAs(normalTab))
        XCTAssertFalse(privateTab.isSameTypeAs(normalOlderTab))
        XCTAssertFalse(normalTab.isSameTypeAs(privateTab))
        XCTAssertFalse(normalOlderTab.isSameTypeAs(privateTab))
    }

    @MainActor
    func testIsSameTypeAs_trueForNormalTab_andNormalOlderTab() {
        let lastMonthDate = Date().lastMonth

        let normalTab = Tab(
            profile: mockProfile,
            windowUUID: windowUUID
        )
        let normalOlderTab = Tab(
            profile: mockProfile,
            windowUUID: windowUUID,
            tabCreatedTime: lastMonthDate
        )

        // In the app, a normal tab is the same type of tab than a normal older tab.
        XCTAssertTrue(normalTab.isSameTypeAs(normalOlderTab))
        XCTAssertTrue(normalOlderTab.isSameTypeAs(normalTab))
    }

    @MainActor
    func testIsSameTypeAs_trueForTwoNormalTabs_bothNormal() {
        let normalTab1 = Tab(
            profile: mockProfile,
            windowUUID: windowUUID
        )
        let normalTab2 = Tab(
            profile: mockProfile,
            windowUUID: windowUUID
        )

        XCTAssertTrue(normalTab1.isSameTypeAs(normalTab2))
        XCTAssertTrue(normalTab2.isSameTypeAs(normalTab1))
    }

    @MainActor
    func testIsSameTypeAs_trueForTwoNormalTabs_bothOlder() {
        let lastMonthDate = Date().lastMonth

        let normalOlderTab1 = Tab(
            profile: mockProfile,
            windowUUID: windowUUID,
            tabCreatedTime: lastMonthDate
        )
        let normalOlderTab2 = Tab(
            profile: mockProfile,
            windowUUID: windowUUID,
            tabCreatedTime: lastMonthDate
        )

        XCTAssertTrue(normalOlderTab1.isSameTypeAs(normalOlderTab2))
        XCTAssertTrue(normalOlderTab2.isSameTypeAs(normalOlderTab1))
    }

    // MARK: - Document Handling
    @MainActor
    func testEnqueueDocument() {
        let subject = createSubject()
        let document = MockTemporaryDocument(withFileURL: url)

        subject.enqueueDocument(document)

        XCTAssertEqual(document.downloadCalled, 1)
        XCTAssertNotNil(subject.temporaryDocument)
    }

    @MainActor
    func testLoadDocumentRequest() {
        let subject = createSubject()
        let document = MockTemporaryDocument(withFileURL: url, request: URLRequest(url: url))

        subject.enqueueDocument(document)

        XCTAssertFalse(subject.shouldDownloadDocument(URLRequest(url: url)))
        XCTAssertNotNil(subject.temporaryDocument)
    }

    @MainActor
    func testReload_whenDocumentIsDownloading_cancelDownload() {
        let subject = createSubject()
        let document = MockTemporaryDocument(withFileURL: url)

        document.isDownloading = true
        subject.webView = mockTabWebView
        subject.enqueueDocument(document)

        subject.reload()
        subject.webView = nil

        XCTAssertNil(subject.temporaryDocument)
        XCTAssertEqual(mockTabWebView.loadFileURLCalled, 1)
        XCTAssertEqual(mockTabWebView.reloadFromOriginCalled, 1)
    }

    @MainActor
    func testGoBack_whenDocumentIsDownloading_cancelDownload() {
        let subject = createSubject()
        let document = MockTemporaryDocument(withFileURL: url)

        subject.webView = mockTabWebView
        subject.url = url
        document.isDownloading = true
        subject.enqueueDocument(document)

        subject.goBack()
        // remove it so in Tab deinit there is no crash for KVO
        subject.webView = nil

        XCTAssertNil(subject.temporaryDocument)
        XCTAssertEqual(mockTabWebView.loadFileURLCalled, 1)
        XCTAssertEqual(mockTabWebView.reloadFromOriginCalled, 1)
        // it doesn't go back while cancelling a document
        XCTAssertEqual(mockTabWebView.goBackCalled, 0)
    }

    @MainActor
    func testGoForward_whenDocumentIsDownloading_cancelDownload() {
        let subject = createSubject()
        let document = MockTemporaryDocument(withFileURL: url)

        subject.webView = mockTabWebView
        document.isDownloading = true
        subject.enqueueDocument(document)

        subject.goForward()
        // remove it so in Tab deinit there is no crash for KVO
        subject.webView = nil

        XCTAssertNil(subject.temporaryDocument)
        XCTAssertEqual(mockTabWebView.loadFileURLCalled, 1)
        XCTAssertEqual(mockTabWebView.reloadFromOriginCalled, 1)
        // it doesn't go forward while cancelling a document
        XCTAssertEqual(mockTabWebView.goForwardCalled, 0)
    }

    @MainActor
    func testLoadRequest_whenDocumentIsDownloading_cancelDownload() {
        let subject = createSubject()
        let document = MockTemporaryDocument(withFileURL: url)

        subject.webView = mockTabWebView
        document.isDownloading = true
        subject.enqueueDocument(document)

        subject.loadRequest(URLRequest(url: url))
        // remove it so in Tab deinit there is no crash for KVO
        subject.webView = nil

        XCTAssertNil(subject.temporaryDocument)

        XCTAssertEqual(
            mockTabWebView.loadFileURLCalled,
            1,
            "enqueue document should call load file url on webView"
        )
        XCTAssertEqual(
            mockTabWebView.loadCalled,
            1,
            "load request should call load on webView"
        )
        XCTAssertEqual(mockTabWebView.reloadFromOriginCalled, 0)
    }

    @MainActor
    func testLoadRequest_whenFileURLIsFromOldAppContainer_loadsFileFromCurrentContainer() throws {
        let homeDirectory = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
        try XCTSkipUnless(homeDirectory.path.contains("/Containers/Data/Application/"), "Needs an app container")
        let fileURL = homeDirectory.appendingPathComponent("tmp/\(UUID().uuidString).html")
        try Data("<p>Saved page</p>".utf8).write(to: fileURL)
        defer { try? FileManager.default.removeItem(at: fileURL) }
        let oldHomeDirectory = homeDirectory.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
        let bookmarkedURL = oldHomeDirectory.appendingPathComponent("tmp/\(fileURL.lastPathComponent)")
        let subject = Tab(profile: mockProfile, windowUUID: windowUUID, fileManager: FileManager.default)
        trackForMemoryLeaks(subject)
        subject.webView = mockTabWebView

        subject.loadRequest(URLRequest(url: bookmarkedURL))
        // remove it so in Tab deinit there is no crash for KVO
        subject.webView = nil

        XCTAssertEqual(mockTabWebView.loadedURL?.path, fileURL.path)
    }

    @MainActor
    func testLoadRequest_whenFileExists_loadsFileURLUnchanged() {
        let fileURL = URL(fileURLWithPath: "/var/mobile/Containers/Data/Application/OLD-ID/Documents/Downloads/a.html")
        mockFileManager.fileExists = true
        let subject = createSubject()
        subject.webView = mockTabWebView

        subject.loadRequest(URLRequest(url: fileURL))
        // remove it so in Tab deinit there is no crash for KVO
        subject.webView = nil

        XCTAssertEqual(mockTabWebView.loadedURL, fileURL)
    }

    @MainActor
    func testLoadRequest_whenFileIsMissingFromBothContainers_loadsFileURLUnchanged() {
        let fileURL = URL(fileURLWithPath: "/var/mobile/Containers/Data/Application/OLD-ID/Documents/Downloads/a.html")
        mockFileManager.fileExists = false
        let subject = createSubject()
        subject.webView = mockTabWebView

        subject.loadRequest(URLRequest(url: fileURL))
        // remove it so in Tab deinit there is no crash for KVO
        subject.webView = nil

        XCTAssertEqual(mockTabWebView.loadedURL, fileURL)
    }

    @MainActor
    func testStop_whenDocumentIsDownloading_cancelDownload() {
        let subject = createSubject()
        let document = MockTemporaryDocument(withFileURL: url)

        subject.webView = mockTabWebView
        document.isDownloading = true

        subject.enqueueDocument(document)
        subject.stop()
        subject.webView = nil

        XCTAssertEqual(mockTabWebView.loadFileURLCalled, 1)
        XCTAssertEqual(mockTabWebView.stopLoadingCalled, 1)
        XCTAssertEqual(mockTabWebView.reloadFromOriginCalled, 1)
    }

    @MainActor
    func testSetURL_showsOnlineURLForLocalDocument() {
        let subject = createSubject()
        let request = URLRequest(url: URL(string: "https://www.example.com")!)
        let localURL = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("test.pdf")
        let document = MockTemporaryDocument(withFileURL: localURL, request: request)

        subject.enqueueDocument(document)

        subject.url = localURL

        XCTAssertEqual(subject.url, request.url)
    }

    @MainActor
    func testPauseDocumentDownload() {
        let subject = createSubject()
        let document = MockTemporaryDocument()

        subject.enqueueDocument(document)
        subject.pauseDocumentDownload()

        XCTAssertEqual(document.pauseDownloadCalled, 1)
    }

    @MainActor
    func testResumeDocumentDownload() {
        let subject = createSubject()
        let document = MockTemporaryDocument()

        subject.enqueueDocument(document)
        subject.resumeDocumentDownload()

        XCTAssertEqual(document.resumeDownloadCalled, 1)
    }

    @MainActor
    func testCancelDocumentDownload() {
        let subject = createSubject()
        let document = MockTemporaryDocument()

        subject.enqueueDocument(document)
        subject.cancelDocumentDownload()

        XCTAssertEqual(document.cancelDownloadCalled, 1)
    }

    @MainActor
    func testShouldDownloadDocument_whenDocumentInSession_addsTemporaryDocument() {
        let subject = createSubject()

        let localPDFUrl = URL(string: "file://test.pdf")!
        let onlinePDFUrl = URL(string: "https://example.com/test.pdf")!

        mockFileManager.fileExists = false
        subject.restoreTemporaryDocumentSession([localPDFUrl: onlinePDFUrl])

        let result = subject.shouldDownloadDocument(URLRequest(url: localPDFUrl))

        XCTAssertNotNil(subject.temporaryDocument)
        XCTAssertTrue(result, "result should be the opposite fileManager.fileExists")
    }

    @MainActor
    func testShouldDownloadDocument_whenDocumentNotInSession_returnsTrueForNilTemporaryDocument() {
        let subject = createSubject()

        let localPDFUrl = URL(string: "file://test.pdf")!

        let result = subject.shouldDownloadDocument(URLRequest(url: localPDFUrl))

        XCTAssertNil(subject.temporaryDocument)
        XCTAssertTrue(result)
    }

    @MainActor
    func testShouldDownloadDocument_whenDocumentNotInSession_forwardRequestToTemporaryDocument() {
        let subject = createSubject()
        let document = MockTemporaryDocument()
        subject.temporaryDocument = document

        let localPDFUrl = URL(string: "file://test.pdf")!

        _ = subject.shouldDownloadDocument(URLRequest(url: localPDFUrl))

        XCTAssertEqual(document.canDownloadCalled, 1)
    }

    @MainActor
    func testTaClose_removesAllDocumentInSession() async {
        let subject: Tab? = createSubject()
        let session = [
            URL(string: "file://local.pdf")!: URL(string: "https://www.example.com")!,
            URL(string: "file://local2.pdf")!: URL(string: "https://www.example2.com")!,
            URL(string: "file://local3.pdf")!: URL(string: "https://www.example3.com")!
        ]

        subject?.restoreTemporaryDocumentSession(session)
        await subject?.close()

        XCTAssertEqual(mockFileManager.removeItemAtURLCalled, session.count)
    }

    // MARK: - HTTPS Navigation Policy
    @MainActor
    func testCreateWebview_whenHTTPSUpgradeEnabled_setsUpgradePolicy() async throws {
        guard #available(iOS 18.2, *) else {
            throw XCTSkip("preferredHTTPSNavigationPolicy requires iOS 18.2+")
        }

        setHTTPSUpgradeFeature(isEnabled: true)

        let subject = createSubject()
        subject.createWebview(configuration: WKWebViewConfiguration())

        let policy = subject.webView?.configuration
            .defaultWebpagePreferences?
            .preferredHTTPSNavigationPolicy
        XCTAssertEqual(policy, .automaticFallbackToHTTP)
        await subject.close()
    }

    @MainActor
    func testCreateWebview_whenHTTPSUpgradeDisabled_doesNotSetUpgradePolicy() async throws {
        guard #available(iOS 18.2, *) else {
            throw XCTSkip("preferredHTTPSNavigationPolicy requires iOS 18.2+")
        }
        setHTTPSUpgradeFeature(isEnabled: false)
        let subject = createSubject()
        subject.createWebview(configuration: WKWebViewConfiguration())

        let policy = subject.webView?.configuration
            .defaultWebpagePreferences?
            .preferredHTTPSNavigationPolicy
        XCTAssertNotEqual(policy, .automaticFallbackToHTTP)
        await subject.close()
    }

    // MARK: - Page Zoom
    @MainActor
    func testCreateWebview_appliesExistingPageZoom() async {
        let subject = createSubject()
        subject.pageZoom = 1.5

        subject.createWebview(configuration: WKWebViewConfiguration())

        XCTAssertEqual(subject.webView?.value(forKey: "viewScale") as? CGFloat, 1.5)
        await subject.close()
    }

    @MainActor
    func testCreateWebview_afterOffload_keepsPageZoom() async {
        let subject = createSubject()
        subject.createWebview(configuration: WKWebViewConfiguration())
        subject.pageZoom = 1.25
        XCTAssertEqual(subject.webView?.value(forKey: "viewScale") as? CGFloat, 1.25)

        await subject.offloadWebView()
        XCTAssertNil(subject.webView)

        subject.createWebview(configuration: WKWebViewConfiguration())

        XCTAssertEqual(subject.webView?.value(forKey: "viewScale") as? CGFloat, 1.25)
        await subject.close()
    }

    // MARK: - loadBlankPage
    @MainActor
    func testLoadBlankPage_whenWebViewIsNil_doesNotCrash() async {
        let subject = createSubject()

        await subject.loadBlankPage()

        XCTAssertNil(subject.webView)
    }

    @MainActor
    func testLoadBlankPage_loadsAboutBlank() async {
        let subject = createSubject()
        subject.webView = mockTabWebView

        await subject.loadBlankPage()
        subject.webView = nil

        XCTAssertEqual(mockTabWebView.loadCalled, 1)
        XCTAssertEqual(mockTabWebView.loadedRequest?.url, URL(string: "about:blank"))
    }

    @MainActor
    func testLoadBlankPage_installsBlankPageDelegateDuringLoad() async {
        let subject = createSubject()
        let previousDelegate = MockNavigationDelegate()
        mockTabWebView.navigationDelegate = previousDelegate
        subject.webView = mockTabWebView

        await subject.loadBlankPage()
        subject.webView = nil

        XCTAssertTrue(mockTabWebView.navigationDelegateAtLoad is BlankPageNavigationDelegate)
    }

    @MainActor
    func testLoadBlankPage_restoresPreviousDelegate() async {
        let subject = createSubject()
        let previousDelegate = MockNavigationDelegate()
        mockTabWebView.navigationDelegate = previousDelegate
        subject.webView = mockTabWebView

        await subject.loadBlankPage()
        subject.webView = nil

        XCTAssertTrue(mockTabWebView.navigationDelegate === previousDelegate)
    }

    @MainActor
    func testLoadBlankPage_waitsForNavigationToFinish() async throws {
        let subject = createSubject()
        let previousDelegate = MockNavigationDelegate()
        let navigationSourceWebView = WKWebView(frame: .zero)
        let navigation = try XCTUnwrap(navigationSourceWebView.loadHTMLString("", baseURL: nil))
        mockTabWebView.navigationDelegate = previousDelegate
        mockTabWebView.mockNavigation = navigation
        let loadCalledExpectation = XCTestExpectation(description: "wait for load to be called")
        mockTabWebView.loadCalledExpectation = loadCalledExpectation
        subject.webView = mockTabWebView
        var didFinishLoading = false

        let task = Task {
            await subject.loadBlankPage()
            didFinishLoading = true
        }

        await fulfillment(of: [loadCalledExpectation])
        XCTAssertFalse(didFinishLoading)
        XCTAssertFalse(mockTabWebView.navigationDelegate === previousDelegate)

        let blankPageDelegate = try XCTUnwrap(mockTabWebView.navigationDelegate as? BlankPageNavigationDelegate)
        blankPageDelegate.webView(mockTabWebView, didFinish: navigation)
        await task.value
        subject.webView = nil

        XCTAssertTrue(didFinishLoading)
        XCTAssertTrue(mockTabWebView.navigationDelegate === previousDelegate)
    }

    @MainActor
    func testLoadBlankPage_whenURLChangesDuringLoad_restoresPreviousURL() async throws {
        let subject = createSubject()
        let homeURL = try XCTUnwrap(URL(string: "internal://local/about/home"))
        let navigationSourceWebView = WKWebView(frame: .zero)
        let navigation = try XCTUnwrap(navigationSourceWebView.loadHTMLString("", baseURL: nil))
        mockTabWebView.mockNavigation = navigation
        let loadCalledExpectation = XCTestExpectation(description: "wait for load to be called")
        mockTabWebView.loadCalledExpectation = loadCalledExpectation
        subject.webView = mockTabWebView
        subject.url = homeURL

        let task = Task {
            await subject.loadBlankPage()
        }

        await fulfillment(of: [loadCalledExpectation])
        // Simulates the BVC URL KVO overwriting the tab URL
        subject.url = URL(string: "about:blank")

        let blankPageDelegate = try XCTUnwrap(mockTabWebView.navigationDelegate as? BlankPageNavigationDelegate)
        blankPageDelegate.webView(mockTabWebView, didFinish: navigation)
        await task.value
        subject.webView = nil

        XCTAssertEqual(subject.url, homeURL)
    }

    // MARK: - Helpers
    @MainActor
    private func createSubject() -> Tab {
        let subject = Tab(
            profile: mockProfile,
            windowUUID: windowUUID,
            fileManager: mockFileManager,
            dispatchQueue: mockDispatchQueue
        )
        trackForMemoryLeaks(subject)
        return subject
    }

    private func setHTTPSUpgradeFeature(isEnabled: Bool = true) {
        FxNimbus.shared.features.httpsUpgradeFeature.with { _ in
            return HttpsUpgradeFeature(enabled: isEnabled)
        }
    }
}

// MARK: - MockLegacyTabDelegate
class MockLegacyTabDelegate: LegacyTabDelegate {
    func tab(_ tab: Tab, didAddLoginAlert alert: SaveLoginAlert) {}

    func tab(_ tab: Tab, didRemoveLoginAlert alert: SaveLoginAlert) {}

    func tab(_ tab: Tab, didSelectFindInPageForSelection selection: String) {}

    func tab(_ tab: Tab, didSelectSearchWithFirefoxForSelection selection: String) {}

    func tab(_ tab: Tab, didCreateWebView webView: WKWebView) {}

    func tab(_ tab: Tab, willDeleteWebView webView: WKWebView) {}
}
