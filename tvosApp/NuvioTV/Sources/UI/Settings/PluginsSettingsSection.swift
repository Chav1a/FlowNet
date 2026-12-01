import SwiftUI

/// Settings → Integrations → Plugins: repositories added by their
/// `manifest.json` link (as on Android), their providers, and each provider's
/// own settings form. The repository list syncs with the Nuvio account.
struct PluginsSettingsSection: View {
    let accentColor: Color

    @ObservedObject private var store = PluginStore.shared
    @State private var manifestURLInput = ""
    @State private var addStatus: String?
    @State private var addFailed = false
    @State private var isAdding = false
    @State private var settingsScraper: PluginScraperRecord?
    @State private var logScraper: PluginScraperRecord?
    @State private var testScraper: PluginScraperRecord?
    @State private var showingWebSetup = false
    @State private var syncSettingsToAccount = PluginSettingsSync.syncChoice() ?? false

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            SettingsGroup(
                title: L10n.string("tvos_settings_plugins", fallback: "Plugins"),
                subtitle: L10n.string(
                    "tvos_settings_plugins_group_subtitle",
                    fallback: "Providers written in JavaScript that run on this Apple TV. The repository list syncs with your Nuvio account; provider settings stay on this device."
                )
            ) {
                SettingsTextFieldRow(
                    title: L10n.string("tvos_settings_plugin_repository_url", fallback: "Repository URL"),
                    subtitle: addStatus ?? L10n.string(
                        "tvos_settings_plugin_repository_url_subtitle",
                        fallback: "Paste the link to a plugin manifest.json — a GitHub link works too"
                    ),
                    placeholder: isAdding
                        ? L10n.string("tvos_settings_plugin_adding", fallback: "Adding…")
                        : "https://.../manifest.json",
                    text: $manifestURLInput,
                    fieldWidth: 560,
                    onCommit: addRepository
                )
                .settingsEntryAnchor()

                SettingsToggleRow(
                    title: L10n.string("tvos_settings_plugins_enabled", fallback: "Use Plugins"),
                    subtitle: L10n.string(
                        "tvos_settings_plugins_enabled_subtitle",
                        fallback: "Ask the enabled providers for streams and subtitles next to your add-ons"
                    ),
                    isOn: Binding(
                        get: { store.state.pluginsEnabled },
                        set: { store.setPluginsEnabled($0) }
                    ),
                    accentColor: accentColor
                )

                SettingsToggleRow(
                    title: L10n.string("tvos_settings_plugins_auto_update", fallback: "Update Automatically"),
                    subtitle: L10n.string(
                        "tvos_settings_plugins_auto_update_subtitle",
                        fallback: "Download new versions of the repositories at most once a day, when FlowNet starts"
                    ),
                    isOn: Binding(
                        get: { store.autoUpdates },
                        set: { store.setAutoUpdates($0) }
                    ),
                    accentColor: accentColor
                )

                // Written only from the toggle: a profile that never chose leaves
                // the account's copy alone (see PluginSettingsSync).
                SettingsToggleRow(
                    title: L10n.string("tvos_settings_plugins_sync", fallback: "Save to Nuvio Account"),
                    subtitle: L10n.string(
                        "tvos_settings_plugins_sync_subtitle",
                        fallback: "Keep the providers' settings, API keys and passwords included, in this profile of your Nuvio account, so a reinstall or another Apple TV gets them back. Stored like debrid keys. Turning it off removes them from the account."
                    ),
                    isOn: Binding(
                        get: { syncSettingsToAccount },
                        set: { value in
                            syncSettingsToAccount = value
                            PluginSettingsSync.setSyncChoice(value)
                        }
                    ),
                    accentColor: accentColor
                )

                SettingsActionRow(
                    title: L10n.string("tvos_settings_plugins_web_setup", fallback: "Set Up from a Computer"),
                    subtitle: L10n.string(
                        "tvos_settings_plugins_web_setup_subtitle",
                        fallback: "Add repositories, enter API keys, test providers and read their logs in a browser on the same network"
                    ),
                    value: L10n.string("tvos_settings_plugins_web_setup_action", fallback: "Open"),
                    accentColor: accentColor
                ) {
                    showingWebSetup = true
                }
            }

