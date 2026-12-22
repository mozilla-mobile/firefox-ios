// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Shared
import Storage
import UIKit
import XCTest
import Common

@testable import Client

@MainActor
final class TopSitesManagerTests: XCTestCase {
    private var profile: MockProfile!
    private var mockNotificationCenter: MockNotificationCenter!
    override func setUp() async throws {
        try await super.setUp()
        profile = makeProfile()
        mockNotificationCenter = MockNotificationCenter()
        DependencyHelperMock().bootstrapDependencies(injectedProfile: profile)
    }

    override func tearDown() async throws {
        DependencyHelperMock().reset()
        profile = nil
        mockNotificationCenter = nil
        try await super.tearDown()
    }

    // MARK: Google Top Site
    func test_recalculateTopSites_shouldShowGoogle_returnGoogleTopSite() throws {
        let subject = try createSubject(googleTopSiteManager: MockGoogleTopSiteManager())
        let topSites = subject.recalculateTopSites(otherSites: [], sponsoredSites: [])

        XCTAssertEqual(topSites.count, 1)
        XCTAssertEqual(topSites.first?.isPinned, true)
        XCTAssertEqual(topSites.first?.isGoogleURL, true)
        XCTAssertEqual(topSites.first?.title, "Google Test")
    }

    func test_recalculateTopSites_noGoogleSiteData_returnNoGoogleTopSite() throws {
        let subject = try createSubject()
        let topSites = subject.recalculateTopSites(otherSites: [], sponsoredSites: [])

        XCTAssertEqual(topSites.count, 0)
        XCTAssertNil(topSites.first)
    }

    func test_recalculateTopSites_withOtherSitesAndShouldShowGoogle_returnGoogleTopSite() throws {
        let subject = try createSubject(googleTopSiteManager: MockGoogleTopSiteManager())
        let topSites = subject.recalculateTopSites(
            otherSites: createOtherSites(),
            sponsoredSites: createSponsoredSites()
        )

        XCTAssertEqual(topSites.count, 10)
        XCTAssertEqual(topSites.first?.isPinned, true)
        XCTAssertEqual(topSites.first?.isGoogleURL, true)
        XCTAssertEqual(topSites.first?.title, "Google Test")
    }

     func test_recalculateTopSites_withOtherSitesAndNoGoogleSite_returnNoGoogleTopSite() throws {
         let subject = try createSubject()
         let topSites = subject.recalculateTopSites(
            otherSites: createOtherSites(),
            sponsoredSites: createSponsoredSites()
         )

         XCTAssertEqual(topSites.count, 10)
         XCTAssertEqual(topSites.first?.isPinned, false)
         XCTAssertEqual(topSites.first?.isGoogleURL, false)
         XCTAssertEqual(topSites.first?.isSponsored, true)
         XCTAssertEqual(topSites.first?.title, "Sponsored Tile 0")
     }

    // MARK: Sponsored Top Site

    func test_fetchSponsoredSites_forUnifiedAds_withSuccessData_returnSponsoredSites() async throws {
        let subject = try createSubject(
            unifiedAdsProvider: MockUnifiedAdsProvider(
                result: .success(MockSponsoredTileData.defaultSuccessData)
            )
        )

        let topSites = await subject.fetchSponsoredSites()
        XCTAssertEqual(topSites.count, 3)
        let expectedTitles = ["Firefox Sponsored Tile", "Mozilla Sponsored Tile", "Focus Sponsored Tile"]
        XCTAssertEqual(topSites.compactMap { $0.title }, expectedTitles)
    }

    func test_fetchSponsoredSites_forUnifiedAds_withEmptySuccess_returnSponsoredSites() async throws {
        let subject = try createSubject(
            unifiedAdsProvider: MockUnifiedAdsProvider(
                result: .success(MockSponsoredTileData.emptySuccessData)
            )
        )

        let topSites = await subject.fetchSponsoredSites()
        XCTAssertEqual(topSites.count, 0)
    }

