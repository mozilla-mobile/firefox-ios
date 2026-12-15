// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import XCTest
import MappaMundi

@MainActor // swiftlint:disable:next function_body_length
func registerSettingsNavigation(in map: MMScreenGraph<FxUserState>, app: XCUIApplication) {
    let table = app.tables.element(boundBy: 0)

    // Where `launchIntoSettings` places the navigator: the browser behind Settings, reached through a deeplink.
    // Entering Settings from here gives it a back edge, which `nowAt(SettingsScreen)` would not.
    map.addScreenState(SettingsDeeplinkEntry) { screenState in
        screenState.noop(to: SettingsScreen)
        screenState.noop(to: NewTabScreen)
    }

    map.addScreenState(SettingsScreen) { screenState in
        screenState.tap(table.cells["Sync"], to: SyncSettings, if: "fxaUsername != nil")
        screenState.tap(table.cells["SignInToSync"], to: Intro_FxASignin, if: "fxaUsername == nil")
        screenState.tap(table.cells[AccessibilityIdentifiers.Settings.Search.searchNavigationBar], to: SearchSettings)
        screenState.tap(table.cells["NewTab"], to: NewTabSettings)
        screenState.tap(table.cells[AccessibilityIdentifiers.Settings.Homepage.homeSettings], to: HomeSettings)
        screenState.tap(table.cells["DisplayThemeOption"], to: DisplaySettings)
        screenState.tap(table.cells[AccessibilityIdentifiers.Settings.SearchBar.searchBarSetting], to: ToolbarSettings)
        screenState.tap(table.cells[AccessibilityIdentifiers.Settings.Browsing.title], to: BrowsingSettings)
        screenState.tap(table.cells[AccessibilityIdentifiers.Settings.Summarize.title], to: SummarizeSettings)
        screenState.tap(table.cells["SiriSettings"], to: SiriSettings)
        screenState.tap(table.cells[AccessibilityIdentifiers.Settings.AutofillsPasswords.title],
                        to: AutofillPasswordSettings)
        screenState.tap(table.cells[AccessibilityIdentifiers.Settings.ClearData.title], to: ClearPrivateDataSettings)
        screenState.tap(
            table.cells[AccessibilityIdentifiers.Settings.ContentBlocker.title],
            to: TrackingProtectionSettings
        )
        screenState.tap(table.cells[AccessibilityIdentifiers.Settings.ShowIntroduction.title],
                        to: ShowTourInSettings)
        screenState.tap(table.cells[AccessibilityIdentifiers.Settings.Notifications.title],
                        to: NotificationsSettings)
        screenState.gesture(forAction: Action.ToggleNoImageMode) { userState in
            app.otherElements.tables.cells.switches[
                AccessibilityIdentifiers.Settings.BlockImages.title].waitAndTap()
        }
        screenState.tap(
            table.cells[AccessibilityIdentifiers.Settings.AppIconSelection.settingsRowTitle], to: AppIconSettings)
        registerSecretSettingsAccess(on: screenState, table: table, app: app)
        // On iPhone Duo the root Settings screen is left with Done rather than a back button
        screenState.backAction = isIPhoneDuo()
            ? { app.buttons[AccessibilityIdentifiers.Settings.navigationBarItem].waitAndTap() }
            : navigationControllerBackAction(for: app)
    }

    map.addScreenState(DebugSettingsScreen) { screenState in
        screenState.tap(table.cells["Firefox Suggest"], to: FirefoxSuggestSettings)
        screenState.tap(table.cells["Experiments"], to: ExperimentsScreen)
        screenState.backAction = navigationControllerBackAction(for: app)
    }

    map.addScreenState(AutofillPasswordSettings) { screenState in
        screenState.tap(table.cells[AccessibilityIdentifiers.Settings.Logins.title], to: LoginsSettings)
        screenState.tap(table.cells[AccessibilityIdentifiers.Settings.CreditCards.title], to: CreditCardsSettings)
        screenState.tap(table.cells[AccessibilityIdentifiers.Settings.Address.title], to: AddressesSettings)
        screenState.backAction = navigationControllerBackAction(for: app)
    }

    map.addScreenState(SearchSettings) { screenState in
        screenState.tap(
            table.cells[AccessibilityIdentifiers.Settings.Search.customEngineViewButton],
            to: AddCustomSearchSettings
        )
        screenState.backAction = navigationControllerBackAction(for: app)
        screenState.gesture(forAction: Action.RemoveCustomSearchEngine) {userSTate in
            // Screengraph will go back to main Settings screen. Manually tap on settings
            app.navigationBars[AccessibilityIdentifiers.Settings.Search.searchNavigationBar].buttons["Edit"].waitAndTap()
            if #unavailable(iOS 17) {
                app.tables.buttons["Delete Mozilla Engine"].waitAndTap()
            } else {
                app.tables.buttons[AccessibilityIdentifiers.Settings.Search.deleteMozillaEngine].waitAndTap()
            }
            app.tables.buttons[AccessibilityIdentifiers.Settings.Search.deleteButton].waitAndTap()
        }
    }

    map.addScreenState(BrowsingSettings) { screenState in
        screenState.tap(table.cells[AccessibilityIdentifiers.Settings.Browsing.autoPlay], to: AutoplaySettings)
        screenState.tap(table.cells["OpenWith.Setting"], to: MailAppSettings)

        screenState.backAction = navigationControllerBackAction(for: app)
    }

    map.addScreenState(SummarizeSettings) { screenState in
        screenState.backAction = navigationControllerBackAction(for: app)
    }

    // swiftlint:disable closure_parameter_position
    map.addScreenState(LoginsSettings) {
        screenState in screenState.backAction = navigationControllerBackAction(for: app)
    }
    // swiftlint:enable closure_parameter_position

    map.addScreenState(CreditCardsSettings) { screenState in
        screenState.backAction = navigationControllerBackAction(for: app)
    }

    map.addScreenState(AddressesSettings) { screenState in
        screenState.backAction = navigationControllerBackAction(for: app)
    }

    map.addScreenState(AutoplaySettings) { screenState in
        screenState.backAction = navigationControllerBackAction(for: app)
    }

    map.addScreenState(NotificationsSettings) { screenState in
        screenState.backAction = navigationControllerBackAction(for: app)
    }

    map.addScreenState(SiriSettings) { screenState in
        screenState.gesture(forAction: Action.OpenSiriFromSettings) { userState in
            // Tap on Open New Tab to open Siri
            app.cells["SiriSettings"].staticTexts.element(boundBy: 0).waitAndTap()
        }
        screenState.backAction = navigationControllerBackAction(for: app)
    }

    map.addScreenState(SyncSettings) { screenState in
        screenState.backAction = navigationControllerBackAction(for: app)
    }

    map.addScreenState(DisplaySettings) { screenState in
        screenState.gesture(forAction: Action.SelectAutomaticTheme) { userState in
            app.buttons[AccessibilityIdentifiers.Settings.Appearance.automaticThemeView].waitAndTap()
        }
        screenState.gesture(forAction: Action.SelectLightTheme) { userState in
            app.buttons[AccessibilityIdentifiers.Settings.Appearance.lightThemeView].waitAndTap()
        }
        screenState.gesture(forAction: Action.SelectDarkTheme) { userState in
            app.buttons[AccessibilityIdentifiers.Settings.Appearance.darkThemeView].waitAndTap()
        }
        screenState.gesture(forAction: Action.SelectBrowserDarkTheme) { userState in
            app.switches[AccessibilityIdentifiers.Settings.Appearance.darkModeToggle].waitAndTap()
        }
        screenState.backAction = navigationControllerBackAction(for: app)
    }

    map.addScreenState(ClearPrivateDataSettings) { screenState in
        screenState.tap(
            app.cells[AccessibilityIdentifiers.Settings.ClearData.websiteDataSection],
            to: WebsiteDataSettings
        )
        screenState.gesture(forAction: Action.AcceptClearPrivateData) { userState in
            app.tables.cells["ClearPrivateData"].waitAndTap()
            app.alerts.buttons["OK"].waitAndTap()
        }
        screenState.backAction = navigationControllerBackAction(for: app)
    }

    map.addScreenState(MailAppSettings) { screenState in
        screenState.backAction = navigationControllerBackAction(for: app)
    }

    map.addScreenState(ShowTourInSettings) { screenState in
        screenState.gesture(to: Intro_FxASignin) {
            let turnOnSyncButton = app.buttons["signInOnboardingButton"]
            turnOnSyncButton.waitAndTap()
        }
    }

    map.addScreenState(TrackingProtectionSettings) { screenState in
        screenState.backAction = navigationControllerBackAction(for: app)

        screenState.tap(
            app.switches["prefkey.trackingprotection.normalbrowsing"],
            forAction: Action.SwitchETP
        ) { userState in
            userState.trackingProtectionSettingOnNormalMode = !userState.trackingProtectionSettingOnNormalMode
        }

        screenState.tap(
            app.cells["Settings.TrackingProtectionOption.BlockListStrict"],
            forAction: Action.EnableStrictMode
        ) { userState in
                userState.trackingProtectionPerTabEnabled = !userState.trackingProtectionPerTabEnabled
        }
    }

    map.addScreenState(AddCustomSearchSettings) { screenState in
        screenState.gesture(forAction: Action.AddCustomSearchEngine) { userState in
            app.tables.textViews["customEngineTitle"].staticTexts["Search Engine"].waitAndTap()
            app.typeText("Mozilla Engine")
            app.tables.textViews["customEngineUrl"].waitAndTap()

            let searchEngineUrl = "https://developer.mozilla.org/search?q=%s"
            let tablesQuery = app.tables
            let customengineurlTextView = tablesQuery.textViews["customEngineUrl"]
            let pasteAction = app.staticTexts["Paste"]
            UIPasteboard.general.string = searchEngineUrl
            customengineurlTextView.mozWaitForElementToExist()
            customengineurlTextView.pressWithRetry(duration: 1.5, element: pasteAction)
            pasteAction.waitAndTap()
        }
        screenState.backAction = navigationControllerBackAction(for: app)
    }

    map.addScreenState(NewTabSettings) { screenState in
        screenState.gesture(forAction: Action.SelectNewTabAsBlankPage) { UserState in
            table.cells["NewTabAsBlankPage"].waitAndTap()
        }
        screenState.gesture(forAction: Action.SelectNewTabAsFirefoxHomePage) { UserState in
            table.cells["NewTabAsFirefoxHome"].waitAndTap()
        }
        screenState.gesture(forAction: Action.SelectNewTabAsCustomURL) { UserState in
            table.cells["NewTabAsCustomURL"].waitAndTap()
        }

        screenState.backAction = navigationControllerBackAction(for: app)
    }

    map.addScreenState(WebsiteDataSettings) { screenState in
        screenState.gesture(forAction: Action.AcceptClearAllWebsiteData) { userState in
            app.tables.cells["ClearAllWebsiteData"].staticTexts["Clear All Website Data"].waitAndTap()
            app.alerts.buttons["OK"].waitAndTap()
        }
        // The swipeDown() is a workaround for an intermittent issue that the search filed is not always in view.
        screenState.gesture(forAction: Action.TapOnFilterWebsites) { userState in
            app.searchFields["Filter Sites"].waitAndTap()
        }
        screenState.gesture(forAction: Action.ShowMoreWebsiteDataEntries) { userState in
            app.tables.cells["ShowMoreWebsiteData"].waitAndTap()
        }
        screenState.backAction = navigationControllerBackAction(for: app)
    }

    map.addScreenState(ToolbarSettings) { screenState in
        screenState.gesture(forAction: Action.SelectToolbarBottom) { UserState in
            app.buttons[AccessibilityIdentifiers.Settings.SearchBar.bottomSetting].waitAndTap()
        }

        screenState.gesture(forAction: Action.SelectToolbarTop) { UserState in
            app.buttons[AccessibilityIdentifiers.Settings.SearchBar.topSetting].waitAndTap()
        }

        screenState.backAction = navigationControllerBackAction(for: app)
    }

    map.addScreenState(AppIconSettings) { screenState in
        screenState.backAction = navigationControllerBackAction(for: app)
    }

    map.addScreenState(FirefoxSuggestSettings) { screenState in
        screenState.gesture(forAction: Action.IngestNewSuggestionsNow) { userState in
            app.cells["Ingest new suggestions now"].waitAndTap()
        }
        screenState.backAction = navigationControllerBackAction(for: app)
    }

    map.addScreenState(ExperimentsScreen) { screenState in
        screenState.gesture(forAction: Action.ListAllExperiments) { userState in
            app.buttons["Edit"].waitAndTap()
            app.buttons["Reset"].waitAndTap()
            app.navigationBars.buttons["BackButton"].waitAndTap()
        }
        screenState.gesture(forAction: Action.EnrollExperiment) { userState in
            app.staticTexts[userState.experimentToEnroll].waitAndTap()
            app.staticTexts["control"].waitAndTap()
            app.navigationBars.buttons["BackButton"].waitAndTap()
        }
        screenState.backAction = navigationControllerBackAction(for: app)
    }
}

@MainActor
private func registerSecretSettingsAccess(
    on screenState: MMScreenStateNode<FxUserState>,
    table: XCUIElement,
    app: XCUIApplication
) {
    screenState.gesture(forAction: Action.OpenSecretSettings) { userState in
        for _ in 0..<5 {
            app.cells[AccessibilityIdentifiers.Settings.Version.title].waitAndTap()
        }
        userState.secretSettingsRevealed = true
    }
    screenState.tap(table.cells[AccessibilityIdentifiers.Settings.Debug.menu],
                    to: DebugSettingsScreen,
                    if: "secretSettingsRevealed == true")
}