            ForEach(Array(store.state.repositories.enumerated()), id: \.element.id) { index, repository in
                SettingsGroup(title: repository.name, subtitle: subtitle(for: repository)) {
                    HStack(spacing: 14) {
                        SettingsActionRow(
                            title: L10n.string("tvos_settings_plugin_update", fallback: "Update Repository"),
                            subtitle: repository.manifestURL,
                            value: store.refreshing.contains(repository.manifestURL)
                                ? L10n.string("tvos_settings_plugin_updating", fallback: "Updating…")
                                : L10n.string("tvos_settings_plugin_update_action", fallback: "Update"),
                            accentColor: accentColor
                        ) {
                            Task { await store.refreshRepository(repository.manifestURL) }
                        }
                        AddonReorderButton(systemImage: "trash", disabled: false) {
                            store.removeRepository(repository.manifestURL)
                        }
                        AddonReorderButton(systemImage: "chevron.up", disabled: index == 0) {
                            store.moveRepository(repository.manifestURL, up: true)
                        }
                        AddonReorderButton(
                            systemImage: "chevron.down",
                            disabled: index == store.state.repositories.count - 1
                        ) {
                            store.moveRepository(repository.manifestURL, up: false)
                        }
                    }

                    SettingsToggleRow(
                        title: L10n.string("tvos_settings_plugin_developer_mode", fallback: "Developer Mode"),
                        subtitle: L10n.string(
                            "tvos_settings_plugin_developer_mode_subtitle",
                            fallback: "Download the providers' code again before every search, so changes show without updating the repository"
                        ),
                        isOn: Binding(
                            get: { repository.alwaysReload == true },
                            set: { store.setAlwaysReload(repository.manifestURL, enabled: $0) }
                        ),
                        accentColor: accentColor
                    )

                    ForEach(store.state.scrapers.filter { $0.repositoryURL == repository.manifestURL }) { scraper in
                        PluginScraperSettingsRow(
                            scraper: scraper,
                            accentColor: accentColor,
                            onToggle: { store.setScraperEnabled(scraper.id, enabled: !scraper.enabled) },
                            onSettings: { settingsScraper = scraper },
                            onTest: { testScraper = scraper },
                            onLogs: { logScraper = scraper }
                        )
                    }
                }
            }
        }
        .onAppear {
            store.ensureLoaded()
            syncSettingsToAccount = PluginSettingsSync.syncChoice() ?? false
        }
        .onReceive(NotificationCenter.default.publisher(for: PluginSettingsSync.syncedFromAccountNotification)) { _ in
            // An account pull may have turned the choice on or off.
            syncSettingsToAccount = PluginSettingsSync.syncChoice() ?? false
        }
        .sheet(item: $settingsScraper) { scraper in
            PluginScraperSettingsSheet(scraper: scraper, accentColor: accentColor)
                .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .sheet(item: $logScraper) { scraper in
            PluginLogSheet(scraper: scraper, accentColor: accentColor)
                .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .sheet(item: $testScraper) { scraper in
            PluginTestSheet(scraper: scraper, accentColor: accentColor)
                .modifier(ClearPresentationBackgroundIfAvailable())
        }
        .sheet(isPresented: $showingWebSetup) {
            PluginWebSetupSheet(accentColor: accentColor)
                .modifier(ClearPresentationBackgroundIfAvailable())
        }
    }

    private func subtitle(for repository: PluginRepositoryRecord) -> String {
        var parts: [String] = []
        if let version = repository.version, !version.isEmpty { parts.append("v\(version)") }
        if let author = repository.author, !author.isEmpty { parts.append(author) }
        parts.append(settingsCountSummary(repository.scraperCount, singular: "provider", plural: "providers"))
        var text = parts.joined(separator: " · ")
        if let description = repository.description, !description.isEmpty { text += "\n" + description }
        if let error = repository.errorMessage, !error.isEmpty { text += "\n⚠︎ " + error }
        return text
    }

    private func addRepository() {
        let input = manifestURLInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty, !isAdding else { return }
        isAdding = true
        addStatus = L10n.string("tvos_settings_plugin_adding", fallback: "Adding…")
        Task { @MainActor in
            defer { isAdding = false }
            do {
                let repository = try await store.addRepository(input)
                manifestURLInput = ""
                addFailed = false
                addStatus = L10n.format(
                    "tvos_settings_plugin_added",
                    fallback: "Added %@",
                    repository.name
                )
            } catch is CancellationError {
                addStatus = nil
            } catch {
                addFailed = true
                addStatus = "✕ " + error.localizedDescription
            }
        }
    }
}