    func test_fetchSponsoredSites_forUnifiedAds_withFailure_returnNoSponsoredSites() async throws {
        let subject = try createSubject(
            unifiedAdsProvider: MockUnifiedAdsProvider(
                result: .failure(MockSponsoredTileData.MockError.testError)
            )
        )

        let topSites = await subject.fetchSponsoredSites()
        XCTAssertEqual(topSites.count, 0)
    }

    func test_fetchSponsoredSites_forUnifiedAds_whenProviderDoesNotComplete_returnNoSponsoredSites() async throws {
        let subject = try createSubject(
            unifiedAdsProvider: MockUnifiedAdsProvider(result: nil),
            sponsoredTilesFetchTimeoutNanoseconds: 1_000_000
        )

        let topSites = await subject.fetchSponsoredSites()
        XCTAssertEqual(topSites.count, 0)
    }

    func test_recalculateTopSites_shouldShowSponsoredSites_returnOnlyMaxSponsoredSites() throws {
        // Max tiles is currently at 2, so it should add 2 tiles only.
        let subject = try createSubject()
        let topSites = subject.recalculateTopSites(
            otherSites: createOtherSites(),
            sponsoredSites: createSponsoredSites()
        )

        XCTAssertEqual(topSites.count, 10)
        let expectedSponsoredSites = [true, true, false, false, false, false, false, false, false, false]
        let expectedTitles = [
            "Sponsored Tile 0",
            "Sponsored Tile 1",
            "Other Sites: Title 0",
            "Other Sites: Title 1",
            "Other Sites: Title 2",
            "Other Sites: Title 3",
            "Other Sites: Title 4",
            "Other Sites: Title 5",
            "Other Sites: Title 6",
            "Other Sites: Title 7"
        ]
        XCTAssertEqual(topSites.compactMap { $0.isSponsored }, expectedSponsoredSites)
        XCTAssertEqual(topSites.compactMap { $0.title }, expectedTitles)
    }

    func test_recalculateTopSites_shouldNotShowSponsoredSites_returnNoSponsoredSites() throws {
        profile?.prefs.setBool(false, forKey: PrefsKeys.FeatureFlags.SponsoredShortcuts)

        let subject = try createSubject()

        let topSites = subject.recalculateTopSites(
            otherSites: [],
            sponsoredSites: createSponsoredSites()
        )

        XCTAssertEqual(topSites.count, 0)
    }

    // MARK: History-based Top Site (otherSites)
    func test_getOtherSites_withHistoryBasedTiles_returnExpectedTopSites() async throws {
        let subject = try createSubject(
            topSiteHistoryManager: MockTopSiteHistoryManager(sites: MockTopSiteHistoryManager.defaultSuccessData)
        )

        let topSites = await subject.getOtherSites()
        XCTAssertEqual(topSites.count, 3)
        let expectedTitles = ["Pinned Site Test", "Pinned Site 2 Test", "History-Based Tile Test"]
        XCTAssertEqual(topSites.compactMap { $0.title }, expectedTitles)
        XCTAssertEqual(topSites.compactMap { $0.site.url }, ["www.mozilla.com", "www.firefox.com", "www.example.com"])
    }

    func test_getOtherSites_withEmptyHistoryBasedTiles_returnNoTopSites() async throws {
        let subject = try createSubject()

        let topSites = await subject.getOtherSites()
        XCTAssertEqual(topSites.count, 0)
    }

    func test_getOtherSites_withNilHistoryBasedTiles_returnNoTopSites() async throws {
        let subject = try createSubject(
            topSiteHistoryManager: MockTopSiteHistoryManager(sites: nil)
        )

        let topSites = await subject.getOtherSites()
        XCTAssertEqual(topSites.count, 0)
    }

    // MARK: Tiles space calculation
    func test_recalculateTopSites_maxCountZero_returnNoSites() throws {
        let subject = try createSubject(
            googleTopSiteManager: MockGoogleTopSiteManager(),
            maxCount: 0
        )

        let topSites = subject.recalculateTopSites(
            otherSites: createOtherSites(),
            sponsoredSites: createSponsoredSites()
        )
        XCTAssertEqual(topSites.count, 0)
    }

