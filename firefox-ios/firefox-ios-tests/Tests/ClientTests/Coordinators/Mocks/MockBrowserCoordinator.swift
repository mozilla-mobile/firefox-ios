// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Foundation
import Glean
import Storage
import WebKit
import SummarizeKit
import QuickAnswersKit

@testable import Client

import struct MozillaAppServices.CreditCard
import enum MozillaAppServices.VisitType

class MockBrowserCoordinator: BrowserNavigationHandler,
                              BrowserDelegate,
                              ParentCoordinatorDelegate {
    var showSettingsCalled = 0
    var showCreditCardAutofillCalled = 0
    var showLoginAutofillCalled = 0
    var showRequiredPassCodeCalled = 0
    var showLibraryCalled = 0
    var showHomepanelSectionCalled = 0
    var showEnhancedTrackingProtectionCalled = 0
    var showTrackerBlockerSheetCalled = 0
    var showShareSheetCalled = 0
    var showTabTrayCalled = 0
    var showNewTabGroupEditorCalled = 0
    var showNewTabGroupEditorURL: URL?
    var showNewTabGroupEditorMovingTabID: TabUUID?
    var showQrCodeCalled = 0
    var didFinishCalled = 0
    var showBackForwardListCalled = 0
    var showSearchEngineSelectionCalled = 0
    var showMicrosurveyCalled = 0
    var showMainMenuCalled = 0
    var showPasswordGeneratorCalled = 0
    var navigateFromHomePanelCalled = 0
    var showContextMenuCalled = 0
    var showEditBookmarkCalled = 0
    var openInNewTabCalled = 0
    var showDocumentLoadingCalled = 0
    var removeDocumentLoadingCalled = 0
    var showHomepageCalled = 0
    var browserHasLoadedCalled = 0
    var showNativeErrorPageCalled = 0
    var showPrivateHomepageCalled = 0
    var showWebViewCalled = 0
    var setHomepageVisibilityCalled = 0
    var showSummarizePanelCalled = 0
    var showShortcutsLibraryCalled = 0
    var showPrivacyNoticeLink = 0
    var showTermsOfUseCalled = 0
    var showCertificatesFromErrorPageCalled = 0
    var showNativeErrorPageLearnMoreCalled = 0
    var shouldShowNewTabToastCalled = 0
    var popToBVCCalled = 0
    var openLearnMoreFromNativeErrorPageCalled = 0
    var showQuickAnswersCalled = 0
    var showFoxDashCalled = 0
    var showGoogleLensPhotoPickerCalled = 0
    var showGoogleLensCameraCalled = 0
    var showVPNFailureAlertCalled = 0
    var showVPNDataLimitAlertCalled = 0
    var showVPNLocationUnavailableAlertCalled = 0
    var showVPNConnectionFailedAlertCalled = 0
    var showVPNLaunchReconnectFailedAlertCalled = 0
    var presentVPNSettingsCalled = 0
    var searchGoogleLensCalled = 0
    var searchGoogleLensSource: GoogleLensTelemetry.Source?
    var searchGoogleLensTimerId: GleanTimerId?

    func show(settings: Client.Route.SettingsSection, onDismiss: (() -> Void)?) {
        showSettingsCalled += 1
    }

    func showRequiredPassCode() {
        showRequiredPassCodeCalled += 1
    }

    func showCreditCardAutofill(
        creditCard: CreditCard?,
        decryptedCard: UnencryptedCreditCardFields?,
        viewType state: CreditCardBottomSheetState,
        frame: WKFrameInfo?,
        viewController: UIViewController,
        alertContainer: UIView
    ) {
        showCreditCardAutofillCalled += 1
    }

    func showSavedLoginAutofill(tabURL: URL, currentRequestId: String, field: FocusFieldType) {
        showLoginAutofillCalled += 1
    }

    func showAddressAutofill(
        frame: WKFrameInfo?
    ) {
        showCreditCardAutofillCalled += 1
    }

    func showShareSheet(shareType: ShareType,
                        shareMessage: ShareMessage?,
                        sourceView: UIView,
                        sourceRect: CGRect?,
                        toastContainer: UIView,
                        popoverArrowDirection: UIPopoverArrowDirection) {
        showShareSheetCalled += 1
    }

    func show(homepanelSection: Route.HomepanelSection) {
        showHomepanelSectionCalled += 1
    }

    func showEnhancedTrackingProtection(sourceView: UIView) {
        showEnhancedTrackingProtectionCalled += 1
    }

    func showTrackerBlockerSheet() {
        showTrackerBlockerSheetCalled += 1
    }

    func showTabTray(selectedPanel: TabTrayPanelType) {
        showTabTrayCalled += 1
    }

    func showQRCode(delegate: QRCodeViewControllerDelegate, rootNavigationController: UINavigationController?) {
        showQrCodeCalled += 1
    }

    func showBackForwardList() {
        showBackForwardListCalled += 1
    }

    func didFinish(from childCoordinator: Coordinator) {
        didFinishCalled += 1
    }

    func showMainMenu() {
        showMainMenuCalled += 1
    }

    func showSearchEngineSelection(forSourceView sourceView: UIView) {
        showSearchEngineSelectionCalled += 1
    }

    func navigateFromHomePanel(to url: URL, visitType: VisitType, isGoogleTopSite: Bool) {
        navigateFromHomePanelCalled += 1
    }

    func showContextMenu(for configuration: ContextMenuConfiguration) {
        showContextMenuCalled += 1
    }

    func showMicrosurvey(model: MicrosurveyModel) {
        showMicrosurveyCalled += 1
    }

    func showPasswordGenerator(tab: Tab, frame: WKFrameInfo) {
        showPasswordGeneratorCalled += 1
    }

    func showPasswordGenerator(tab: Tab, frameContext: PasswordGeneratorFrameContext) {
        showPasswordGeneratorCalled += 1
    }

    func showEditBookmark(parentFolder: FxBookmarkNode, bookmark: FxBookmarkNode) {
        showEditBookmarkCalled += 1
    }

    func openInNewTab(url: URL, isPrivate: Bool, selectNewTab: Bool) {
        openInNewTabCalled += 1
    }

    func showNewTabGroupEditor(url: URL?, movingTabID: TabUUID?) {
        showNewTabGroupEditorCalled += 1
        showNewTabGroupEditorURL = url
        showNewTabGroupEditorMovingTabID = movingTabID
    }

    func showDocumentLoading() {
        showDocumentLoadingCalled += 1
    }

    func removeDocumentLoading() {
        removeDocumentLoadingCalled += 1
    }

    func showSummarizePanel(_ trigger: SummarizerTrigger, config: SummarizerConfig?) {
        showSummarizePanelCalled += 1
    }

    func showTermsOfUse(context: TriggerContext) {
        showTermsOfUseCalled += 1
    }

    func showCertificatesFromErrorPage(errorPageURL: URL, originalURL: URL, title: String) {
        showCertificatesFromErrorPageCalled += 1
    }

    func openLearnMoreFromNativeErrorPage(url: URL) {
        openLearnMoreFromNativeErrorPageCalled += 1
    }

    func showQuickAnswers(transitionType: QuickAnswersTransitionType) {
        showQuickAnswersCalled += 1
    }

    func showFoxDash() {
        showFoxDashCalled += 1
    }

    func showGoogleLensPhotoPicker() {
        showGoogleLensPhotoPickerCalled += 1
    }

    func showGoogleLensCamera() {
        showGoogleLensCameraCalled += 1
    }

    func showVPNFailureAlert() {
        showVPNFailureAlertCalled += 1
    }

    func showVPNDataLimitAlert(dataLimitBytes: Int64) {
        showVPNDataLimitAlertCalled += 1
    }

    func showVPNLocationUnavailableAlert() {
        showVPNLocationUnavailableAlertCalled += 1
    }

    func showVPNConnectionFailedAlert() {
        showVPNConnectionFailedAlertCalled += 1
    }

    func showVPNLaunchReconnectFailedAlert() {
        showVPNLaunchReconnectFailedAlertCalled += 1
    }

    func presentVPNSettings() {
        presentVPNSettingsCalled += 1
    }

    func searchGoogleLens(with image: UIImage,
                          source: GoogleLensTelemetry.Source,
                          searchTimerId: GleanTimerId?) {
        searchGoogleLensCalled += 1
        searchGoogleLensSource = source
        searchGoogleLensTimerId = searchTimerId
    }

    // MARK: - BrowserDelegate

    func show(webView: WKWebView) {
        showWebViewCalled += 1
    }

    func showHomepage(
        overlayManager: any Client.OverlayModeManager,
        isZeroSearch: Bool,
        statusBarScrollDelegate: any Client.StatusBarScrollDelegate,
        toastContainer: UIView
    ) {
        showHomepageCalled += 1
    }

    func setHomepageVisibility(isVisible: Bool) {
        setHomepageVisibilityCalled += 1
    }

    func showPrivateHomepage(overlayManager: any Client.OverlayModeManager) {
        showPrivateHomepageCalled += 1
    }

    func browserHasLoaded() {
        browserHasLoadedCalled += 1
    }

    func showNativeErrorPage(overlayManager: any Client.OverlayModeManager) {
        showNativeErrorPageCalled += 1
    }

    func showShortcutsLibrary() {
        showShortcutsLibraryCalled += 1
    }

    func showPrivacyNoticeLink(url: URL) {
        showPrivacyNoticeLink += 1
    }

    func shouldShowNewTabToast(tab: Client.Tab) -> Bool {
        shouldShowNewTabToastCalled += 1
        return true
    }

    func popToBVC() {
        popToBVCCalled += 1
    }
}
