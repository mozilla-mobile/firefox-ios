// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest

@testable import Client

@MainActor
final class HomepageSectionLayoutProviderTests: XCTestCase {
    typealias UX = HomepageSectionLayoutProvider.UX

    func test_createLayoutSection_withMessageCardAboveCenterSearchBar_hasExpectedMarginBetweenThem() {
        let subject = createSubject()
        let environment = createEnvironment()
        let config = HomepageDiffableDataSource.CenterSearchBarLayoutConfiguration(
            isShowingCenterSearchBar: true,
            isShowingPrivacyNotice: false,
            isShowingMessageCard: true
        )

        let messageCardSection = subject.createLayoutSection(for: .messageCard(config), with: environment)
        let centerSearchBarSection = subject.createLayoutSection(for: .centerSearchBar(config), with: environment)
        let margin = messageCardSection.contentInsets.bottom + centerSearchBarSection.contentInsets.top

        XCTAssertEqual(margin, UX.CenterSearchBarConstants.spacingBelowMessageCard)
    }

    func test_createLayoutSection_withMessageCardAndNoCenterSearchBar_hasStandardBottomInset() {
        let subject = createSubject()
        let config = HomepageDiffableDataSource.CenterSearchBarLayoutConfiguration(
            isShowingCenterSearchBar: false,
            isShowingPrivacyNotice: false,
            isShowingMessageCard: true
        )

        let section = subject.createLayoutSection(for: .messageCard(config), with: createEnvironment())

        XCTAssertEqual(section.contentInsets.bottom, UX.spacingBetweenSections)
    }

    func test_createLayoutSection_withWebWidgetOnPhone_usesStandardInsets() {
        let subject = createSubject()

        let section = subject.createLayoutSection(for: .webWidget, with: createEnvironment())

        XCTAssertEqual(section.contentInsets.leading, UX.standardInset)
        XCTAssertEqual(section.contentInsets.trailing, UX.standardInset)
        XCTAssertEqual(section.contentInsets.bottom, UX.spacingBetweenSections)
    }

    func test_createLayoutSection_withWebWidgetInWideContainer_centersWidgetAtMaxWidth() {
        let subject = createSubject()
        let containerWidth: CGFloat = 1000

        let section = subject.createLayoutSection(for: .webWidget, with: createEnvironment(width: containerWidth))

        let expectedInset = (containerWidth - WebWidgetCell.UX.maxWidth) / 2
        XCTAssertEqual(section.contentInsets.leading, expectedInset)
        XCTAssertEqual(section.contentInsets.trailing, expectedInset)
    }

    // MARK: - Helpers
    private func createSubject() -> HomepageSectionLayoutProvider {
        return HomepageSectionLayoutProvider(windowUUID: .XCTestDefaultUUID)
    }

    private func createEnvironment(width: CGFloat = 393) -> NSCollectionLayoutEnvironment {
        let traitCollection = UITraitCollection(traitsFrom: [
            UITraitCollection(userInterfaceIdiom: .phone),
            UITraitCollection(horizontalSizeClass: .compact),
            UITraitCollection(verticalSizeClass: .regular)
        ])
        return MockLayoutEnvironment(
            container: MockLayoutContainer(size: CGSize(width: width, height: 852)),
            traitCollection: traitCollection
        )
    }
}

private final class MockLayoutContainer: NSObject, NSCollectionLayoutContainer {
    let contentSize: CGSize
    let effectiveContentSize: CGSize
    let contentInsets: NSDirectionalEdgeInsets = .zero
    let effectiveContentInsets: NSDirectionalEdgeInsets = .zero

    init(size: CGSize) {
        contentSize = size
        effectiveContentSize = size
    }
}

private final class MockLayoutEnvironment: NSObject, NSCollectionLayoutEnvironment {
    let container: NSCollectionLayoutContainer
    let traitCollection: UITraitCollection

    init(container: NSCollectionLayoutContainer, traitCollection: UITraitCollection) {
        self.container = container
        self.traitCollection = traitCollection
    }
}