private struct PluginScraperSettingsRow: View {
    let scraper: PluginScraperRecord
    let accentColor: Color
    let onToggle: () -> Void
    let onSettings: () -> Void
    let onTest: () -> Void
    let onLogs: () -> Void

    @FocusState private var isFocused: Bool

    private var isActive: Bool { scraper.enabled && scraper.manifestEnabled }

    var body: some View {
        HStack(spacing: 14) {
            Button(action: onToggle) {
                SettingsRowShell(isFocused: isFocused, accentColor: accentColor) {
                    artwork

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(scraper.name)
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundColor(isActive ? .white : .white.opacity(0.46))
                                .lineLimit(1)
                            Text("v\(scraper.version)")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(.white.opacity(0.4))
                        }
                        Text(details)
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.white.opacity(isActive ? 0.56 : 0.36))
                            .lineLimit(2)
                    }

                    Spacer(minLength: 20)

                    Text(isActive
                         ? L10n.string("settings_fusion_badge_url_active", fallback: "Active")
                         : L10n.string("tvos_settings_disabled", fallback: "Disabled"))
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(isActive ? .white.opacity(0.7) : .white.opacity(0.42))
                        .lineLimit(1)
                }
            }
            .buttonStyle(PosterCardButtonStyle())
            .focused($isFocused)
            .focusEffectDisabledIfAvailable()
            .entryLockable()
            .disabled(!scraper.manifestEnabled)

            AddonReorderButton(systemImage: "gearshape", disabled: false, action: onSettings)
            AddonReorderButton(systemImage: "play.circle", disabled: false, action: onTest)
            AddonReorderButton(systemImage: "doc.text.magnifyingglass", disabled: false, action: onLogs)
        }
    }

    private var details: String {
        var parts: [String] = []
        let offers = PluginResourceNames.summary(scraper)
        if !offers.isEmpty { parts.append(offers) }
        let types = scraper.supportedTypes.map { $0 == "tv" ? "Series" : $0.capitalized }
        if !types.isEmpty { parts.append(types.joined(separator: ", ")) }
        if !scraper.contentLanguage.isEmpty { parts.append(scraper.contentLanguage.joined(separator: ", ").uppercased()) }
        if !scraper.description.isEmpty { parts.append(scraper.description) }
        if scraper.uploadedCode == true {
            parts.append(L10n.string("tvos_settings_plugin_uploaded_code", fallback: "Uploaded code"))
        }
        return parts.joined(separator: " · ")
    }

    private var artwork: some View {
        Group {
            if let logo = scraper.logo, let url = URL(string: logo) {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().aspectRatio(contentMode: .fit)
                    } else {
                        fallbackGlyph
                    }
                }
            } else {
                fallbackGlyph
            }
        }
        .frame(width: 48, height: 48)
        .opacity(isActive ? 1 : 0.42)
    }

    private var fallbackGlyph: some View {
        Image(systemName: "puzzlepiece.extension")
            .font(.system(size: 26))
            .foregroundColor(isActive ? accentColor : .white.opacity(0.38))
    }
}

/// A provider's own settings, built from the form its `onSettings()` returns
/// (text and password fields, choices, switches and notes, as on Android).
private struct PluginScraperSettingsSheet: View {
    let scraper: PluginScraperRecord
    let accentColor: Color

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = PluginStore.shared
    @State private var fields: [PluginSettingField] = []
    @State private var texts: [String: String] = [:]
    @State private var toggles: [String: Bool] = [:]
    @State private var isLoading = true
    @State private var loadError: String?
    @State private var canVerify = false
    @State private var status: String?
    @State private var isWorking = false

