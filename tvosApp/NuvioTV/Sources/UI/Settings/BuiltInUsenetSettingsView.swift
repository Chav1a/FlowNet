import CoreImage.CIFilterBuiltins
import SwiftUI

// Fork addition (Chav1a/NuvioTVOS): Settings → Usenet → Built-in Usenet. The options of official
// NuvioTV's Usenet sources and sorting screens (indexers, provider priorities, sorting profiles,
// filters and limits). Its rows are self-contained so the upstream settings file stays untouched
// apart from the one row that opens this sheet. See FORK.md.

@MainActor
final class BuiltInUsenetSettingsModel: ObservableObject {
    /// The profile this screen was opened in, captured once (upstream's profile-binding rule): every
    /// read, save, check and the phone page stay bound to it, whatever profile becomes active later.
    let profileScope: String
    private let profileID: String?
    private let store: UserDefaults

    @Published private(set) var config: BuiltInUsenetConfiguration
    @Published private(set) var servers: [UsenetSavedServer]
    @Published var message: String?
    @Published var statuses: [String: IndexerStatus] = [:]
    @Published var checking: Set<String> = []
    @Published var checks: [String: String] = [:]
    @Published private(set) var page: BuiltInUsenetPhonePage.State = .stopped
    /// The phone page's QR code, made once when the page is ready, never in a view's body.
    @Published private(set) var pageCode: UIImage?
    private let phonePage = BuiltInUsenetPhonePage()

    init(profileID: String?) {
        let store = ProfileSettings.store(for: profileID)
        let profileScope = profileID ?? "default"
        self.profileID = profileID
        self.profileScope = profileScope
        self.store = store
        config = BuiltInUsenetStore.configuration(profileScope: profileScope)
        servers = UsenetSettings.servers(store: store)
    }

    func reload() {
        config = BuiltInUsenetStore.configuration(profileScope: profileScope)
        servers = UsenetSettings.servers(store: store)
        Task { await refreshStatuses() }
    }

