import Foundation
import Security

enum AISubtitleProvider: String, CaseIterable, Identifiable {
    case gemini = "Gemini"
    case openRouter = "OpenRouter"

    var id: String { rawValue }

    var setupSubtitle: String {
        switch self {
        case .gemini:
            return L10n.string(
                "settings_ai_subtitles_gemini_setup_subtitle",
                fallback: "Create a free key in Google AI Studio; it stays on this Apple TV"
            )
        case .openRouter:
            return L10n.string(
                "settings_ai_subtitles_openrouter_setup_subtitle",
                fallback: "Use an OpenRouter API key; it stays on this Apple TV"
            )
        }
    }

    var apiKeyTitle: String {
        L10n.format("settings_ai_subtitles_provider_api_key_title", fallback: "%@ API Key", rawValue)
    }

    var apiKeySubtitle: String {
        switch self {
        case .gemini:
            return L10n.string(
                "settings_ai_subtitles_gemini_api_key_subtitle",
                fallback: "Paste a Google AI Studio API key"
            )
        case .openRouter:
            return L10n.string(
                "settings_ai_subtitles_openrouter_api_key_subtitle",
                fallback: "Paste an OpenRouter API key"
            )
        }
    }

    var privacyDescription: String {
        switch self {
        case .gemini:
            return L10n.string(
                "settings_ai_subtitles_gemini_privacy_description",
                fallback: "Gemini translates subtitle cues as they appear. Your key and subtitle text are sent directly to Google only while this feature is on."
            )
        case .openRouter:
            return L10n.string(
                "settings_ai_subtitles_openrouter_privacy_description",
                fallback: "OpenRouter translates subtitle cues as they appear. Your key and subtitle text are sent to OpenRouter and its selected model provider only while this feature is on."
            )
        }
    }
}

/// Device-local AI subtitle credentials. The non-secret enable/model
/// preferences remain per-profile in UserDefaults, while keys stay in Keychain.
enum AISubtitleKeyStore {
    /// Fork (FlowNet TV): read by `ProfileDataEraser` to remove a deleted profile's items.
    static let service = "com.nuvio.tv.ai-subtitles"
    private static let lock = NSLock()
    private static var cachedValues: [String: String] = [:]
    private static var missingAccounts: Set<String> = []

    /// Fork (FlowNet TV): forgets what was read from the Keychain, after Local Account items moved.
    static func forgetCachedValues() {
        lock.lock(); cachedValues.removeAll(); missingAccounts.removeAll(); lock.unlock()
    }

    static func apiKey(for provider: AISubtitleProvider, profileID: String?) -> String {
        if provider == .gemini { return migrateLegacyKey(profileID: profileID) }
        return read(for: provider, profileScope: profileID ?? "default") ?? ""
    }

    /// Moves a legacy preference to the same owner's Keychain before removing the preference.
    @discardableResult
    static func migrateLegacyKey(profileID: String?) -> String {
        let scope = profileID ?? "default"
        let defaults = ProfileSettings.store(for: profileID)
        let key = SettingsKey.aiSubtitlesGeminiAPIKey
        guard defaults.object(forKey: key) != nil else {
            return read(for: .gemini, profileScope: scope) ?? ""
        }

        var migrated = ""
        let kept = ProfileRetirement.commit(owner: scope) {
            if let secureKey = readKey(for: .gemini, profileScope: scope) {
                migrated = secureKey
            } else {
                let legacyKey = (defaults.string(forKey: key) ?? "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !legacyKey.isEmpty, write(legacyKey, for: .gemini, profileScope: scope) else { return false }
                migrated = legacyKey
            }
            defaults.removeObject(forKey: key)
            return true
        } undo: {
            forgetCachedValues(profileScope: scope)
        }
        return kept ? migrated : ""
    }

    @discardableResult
    static func save(_ key: String, for provider: AISubtitleProvider, profileScope: String) -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        return ProfileRetirement.commit(owner: profileScope) {
            if trimmed.isEmpty { return delete(for: provider, profileScope: profileScope) }
            return write(trimmed, for: provider, profileScope: profileScope)
        } undo: {
            forgetCachedValues(profileScope: profileScope)
        }
    }