    var body: some View {
        SettingsFeatureSettingsSheet(
            title: scraper.name,
            subtitle: L10n.string(
                "tvos_settings_plugin_settings_subtitle",
                fallback: "Saved on this Apple TV only, for the active profile"
            )
        ) {
            VStack(alignment: .leading, spacing: 18) {
                // Fork (FlowNet TV): no "Through AIOStreams" switch; the built-in AIOStreams it
                // served is removed, and plugins always show their results here. See FORK.md.
                if isLoading {
                    SettingsInfoRow(
                        title: L10n.string("tvos_settings_plugin_settings_loading", fallback: "Loading the provider's settings…"),
                        value: ""
                    )
                } else if let loadError {
                    SettingsInfoRow(title: L10n.string("tvos_settings_plugin_settings_error", fallback: "Settings unavailable"), value: loadError, isDiagnostic: true)
                } else if fields.isEmpty {
                    SettingsInfoRow(
                        title: L10n.string("tvos_settings_plugin_settings_none", fallback: "This provider has no settings."),
                        value: ""
                    )
                } else {
                    ForEach(fields) { field in
                        fieldRow(field)
                    }

                    SettingsActionRow(
                        title: L10n.string("tvos_settings_plugin_settings_save", fallback: "Save"),
                        subtitle: status ?? L10n.string(
                            "tvos_settings_plugin_settings_save_subtitle",
                            fallback: "The provider uses the new values on its next search"
                        ),
                        value: isWorking ? "…" : L10n.string("tvos_settings_plugin_settings_save_action", fallback: "Save"),
                        accentColor: accentColor,
                        action: save
                    )

                    if canVerify {
                        SettingsActionRow(
                            title: L10n.string("tvos_settings_plugin_settings_verify", fallback: "Verify"),
                            subtitle: L10n.string(
                                "tvos_settings_plugin_settings_verify_subtitle",
                                fallback: "Let the provider check these values (keys, addresses) before you save"
                            ),
                            value: isWorking ? "…" : L10n.string("tvos_settings_plugin_settings_verify_action", fallback: "Verify"),
                            accentColor: accentColor,
                            action: verify
                        )
                    }
                }
            }
            .settingsEntryAnchor()
        }
        .task { await load() }
    }