    func change(_ edit: (inout BuiltInUsenetConfiguration) -> Void) {
        var copy = config
        edit(&copy)
        do {
            try BuiltInUsenetStore.save(copy, profileScope: profileScope)
            config = BuiltInUsenetStore.configuration(profileScope: profileScope)
            message = nil
        } catch {
            message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    func save(_ indexer: UsenetIndexer) -> String? {
        var copy = config
        if let index = copy.indexers.firstIndex(where: { $0.id == indexer.id }) {
            copy.indexers[index] = indexer
        } else {
            copy.indexers.append(indexer)
        }
        do {
            try BuiltInUsenetStore.save(copy, profileScope: profileScope)
            config = BuiltInUsenetStore.configuration(profileScope: profileScope)
            return nil
        } catch {
            return (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    func remove(_ indexer: UsenetIndexer) { change { $0.indexers.removeAll { $0.id == indexer.id } } }

    func check(_ indexer: UsenetIndexer) {
        checking.insert(indexer.id)
        let agent = config.searchAgent
        Task {
            let result: String
            do {
                try await NewznabClient.$agent.withValue(agent) { try await NewznabClient.shared.verify(indexer) }
                result = L10n.string("fork_usenet_check_ok", fallback: "Key accepted")
            } catch is NewznabAuthError {
                result = L10n.string("fork_usenet_check_auth", fallback: "The indexer rejected the API key")
            } catch {
                result = L10n.string("fork_usenet_check_failed", fallback: "No Newznab answer: check the URL, path and key")
            }
            checking.remove(indexer.id)
            checks[indexer.id] = result
            await refreshStatuses()
        }
    }

    func resume(_ indexer: UsenetIndexer) {
        Task {
            await NewznabClient.shared.resume(indexer)
            await refreshStatuses()
        }
    }

    func refreshStatuses() async {
        var result: [String: IndexerStatus] = [:]
        for indexer in config.indexers { result[indexer.id] = await NewznabClient.shared.status(indexer) }
        statuses = result
    }

    func priority(of server: UsenetSavedServer) -> Int { BuiltInUsenetStore.priority(forServerID: server.id, store: store) }

    func setPriority(_ priority: Int, for server: UsenetSavedServer) {
        BuiltInUsenetStore.setPriority(priority, forServerID: server.id, profileID: profileID)
        objectWillChange.send()
    }

    func togglePage() {
        if case .ready = page { phonePage.stop(); return }
        phonePage.start(profileScope: profileScope) { [weak self] state in
            Task { @MainActor in self?.pageChanged(state) }
        }
    }

    func stopPage() { phonePage.stop() }

    private func pageChanged(_ state: BuiltInUsenetPhonePage.State) {
        page = state
        if case .ready(let url) = state { pageCode = Self.qrCode(url.absoluteString) } else { pageCode = nil }
    }

    static func qrCode(_ text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let image = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: image)
    }
}

struct BuiltInUsenetSettingsSheet: View {
    let accentColor: Color
    @Environment(\.dismiss) private var dismiss
    @StateObject private var model: BuiltInUsenetSettingsModel
    @State private var editing: UsenetIndexer?
    @State private var userAgent = ""
    // The same theme background as upstream's settings panels (UsenetServerEditSheet,
    // SettingsFeatureSettingsSheet): opaque, so Settings doesn't show through this cover.
    @AppStorage(SettingsKey.amoled) private var amoled = false
    @AppStorage(SettingsKey.bodyColor) private var bodyColor = SettingsBackground.charcoal.rawValue

    init(accentColor: Color, profileID: String?) {
        self.accentColor = accentColor
        _model = StateObject(wrappedValue: BuiltInUsenetSettingsModel(profileID: profileID))
    }

    private static let resolutionOptions = [0, 480, 720, 1080, 2160]
    private static let sizeOptions = [0, 2, 5, 10, 20, 40, 60, 100]
    private static let ageOptions = [0, 30, 365, 1000, 3000]
    /// The phone page's QR code, scrolled into view as soon as it's laid out.
    static let phoneCodeID = "builtInUsenet.phoneCode"

    var body: some View {
        ZStack {
            Color.nuvioBackground(amoled: amoled, body: bodyColor).ignoresSafeArea()

            ScrollViewReader { scroller in
                ScrollView {
                    VStack(alignment: .leading, spacing: 28) {
                        HStack {
                            // FlowNet TV names this screen after what it configures.
                            Text(L10n.string("flownet_newznab_indexers", fallback: "Newznab Indexers"))
                                .font(.appFont(size: 38, weight: .bold)).foregroundColor(.white)
                            Spacer()
                            BIButton(title: L10n.string("tvos_done", fallback: "Done"), accentColor: accentColor) { dismiss() }
                                .frame(width: 220)
                        }
                        if let message = model.message {
                            Text(message).font(.appFont(size: 18, weight: .medium)).foregroundColor(.red)
                        }
                        searchGroup
                        indexersGroup
                        providersGroup
                        sortingGroup
                        filtersGroup
                        phoneGroup(scroller)
                    }
                    .padding(60)
                }
            }
        }
        .task {
            model.reload()
            userAgent = model.config.searchUserAgent
        }
        // The phone page lives only while this screen is open and the app in front.
        .onDisappear { model.stopPage() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
            model.stopPage()
        }
        // Saved from the phone page, on its own queue.
        .onReceive(NotificationCenter.default.publisher(for: .builtInUsenetChanged).receive(on: RunLoop.main)) { _ in
            model.reload()
            userAgent = model.config.searchUserAgent
        }
        .sheet(item: $editing) { indexer in
            BuiltInIndexerEditSheet(indexer: indexer, accentColor: accentColor, model: model)
        }
    }

    // MARK: Groups

    private var searchGroup: some View {
        BIGroup(title: L10n.string("fork_usenet_search_title", fallback: "Search"),
                subtitle: L10n.string("fork_usenet_search_subtitle", fallback: "Search your Newznab indexers for every movie and episode and list the results beside your add-ons. They stream with the servers above, in priority order.")) {
            BIToggle(title: L10n.string("fork_usenet_enabled", fallback: "Built-in Usenet"),
                     subtitle: readiness, isOn: model.config.enabled, accentColor: accentColor) { value in
                model.change { $0.enabled = value }
            }
            BIToggle(title: L10n.string("fork_usenet_progressive", fallback: "Show Results as They Come"),
                     subtitle: L10n.string("fork_usenet_progressive_subtitle", fallback: "Off: the list shows once every indexer answered, or after 5 seconds."),
                     isOn: model.config.progressiveResults, accentColor: accentColor) { value in model.change { $0.progressiveResults = value } }
            BIToggle(title: L10n.string("fork_usenet_fallback", fallback: "Search Lower Priorities Only as Fallback"),
                     subtitle: L10n.string("fork_usenet_fallback_subtitle", fallback: "Equal priorities are searched together; lower ones only when higher ones list nothing."),
                     isOn: model.config.indexerFallback, accentColor: accentColor) { value in model.change { $0.indexerFallback = value } }
            BIToggle(title: L10n.string("fork_usenet_duplicates", fallback: "Hide Duplicates"),
                     subtitle: L10n.string("fork_usenet_duplicates_subtitle", fallback: "A release found by several indexers shows once, from the highest priority."),
                     isOn: model.config.hideDuplicates, accentColor: accentColor) { value in model.change { $0.hideDuplicates = value } }
            BIToggle(title: L10n.string("fork_usenet_release_names", fallback: "Show Release Names"),
                     subtitle: L10n.string("fork_usenet_release_names_subtitle", fallback: "Each result shows its release name above its size, age and indexer."),
                     isOn: model.config.showReleaseNames, accentColor: accentColor) { value in model.change { $0.showReleaseNames = value } }
            BIField(title: L10n.string("fork_usenet_search_agent", fallback: "Search/API User-Agent"), text: $userAgent,
                    placeholder: BuiltInUsenetService.userAgent + " (default)")
                .onSubmit { model.change { $0.searchUserAgent = userAgent.trimmingCharacters(in: .whitespaces) } }
            Text(L10n.string("fork_usenet_search_agent_subtitle", fallback: "How Nuvio names itself for indexer searches, capability checks and connection tests. Change it only if an indexer asks for a different one."))
                .font(.appFont(size: 17, weight: .medium)).foregroundColor(.white.opacity(0.56))
        }
    }

    /// Fork (FlowNet TV): the same answer stream discovery uses (`BuiltInUsenetReadiness`): this used
    /// to say Ready with the switch off or every server turned off, while search didn't run.
    private var readiness: String {
        if model.servers.isEmpty { return L10n.string("fork_usenet_needs_server", fallback: "Add a server under Settings → Usenet first.") }
        return model.config.readiness(hasProviders: model.servers.contains { $0.isEnabled }).message
    }

    private var indexersGroup: some View {
        BIGroup(title: L10n.string("fork_usenet_indexers", fallback: "Indexers"),
                subtitle: L10n.string("fork_usenet_indexers_subtitle", fallback: "Newznab indexers, by priority (1 is highest). Quicker from your phone: see Phone Page below.")) {
            BIButton(title: L10n.string("fork_usenet_add_indexer", fallback: "Add Indexer"), accentColor: accentColor) {
                editing = UsenetIndexer()
            }
            ForEach(model.config.indexers) { indexer in
                BIRow(title: "\(indexer.priority) · \(indexer.name)" + (indexer.enabled ? "" : " (off)"),
                      subtitle: indexerSubtitle(indexer), accentColor: accentColor) { editing = indexer }
                HStack(spacing: 16) {
                    BIButton(title: model.checking.contains(indexer.id) ? "…" : L10n.string("fork_usenet_check", fallback: "Check"), accentColor: accentColor) {
                        model.check(indexer)
                    }
                    if (model.statuses[indexer.id]?.pausedUntil ?? 0) > BuiltInClock.nowMs() {
                        BIButton(title: L10n.string("fork_usenet_resume", fallback: "Resume Now"), accentColor: accentColor) { model.resume(indexer) }
                    }
                    BIButton(title: L10n.string("tvos_delete", fallback: "Delete"), accentColor: .red) { model.remove(indexer) }
                }
            }
        }
    }

    private func indexerSubtitle(_ indexer: UsenetIndexer) -> String {
        var parts = [URL(string: indexer.endpoint)?.host ?? indexer.apiUrl]
        if let status = model.statuses[indexer.id] {
            if status.pausedUntil > BuiltInClock.nowMs() {
                let time = DateFormatter.localizedString(from: Date(timeIntervalSince1970: Double(status.pausedUntil) / 1000), dateStyle: .none, timeStyle: .short)
                parts.append(L10n.format("fork_usenet_paused_until", fallback: "Limit reached, paused until %@", time))
            }
            switch status.problem {
            case .AUTH?: parts.append(L10n.string("fork_usenet_problem_auth", fallback: "Key rejected"))
            case .UNREACHABLE?: parts.append(L10n.string("fork_usenet_problem_unreachable", fallback: "Unreachable"))
            case .RESPONSE?: parts.append(L10n.string("fork_usenet_problem_response", fallback: "Unexpected answer"))
            case nil: break
            }
            if let hits = status.apiHitsLeft { parts.append(L10n.format("fork_usenet_hits_left", fallback: "%d API hits left", hits)) }
            if let grabs = status.grabsLeft { parts.append(L10n.format("fork_usenet_grabs_left", fallback: "%d grabs left", grabs)) }
        }
        if let check = model.checks[indexer.id] { parts.append(check) }
        return parts.joined(separator: " · ")
    }

    private var providersGroup: some View {
        BIGroup(title: L10n.string("fork_usenet_priorities", fallback: "Provider Priority"),
                subtitle: L10n.string("fork_usenet_priorities_subtitle", fallback: "The servers of Settings → Usenet. Articles come from priority 1 first; lower priorities fill in what it misses. Equal priorities are used in list order.")) {
            if model.servers.isEmpty {
                Text(L10n.string("fork_usenet_needs_server", fallback: "Add a server under Settings → Usenet first."))
                    .font(.appFont(size: 18, weight: .medium)).foregroundColor(.white.opacity(0.6))
            }
            ForEach(model.servers) { server in
                BIChoice(title: server.displayName, subtitle: "\(server.host):\(server.port)",
                         options: Array(builtInUsenetPriorities), selection: model.priority(of: server),
                         label: { L10n.format("fork_usenet_priority_value", fallback: "Priority %d", $0) }, accentColor: accentColor) {
                    model.setPriority($0, for: server)
                }
            }
        }
    }

    private static let presetLabels: [StreamRankingPreset: String] = [
        .ORIGINAL: "Current sorting", .BALANCED: "Balanced", .BEST_QUALITY: "Best Quality",
        .SMALLER_FILES: "Smaller Files", .HD_SDR: "1080p / SDR", .CUSTOM: "Custom profile",
    ]

    private var sortingGroup: some View {
        let presets: [StreamRankingPreset] = StreamRankingPreset.allCases.filter { $0 != .CUSTOM || model.config.ranking.custom != nil }
        return BIGroup(title: L10n.string("fork_usenet_sorting", fallback: "Sorting Profile"),
                       subtitle: L10n.string("fork_usenet_sorting_subtitle", fallback: "Official Nuvio sorting profiles: quality tiers, release-group scores and preferred sizes. Import a custom profile from Android TV with the Phone Page.")) {
            BIChoice(title: L10n.string("fork_usenet_profile", fallback: "Profile"),
                     subtitle: model.config.ranking.preset == .CUSTOM ? (model.config.ranking.custom?.name ?? "") : "",
                     options: presets, selection: model.config.ranking.preset, label: { Self.presetLabels[$0] ?? $0.rawValue },
                     accentColor: accentColor) { value in model.change { $0.ranking.preset = value } }
            if model.config.ranking.preset != .ORIGINAL && model.config.ranking.preset != .CUSTOM {
                BIChoice(title: L10n.string("fork_usenet_language", fallback: "Preferred Language"),
                         subtitle: L10n.string("fork_usenet_language_subtitle", fallback: "Tagged releases lead; others stay eligible."),
                         options: [""] + StreamRankingPresets.languages, selection: model.config.ranking.preferredLanguage,
                         label: { $0.isEmpty ? "No preference" : $0.uppercased() }, accentColor: accentColor) { value in
                    model.change { $0.ranking.preferredLanguage = value }
                }
            }
            if model.config.ranking.preset == .ORIGINAL {
                BIChoice(title: L10n.string("fork_usenet_sort", fallback: "Sort"), subtitle: "",
                         options: UsenetSort.allCases, selection: model.config.sort,
                         label: { ["QUALITY": "Quality", "LARGEST": "Largest", "SMALLEST": "Smallest", "NEWEST": "Newest", "INDEXER": "Indexer"][$0.rawValue] ?? $0.rawValue },
                         accentColor: accentColor) { value in model.change { $0.sort = value } }
            }
        }
    }

    private var filtersGroup: some View {
        BIGroup(title: L10n.string("fork_usenet_filters", fallback: "Filters and Limits"), subtitle: "") {
            BIChoice(title: L10n.string("fork_usenet_min_resolution", fallback: "Minimum Resolution"), subtitle: "",
                     options: Self.resolutionOptions, selection: model.config.minResolution,
                     label: { $0 == 0 ? "Any" : ($0 == 2160 ? "4K" : "\($0)p") }, accentColor: accentColor) { value in model.change { $0.minResolution = value } }
            BIChoice(title: L10n.string("fork_usenet_max_size", fallback: "Maximum Size"),
                     subtitle: L10n.string("fork_usenet_max_size_subtitle", fallback: "Per episode for season packs, when the episode count is known."),
                     options: Self.sizeOptions.contains(model.config.maxSizeGb) ? Self.sizeOptions : Self.sizeOptions + [model.config.maxSizeGb],
                     selection: model.config.maxSizeGb, label: { $0 == 0 ? "No limit" : "\($0) GB" }, accentColor: accentColor) { value in model.change { $0.maxSizeGb = value } }
            BIChoice(title: L10n.string("fork_usenet_max_age", fallback: "Maximum Age"), subtitle: "",
                     options: Self.ageOptions.contains(model.config.maxAgeDays) ? Self.ageOptions : Self.ageOptions + [model.config.maxAgeDays],
                     selection: model.config.maxAgeDays, label: { $0 == 0 ? "No limit" : "\($0) days" }, accentColor: accentColor) { value in model.change { $0.maxAgeDays = value } }
            BIChoice(title: L10n.string("fork_usenet_max_results", fallback: "Results Listed"), subtitle: "",
                     options: BuiltInUsenetConfiguration.maxResultChoices.contains(model.config.maxResults)
                        ? BuiltInUsenetConfiguration.maxResultChoices : BuiltInUsenetConfiguration.maxResultChoices + [model.config.maxResults],
                     selection: model.config.maxResults, label: { $0 == 0 ? "All" : "\($0)" }, accentColor: accentColor) { value in model.change { $0.maxResults = value } }
            BIChoice(title: L10n.string("fork_usenet_fetch", fallback: "Results Fetched per Indexer"),
                     subtitle: L10n.string("fork_usenet_fetch_subtitle", fallback: "Each 100 results is usually one API hit."),
                     options: [0] + BuiltInUsenetConfiguration.indexerResultChoices, selection: model.config.indexerResultsLimit,
                     label: { $0 == 0 ? "Auto" : "\($0)" }, accentColor: accentColor) { value in model.change { $0.indexerResultsLimit = value } }
            BIToggle(title: L10n.string("fork_usenet_low_quality", fallback: "Hide CAM and Telesync"), subtitle: "",
                     isOn: model.config.excludeLowQuality, accentColor: accentColor) { value in model.change { $0.excludeLowQuality = value } }
            BIToggle(title: L10n.string("fork_usenet_full_disc", fallback: "Hide Full Discs"),
                     subtitle: L10n.string("fork_usenet_full_disc_subtitle", fallback: "Whole Blu-ray and DVD folders and ISOs."),
                     isOn: model.config.excludeFullDisc, accentColor: accentColor) { value in model.change { $0.excludeFullDisc = value } }
        }
    }

    private func phoneGroup(_ scroller: ScrollViewProxy) -> some View {
        BIGroup(title: L10n.string("fork_usenet_phone", fallback: "Phone Page"),
                subtitle: L10n.string("fork_usenet_phone_subtitle", fallback: "Open the address on a phone or computer on the same network to add indexers and import or export the sorting profile. It works while this screen is open.")) {
            BIRow(title: { if case .ready = model.page { return "Stop Phone Page" } else { return "Start Phone Page" } }(),
                  subtitle: pageText, accentColor: accentColor) { model.togglePage() }
            if let code = model.pageCode {
                Image(uiImage: code).interpolation(.none).resizable().frame(width: 260, height: 260)
                    .padding(12).background(Color.white).cornerRadius(12)
                    .id(Self.phoneCodeID)
                    // The code isn't focusable, so the focus engine never scrolls to it: the
                    // Start row it appears under stays where it was and the code sat partly
                    // off screen. Once the code is in the layout, bring all of it into view;
                    // the focused row above it stays visible.
                    .onAppear {
                        withAnimation(.easeOut(duration: 0.25)) {
                            scroller.scrollTo(Self.phoneCodeID, anchor: .bottom)
                        }
                    }
            }
        }
    }

    private var pageText: String {
        switch model.page {
        case .ready(let url): return url.absoluteString
        case .starting: return "Starting…"
        case .failed: return "Couldn't start. Check the Apple TV is on Wi-Fi or Ethernet and allowed local network access."
        case .stopped: return ""
        }
    }
}

// MARK: - Indexer editor

private struct BuiltInIndexerEditSheet: View {
    let accentColor: Color
    @ObservedObject var model: BuiltInUsenetSettingsModel
    @Environment(\.dismiss) private var dismiss
    @State private var indexer: UsenetIndexer
    @State private var error: String?
    @AppStorage(SettingsKey.amoled) private var amoled = false
    @AppStorage(SettingsKey.bodyColor) private var bodyColor = SettingsBackground.charcoal.rawValue

    init(indexer: UsenetIndexer, accentColor: Color, model: BuiltInUsenetSettingsModel) {
        _indexer = State(initialValue: indexer)
        self.accentColor = accentColor
        self.model = model
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(indexer.name.isEmpty ? "Add Indexer" : indexer.name).font(.appFont(size: 34, weight: .bold)).foregroundColor(.white)
                BIField(title: "Name", text: $indexer.name, placeholder: "NZBgeek")
                BIField(title: "API URL", text: $indexer.apiUrl, placeholder: "https://api.nzbgeek.info")
                BIField(title: "API Path", text: $indexer.apiPath, placeholder: "/api")
                BIField(title: "API Key", text: $indexer.apiKey, placeholder: "", secure: true)
                BIChoice(title: "Priority", subtitle: "1 is highest", options: Array(builtInUsenetPriorities), selection: indexer.priority,
                         label: { "\($0)" }, accentColor: accentColor) { indexer.priority = $0 }
                BIChoice(title: "Results Fetched", subtitle: "Default follows the global setting; All reads every page.",
                         options: [-1, 0] + BuiltInUsenetConfiguration.indexerResultChoices, selection: indexer.fetchResultsLimit ?? -1,
                         label: { $0 == -1 ? "Default" : ($0 == 0 ? "All" : "\($0)") }, accentColor: accentColor) {
                    indexer.fetchResultsLimit = $0 == -1 ? nil : $0
                }
                BIToggle(title: "Enabled", subtitle: "", isOn: indexer.enabled, accentColor: accentColor) { indexer.enabled = $0 }
                if let error { Text(error).font(.appFont(size: 18, weight: .medium)).foregroundColor(.red) }
                HStack(spacing: 16) {
                    BIButton(title: "Save", accentColor: accentColor) {
                        indexer.name = indexer.name.trimmingCharacters(in: .whitespaces)
                        indexer.apiUrl = indexer.apiUrl.trimmingCharacters(in: .whitespaces)
                        indexer.apiKey = indexer.apiKey.trimmingCharacters(in: .whitespaces)
                        if let message = model.save(indexer) { error = message } else {
                            model.check(indexer)
                            dismiss()
                        }
                    }
                    BIButton(title: "Cancel", accentColor: .gray) { dismiss() }
                }
            }
            .padding(60)
        }
        .background(Color.nuvioBackground(amoled: amoled, body: bodyColor).ignoresSafeArea())
    }
}

// MARK: - Rows

private struct BIGroup<Content: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.appFont(size: 28, weight: .bold)).foregroundColor(.white)
            if !subtitle.isEmpty {
                Text(subtitle).font(.appFont(size: 18, weight: .medium)).foregroundColor(.white.opacity(0.56))
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 12) { content }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 32, style: .continuous).fill(Color.white.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 32, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
    }
}