    private static func write(_ key: String, for provider: AISubtitleProvider, profileScope: String) -> Bool {
        let account = accountKey(for: provider, profileScope: profileScope)
        let data = Data(key.utf8)
        let query = keychainQuery(for: provider, profileScope: profileScope)
        var add = query
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        add[kSecValueData as String] = data
        let status = SecItemAdd(add as CFDictionary, nil)
        let succeeded = status == errSecDuplicateItem
            ? SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary) == errSecSuccess
            : status == errSecSuccess
        if succeeded {
            lock.withLock {
                cachedValues[account] = key
                missingAccounts.remove(account)
            }
        }
        return succeeded
    }

    private static func delete(for provider: AISubtitleProvider, profileScope: String) -> Bool {
        let account = accountKey(for: provider, profileScope: profileScope)
        let status = SecItemDelete(keychainQuery(for: provider, profileScope: profileScope) as CFDictionary)
        let succeeded = status == errSecSuccess || status == errSecItemNotFound
        if succeeded {
            lock.withLock {
                cachedValues.removeValue(forKey: account)
                missingAccounts.insert(account)
            }
        }
        return succeeded
    }

    @discardableResult
    static func remove(profileScope: String) -> Bool {
        ProfileRetirement.commit(owner: profileScope) {
            AISubtitleProvider.allCases.reduce(true) { result, provider in
                delete(for: provider, profileScope: profileScope) && result
            }
        } undo: {
            forgetCachedValues(profileScope: profileScope)
        }
    }

    static func forgetCachedValues(profileScope: String) {
        lock.withLock {
            for provider in AISubtitleProvider.allCases {
                let account = accountKey(for: provider, profileScope: profileScope)
                cachedValues.removeValue(forKey: account)
                missingAccounts.remove(account)
            }
        }
    }

    private static func accountKey(for provider: AISubtitleProvider, profileScope: String) -> String {
        "\(provider.rawValue.lowercased()).\(profileScope)"
    }

    static func read(for provider: AISubtitleProvider, profileScope: String) -> String? {
        var value: String?
        let available = ProfileRetirement.commit(owner: profileScope) {
            value = readKey(for: provider, profileScope: profileScope)
            return true
        } undo: {
            forgetCachedValues(profileScope: profileScope)
        }
        return available ? value : nil
    }

    private static func readKey(for provider: AISubtitleProvider, profileScope: String) -> String? {
        let account = accountKey(for: provider, profileScope: profileScope)
        if let cached = lock.withLock({ () -> String?? in
            if let value = cachedValues[account] { return .some(value) }
            if missingAccounts.contains(account) { return .some(nil) }
            return nil
        }) {
            return cached
        }
        var query = keychainQuery(for: provider, profileScope: profileScope)
        query[kSecReturnData as String] = kCFBooleanTrue
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound {
            lock.withLock {
                cachedValues.removeValue(forKey: account)
                missingAccounts.insert(account)
            }
            return nil
        }
        guard status == errSecSuccess,
              let data = item as? Data,
              let trimmed = String(data: data, encoding: .utf8)?
                  .trimmingCharacters(in: .whitespacesAndNewlines) else {
            return nil
        }
        lock.withLock {
            cachedValues[account] = trimmed
            missingAccounts.remove(account)
        }
        return trimmed
    }

    private static func keychainQuery(
        for provider: AISubtitleProvider,
        profileScope: String
    ) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: accountKey(for: provider, profileScope: profileScope)
        ]
    }
}

/// Runtime configuration shared by the settings screen and the player cue
/// translator. The key remains device-local; it is never included in profile
/// sync payloads.
struct AISubtitleTranslationSettings: Equatable {
    static let defaultModel = "gemini-3.6-flash"
    /// Gemini and Gemma models that support the Gemini API's
    /// `generateContent` endpoint used for subtitle translation.
    static let availableModels = [
        "gemini-3.6-flash",
        "gemini-3.5-flash-lite",
        "gemini-3.1-flash-lite",
        "gemma-4-26b-a4b-it",
        "gemma-4-31b-it"
    ]
    /// Qwen 3.7 Flash: fast, cheap and run without reasoning, which keeps live
    /// translation quick. qwen/qwen3.7-flash is being retired.
    static let defaultOpenRouterModel = "qwen/qwen3.7-flash"

