// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Glean
import Shared
import XCTest

@testable import Client

@MainActor
final class WallpaperSettingsViewModelTests: XCTestCase {
    private var wallpaperManager: WallpaperManagerInterface!
    private var featureFlagsProvider: MockNimbusFeatureFlags!
    private var customWallpaperTelemetry: MockCustomWallpaperTelemetry!
    private let customWallpaper = Wallpaper(id: CustomWallpaperEditorViewModel.wallpaperID,
                                            textColor: nil,
                                            cardColor: nil,
                                            logoTextColor: nil)

    override func setUp() async throws {
        try await super.setUp()

        wallpaperManager = WallpaperManagerMock()
        featureFlagsProvider = MockNimbusFeatureFlags()
        customWallpaperTelemetry = MockCustomWallpaperTelemetry()
        addWallpaperCollections()
    }

    override func tearDown() async throws {
        wallpaperManager = nil
        featureFlagsProvider = nil
        customWallpaperTelemetry = nil
        try await super.tearDown()
    }

    func testInit_hasDefaultLayout() {
        let subject = createSubject()
        let expectedLayout: WallpaperSettingsViewModel.WallpaperSettingsLayout = .compact
        XCTAssertEqual(subject.sectionLayout, expectedLayout)
    }

    func testUpdateSectionLayout_hasRegularLayout() {
        let subject = createSubject()
        let expectedLayout: WallpaperSettingsViewModel.WallpaperSettingsLayout = .regular

        let landscapeTrait = MockTraitCollection(verticalSizeClass: .compact).getTraitCollection()

        subject.updateSectionLayout(for: landscapeTrait)

        XCTAssertEqual(subject.sectionLayout, expectedLayout)
    }

    func testNumberOfSections() {
        let subject = createSubject()

        XCTAssertEqual(subject.numberOfSections, 2)
    }

    func testNumberOfItemsInSection() {
        let subject = createSubject()

        XCTAssertEqual(subject.numberOfWallpapers(in: 0),
                       wallpaperManager.availableCollections[safe: 0]?.wallpapers.count)

        XCTAssertEqual(subject.numberOfWallpapers(in: 1),
                       wallpaperManager.availableCollections[safe: 1]?.wallpapers.count)
    }

    func testSectionHeaderViewModel_defaultCollectionWithoutLinkAndDescription() {
        let subject = createSubject()
        let headerViewModel = subject.sectionHeaderViewModel(for: 0) {
        }

        XCTAssertNotNil(headerViewModel?.title)
        XCTAssertNil(headerViewModel?.description)
        XCTAssertNil(headerViewModel?.buttonTitle)
    }

    func testSectionHeaderViewModel_limitedCollectionWithLinkAndDescription() {
        let subject = createSubject()
        let headerViewModel = subject.sectionHeaderViewModel(for: 1) {
        }

        XCTAssertNotNil(headerViewModel?.title)
        XCTAssertNotNil(headerViewModel?.description)
        XCTAssertNotNil(headerViewModel?.buttonTitle)
    }

    func testSectionHeaderViewModel_wrexhamCollection_hasBrandTitleWithoutDescriptionAndLink() {
        setCollections([
            makeCollection(id: WallpaperCollection.classicFirefoxID),
            makeCollection(id: WallpaperCollection.wrexhamID, learnMoreURL: "https://www.mozilla.com")
        ])
        let subject = createSubject()

        let headerViewModel = subject.sectionHeaderViewModel(for: 1) {
        }

        XCTAssertEqual(headerViewModel?.title, WallpaperCollection.wrexhamTitle)
        XCTAssertNil(headerViewModel?.description)
        XCTAssertNil(headerViewModel?.buttonTitle)
    }

    func testSectionHeaderViewModel_limitedCollection_usesDescriptionFromMetadata() {
        setCollections([
            makeCollection(id: WallpaperCollection.classicFirefoxID),
            makeCollection(id: "otherCollection", description: "A described collection")
        ])
        let subject = createSubject()

        let headerViewModel = subject.sectionHeaderViewModel(for: 1) {
        }

        XCTAssertEqual(headerViewModel?.description, "A described collection")
    }