    func test_recalculateTopSites_noAvailableSpace_returnOnlyPinnedSites() throws {
        let subject = try createSubject(googleTopSiteManager: MockGoogleTopSiteManager(), maxCount: 2)

        let topSites = subject.recalculateTopSites(
            otherSites: MockTopSiteHistoryManager.defaultSuccessData.compactMap { TopSiteConfiguration(site: $0) },
            sponsoredSites: createSponsoredSites()
        )
        XCTAssertEqual(topSites.count, 2)
        XCTAssertTrue(topSites[0].isPinned)
        XCTAssertTrue(topSites[1].isPinned)
        XCTAssertEqual(topSites.compactMap { $0.title }, ["Pinned Site Test", "Pinned Site 2 Test"])
        XCTAssertEqual(topSites.compactMap { $0.site.url }, ["www.mozilla.com", "www.firefox.com"])
    }

    func test_recalculateTopSites_duplicatePinnedTile_doesNotShowDuplicateSponsoredSite() throws {
        let subject = try createSubject()

        let topSites = subject.recalculateTopSites(
            otherSites: MockTopSiteHistoryManager.duplicateTile.compactMap { TopSiteConfiguration(site: $0) },
            sponsoredSites: MockSponsoredTileData.defaultSuccessData
        )

        XCTAssertEqual(topSites.count, 2)
        XCTAssertTrue(topSites[0].isSponsored)
        XCTAssertTrue(topSites[1].isPinned)
        XCTAssertEqual(topSites.compactMap { $0.title }, ["Mozilla Sponsored Tile", "Firefox Sponsored Tile"])
        XCTAssertEqual(topSites.compactMap { $0.site.url }, ["https://mozilla.com", "https://firefox.com"])
    }

    func test_recalculateTopSites_andNoPinnedSites_returnGoogleAndSponsoredSites() throws {
        let subject = try createSubject(googleTopSiteManager: MockGoogleTopSiteManager(), maxCount: 2)
        let topSites = subject.recalculateTopSites(
            otherSites: MockTopSiteHistoryManager.noPinnedData.compactMap { TopSiteConfiguration(site: $0) },
            sponsoredSites: MockSponsoredTileData.defaultSuccessData
        )

        XCTAssertEqual(topSites.count, 2)
        XCTAssertTrue(topSites[0].isGoogleURL)
        XCTAssertTrue(topSites[1].isSponsored)
        XCTAssertEqual(topSites.compactMap { $0.title }, ["Google Test", "Firefox Sponsored Tile"])
        XCTAssertEqual(topSites.compactMap { $0.site.url }, ["https://www.google.com/webhp?client=firefox-b-1-m&channel=ts", "https://firefox.com"])
    }

    func test_recalculateTopSites_availableSpace_returnSitesInOrder() throws {
        let subject = try createSubject(googleTopSiteManager: MockGoogleTopSiteManager())

        let topSites = subject.recalculateTopSites(
            otherSites: MockTopSiteHistoryManager.defaultSuccessData.compactMap { TopSiteConfiguration(site: $0) },
            sponsoredSites: MockSponsoredTileData.defaultSuccessData
        )
        XCTAssertEqual(topSites.count, 6)
        let expectedTitles = [
            "Google Test",
            "Firefox Sponsored Tile",
            "Mozilla Sponsored Tile",
            "Pinned Site Test",
            "Pinned Site 2 Test",
            "History-Based Tile Test"
        ]
        XCTAssertEqual(topSites.compactMap { $0.title }, expectedTitles)
        let expectedURLs = [
            "https://www.google.com/webhp?client=firefox-b-1-m&channel=ts",
            "https://firefox.com",
            "https://mozilla.com",
            "www.mozilla.com",
            "www.firefox.com",
            "www.example.com"
        ]
        XCTAssertEqual(topSites.compactMap { $0.site.url }, expectedURLs)
    }

