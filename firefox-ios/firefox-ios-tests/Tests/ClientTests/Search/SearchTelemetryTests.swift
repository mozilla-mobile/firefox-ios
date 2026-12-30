// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Glean
import Storage
import TestKit
import UIKit
import XCTest
@testable import Client

final class SearchTelemetryTests: XCTestCase {
    var mockGleanWrapper: MockGleanWrapper!

    override func setUp() {
        super.setUp()
        mockGleanWrapper = MockGleanWrapper()
    }

    override func tearDown() {
        mockGleanWrapper = nil
        super.tearDown()
    }

    func test_recordEvent_whenTrendingSearchSectionShown_thenProperEventCalled() throws {
        let subject = createSubject()
        let event = GleanMetrics.SearchTrendingSearches.suggestionsShown
        typealias EventExtrasType = GleanMetrics.SearchTrendingSearches.SuggestionsShownExtra

        subject.trendingSearchesShown(count: 3)

        let savedExtras = try XCTUnwrap(mockGleanWrapper.savedExtras.first as? EventExtrasType)
        let savedMetric = try XCTUnwrap(mockGleanWrapper.savedEvents.first as? EventMetricType<EventExtrasType>)

        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 1)
        XCTAssertEqual(savedExtras.count, 3)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
    }

    func test_recordEvent_whenTrendingSearchTapped_thenProperEventCalled() throws {
        let subject = createSubject()
        let event = GleanMetrics.SearchTrendingSearches.suggestionTapped
        typealias EventExtrasType = GleanMetrics.SearchTrendingSearches.SuggestionTappedExtra

        subject.trendingSearchesTapped(at: 0)

        let savedExtras = try XCTUnwrap(mockGleanWrapper.savedExtras.first as? EventExtrasType)
        let savedMetric = try XCTUnwrap(mockGleanWrapper.savedEvents.first as? EventMetricType<EventExtrasType>)

        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 1)
        XCTAssertEqual(savedExtras.position, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
    }

    func test_recordEvent_whenRecentSearchSectionShown_thenProperEventCalled() throws {
        let subject = createSubject()
        let event = GleanMetrics.SearchRecentSearches.suggestionsShown
        typealias EventExtrasType = GleanMetrics.SearchRecentSearches.SuggestionsShownExtra

        subject.recentSearchesShown(count: 3)

        let savedExtras = try XCTUnwrap(mockGleanWrapper.savedExtras.first as? EventExtrasType)
        let savedMetric = try XCTUnwrap(mockGleanWrapper.savedEvents.first as? EventMetricType<EventExtrasType>)

        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 1)
        XCTAssertEqual(savedExtras.count, 3)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
    }

    func test_recordEvent_whenRecentSearchTapped_thenProperEventCalled() throws {
        let subject = createSubject()
        let event = GleanMetrics.SearchRecentSearches.suggestionTapped
        typealias EventExtrasType = GleanMetrics.SearchRecentSearches.SuggestionTappedExtra

        subject.recentSearchesTapped(at: 0)

        let savedExtras = try XCTUnwrap(mockGleanWrapper.savedExtras.first as? EventExtrasType)
        let savedMetric = try XCTUnwrap(mockGleanWrapper.savedEvents.first as? EventMetricType<EventExtrasType>)

        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 1)
        XCTAssertEqual(savedExtras.position, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
    }

    func test_recordEvent_whenRecentSearchClearButtonTapped_thenProperEventCalled() throws {
        let subject = createSubject()
        let event = GleanMetrics.SearchRecentSearches.clearButtonTapped

        subject.recentSearchesClearButtonTapped()

        let savedMetric = try XCTUnwrap(mockGleanWrapper.savedEvents.first as? EventMetricType<NoExtras>)

        XCTAssertEqual(mockGleanWrapper.recordEventNoExtraCalled, 1)
        XCTAssert(savedMetric === event, "Received \(savedMetric) instead of \(event)")
    }

    func test_resetSearchSessionState_resetsSessionValues_keepsSAPState() {
        let subject = createSubject()
        subject.interactionType = .pasted
        subject.selectedResult = .bookmark
        subject.engagementType = .dismiss
        subject.searchQuery = "mozilla"
        subject.savedQuery = "mozill"
        subject.visibleSuggestions = ["mozilla"]
        subject.visibleData = [Site.createBasicSite(url: "https://mozilla.org", title: "Mozilla")]
        subject.hasSeenRecentSearches = true
        subject.hasSeenTrendingSearches = true
        subject.code = "ios-firefox-o-re"
        subject.provider = .google
        subject.shouldSetUrlTypeSearch = true
        subject.shouldSetGoogleTopSiteSearch = true

        subject.resetSearchSessionState()

        XCTAssertEqual(subject.interactionType, .typed)
        XCTAssertEqual(subject.selectedResult, .unknown)
        XCTAssertEqual(subject.engagementType, .tap)
        XCTAssertEqual(subject.searchQuery, "")
        XCTAssertEqual(subject.savedQuery, "")
        XCTAssertEqual(subject.numberOfSearchResults(), 0)
        XCTAssertFalse(subject.hasSeenRecentSearches)
        XCTAssertFalse(subject.hasSeenTrendingSearches)
        XCTAssertEqual(subject.code, "ios-firefox-o-re")
        XCTAssertEqual(subject.provider, .google)
        XCTAssertTrue(subject.shouldSetUrlTypeSearch)
        XCTAssertTrue(subject.shouldSetGoogleTopSiteSearch)
    }

    private func createSubject() -> SearchTelemetry {
        return SearchTelemetry(tabManager: MockTabManager(), gleanWrapper: mockGleanWrapper)
    }
}

