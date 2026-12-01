import SwiftUI

struct AISubtitleOptionsSheet: View {
    let accentColor: Color

    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.amoled) private var amoled = false
    @AppStorage(SettingsKey.bodyColor) private var bodyColor = SettingsBackground.charcoal.rawValue
    @AppStorage(SettingsKey.aiSubtitlesEnabled) private var isEnabled = false
    @AppStorage(SettingsKey.aiSubtitlesProvider) private var provider = AISubtitleProvider.gemini.rawValue
    @AppStorage(SettingsKey.aiSubtitlesGeminiModel) private var geminiModel = AISubtitleTranslationSettings.defaultModel
    @AppStorage(SettingsKey.aiSubtitlesOpenRouterModel) private var openRouterModel = AISubtitleTranslationSettings.defaultOpenRouterModel
    @AppStorage(SettingsKey.aiSubtitlesTargetLanguage) private var targetLanguage = "Preferred Subtitle"
    @AppStorage(SettingsKey.aiSubtitlesAutoSelect) private var autoSelect = true
    @AppStorage(SettingsKey.aiSubtitlesStripHearingImpaired) private var stripHearingImpaired = true
    @State private var apiKey = ""
    @State private var isKeyStored = false
    @State private var keyStorageError: String?

    private let providers = AISubtitleProvider.allCases.map(\.rawValue)
    private let geminiModels = AISubtitleTranslationSettings.availableModels
    private let languages = ["Preferred Subtitle"] + SubtitleLanguagePreferences.supportedLanguages

    var body: some View {
        ZStack {
            Color.nuvioBackground(amoled: amoled, body: bodyColor)
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(L10n.string("settings_ai_subtitles_title", fallback: "AI Subtitle Translation"))
                            .font(.system(size: 36, weight: .bold))
                            .foregroundColor(.white)
                        Text(selectedProvider.privacyDescription)
                            .font(.system(size: 20, weight: .medium))
                            .foregroundColor(.white.opacity(0.62))
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    SettingsGroup(
                        title: L10n.string("settings_ai_subtitles_group_provider", fallback: "AI Provider"),
                        subtitle: selectedProvider.setupSubtitle
                    ) {
                        SettingsOptionRow(
                            title: L10n.string("settings_ai_subtitles_provider", fallback: "Provider"),
                            subtitle: L10n.string("settings_ai_subtitles_provider_subtitle", fallback: "Choose where subtitle text is translated"),
                            selection: $provider,
                            options: providers,
                            accentColor: accentColor
                        )

                        SettingsNativeTextFieldRow(
                            title: selectedProvider.apiKeyTitle,
                            subtitle: selectedProvider.apiKeySubtitle,
                            placeholder: L10n.string("debrid_not_set", fallback: "Not set"),
                            text: $apiKey,
                            isSecure: true,
                            onCommit: persistKey
                        )

                        Text(L10n.string(
                            "settings_ai_subtitles_keyboard_hint",
                            fallback: "Use the Apple TV keyboard or a paired iPhone keyboard. Your key is stored securely in this Apple TV's Keychain."
                        ))
                        .font(.system(size: 17, weight: .medium))
                        .foregroundColor(.white.opacity(0.56))
                        .fixedSize(horizontal: false, vertical: true)

                        if let keyStorageError {
                            Text(keyStorageError)
                                .font(.system(size: 17, weight: .medium))
                                .foregroundColor(.red.opacity(0.9))
                        }

                        if selectedProvider == .gemini {
                            SettingsOptionRow(
                                title: L10n.string("settings_ai_subtitles_gemini_model", fallback: "Gemini Model"),
                                subtitle: L10n.string(
                                    "settings_ai_subtitles_gemini_model_subtitle",
                                    fallback: "Compact Gemini and Gemma models keep translations fast and affordable"
                                ),
                                selection: $geminiModel,
                                options: geminiModels,
                                accentColor: accentColor
                            )
                        } else {
                            // Chosen from a list of models known to work, never typed.
                            let models = AISubtitleTranslationSettings.availableOpenRouterModels
                            SettingsOptionRow(
                                title: L10n.string("settings_ai_subtitles_openrouter_model", fallback: "OpenRouter Model"),
                                subtitle: L10n.string(
                                    "settings_ai_subtitles_openrouter_model_choose",
                                    fallback: "Choose which model translates subtitles"
                                ),
                                selection: Binding(
                                    get: { AISubtitleTranslationSettings.normalizedOpenRouterModel(openRouterModel) },
                                    set: { openRouterModel = $0 }
                                ),
                                options: models.map(\.id),
                                accentColor: accentColor,
                                optionLabel: { id in models.first { $0.id == id }?.name ?? id }
                            )
                        }

                        SettingsToggleRow(
                            title: L10n.string("settings_ai_subtitles_enable", fallback: "Enable AI Translation"),
                            subtitle: L10n.string(
                                "settings_ai_subtitles_enable_subtitle",
                                fallback: "Off by default. When off, no subtitle text leaves this Apple TV."
                            ),
                            isOn: $isEnabled,
                            accentColor: accentColor,
                            isAvailable: hasAPIKey
                        )
                    }

                    if translationControlsEnabled {
                        SettingsGroup(
                            title: L10n.string("settings_ai_subtitles_group_translation", fallback: "Translation"),
                            subtitle: L10n.string("settings_ai_subtitles_group_translation_subtitle", fallback: "Choose how live translated subtitles behave")
                        ) {
                            SettingsOptionRow(
                                title: L10n.string("settings_ai_subtitles_translate_to", fallback: "Translate To"),
                                subtitle: L10n.string(
                                    "settings_ai_subtitles_translate_to_subtitle",
                                    fallback: "Preferred Subtitle follows the first preferred subtitle language"
                                ),
                                selection: $targetLanguage,
                                options: languages,
                                accentColor: accentColor
                            )

                            SettingsToggleRow(
                                title: L10n.string("settings_ai_subtitles_auto_select", fallback: "Auto-select Mode"),
                                subtitle: L10n.string(
                                    "settings_ai_subtitles_auto_select_subtitle",
                                    fallback: "Start translating automatically on compatible playback"
                                ),
                                isOn: $autoSelect,
                                accentColor: accentColor,
                                enabled: true
                            )

                            SettingsToggleRow(
                                title: L10n.string("settings_ai_subtitles_strip_annotations", fallback: "Strip Hearing-impaired Annotations"),
                                subtitle: L10n.string(
                                    "settings_ai_subtitles_strip_annotations_subtitle",
                                    fallback: "Remove sound and music annotations from translated text"
                                ),
                                isOn: $stripHearingImpaired,
                                accentColor: accentColor,
                                enabled: true
                            )
                        }
                    }
                }
                .frame(width: 1_000, alignment: .leading)
                .padding(.horizontal, 52)
                .padding(.vertical, 38)
            }
            .focusSection()
        }
        .onAppear(perform: loadKey)
        .onChange(of: apiKey) { _, _ in
            persistKey()
        }
        .onChange(of: provider) { _, _ in
            keyStorageError = nil
            loadKey()
        }
        .onExitCommand { dismiss() }
    }

    private var hasAPIKey: Bool {
        isKeyStored && !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var translationControlsEnabled: Bool {
        isEnabled && hasAPIKey
    }

    private var selectedProvider: AISubtitleProvider {
        AISubtitleProvider(rawValue: provider) ?? .gemini
    }

    private func loadKey() {
        provider = selectedProvider.rawValue
        apiKey = AISubtitleKeyStore.apiKey(for: selectedProvider)
        isKeyStored = !apiKey.isEmpty
        geminiModel = AISubtitleTranslationSettings.normalizedModel(geminiModel)
        normalizeOpenRouterModel()
    }

    private func persistKey() {
        let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if apiKey != trimmed {
            apiKey = trimmed
            return
        }
        isKeyStored = AISubtitleKeyStore.save(trimmed, for: selectedProvider)
        keyStorageError = isKeyStored || trimmed.isEmpty
            ? nil
            : "This Apple TV could not save the \(selectedProvider.rawValue) API key securely."
        if !hasAPIKey { isEnabled = false }
    }

    private func normalizeOpenRouterModel() {
        openRouterModel = AISubtitleTranslationSettings.normalizedOpenRouterModel(openRouterModel)
    }
}