    func test_recalculateTopSites_matchingSponsoredAndHistoryBasedTiles_removeDuplicates() throws {
        let subject = try createSubject()

        let topSites = subject.recalculateTopSites(
            otherSites: MockTopSiteHistoryManager.noPinnedData.compactMap { TopSiteConfiguration(site: $0) },
            sponsoredSites: MockSponsoredTileData.defaultSuccessData
        )
        XCTAssertEqual(topSites.count, 3)
        let expectedTitles = [
            "Firefox Sponsored Tile",
            "Mozilla Sponsored Tile",
            "History-Based Tile 2 Test"
        ]
        XCTAssertEqual(topSites.compactMap { $0.title }, expectedTitles)
        let expectedURLs = [
            "https://firefox.com",
            "https://mozilla.com",
            "www.example.com"
        ]
        XCTAssertEqual(topSites.compactMap { $0.site.url }, expectedURLs)
    }

    // MARK: - Search engine
    func test_searchEngine_sponsoredSite_getsRemoved() throws {
        let searchEngine = OpenSearchEngine(engineID: "Firefox",
                                            shortName: "Firefox",
                                            telemetrySuffix: nil,
                                            image: UIImage(),
                                            searchTemplate: "https://firefox.com/find?q={searchTerm}",
                                            suggestTemplate: nil,
                                            isCustomEngine: false)
        let subject = try createSubject(
            googleTopSiteManager: MockGoogleTopSiteManager(),
            searchEngineManager: MockSearchEnginesManager(searchEngines: [searchEngine])
        )

        let topSites = subject.recalculateTopSites(
            otherSites: [],
            sponsoredSites: MockSponsoredTileData.defaultSuccessData
        )

        XCTAssertEqual(topSites.compactMap { $0.title }, ["Google Test", "Mozilla Sponsored Tile"])
        XCTAssertEqual(topSites.compactMap { $0.site.url }, ["https://www.google.com/webhp?client=firefox-b-1-m&channel=ts", "https://mozilla.com"])
    }

    // MARK: Context menu actions
    func test_unpinTopSite_callsProperMethods() async throws {
        let mockGoogleTopSiteManager = MockGoogleTopSiteManager()
        let mockTopSiteHistoryManager = MockTopSiteHistoryManager()
        let subject = try createSubject(
            googleTopSiteManager: mockGoogleTopSiteManager,
            topSiteHistoryManager: mockTopSiteHistoryManager
        )
        let site = Site.createBasicSite(url: "www.example.com", title: "Example Pinned Site")
        let unpinnedSiteExpectation = XCTestExpectation(
            description: "Remove top sites method is called from top site manager"
        )

        mockTopSiteHistoryManager.removePinnedSiteCalled = {
            unpinnedSiteExpectation.fulfill()
        }
        await subject.unpinTopSite(site)

        XCTAssertEqual(mockGoogleTopSiteManager.removeGoogleTopSiteCalledCount, 1)
        await fulfillment(of: [unpinnedSiteExpectation], timeout: 1)
    }

    func test_removeTopSite_callsProperMethods() async throws {
        let mockGoogleTopSiteManager = MockGoogleTopSiteManager()
        let mockTopSiteHistoryManager = MockTopSiteHistoryManager()
        let subject = try createSubject(
            googleTopSiteManager: mockGoogleTopSiteManager,
            topSiteHistoryManager: mockTopSiteHistoryManager
        )
        let site = Site.createBasicSite(url: "www.example.com", title: "Example Pinned Site")
        let removePinnedSiteExpectation = XCTestExpectation(
            description: "Remove top sites method is called from top site manager"
        )

        let postCalledExpectation = XCTestExpectation(
            description: "Notification post method is called from top site manager"
        )

        mockTopSiteHistoryManager.removePinnedSiteCalled = {
            removePinnedSiteExpectation.fulfill()
        }

        mockNotificationCenter.postCalled = { name in
            guard name == .TopSitesUpdated else { return }
            postCalledExpectation.fulfill()
        }

        await subject.removeTopSite(site)

        XCTAssertEqual(mockGoogleTopSiteManager.removeGoogleTopSiteCalledCount, 1)
        XCTAssertEqual(mockTopSiteHistoryManager.removeDefaultTopSitesTileCalledCount, 1)
        await fulfillment(of: [removePinnedSiteExpectation, postCalledExpectation], timeout: 1)
    }