private struct BIShell<Content: View>: View {
    let isFocused: Bool
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: 16) { content }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.white.opacity(isFocused ? 0.16 : 0.07)))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(isFocused ? AppFocusOutline.color : Color.white.opacity(0.10), lineWidth: isFocused ? AppFocusOutline.width : 1))
            .animation(.easeOut(duration: 0.18), value: isFocused)
    }
}

private struct BIText: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.appFont(size: 22, weight: .semibold)).foregroundColor(.white).lineLimit(1).minimumScaleFactor(0.82)
            if !subtitle.isEmpty {
                Text(subtitle).font(.appFont(size: 17, weight: .medium)).foregroundColor(.white.opacity(0.56)).lineLimit(3).minimumScaleFactor(0.82)
            }
        }
    }
}

private struct BIRow: View {
    let title: String
    let subtitle: String
    let accentColor: Color
    let action: () -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        Button(action: action) {
            BIShell(isFocused: isFocused) {
                BIText(title: title, subtitle: subtitle)
                Spacer(minLength: 24)
                Image(systemName: "chevron.right").font(.system(size: 17, weight: .bold)).foregroundColor(accentColor)
            }
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused($isFocused)
        .focusEffectDisabledIfAvailable()
    }
}

private struct BIButton: View {
    let title: String
    let accentColor: Color
    let action: () -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        Button(action: action) {
            BIShell(isFocused: isFocused) {
                Spacer()
                Text(title).font(.appFont(size: 20, weight: .semibold)).foregroundColor(isFocused ? .white : accentColor)
                Spacer()
            }
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused($isFocused)
        .focusEffectDisabledIfAvailable()
    }
}