    func testSectionHeaderViewModel_limitedCollectionWithoutMetadataDescription_usesDefaultDescription() {
        setCollections([
            makeCollection(id: WallpaperCollection.classicFirefoxID),
            makeCollection(id: "otherCollection")
        ])
        let subject = createSubject()

        let headerViewModel = subject.sectionHeaderViewModel(for: 1) {
        }

        XCTAssertEqual(headerViewModel?.description,
                       String.Settings.Homepage.Wallpaper.LimitedEditionDefaultDescription)
    }

    func testSectionHeaderViewModel_descriptionIsNotDerivedFromSectionIndex() {
        setCollections([
            makeCollection(id: WallpaperCollection.classicFirefoxID),
            makeCollection(id: "firstLimitedCollection", description: "First description"),
            makeCollection(id: "secondLimitedCollection", description: "Second description")
        ])
        let subject = createSubject()

        XCTAssertEqual(subject.sectionHeaderViewModel(for: 1) {}?.description, "First description")
        XCTAssertEqual(subject.sectionHeaderViewModel(for: 2) {}?.description, "Second description")
    }

    func testCellViewModel_wrexhamCollection_a11yLabelUsesBrandTitle() {
        setCollections([
            makeCollection(id: WallpaperCollection.classicFirefoxID),
            makeCollection(id: WallpaperCollection.wrexhamID)
        ])
        let subject = createSubject()

        let cellViewModel = subject.cellViewModel(for: IndexPath(row: 0, section: 1))

        XCTAssertEqual(cellViewModel?.a11yLabel, "\(WallpaperCollection.wrexhamTitle) 1")
    }

    func testCellViewModel_limitedEditionCollection_a11yLabelUsesLimitedEditionTitle() {
        setCollections([
            makeCollection(id: WallpaperCollection.classicFirefoxID),
            makeCollection(id: "otherCollection")
        ])
        let subject = createSubject()

        let cellViewModel = subject.cellViewModel(for: IndexPath(row: 0, section: 1))

        XCTAssertEqual(cellViewModel?.a11yLabel,
                       "\(String.Settings.Homepage.Wallpaper.LimitedEditionWallpaper) 1")
    }

    func testCellViewModel_classicCollection_a11yLabelUsesClassicTitle() {
        setCollections([makeCollection(id: WallpaperCollection.classicFirefoxID)])
        let subject = createSubject()

        let cellViewModel = subject.cellViewModel(for: IndexPath(row: 0, section: 0))

        let expectedTitle = String(format: String.Settings.Homepage.Wallpaper.ClassicWallpaper,
                                   AppName.shortName.rawValue)
        XCTAssertEqual(cellViewModel?.a11yLabel, "\(expectedTitle) 1")
    }

    func testDownloadAndSetWallpaper_downloaded_wallpaperIsSet() {
        guard let mockManager = wallpaperManager as? WallpaperManagerMock else { return }
        let subject = createSubject()
        let indexPath = IndexPath(item: 1, section: 0)

        subject.downloadAndSetWallpaper(at: indexPath) { result in
            XCTAssertEqual(subject.selectedIndexPath, indexPath)
            XCTAssertEqual(mockManager.setCurrentWallpaperCallCount, 1)
        }
    }

//    func testClickingCell_recordsWallpaperChange() {
//        wallpaperManager = WallpaperManager()
//        let subject = createSubject()
//
//        let expectation = self.expectation(description: "Download and set wallpaper")
//        subject.downloadAndSetWallpaper(at: IndexPath(item: 0, section: 0)) { _ in
//            self.testEventMetricRecordingSuccess(metric: GleanMetrics.WallpaperAnalytics.wallpaperSelected)
//            expectation.fulfill()
//        }
//
//        waitForExpectations(timeout: 5, handler: nil)
//    }

    // MARK: - Custom wallpaper

    func test_addCustomWallpaperTapped_recordsAddPhotoTapped() {
        let subject = createSubject()

        subject.addCustomWallpaperTapped()

        XCTAssertEqual(customWallpaperTelemetry.addPhotoButtonTappedCalled, 1)
    }

    func testIsAddPhotoEnabled_flagOn_returnsTrue() {
        featureFlagsProvider.enabledFlags = [.customWallpapers]

        XCTAssertTrue(createSubject().isCustomWallpaperEnabled)
    }

    func testIsAddPhotoEnabled_flagOff_returnsFalse() {
        XCTAssertFalse(createSubject().isCustomWallpaperEnabled)
    }