// MARK: - search-config-v3 partner codes

extension SearchTelemetryTests {
    @MainActor
    func test_searchConfigV3PartnerCode_withoutV3Engine_returnsNil() throws {
        let subject = try createV3Subject(partners: nil)
        let url = URL(string: "https://www.google.com/search?client=ios-firefox-o-re&q=kitten")

        XCTAssertNil(subject.searchConfigV3PartnerCode(for: .google, url: url))
    }

    @MainActor
    func test_searchConfigV3PartnerCode_withConfiguredClient_returnsClient() throws {
        let subject = try createV3Subject(partners: SearchPartnerResolverTests.googleIOSPartners)
        let url = URL(string: "https://www.google.com/search?client=ios-firefox-cm-re&q=kitten")

        XCTAssertEqual(subject.searchConfigV3PartnerCode(for: .google, url: url), "ios-firefox-cm-re")
    }

    @MainActor
    func test_searchConfigV3PartnerCode_withUnknownOrMissingClient_returnsNone() throws {
        let subject = try createV3Subject(partners: SearchPartnerResolverTests.googleIOSPartners)

        let unknown = URL(string: "https://www.google.com/search?client=other&q=kitten")
        let missing = URL(string: "https://www.google.com/search?q=kitten")

        XCTAssertEqual(subject.searchConfigV3PartnerCode(for: .google, url: unknown), "none")
        XCTAssertEqual(subject.searchConfigV3PartnerCode(for: .google, url: missing), "none")
    }

    @MainActor
    func test_searchConfigV3PartnerCode_nonGoogleProvider_returnsNil() throws {
        let subject = try createV3Subject(partners: SearchPartnerResolverTests.googleIOSPartners)
        let url = URL(string: "https://duckduckgo.com/?q=kitten")

        XCTAssertNil(subject.searchConfigV3PartnerCode(for: .none, url: url))
    }

    private func createV3Subject(partners: [String: SearchEnginePartner]?) throws -> SearchTelemetry {
        let image = try XCTUnwrap(UIImage(named: "wikipedia", in: Bundle(for: SearchTelemetryTests.self), with: nil))
        let engine = OpenSearchEngine(engineID: "google",
                                      shortName: "Google",
                                      telemetrySuffix: nil,
                                      image: image,
                                      searchTemplate: "https://www.google.com/search?client={partnerCode}&q={searchTerms}",
                                      suggestTemplate: nil,
                                      isCustomEngine: false,
                                      partners: partners)
        return SearchTelemetry(tabManager: MockTabManager(),
                               gleanWrapper: mockGleanWrapper,
                               searchEnginesManager: MockSearchEnginesManager(searchEngines: [engine]))
    }
}

// MARK: - Urlbar impression / engagement / abandonment