private struct BIToggle: View {
    let title: String
    let subtitle: String
    let isOn: Bool
    let accentColor: Color
    let onChange: (Bool) -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        Button { onChange(!isOn) } label: {
            BIShell(isFocused: isFocused) {
                BIText(title: title, subtitle: subtitle)
                Spacer(minLength: 24)
                Text(isOn ? "On" : "Off").font(.appFont(size: 20, weight: .semibold)).foregroundColor(isOn ? accentColor : .white.opacity(0.6))
            }
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused($isFocused)
        .focusEffectDisabledIfAvailable()
    }
}

/// A choice that moves to the next option on each press, as tvOS settings often do.
private struct BIChoice<Value: Hashable>: View {
    let title: String
    let subtitle: String
    let options: [Value]
    let selection: Value
    let label: (Value) -> String
    let accentColor: Color
    let onChange: (Value) -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        Button {
            guard !options.isEmpty else { return }
            let index = options.firstIndex(of: selection) ?? -1
            onChange(options[(index + 1) % options.count])
        } label: {
            BIShell(isFocused: isFocused) {
                BIText(title: title, subtitle: subtitle)
                Spacer(minLength: 24)
                Text(label(selection)).font(.appFont(size: 20, weight: .semibold)).foregroundColor(accentColor)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 15, weight: .bold)).foregroundColor(accentColor)
            }
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused($isFocused)
        .focusEffectDisabledIfAvailable()
    }
}

private struct BIField: View {
    let title: String
    @Binding var text: String
    let placeholder: String
    var secure = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.appFont(size: 18, weight: .semibold)).foregroundColor(.white.opacity(0.7))
            if secure {
                SecureField(placeholder, text: $text)
            } else {
                TextField(placeholder, text: $text)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }
        }
    }
}