    func testSetupWallpapers_flagOnAndCustomIsCurrent_insertsCustomWallpaperAtIndexOne() {
        featureFlagsProvider.enabledFlags = [.customWallpapers]
        (wallpaperManager as? WallpaperManagerMock)?.currentWallpaper = customWallpaper
        let classicCount = wallpaperManager.availableCollections[0].wallpapers.count

        let subject = createSubject()

        XCTAssertEqual(subject.numberOfWallpapers(in: 0), classicCount + 1)
        XCTAssertEqual(subject.numberOfWallpapers(in: 1), wallpaperManager.availableCollections[1].wallpapers.count)
    }

    func testSetupWallpapers_flagOnAndCustomIsCurrent_selectsCustomWallpaper() {
        featureFlagsProvider.enabledFlags = [.customWallpapers]
        (wallpaperManager as? WallpaperManagerMock)?.currentWallpaper = customWallpaper

        let subject = createSubject()

        XCTAssertEqual(subject.selectedIndexPath, IndexPath(row: 1, section: 0))
    }

    func testSetupWallpapers_flagOffAndCustomIsCurrent_doesNotInsertCustomWallpaper() {
        (wallpaperManager as? WallpaperManagerMock)?.currentWallpaper = customWallpaper
        let classicCount = wallpaperManager.availableCollections[0].wallpapers.count

        let subject = createSubject()

        XCTAssertEqual(subject.numberOfWallpapers(in: 0), classicCount)
    }

    func testSetupWallpapers_flagOnAndCustomIsNotCurrent_doesNotInsertCustomWallpaper() {
        featureFlagsProvider.enabledFlags = [.customWallpapers]
        let classicCount = wallpaperManager.availableCollections[0].wallpapers.count

        let subject = createSubject()

        XCTAssertEqual(subject.numberOfWallpapers(in: 0), classicCount)
    }

    func testSetupWallpapers_customAppliedAfterInit_insertsAndSelectsCustomWallpaper() {
        featureFlagsProvider.enabledFlags = [.customWallpapers]
        let subject = createSubject()
        let classicCount = wallpaperManager.availableCollections[0].wallpapers.count
        (wallpaperManager as? WallpaperManagerMock)?.currentWallpaper = customWallpaper

        subject.setupWallpapers()

        XCTAssertEqual(subject.numberOfWallpapers(in: 0), classicCount + 1)
        XCTAssertEqual(subject.selectedIndexPath, IndexPath(row: 1, section: 0))
    }

    func testSetupWallpapers_customReplacedAfterInit_removesCustomWallpaper() {
        featureFlagsProvider.enabledFlags = [.customWallpapers]
        (wallpaperManager as? WallpaperManagerMock)?.currentWallpaper = customWallpaper
        let subject = createSubject()
        let classicCount = wallpaperManager.availableCollections[0].wallpapers.count
        (wallpaperManager as? WallpaperManagerMock)?.currentWallpaper = Wallpaper.baseWallpaper

        subject.setupWallpapers()

        XCTAssertEqual(subject.numberOfWallpapers(in: 0), classicCount)
    }

    func testCanDeleteWallpaper_customWallpaper_returnsTrue() {
        featureFlagsProvider.enabledFlags = [.customWallpapers]
        (wallpaperManager as? WallpaperManagerMock)?.currentWallpaper = customWallpaper

        let subject = createSubject()

        XCTAssertTrue(subject.canDeleteWallpaper(at: IndexPath(row: 1, section: 0)))
    }

    func testCanDeleteWallpaper_nonCustomWallpaper_returnsFalse() {
        featureFlagsProvider.enabledFlags = [.customWallpapers]
        (wallpaperManager as? WallpaperManagerMock)?.currentWallpaper = customWallpaper

        let subject = createSubject()

        XCTAssertFalse(subject.canDeleteWallpaper(at: IndexPath(row: 0, section: 0)))
    }

    func testCanDeleteWallpaper_flagOff_returnsFalse() {
        let subject = createSubject()

        XCTAssertFalse(subject.canDeleteWallpaper(at: IndexPath(row: 0, section: 0)))
    }

    func testDeleteCustomWallpaper_flagOff_doesNotChangeWallpaper() {
        guard let mockManager = wallpaperManager as? WallpaperManagerMock else { return }
        mockManager.currentWallpaper = customWallpaper
        let subject = createSubject()

        subject.deleteCustomWallpaper { _ in }

        XCTAssertEqual(mockManager.setCurrentWallpaperCallCount, 0)
        XCTAssertEqual(mockManager.removeUnusedAssetsCallCount, 0)
    }