    func test_pinTopSite_callsProperMethods() throws {
        let mockPinnedSites = MockablePinnedSites()
        let profile = makeProfile(injectedPinnedSites: mockPinnedSites)
        let mockTopSiteHistoryManager = MockTopSiteHistoryManager()
        let subject = try createSubject(
            injectedProfile: profile,
            topSiteHistoryManager: mockTopSiteHistoryManager
        )
        let site = Site.createBasicSite(url: "www.example.com", title: "Example Pinned Site")

        subject.pinTopSite(site)

        XCTAssertEqual(mockPinnedSites.addPinnedTopSiteCalledCount, 1)
    }

    func test_sponsoredShortcutsFlagEnabled_withoutUserPref_returnsSponsoredSites() throws {
        let subject = try createSubject()

        let topSites = subject.recalculateTopSites(
            otherSites: [],
            sponsoredSites: createSponsoredSites()
        )

        XCTAssertEqual(topSites.count, 2)
    }

    func test_sponsoredShortcutsFlagEnabled_withUserPref_returnsNoSponsoredSites() throws {
        profile?.prefs.setBool(false, forKey: PrefsKeys.FeatureFlags.SponsoredShortcuts)

        let subject = try createSubject()

        let topSites = subject.recalculateTopSites(
            otherSites: [],
            sponsoredSites: createSponsoredSites()
        )

        XCTAssertEqual(topSites.count, 0)
    }

    private func createSubject(
        injectedProfile: Profile? = nil,
        googleTopSiteManager: GoogleTopSiteManagerProvider = MockGoogleTopSiteManager(mockSiteData: nil),
        unifiedAdsProvider: UnifiedAdsProviderInterface = MockUnifiedAdsProvider(
            result: .success(MockSponsoredTileData.defaultSuccessData)
        ),
        topSiteHistoryManager: TopSiteHistoryManagerProvider = MockTopSiteHistoryManager(sites: []),
        searchEngineManager: SearchEnginesManagerProvider = MockSearchEnginesManager(),
        maxCount: Int = 10,
        sponsoredTilesFetchTimeoutNanoseconds: UInt64 = 3_000_000_000,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> TopSitesManager {
        let mockProfile = try XCTUnwrap(injectedProfile ?? profile)
        let mockNotificationCenter = try XCTUnwrap(mockNotificationCenter)
        let subject = TopSitesManager(
            profile: mockProfile,
            unifiedAdsProvider: unifiedAdsProvider,
            googleTopSiteManager: googleTopSiteManager,
            topSiteHistoryManager: topSiteHistoryManager,
            searchEnginesManager: searchEngineManager,
            notification: mockNotificationCenter,
            maxTopSites: maxCount,
            sponsoredTilesFetchTimeoutNanoseconds: sponsoredTilesFetchTimeoutNanoseconds
        )
        trackForMemoryLeaks(subject, file: file, line: line)
        return subject
    }

    private func createOtherSites(count: Int = 10) -> [TopSiteConfiguration] {
        var sites = [TopSiteConfiguration]()
        (0..<count).forEach {
            let site = Site.createBasicSite(url: "www.url\($0).com",
                                            title: "Other Sites: Title \($0)")
            sites.append(TopSiteConfiguration(site: site))
        }
        return sites
    }

    private func createSponsoredSites(count: Int = 10) -> [Site] {
        var sponsoredSites = [Site]()
        (0..<count).forEach {
            sponsoredSites.append(
                MockSponsoredTileData.makeSponsoredSite(
                    url: "www.url\($0).com",
                    title: "Sponsored Tile \($0)",
                    clickURL: "www.url\($0).com/click",
                    impressionURL: "www.url\($0).com",
                    imageURL: "www.url\($0).com/image1.jpg"
                )
            )
        }
        return sponsoredSites
    }
}

// MARK: - search-config-v3 Google top site

extension TopSitesManagerTests {
    func test_recalculateTopSites_withV3GoogleEngine_usesTopSitePartnerCode() throws {
        let engines = MockSearchEnginesManager(searchEngines: [try makeGoogleEngine(partners: [
            "default": SearchEnginePartner(code: "ios-firefox-o-re", telemetrySuffix: "ios-main"),
            "topsite": SearchEnginePartner(code: "ios-firefox-b-re", telemetrySuffix: "ios-topsite")
        ])])
        let subject = try createSubject(googleTopSiteManager: MockGoogleTopSiteManager(), searchEngineManager: engines)

        let topSites = subject.recalculateTopSites(otherSites: [], sponsoredSites: [])

        XCTAssertEqual(topSites.first?.site.url, "https://www.google.com/webhp?client=ios-firefox-b-re&channel=ts")
        XCTAssertEqual(topSites.first?.isGoogleURL, true)
        XCTAssertEqual(topSites.first?.isGooglePinnedTile, true)
    }