    @ViewBuilder
    private func fieldRow(_ field: PluginSettingField) -> some View {
        switch field.kind {
        case .text(let isPassword, let placeholder):
            SettingsTextFieldRow(
                title: field.label,
                subtitle: field.description ?? "",
                placeholder: placeholder ?? L10n.string("debrid_not_set", fallback: "Not set"),
                text: Binding(
                    get: { texts[field.key] ?? "" },
                    set: { texts[field.key] = $0 }
                ),
                isSecure: isPassword,
                fieldWidth: 420
            )
        case .select(let options):
            SettingsChoiceRow(
                title: field.label,
                subtitle: field.description ?? "",
                selection: Binding(
                    get: { texts[field.key] ?? options.first?.value ?? "" },
                    set: { texts[field.key] = $0 }
                ),
                options: options.map(\.value),
                optionLabels: Dictionary(options.map { ($0.value, $0.label) }, uniquingKeysWith: { first, _ in first }),
                accentColor: accentColor
            )
        case .toggle:
            SettingsToggleRow(
                title: field.label,
                subtitle: field.description ?? "",
                isOn: Binding(
                    get: { toggles[field.key] ?? false },
                    set: { toggles[field.key] = $0 }
                ),
                accentColor: accentColor
            )
        case .info:
            VStack(alignment: .leading, spacing: 6) {
                if !field.label.isEmpty {
                    Text(field.label)
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundColor(.white)
                }
                if let description = field.description, !description.isEmpty {
                    Text(description)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(.white.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func load() async {
        isLoading = true
        let saved = PluginSettingsVault.settings(scraperID: scraper.id)
        do {
            let layout = try await PluginSettingsService.layout(for: scraper)
            var nextTexts: [String: String] = [:]
            var nextToggles: [String: Bool] = [:]
            for field in layout where !field.key.isEmpty {
                let value = saved[field.key]
                switch field.kind {
                case .toggle:
                    nextToggles[field.key] = (value as? Bool) ?? field.defaultBool ?? false
                case .text, .select:
                    nextTexts[field.key] = value.flatMap(PluginJSON.text) ?? field.defaultText ?? ""
                case .info:
                    break
                }
            }
            fields = layout
            texts = nextTexts
            toggles = nextToggles
            if let code = await PluginStore.shared.code(for: scraper) {
                canVerify = PluginSettingsService.hasVerify(code: code)
            }
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
        isLoading = false
    }

    private var currentValues: [String: Any] {
        var values = PluginSettingsVault.settings(scraperID: scraper.id)
        for field in fields where !field.key.isEmpty {
            switch field.kind {
            case .toggle:
                values[field.key] = toggles[field.key] ?? false
            case .text, .select:
                values[field.key] = (texts[field.key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            case .info:
                break
            }
        }
        return values
    }

    private func save() {
        guard !isWorking else { return }
        if PluginSettingsVault.save(currentValues, scraperID: scraper.id) {
            status = "✓ " + L10n.string("tvos_settings_plugin_settings_saved", fallback: "Saved")
            dismiss()
        } else {
            status = "✕ " + L10n.string("tvos_settings_plugin_settings_save_failed", fallback: "The settings could not be saved")
        }
    }

    private func verify() {
        guard !isWorking else { return }
        isWorking = true
        status = L10n.string("tvos_settings_plugin_settings_verifying", fallback: "Checking…")
        let values = currentValues
        Task { @MainActor in
            let result = await PluginSettingsService.verify(scraper: scraper, settings: values)
            isWorking = false
            if let result {
                status = (result.ok ? "✓ " : "✕ ") + result.message
            } else {
                status = L10n.string("tvos_settings_plugin_settings_no_verify", fallback: "This provider cannot check its settings")
            }
        }
    }
}

/// The provider's recent console output, to see why it found nothing.
private struct PluginLogSheet: View {
    let scraper: PluginScraperRecord
    let accentColor: Color

    @State private var entries: [PluginLogEntry] = []

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    var body: some View {
        SettingsFeatureSettingsSheet(
            title: L10n.format("tvos_settings_plugin_logs_title", fallback: "%@ Logs", scraper.name),
            subtitle: L10n.string(
                "tvos_settings_plugin_logs_subtitle",
                fallback: "The newest lines the provider wrote with console.log, its requests (blue, keys hidden) and how long each call took, on this Apple TV since the app started"
            )
        ) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    SettingsActionRow(
                        title: L10n.string("tvos_settings_plugin_logs_refresh", fallback: "Refresh"),
                        subtitle: settingsCountSummary(entries.count, singular: "line", plural: "lines"),
                        value: L10n.string("tvos_settings_plugin_logs_refresh_action", fallback: "Refresh"),
                        accentColor: accentColor
                    ) {
                        entries = PluginLogStore.shared.entries(for: scraper.id)
                    }
                    AddonReorderButton(systemImage: "trash", disabled: entries.isEmpty) {
                        PluginLogStore.shared.clear(scraper.id)
                        entries = []
                    }
                }

                ForEach(entries.reversed()) { entry in
                    PluginLogLine(entry: entry, time: Self.timeFormatter.string(from: entry.date))
                }
            }
            .settingsEntryAnchor()
        }
        .onAppear { entries = PluginLogStore.shared.entries(for: scraper.id) }
    }
}

private struct PluginLogLine: View {
    let entry: PluginLogEntry
    let time: String

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(time)
                .font(.system(size: 15, weight: .medium, design: .monospaced))
                .foregroundColor(.white.opacity(0.45))
            Text(entry.message)
                .font(.system(size: 16, weight: .regular, design: .monospaced))
                .foregroundColor(color)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(isFocused ? 0.16 : 0.05))
        )
        .focusable(true)
        .focused($isFocused)
    }

    private var color: Color {
        switch entry.level {
        case .error: return Color(red: 1, green: 0.55, blue: 0.5)
        case .warn: return Color(red: 1, green: 0.82, blue: 0.45)
        case .net: return Color(red: 0.55, green: 0.78, blue: 1).opacity(0.85)
        default: return .white.opacity(0.85)
        }
    }
}

/// "Test" next to a provider: one stream search for a sample movie or
/// episode, with what came back and what the provider logged meanwhile.
private struct PluginTestSheet: View {
    let scraper: PluginScraperRecord
    let accentColor: Color

    @State private var running: PluginTester.Sample?
    @State private var report: PluginTester.Report?

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    var body: some View {
        SettingsFeatureSettingsSheet(
            title: L10n.format("tvos_settings_plugin_test_title", fallback: "Test %@", scraper.name),
            subtitle: L10n.string(
                "tvos_settings_plugin_test_subtitle",
                fallback: "Asks the provider for everything it offers (streams, subtitles, catalogs, metadata, ratings) for a sample title, with its current settings"
            )
        ) {
            VStack(alignment: .leading, spacing: 14) {
                if scraper.supportedTypes.isEmpty || scraper.supportedTypes.contains("movie") {
                    sampleRow(
                        .movie,
                        title: L10n.string("tvos_settings_plugin_test_movie", fallback: "Movie"),
                        subtitle: "The Matrix · tt0133093"
                    )
                }
                if scraper.supportedTypes.isEmpty || scraper.supportedTypes.contains("tv") {
                    sampleRow(
                        .episode,
                        title: L10n.string("tvos_settings_plugin_test_episode", fallback: "Episode"),
                        subtitle: "Breaking Bad S1E1 · tt0903747"
                    )
                }

                if let report {
                    SettingsInfoRow(title: report.sample.label, value: report.summary, isDiagnostic: report.failed)

                    ForEach(Array(report.streams.prefix(30).enumerated()), id: \.offset) { _, stream in
                        PluginTestStreamRow(stream: stream)
                    }

                    ForEach(Array(report.subtitles.prefix(30).enumerated()), id: \.offset) { _, subtitle in
                        PluginTestSubtitleRow(subtitle: subtitle)
                    }

                    ForEach(Array(report.sections.enumerated()), id: \.offset) { _, section in
                        SettingsInfoRow(title: section.title, value: section.error ?? section.summary, isDiagnostic: section.error != nil)
                        ForEach(Array(section.lines.enumerated()), id: \.offset) { _, line in
                            PluginTestTextRow(text: line)
                        }
                    }

                    ForEach(report.log) { entry in
                        PluginLogLine(entry: entry, time: Self.timeFormatter.string(from: entry.date))
                    }
                }
            }
            .settingsEntryAnchor()
        }
    }

    private func sampleRow(_ sample: PluginTester.Sample, title: String, subtitle: String) -> some View {
        SettingsActionRow(
            title: title,
            subtitle: subtitle,
            value: running == sample
                ? L10n.string("tvos_settings_plugin_test_running", fallback: "Searching…")
                : L10n.string("tvos_settings_plugin_test_action", fallback: "Run"),
            accentColor: accentColor
        ) {
            guard running == nil else { return }
            running = sample
            Task { @MainActor in
                let result = await PluginTester.run(scraper, sample: sample)
                report = result
                running = nil
            }
        }
    }
}

private struct PluginTestStreamRow: View {
    let stream: NuvioStream

    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(stream.name ?? "—")
                .font(.system(size: 19, weight: .semibold))
                .foregroundColor(.white)
                .fixedSize(horizontal: false, vertical: true)
            if let description = stream.description, !description.isEmpty {
                Text(description)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white.opacity(0.58))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(isFocused ? 0.16 : 0.05))
        )
        .focusable(true)
        .focused($isFocused)
    }
}