    func testDeleteCustomWallpaper_success_setsBaseWallpaperAndRemovesCustomCell() {
        guard let mockManager = wallpaperManager as? WallpaperManagerMock else { return }
        featureFlagsProvider.enabledFlags = [.customWallpapers]
        mockManager.currentWallpaper = customWallpaper
        let classicCount = wallpaperManager.availableCollections[0].wallpapers.count
        let subject = createSubject()

        subject.deleteCustomWallpaper { _ in }

        XCTAssertEqual(mockManager.currentWallpaper, Wallpaper.baseWallpaper)
        XCTAssertEqual(mockManager.removeUnusedAssetsCallCount, 1)
        XCTAssertEqual(subject.numberOfWallpapers(in: 0), classicCount)
    }

    func testDeleteCustomWallpaper_failure_keepsCustomCell() {
        guard let mockManager = wallpaperManager as? WallpaperManagerMock else { return }
        featureFlagsProvider.enabledFlags = [.customWallpapers]
        mockManager.currentWallpaper = customWallpaper
        mockManager.setCurrentWallpaperResult = .failure(WallpaperSettingsError.itemNotFound)
        let classicCount = wallpaperManager.availableCollections[0].wallpapers.count
        let subject = createSubject()

        subject.deleteCustomWallpaper { _ in }

        XCTAssertEqual(mockManager.removeUnusedAssetsCallCount, 0)
        XCTAssertEqual(subject.numberOfWallpapers(in: 0), classicCount + 1)
    }

    func createSubject() -> WallpaperSettingsViewModel {
        let subject = WallpaperSettingsViewModel(
            wallpaperManager: wallpaperManager,
            tabManager: MockTabManager(),
            theme: LightTheme(),
            windowUUID: .XCTestDefaultUUID,
            featureFlagsProvider: featureFlagsProvider,
            customWallpaperTelemetry: customWallpaperTelemetry
        )
        trackForMemoryLeaks(subject)
        return subject
    }

    func makeCollection(id: String,
                        learnMoreURL: String? = nil,
                        description: String? = nil) -> WallpaperCollection {
        return WallpaperCollection(
            id: id,
            learnMoreURL: learnMoreURL,
            availableLocales: nil,
            availability: nil,
            wallpapers: [Wallpaper(id: "fxAmethyst",
                                   textColor: .red,
                                   cardColor: .red,
                                   logoTextColor: .red)],
            description: description,
            heading: nil)
    }

    func setCollections(_ collections: [WallpaperCollection]) {
        guard let mockManager = wallpaperManager as? WallpaperManagerMock else { return }
        mockManager.mockAvailableCollections = collections
    }

    func addWallpaperCollections() {
        guard let mockManager = wallpaperManager as? WallpaperManagerMock else { return }

        var wallpapersForClassic: [Wallpaper] {
            var wallpapers = [Wallpaper]()
            wallpapers.append(Wallpaper(id: "fxDefault",
                                        textColor: .green,
                                        cardColor: .green,
                                        logoTextColor: .green))

            for _ in 0..<4 {
                wallpapers.append(Wallpaper(id: "fxAmethyst",
                                            textColor: .red,
                                            cardColor: .red,
                                            logoTextColor: .red))
            }

            return wallpapers
        }

        var wallpapersForOther: [Wallpaper] {
            var wallpapers = [Wallpaper]()
            for _ in 0..<6 {
                wallpapers.append(Wallpaper(id: "fxCerulean",
                                            textColor: .purple,
                                            cardColor: .purple,
                                            logoTextColor: .purple))
            }

            return wallpapers
        }

        mockManager.mockAvailableCollections = [
            WallpaperCollection(
                id: WallpaperCollection.classicFirefoxID,
                learnMoreURL: nil,
                availableLocales: nil,
                availability: nil,
                wallpapers: wallpapersForOther,
                description: nil,
                heading: nil),
            WallpaperCollection(
                id: "otherCollection",
                learnMoreURL: "https://www.mozilla.com",
                availableLocales: nil,
                availability: nil,
                wallpapers: wallpapersForOther,
                description: nil,
                heading: nil)
        ]
    }
}