    func test_recalculateTopSites_withV2GoogleEngine_usesExistingGoogleTopSite() throws {
        let engines = MockSearchEnginesManager(searchEngines: [try makeGoogleEngine(partners: nil)])
        let subject = try createSubject(googleTopSiteManager: MockGoogleTopSiteManager(), searchEngineManager: engines)

        let topSites = subject.recalculateTopSites(otherSites: [], sponsoredSites: [])

        XCTAssertEqual(topSites.first?.site.url, GoogleTopSiteManager.Constants.usUrl)
    }

    func test_searchConfigV3URL_withoutPartnerCode_omitsClient() {
        XCTAssertEqual(GoogleTopSiteManager.searchConfigV3URL(partnerCode: nil),
                       "https://www.google.com/webhp?channel=ts")
        XCTAssertEqual(GoogleTopSiteManager.searchConfigV3URL(partnerCode: ""),
                       "https://www.google.com/webhp?channel=ts")
    }

    func test_googleTopSiteV2URLs_areUnchanged_andUseSearchPartnerCodes() {
        XCTAssertEqual(GoogleTopSiteManager.Constants.usUrl,
                       "https://www.google.com/webhp?client=firefox-b-1-m&channel=ts")
        XCTAssertEqual(GoogleTopSiteManager.Constants.rowUrl,
                       "https://www.google.com/webhp?client=firefox-b-m&channel=ts")

        let usClient = URLComponents(string: GoogleTopSiteManager.Constants.usUrl)?
            .queryItems?.first { $0.name == "client" }?.value
        let rowClient = URLComponents(string: GoogleTopSiteManager.Constants.rowUrl)?
            .queryItems?.first { $0.name == "client" }?.value
        XCTAssertEqual(usClient, SearchPartner.getCode(searchEngine: .google, region: "US"))
        XCTAssertEqual(rowClient, SearchPartner.getCode(searchEngine: .google, region: "ROW"))
    }

    func test_isGoogleTopSiteURL() {
        XCTAssertTrue(GoogleTopSiteManager.isGoogleTopSiteURL(GoogleTopSiteManager.Constants.usUrl))
        XCTAssertTrue(GoogleTopSiteManager.isGoogleTopSiteURL(GoogleTopSiteManager.Constants.rowUrl))
        XCTAssertTrue(GoogleTopSiteManager.isGoogleTopSiteURL("https://www.google.com/webhp?client=ios-firefox-b-re&channel=ts"))
        XCTAssertTrue(GoogleTopSiteManager.isGoogleTopSiteURL("https://www.google.com/webhp?channel=ts"))
        XCTAssertFalse(GoogleTopSiteManager.isGoogleTopSiteURL("https://www.google.com/webhp?client=firefox-b-m"))
        XCTAssertFalse(GoogleTopSiteManager.isGoogleTopSiteURL("https://www.google.com/search?channel=ts"))
        XCTAssertFalse(GoogleTopSiteManager.isGoogleTopSiteURL("https://example.com/webhp?channel=ts"))
    }

    private func makeGoogleEngine(partners: [String: SearchEnginePartner]?) throws -> OpenSearchEngine {
        let image = try XCTUnwrap(UIImage(named: "wikipedia", in: Bundle(for: TopSitesManagerTests.self), with: nil))
        return OpenSearchEngine(engineID: "google",
                                shortName: "Google",
                                telemetrySuffix: nil,
                                image: image,
                                searchTemplate: "https://www.google.com/search?client={partnerCode}&q={searchTerms}",
                                suggestTemplate: nil,
                                isCustomEngine: false,
                                partners: partners)
    }
}