private struct PluginTestTextRow: View {
    let text: String

    @FocusState private var isFocused: Bool

    var body: some View {
        Text(text)
            .font(.system(size: 17, weight: .medium))
            .foregroundColor(.white.opacity(0.8))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(isFocused ? 0.16 : 0.05))
            )
            .focusable(true)
            .focused($isFocused)
    }
}

private struct PluginTestSubtitleRow: View {
    let subtitle: NuvioSubtitle

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(subtitle.language.uppercased())
                .font(.system(size: 15, weight: .bold, design: .monospaced))
                .foregroundColor(.white.opacity(0.7))
                .frame(width: 70, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                Text(subtitle.label ?? subtitle.language)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(.white)
                    .fixedSize(horizontal: false, vertical: true)
                Text(URL(string: subtitle.url)?.host ?? subtitle.url)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundColor(.white.opacity(0.5))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.white.opacity(isFocused ? 0.16 : 0.05))
        )
        .focusable(true)
        .focused($isFocused)
    }
}

/// "Set Up from a Computer": runs `PluginWebServer` while open and shows its
/// address as a QR code and as text.
private struct PluginWebSetupSheet: View {
    let accentColor: Color

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var server = PluginWebServer.shared

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        formatter.dateStyle = .none
        return formatter
    }()

    var body: some View {
        SettingsFeatureSettingsSheet(
            title: L10n.string("tvos_settings_plugins_web_setup", fallback: "Set Up from a Computer"),
            subtitle: L10n.string(
                "tvos_settings_plugins_web_setup_sheet_subtitle",
                fallback: "Open this address in a browser on a computer or phone connected to the same network as this Apple TV"
            )
        ) {
            VStack(alignment: .leading, spacing: 26) {
                HStack(alignment: .center, spacing: 40) {
                    qrCode

                    VStack(alignment: .leading, spacing: 14) {
                        Text(address)
                            .font(.system(size: 30, weight: .bold, design: .monospaced))
                            .foregroundColor(.white)
                            .lineLimit(2)
                            .minimumScaleFactor(0.6)
                        Text(status)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(statusColor)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(L10n.string(
                            "tvos_settings_plugins_web_setup_note",
                            fallback: "Keep this screen open while you use the page. It stops when you close this screen or after 15 minutes without use. Saved passwords and keys are never shown in full."
                        ))
                        .font(.system(size: 17, weight: .medium))
                        .foregroundColor(.white.opacity(0.55))
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }

                SettingsToggleRow(
                    title: L10n.string("tvos_settings_plugins_web_setup_keep", fallback: "Keep the Same Address"),
                    subtitle: L10n.string(
                        "tvos_settings_plugins_web_setup_keep_subtitle",
                        fallback: "The address stays the same after restarts, so you can bookmark it. Give the Apple TV a fixed IP address in your router so that part doesn't change either."
                    ),
                    isOn: Binding(
                        get: { server.keepsAddress },
                        set: { server.setKeepsAddress($0) }
                    ),
                    accentColor: accentColor
                )

                if server.keepsAddress {
                    SettingsActionRow(
                        title: L10n.string("tvos_settings_plugins_web_setup_new_address", fallback: "New Address"),
                        subtitle: L10n.string(
                            "tvos_settings_plugins_web_setup_new_address_subtitle",
                            fallback: "Make a new code in the address, for example when someone else knows this one"
                        ),
                        value: L10n.string("tvos_settings_plugins_web_setup_new_address_action", fallback: "Change"),
                        accentColor: accentColor
                    ) {
                        server.makeNewAddress()
                    }
                }

                if canRestart {
                    SettingsActionRow(
                        title: L10n.string("tvos_settings_plugins_web_setup_retry", fallback: "Try Again"),
                        subtitle: L10n.string(
                            "tvos_settings_plugins_web_setup_retry_subtitle",
                            fallback: "Start the page again"
                        ),
                        value: L10n.string("tvos_settings_plugins_web_setup_retry_action", fallback: "Start"),
                        accentColor: accentColor
                    ) {
                        server.start()
                    }
                }

                SettingsActionRow(
                    title: L10n.string("tvos_settings_plugins_web_setup_done", fallback: "Done"),
                    subtitle: L10n.string(
                        "tvos_settings_plugins_web_setup_done_subtitle",
                        fallback: "Stop the page and go back to Plugins"
                    ),
                    value: L10n.string("tvos_settings_plugins_web_setup_done_action", fallback: "Close"),
                    accentColor: accentColor
                ) {
                    dismiss()
                }
            }
            .settingsEntryAnchor()
        }
        .onAppear { server.start() }
        .onDisappear { server.stop() }
    }

    @ViewBuilder
    private var qrCode: some View {
        if case .ready(let url) = server.phase, let image = SettingsQRCode.image(for: url.absoluteString) {
            Image(decorative: image, scale: 1, orientation: .up)
                .interpolation(.none)
                .resizable()
                .frame(width: 240, height: 240)
                .padding(14)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        } else {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.white.opacity(0.08))
                .frame(width: 268, height: 268)
                .overlay(ProgressView().opacity(server.phase == .starting ? 1 : 0))
        }
    }

    private var canRestart: Bool {
        switch server.phase {
        case .failed, .stopped: return true
        case .starting, .ready: return false
        }
    }

    private var address: String {
        switch server.phase {
        case .ready(let url): return url.absoluteString
        case .starting: return L10n.string("tvos_settings_plugins_web_setup_starting", fallback: "Starting…")
        case .failed, .stopped: return "—"
        }
    }

    private var status: String {
        switch server.phase {
        case .ready:
            if let lastActivity = server.lastActivity {
                return L10n.format(
                    "tvos_settings_plugins_web_setup_connected",
                    fallback: "✓ A browser used the page at %@",
                    Self.timeFormatter.string(from: lastActivity)
                )
            }
            return L10n.string("tvos_settings_plugins_web_setup_waiting", fallback: "Waiting for a browser…")
        case .starting:
            return ""
        case .failed(let message):
            return "✕ " + message
        case .stopped:
            return L10n.string("tvos_settings_plugins_web_setup_stopped", fallback: "The page has stopped.")
        }
    }

    private var statusColor: Color {
        switch server.phase {
        case .failed: return Color(red: 1, green: 0.55, blue: 0.5)
        case .ready where server.lastActivity != nil: return Color(red: 0.45, green: 0.85, blue: 0.55)
        default: return .white.opacity(0.7)
        }
    }
}
