// This Source Code Form is subject to the terms of the Mozilla Public
// License, v. 2.0. If a copy of the MPL was not distributed with this
// file, You can obtain one at http://mozilla.org/MPL/2.0/

import Common
import Redux
import Shared

@MainActor
final class TranslationSettingsMiddleware {
    private let prefs: Prefs
    private let manager: PreferredTranslationLanguagesManager
    private let modelsFetcher: TranslationModelsFetcherProtocol
    private let localeProvider: LocaleProvider
    private var resetStorageTask: Task<Void, Never>?
    private var loadSettingsTask: Task<Void, Never>?

    private var isAutoTranslateEnabled: Bool {
        prefs.boolForKey(PrefsKeys.Settings.translationAutoTranslate) ?? false
    }

    init(profile: Profile = AppContainer.shared.resolve(),
         manager: PreferredTranslationLanguagesManager? = nil,
         modelsFetcher: TranslationModelsFetcherProtocol = ASTranslationModelsFetcher.shared,
         localeProvider: LocaleProvider = SystemLocaleProvider()) {
        self.prefs = profile.prefs
        self.manager = manager ?? PreferredTranslationLanguagesManager(prefs: profile.prefs)
        self.modelsFetcher = modelsFetcher
        self.localeProvider = localeProvider
    }

    deinit {
        resetStorageTask?.cancel()
        loadSettingsTask?.cancel()
    }

    lazy var translationSettingsProvider: Middleware<AppState> = (legacyProvider, modernProvider)

    lazy var modernProvider: MiddlewareClosure<AppState> = { [self] state, action, windowUUID in
        // Does not test any modern actions
    }

    lazy var legacyProvider: LegacyMiddlewareClosure<AppState> = { [self] state, action in
        guard let action = action as? TranslationSettingsViewAction else { return }
        self.handleAction(action, state: state)
    }

    private func handleAction(_ action: TranslationSettingsViewAction, state: AppState) {
        let translationState = state.componentState(
            TranslationSettingsState.self,
            for: .translationSettings,
            window: action.windowUUID
        )

        switch action.actionType {
        case TranslationSettingsViewActionType.viewDidLoad:
            let isTranslationsEnabled = prefs.boolForKey(PrefsKeys.Settings.translationsFeature) ?? true
            let isAutoTranslateEnabled = prefs.boolForKey(PrefsKeys.Settings.translationAutoTranslate) ?? false
            store.dispatch(TranslationSettingsMiddlewareAction(
                isTranslationsEnabled: isTranslationsEnabled,
                isAutoTranslateEnabled: isAutoTranslateEnabled,
                windowUUID: action.windowUUID,
                actionType: TranslationSettingsMiddlewareActionType.didLoadSettings
            ))
            loadSettingsTask?.cancel()
            loadSettingsTask = Task { [weak self] in
                await self?.loadSettings(windowUUID: action.windowUUID)
            }

        case TranslationSettingsViewActionType.toggleTranslationsEnabled:
            let current = prefs.boolForKey(PrefsKeys.Settings.translationsFeature) ?? true
            // TODO: FXIOS-15421 Always configure new setting value instead of toggling pref
            let newValue = action.newSettingValue ?? !current
            prefs.setBool(newValue, forKey: PrefsKeys.Settings.translationsFeature)
            // If coming from AI Controls don't log telemetry, we are handling telemetry there
            if !(action.toggledViaAIControls ?? false) {
                SettingsTelemetry().changedSetting(
                    PrefsKeys.Settings.translationsFeature,
                    to: "\(newValue)",
                    from: "\(current)"
                )
            }
            store.dispatch(TranslationsAction(
                isTranslationsEnabled: newValue,
                translationConfiguration: TranslationConfiguration(prefs: prefs, isUserSettingEnabled: newValue),
                windowUUID: action.windowUUID,
                actionType: TranslationsActionType.didTranslationSettingsChange
            ))
            if !newValue {
                resetStorageTask?.cancel()
                resetStorageTask = Task { [modelsFetcher] in
                    await modelsFetcher.resetStorage()
                }
            }
        case TranslationSettingsViewActionType.toggleAutoTranslate:
            let newValue = !isAutoTranslateEnabled
            prefs.setBool(newValue, forKey: PrefsKeys.Settings.translationAutoTranslate)
            SettingsTelemetry().changedSetting(
                PrefsKeys.Settings.translationAutoTranslate,
                to: "\(newValue)",
                from: "\(!newValue)"
            )
            store.dispatch(TranslationSettingsMiddlewareAction(
                isAutoTranslateEnabled: newValue,
                windowUUID: action.windowUUID,
                actionType: TranslationSettingsMiddlewareActionType.didUpdateSettings
            ))
            if newValue {
                store.dispatch(TranslationsAction(
                    translationConfiguration: TranslationConfiguration(prefs: prefs),
                    windowUUID: action.windowUUID,
                    actionType: TranslationsActionType.didTranslationSettingsChange
                ))
            }

        case TranslationSettingsViewActionType.addLanguage:
            guard let code = action.languageCode else { break }
            let updated = manager.addLanguage(code)
            let preferred = buildLanguageDetails(from: updated)
            let supported = translationState?.supportedLanguages ?? []
            store.dispatch(TranslationSettingsMiddlewareAction(
                preferredLanguages: preferred,
                availableLanguages: buildAvailableLanguages(preferred: updated, supported: supported),
                windowUUID: action.windowUUID,
                actionType: TranslationSettingsMiddlewareActionType.didUpdateSettings
            ))

        case TranslationSettingsViewActionType.saveLanguages:
            guard let languages = action.languages else { break }
            manager.save(languages: languages)
            let preferred = buildLanguageDetails(from: languages)
            let supported = translationState?.supportedLanguages ?? []
            store.dispatch(TranslationSettingsMiddlewareAction(
                preferredLanguages: preferred,
                availableLanguages: buildAvailableLanguages(preferred: languages, supported: supported),
                windowUUID: action.windowUUID,
                actionType: TranslationSettingsMiddlewareActionType.didUpdateSettings
            ))

        default:
            break
        }
    }

