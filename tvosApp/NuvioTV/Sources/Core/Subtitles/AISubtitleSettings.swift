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

    static func apiKey(
        for provider: AISubtitleProvider,
        defaults: UserDefaults = ProfileSettings.current
    ) -> String {
        let scope = ProfileSettings.activeProfileScope
        if provider == .gemini {
            return migrateLegacyKey(from: defaults, profileScope: scope)
        }
        return read(for: provider, profileScope: scope) ?? ""
    }

    /// Moves a legacy UserDefaults key into the named Keychain namespace. This
    /// is internal so profile activation can migrate the pre-profile store
    /// before its value is intentionally excluded from settings copies.
    @discardableResult
    static func migrateLegacyKey(from defaults: UserDefaults, profileScope: String) -> String {
        if let secureKey = read(for: .gemini, profileScope: profileScope) {
            if defaults.object(forKey: SettingsKey.aiSubtitlesGeminiAPIKey) != nil {
                defaults.removeObject(forKey: SettingsKey.aiSubtitlesGeminiAPIKey)
            }
            return secureKey
        }
        let legacyKey = (defaults.string(forKey: SettingsKey.aiSubtitlesGeminiAPIKey) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !legacyKey.isEmpty else { return "" }
        guard save(legacyKey, for: .gemini, profileScope: profileScope) else { return "" }
        defaults.removeObject(forKey: SettingsKey.aiSubtitlesGeminiAPIKey)
        return legacyKey
    }

    @discardableResult
    static func save(
        _ key: String,
        for provider: AISubtitleProvider,
        profileScope: String = ProfileSettings.activeProfileScope
    ) -> Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return remove(for: provider, profileScope: profileScope)
        }

        let account = accountKey(for: provider, profileScope: profileScope)
        let data = Data(trimmed.utf8)
        var addQuery = keychainQuery(for: provider, profileScope: profileScope)
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        addQuery[kSecValueData as String] = data
        let status = SecItemAdd(addQuery as CFDictionary, nil)
        let succeeded: Bool
        if status == errSecDuplicateItem {
            succeeded = SecItemUpdate(
                keychainQuery(for: provider, profileScope: profileScope) as CFDictionary,
                [kSecValueData as String: data] as CFDictionary
            ) == errSecSuccess
        } else {
            succeeded = status == errSecSuccess
        }
        if succeeded {
            lock.withLock {
                cachedValues[account] = trimmed
                missingAccounts.remove(account)
            }
        }
        return succeeded
    }

    @discardableResult
    static func remove(
        for provider: AISubtitleProvider,
        profileScope: String = ProfileSettings.activeProfileScope
    ) -> Bool {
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
    static func remove(profileScope: String = ProfileSettings.activeProfileScope) -> Bool {
        AISubtitleProvider.allCases.reduce(true) { result, provider in
            remove(for: provider, profileScope: profileScope) && result
        }
    }

    private static func accountKey(for provider: AISubtitleProvider, profileScope: String) -> String {
        "\(provider.rawValue.lowercased()).\(profileScope)"
    }

    private static func read(for provider: AISubtitleProvider, profileScope: String) -> String? {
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

    static func current(defaults: UserDefaults = ProfileSettings.current) -> Self {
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
            apiKey: AISubtitleKeyStore.apiKey(for: provider, defaults: defaults),
            model: model,
            targetLanguage: configuredTarget == "Preferred Subtitle" ? preferredLanguage : configuredTarget,
            autoSelect: defaults.object(forKey: SettingsKey.aiSubtitlesAutoSelect) as? Bool ?? true,
            stripHearingImpaired: defaults.object(forKey: SettingsKey.aiSubtitlesStripHearingImpaired) as? Bool ?? true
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