extension SearchTelemetryTests {
    @MainActor
    func test_recordURLBarSearchImpression_recordsEventWithExtras() throws {
        let subject = createURLBarSubject()
        typealias EventExtrasType = GleanMetrics.Urlbar.ImpressionExtra

        subject.recordURLBarSearchImpressionTelemetryEvent()

        let savedExtras = try XCTUnwrap(mockGleanWrapper.savedExtras.first as? EventExtrasType)
        let savedMetric = try XCTUnwrap(mockGleanWrapper.savedEvents.first as? EventMetricType<EventExtrasType>)
        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 1)
        XCTAssert(savedMetric === GleanMetrics.Urlbar.impression)
        XCTAssertEqual(savedExtras.reason, "pause")
        XCTAssertEqual(savedExtras.sap, "urlbar")
        XCTAssertEqual(savedExtras.interaction, "pasted")
        XCTAssertEqual(savedExtras.searchMode, "tabs")
        XCTAssertEqual(savedExtras.nChars, 15)
        XCTAssertEqual(savedExtras.nWords, 2)
        XCTAssertEqual(savedExtras.nResults, 2)
        XCTAssertEqual(savedExtras.groups, "search_suggest,search_suggest")
        XCTAssertEqual(savedExtras.results, "search_suggest,search_suggest")
    }

    @MainActor
    func test_recordURLBarSearchEngagement_recordsEventWithExtras() throws {
        let subject = createURLBarSubject()
        subject.selectedResult = .searchSuggest
        subject.engagementType = .tap
        typealias EventExtrasType = GleanMetrics.Urlbar.EngagementExtra

        subject.recordURLBarSearchEngagementTelemetryEvent()

        let savedExtras = try XCTUnwrap(mockGleanWrapper.savedExtras.first as? EventExtrasType)
        let savedMetric = try XCTUnwrap(mockGleanWrapper.savedEvents.first as? EventMetricType<EventExtrasType>)
        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 1)
        XCTAssert(savedMetric === GleanMetrics.Urlbar.engagement)
        XCTAssertEqual(savedExtras.sap, "urlbar")
        XCTAssertEqual(savedExtras.interaction, "pasted")
        XCTAssertEqual(savedExtras.searchMode, "tabs")
        XCTAssertEqual(savedExtras.nChars, 15)
        XCTAssertEqual(savedExtras.nWords, 2)
        XCTAssertEqual(savedExtras.nResults, 2)
        XCTAssertEqual(savedExtras.selectedResult, "search_suggest")
        // Current behavior: the subtype mirrors the selected result.
        XCTAssertEqual(savedExtras.selectedResultSubtype, "search_suggest")
        XCTAssertEqual(savedExtras.provider, "none")
        XCTAssertEqual(savedExtras.engagementType, "tap")
        XCTAssertEqual(savedExtras.groups, "search_suggest,search_suggest")
        XCTAssertEqual(savedExtras.results, "search_suggest,search_suggest")
    }

    @MainActor
    func test_recordURLBarSearchAbandonment_recordsEventWithExtras() throws {
        let subject = createURLBarSubject()
        typealias EventExtrasType = GleanMetrics.Urlbar.AbandonmentExtra

        subject.recordURLBarSearchAbandonmentTelemetryEvent()

        let savedExtras = try XCTUnwrap(mockGleanWrapper.savedExtras.first as? EventExtrasType)
        let savedMetric = try XCTUnwrap(mockGleanWrapper.savedEvents.first as? EventMetricType<EventExtrasType>)
        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 1)
        XCTAssert(savedMetric === GleanMetrics.Urlbar.abandonment)
        XCTAssertEqual(savedExtras.sap, "urlbar")
        XCTAssertEqual(savedExtras.interaction, "pasted")
        XCTAssertEqual(savedExtras.searchMode, "tabs")
        XCTAssertEqual(savedExtras.nChars, 15)
        XCTAssertEqual(savedExtras.nWords, 2)
        XCTAssertEqual(savedExtras.nResults, 2)
        XCTAssertEqual(savedExtras.groups, "search_suggest,search_suggest")
        XCTAssertEqual(savedExtras.results, "search_suggest,search_suggest")
    }

    @MainActor
    func test_recordURLBarSearchEvents_withoutSelectedTab_recordNothing() {
        let subject = SearchTelemetry(tabManager: MockTabManager(), gleanWrapper: mockGleanWrapper)

        subject.recordURLBarSearchImpressionTelemetryEvent()
        subject.recordURLBarSearchEngagementTelemetryEvent()
        subject.recordURLBarSearchAbandonmentTelemetryEvent()

        XCTAssertEqual(mockGleanWrapper.recordEventCalled, 0)
    }

    @MainActor
    private func createURLBarSubject() -> SearchTelemetry {
        let tabManager = MockTabManager()
        tabManager.selectedTab = Tab(profile: makeProfile(),
                                     windowUUID: .XCTestDefaultUUID,
                                     documentLogger: DocumentLogger(logger: MockLogger()))
        let subject = SearchTelemetry(tabManager: tabManager, gleanWrapper: mockGleanWrapper)
        subject.interactionType = .pasted
        subject.searchQuery = "mozilla firefox"
        subject.visibleSuggestions = ["mozilla", "mozilla firefox"]
        return subject
    }
}

// MARK: - SERP (search.in_content, search.google_topsite_pressed)