    private func loadSettings(windowUUID: WindowUUID) async {
        let supported = await modelsFetcher.fetchSupportedTargetLanguages()
        let codes = manager.preferredLanguages(supportedTargetLanguages: supported)
        let isEnabled = prefs.boolForKey(PrefsKeys.Settings.translationsFeature) ?? true
        let isAutoTranslateEnabled = prefs.boolForKey(PrefsKeys.Settings.translationAutoTranslate) ?? false
        let preferred = buildLanguageDetails(from: codes)
        let available = buildAvailableLanguages(preferred: codes, supported: supported)
        store.dispatch(TranslationSettingsMiddlewareAction(
            isTranslationsEnabled: isEnabled,
            isAutoTranslateEnabled: isAutoTranslateEnabled,
            preferredLanguages: preferred,
            supportedLanguages: supported,
            availableLanguages: available,
            windowUUID: windowUUID,
            actionType: TranslationSettingsMiddlewareActionType.didLoadSettings
        ))
    }

    private func buildAvailableLanguages(preferred: [String], supported: [String]) -> [String] {
        let preferredSet = Set(preferred)
        return supported
            .filter { !preferredSet.contains($0) }
            .sorted { [localeProvider] lhs, rhs in
                let lhsName = localeProvider.nativeLanguageName(for: lhs)
                let rhsName = localeProvider.nativeLanguageName(for: rhs)
                return lhsName.localizedCaseInsensitiveCompare(rhsName) == .orderedAscending
            }
    }

    private func buildLanguageDetails(from codes: [String]) -> [PreferredLanguageDetails] {
        let deviceCode = localeProvider.current.language.languageCode?.identifier ?? ""
        return codes.map { code in
            let native = localeProvider.nativeLanguageName(for: code)
            let localized = localeProvider.localizedLanguageName(for: code)
            let isDeviceLanguage = code == deviceCode
            let subtitle: String? = isDeviceLanguage
                ? .Settings.Translation.PreferredLanguages.DeviceLanguage
                : (native == localized ? nil : localized)
            return PreferredLanguageDetails(
                code: code, mainText: native, subtitleText: subtitle, isDeviceLanguage: isDeviceLanguage
            )
        }
    }
}