    let isEnabled: Bool
    let provider: AISubtitleProvider
    let apiKey: String
    let model: String
    let targetLanguage: String
    let autoSelect: Bool
    let stripHearingImpaired: Bool

    let profileScope: String

    static let optionKeys: Set<String> = [
        SettingsKey.aiSubtitlesEnabled, SettingsKey.aiSubtitlesProvider, SettingsKey.aiSubtitlesGeminiAPIKey,
        SettingsKey.aiSubtitlesGeminiModel, SettingsKey.aiSubtitlesOpenRouterModel,
        SettingsKey.aiSubtitlesTargetLanguage, SettingsKey.aiSubtitlesAutoSelect, SettingsKey.aiSubtitlesStripHearingImpaired,
    ]

    @discardableResult
    static func saveOption(_ value: Any, forKey key: String, profileID: String?) -> Bool {
        guard optionKeys.contains(key), key != SettingsKey.aiSubtitlesGeminiAPIKey else { return false }
        return ProfileRetirement.commit(owner: profileID ?? "default") {
            ProfileSettings.store(for: profileID).set(value, forKey: key)
            return true
        } undo: {}
    }

    static func resetOptions(profileID: String?) {
        ProfileRetirement.commit(owner: profileID ?? "default") {
            let defaults = ProfileSettings.store(for: profileID)
            for key in optionKeys { defaults.removeObject(forKey: key) }
            return true
        } undo: {}
    }

    static func current(profileID: String? = ProfileSettings.activeProfileID) -> Self {
        let defaults = ProfileSettings.store(for: profileID)
        let preferredLanguage = SubtitleLanguagePreferences.orderedFromDefaults(defaults: defaults).first
            ?? SubtitleLanguagePreferences.preferredAudioLanguage(defaults: defaults)
            ?? "English"
        let configuredTarget = defaults.string(forKey: SettingsKey.aiSubtitlesTargetLanguage) ?? "Preferred Subtitle"
        let provider = AISubtitleProvider(
            rawValue: defaults.string(forKey: SettingsKey.aiSubtitlesProvider) ?? ""
        ) ?? .gemini
        let model: String
        switch provider {
        case .gemini:
            model = normalizedModel(defaults.string(forKey: SettingsKey.aiSubtitlesGeminiModel))
        case .openRouter:
            model = normalizedOpenRouterModel(defaults.string(forKey: SettingsKey.aiSubtitlesOpenRouterModel))
        }
        return Self(
            isEnabled: defaults.bool(forKey: SettingsKey.aiSubtitlesEnabled),
            provider: provider,
            apiKey: AISubtitleKeyStore.apiKey(for: provider, profileID: profileID),
            model: model,
            targetLanguage: configuredTarget == "Preferred Subtitle" ? preferredLanguage : configuredTarget,
            autoSelect: defaults.object(forKey: SettingsKey.aiSubtitlesAutoSelect) as? Bool ?? true,
            stripHearingImpaired: defaults.object(forKey: SettingsKey.aiSubtitlesStripHearingImpaired) as? Bool ?? true,
            profileScope: profileID ?? "default"
        )
    }

    static func normalizedModel(_ storedModel: String?) -> String {
        let model = (storedModel ?? defaultModel).trimmingCharacters(in: .whitespacesAndNewlines)
        return availableModels.contains(model) ? model : defaultModel
    }

    /// OpenRouter models offered for live translation: (model id, name shown).
    /// Qwen and Claude Haiku run without reasoning, so cues come back quickly;
    /// Gemini 3.6 Flash uses minimal reasoning.
    static let availableOpenRouterModels: [(id: String, name: String)] = [
        ("qwen/qwen3.7-flash", "Qwen 3.7 Flash"),
        ("anthropic/claude-haiku-4.5", "Claude Haiku 4.5"),
        ("google/gemini-3.6-flash", "Gemini 3.6 Flash"),
    ]

    /// The stored model when it is on the list; otherwise, including a model
    /// typed in an older version, the default.
    static func normalizedOpenRouterModel(_ storedModel: String?) -> String {
        let model = (storedModel ?? defaultOpenRouterModel).trimmingCharacters(in: .whitespacesAndNewlines)
        return availableOpenRouterModels.contains { $0.id == model } ? model : defaultOpenRouterModel
    }

    var cacheModelIdentifier: String { "\(provider.rawValue):\(model)" }
}