extension SearchTelemetryTests {
    func test_trackSAP_incrementsInContentWithSAPLabel() throws {
        let subject = createSERPSubject()

        subject.trackSAP()

        try assertLabeledCounter(GleanMetrics.Search.inContent, label: "google.in-content.sap.ios-firefox-o-re")
    }

    func test_trackSAPFollowOn_incrementsInContentWithFollowOnLabel() throws {
        let subject = createSERPSubject()

        subject.trackSAPFollowOn()

        try assertLabeledCounter(GleanMetrics.Search.inContent,
                                 label: "google.in-content.sap-follow-on.ios-firefox-o-re")
    }

    func test_trackOrganic_incrementsInContentWithOrganicLabel() throws {
        let subject = createSERPSubject()

        subject.trackOrganic()

        try assertLabeledCounter(GleanMetrics.Search.inContent, label: "google.organic.none")
    }

    func test_trackGoogleTopSiteTap_incrementsGoogleTopsitePressed() throws {
        let subject = createSERPSubject()

        subject.trackGoogleTopSiteTap()

        try assertLabeledCounter(GleanMetrics.Search.googleTopsitePressed, label: "google.ios-firefox-o-re")
    }

    func test_trackGoogleTopSiteFollowOn_incrementsInContentWithTopSiteFollowOnLabel() throws {
        let subject = createSERPSubject()

        subject.trackGoogleTopSiteFollowOn()

        try assertLabeledCounter(GleanMetrics.Search.inContent,
                                 label: "google.in-content.google-topsite-follow-on.ios-firefox-o-re")
    }

    private func createSERPSubject() -> SearchTelemetry {
        let subject = createSubject()
        subject.provider = .google
        subject.code = "ios-firefox-o-re"
        return subject
    }

    private func assertLabeledCounter(_ metric: LabeledMetricType<CounterMetricType>,
                                      label: String,
                                      file: StaticString = #filePath,
                                      line: UInt = #line) throws {
        let savedMetric = try XCTUnwrap(mockGleanWrapper.savedEvents.first as? LabeledMetricType<CounterMetricType>,
                                        file: file,
                                        line: line)
        XCTAssertEqual(mockGleanWrapper.incrementLabeledCounterCalled, 1, file: file, line: line)
        XCTAssert(savedMetric === metric, "Received \(savedMetric) instead of \(metric)", file: file, line: line)
        XCTAssertEqual(mockGleanWrapper.savedLabel as? String, label, file: file, line: line)
    }
}

// MARK: - search.counts

extension SearchTelemetryTests {
    func test_recordSearchCount_actionBar_incrementsCountsWithEngineAndLocation() throws {
        let subject = createSubject()

        subject.recordSearchCount(engineTelemetryID: "google-ios-main", location: .actionBar)

        try assertLabeledCounter(GleanMetrics.Search.counts, label: "google-ios-main.actionbar")
    }

    func test_recordSearchCount_quickSearch_incrementsCountsWithEngineAndLocation() throws {
        let subject = createSubject()

        subject.recordSearchCount(engineTelemetryID: "ddg", location: .quickSearch)

        try assertLabeledCounter(GleanMetrics.Search.counts, label: "ddg.quicksearch")
    }

    func test_recordSearchCount_suggestion_incrementsCountsWithEngineAndLocation() throws {
        let subject = createSubject()

        subject.recordSearchCount(engineTelemetryID: "google-ios-widget", location: .suggestion)

        try assertLabeledCounter(GleanMetrics.Search.counts, label: "google-ios-widget.suggestion")
    }
}

// MARK: - Interaction type

extension SearchTelemetryTests {
    func test_determineInteractionType_typingOneCharacterAtATime_staysTyped() {
        let subject = createSubject()

        for query in ["f", "fo", "foo", "food"] {
            subject.searchQuery = query
            subject.determineInteractionType()
            XCTAssertEqual(subject.interactionType, .typed, "Unexpected interaction after \"\(query)\"")
        }
    }

    func test_determineInteractionType_addingSeveralCharactersAtOnce_isPasted() {
        let subject = createSubject()

        subject.searchQuery = "food near me"
        subject.determineInteractionType()

        XCTAssertEqual(subject.interactionType, .pasted)
    }

    func test_determineInteractionType_deletingCharacters_keepsPreviousInteraction() {
        let subject = createSubject()
        subject.searchQuery = "f"
        subject.determineInteractionType()

        subject.searchQuery = ""
        subject.determineInteractionType()

        XCTAssertEqual(subject.interactionType, .typed)
        XCTAssertEqual(subject.savedQuery, "")
    }
}
