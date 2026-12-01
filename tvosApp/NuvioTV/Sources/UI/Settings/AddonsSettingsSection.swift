import SwiftUI

/// Installed add-ons that declare Stremio's `player` or `library` resource.
/// They receive the user's watch activity, so each one stays off until the
/// user turns it on here. Hidden when none is installed.
/// Settings > Integrations > Manage Tracking Add-ons.
struct TrackingAddonsManageSheet: View {
    let accentColor: Color

    @AppStorage(SettingsKey.amoled) private var amoled = false
    @AppStorage(SettingsKey.bodyColor) private var bodyColor = SettingsBackground.charcoal.rawValue
    @AppStorage(SettingsKey.streamAddonManifestURL) private var streamAddonManifestURL = ""
    @AppStorage(SettingsKey.streamAddonManifestURLs) private var streamAddonManifestURLs = ""
    @AppStorage(SettingsKey.streamAddonManifestStates) private var streamAddonManifestStates = ""

    var body: some View {
        ZStack {
            Color.nuvioBackground(amoled: amoled, body: bodyColor).ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text(L10n.string("tvos_settings_manage_tracking_addons", fallback: "Manage Tracking Add-ons"))
                        .font(.system(size: 36, weight: .bold))
                        .foregroundColor(.white)
                    TrackingAddonsSettingsGroup(
                        accentColor: accentColor,
                        addonsSignature: streamAddonManifestURL + "\n" + streamAddonManifestURLs + "\n" + streamAddonManifestStates,
                        showsAllAddons: true
                    )
                }
                .frame(width: 1_000, alignment: .leading)
                .padding(.horizontal, 52)
                .padding(.vertical, 38)
            }
            .focusSection()
        }
    }
}

private struct TrackingAddonsSettingsGroup: View {
    struct Entry: Identifiable, Equatable {
        let manifestURL: URL
        let name: String
        let tracksPlayback: Bool
        let tracksLibrary: Bool
        var id: String { manifestURL.absoluteString }
    }

    /// An installed add-on that doesn't track, with what its manifest declares.
    struct OtherAddon: Identifiable, Equatable {
        let id: String
        let name: String
        let resources: String
    }

    let accentColor: Color
    let addonsSignature: String
    /// Manage Tracking Add-ons: show the group even when none is installed, and
    /// list the other add-ons with what they declare, so it's clear why one
    /// doesn't appear.
    var showsAllAddons = false

    @State private var entries: [Entry] = []
    @State private var others: [OtherAddon] = []
    /// Add-ons whose manifest couldn't be read: whether they track is unknown,
    /// so they are neither offered for tracking nor listed as not tracking.
    @State private var unreadable: [OtherAddon] = []
    @State private var didLoad = false
    @State private var approved: Set<String> = TrackingAddonService.approvedManifestURLs()

    var body: some View {
        Group {
            if showsAllAddons {
                VStack(alignment: .leading, spacing: 28) {
                    trackingGroup
                    if !others.isEmpty {
                        SettingsGroup(
                            title: L10n.string("tvos_settings_tracking_addons_others", fallback: "Other add-ons"),
                            subtitle: L10n.string(
                                "tvos_settings_tracking_addons_others_subtitle",
                                fallback: "These don't support tracking. Shown with the resources their manifest declares."
                            )
                        ) {
                            // Focusable rows, so a long list can be scrolled with the remote.
                            ForEach(others) { other in
                                SettingsActionRow(
                                    title: other.name,
                                    subtitle: other.resources,
                                    value: "",
                                    accentColor: accentColor
                                ) {}
                            }
                        }
                    }
                    if !unreadable.isEmpty {
                        SettingsGroup(
                            title: L10n.string("tvos_settings_tracking_addons_unknown", fallback: "Couldn't check"),
                            subtitle: L10n.string(
                                "tvos_settings_tracking_addons_unknown_subtitle",
                                fallback: "Their manifest couldn't be read, so it isn't known whether they support tracking. Select one to check again."
                            )
                        ) {
                            ForEach(unreadable) { addon in
                                SettingsActionRow(
                                    title: addon.name,
                                    subtitle: addon.resources,
                                    value: "",
                                    accentColor: accentColor
                                ) {
                                    Task { await loadEntries() }
                                }
                            }
                        }
                    }
                }
            } else if !entries.isEmpty {
                trackingGroup
            }
        }
        .task(id: addonsSignature) {
            await loadEntries()
        }
    }

    private var trackingGroup: some View {
        SettingsGroup(
            title: L10n.string("tvos_settings_tracking_addons", fallback: "Tracking Add-ons"),
            subtitle: L10n.string(
                "tvos_settings_tracking_addons_subtitle",
                fallback: "These add-ons can follow what you watch for a tracking service. Turning one on shares your playback and library activity (what you watch, when and how far) with it."
            )
        ) {
            if entries.isEmpty {
                SettingsActionRow(
                    title: didLoad
                        ? L10n.string("tvos_settings_tracking_addons_none", fallback: "No tracking add-ons")
                        : L10n.string("tvos_settings_tracking_addons_loading", fallback: "Checking your add-ons…"),
                    subtitle: didLoad
                        ? L10n.string(
                            "tvos_settings_tracking_addons_none_detail",
                            fallback: "An add-on supports tracking when its manifest declares Stremio's player or library resource."
                        )
                        : "",
                    value: "",
                    accentColor: accentColor
                ) {}
            }
            ForEach(entries) { entry in
                SettingsToggleRow(
                    title: entry.name,
                    subtitle: subtitle(for: entry),
                    isOn: binding(for: entry),
                    accentColor: accentColor
                )
            }
        }
    }

    private func subtitle(for entry: Entry) -> String {
        var parts: [String] = []
        if entry.tracksPlayback {
            parts.append(L10n.string("tvos_settings_tracking_addons_playback", fallback: "Playback"))
        }
        if entry.tracksLibrary {
            parts.append(L10n.string("tvos_settings_tracking_addons_library", fallback: "Library"))
        }
        return parts.joined(separator: " · ")
    }

    private func binding(for entry: Entry) -> Binding<Bool> {
        Binding(
            get: { approved.contains(entry.id) },
            set: { isOn in
                TrackingAddonService.setApproved(isOn, manifestURL: entry.manifestURL)
                approved = TrackingAddonService.approvedManifestURLs()
            }
        )
    }

    private func loadEntries() async {
        let manifestURLs = CinemetaCatalogRepository.configuredStreamAddonManifestURLs
        var loaded: [Entry] = []
        var otherAddons: [OtherAddon] = []
        var unreadableAddons: [OtherAddon] = []
        for manifestURL in manifestURLs {
            let manifest = await TrackingAddonService.manifest(for: manifestURL)
            let trimmed = manifest?.name?.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = (trimmed?.isEmpty == false ? trimmed : nil)
                ?? CinemetaCatalogRepository.streamAddonName(for: manifestURL)
            guard let manifest else {
                unreadableAddons.append(OtherAddon(
                    id: manifestURL.absoluteString,
                    name: name,
                    resources: L10n.string("tvos_settings_tracking_addons_unreadable", fallback: "Manifest couldn't be read")
                ))
                continue
            }
            guard manifest.isTrackingAddon else {
                let resources = manifest.resources.map(\.name).filter { !$0.isEmpty }
                otherAddons.append(OtherAddon(
                    id: manifestURL.absoluteString,
                    name: name,
                    resources: resources.isEmpty ? "—" : resources.joined(separator: ", ")
                ))
                continue
            }
            loaded.append(Entry(
                manifestURL: manifestURL,
                name: name,
                tracksPlayback: manifest.tracksPlayback,
                tracksLibrary: manifest.tracksLibrary
            ))
        }
        guard !Task.isCancelled else { return }
        entries = loaded
        others = otherAddons
        unreadable = unreadableAddons
        didLoad = true
        approved = TrackingAddonService.approvedManifestURLs()
    }
}

struct AddonsSettingsSection: View {
    let accentColor: Color
    var onSyncedAddonsChange: (([SyncedAddon]) -> Void)? = nil

    @AppStorage(SettingsKey.streamAddonManifestURL) private var streamAddonManifestURL = ""
    @AppStorage(SettingsKey.streamAddonManifestURLs) private var streamAddonManifestURLs = ""
    @AppStorage(SettingsKey.streamAddonManifestStates) private var streamAddonManifestStates = ""
    @State private var addonURLInput = ""
    @State private var addonNameInput = ""
    @State private var renamingAddonID: String?
    @State private var renamingText = ""
    @State private var addons: [AddonItem] = AddonsSettingsSection.initialLocalAddons()
    @State private var syncedAddons: [SyncedAddon] = []
    @State private var syncRefreshGeneration: UInt = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            SettingsGroup(title: L10n.string("tvos_settings_add_ons", fallback: "Add-ons"), subtitle: L10n.string("tvos_settings_stremio_compatible_catalogs_streams_and__cd03738a", fallback: "Stremio-compatible catalogs, streams, and subtitles")) {
                SettingsTextFieldRow(
                    title: L10n.string("tvos_settings_add_on_url", fallback: "Add-on URL"),
                    subtitle: L10n.string("tvos_settings_paste_a_stremio_manifest_link_or_stremio_2968c517", fallback: "Paste a Stremio manifest link or stremio:// install URL"),
                    placeholder: L10n.string(
                        "tvos_settings_addon_url_placeholder",
                        fallback: "https://.../manifest.json"
                    ),
                    text: $addonURLInput,
                    fieldWidth: 560,
                    onCommit: addAddonFromInput
                )
                .settingsEntryAnchor()

                SettingsTextFieldRow(
                    title: L10n.string("tvos_settings_add_on_name_optional", fallback: "Add-on Name (Optional)"),
                    subtitle: L10n.string("tvos_settings_add_on_name_optional_subtitle", fallback: "Custom title for this add-on (e.g. AIOStreams 4K)"),
                    placeholder: L10n.string(
                        "tvos_settings_addon_name_placeholder",
                        fallback: "e.g. AIOStreams 4K"
                    ),
                    text: $addonNameInput,
                    fieldWidth: 560,
                    onCommit: {
                        if !addonURLInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            addAddonFromInput()
                        }
                    }
                )

                ForEach(Array(syncedAddons.enumerated()), id: \.element.id) { index, addon in
                    VStack(alignment: .leading, spacing: 12) {
                        SyncedAddonSettingsRow(
                            addon: addon,
                            accentColor: accentColor,
                            canMoveUp: index > 0,
                            canMoveDown: index < syncedAddons.count - 1,
                            onEnabledChange: { isEnabled in setAddonEnabled(at: index, isEnabled: isEnabled) },
                            onRename: {
                                if renamingAddonID == addon.id {
                                    renamingAddonID = nil
                                    renamingText = ""
                                } else {
                                    renamingAddonID = addon.id
                                    renamingText = addon.customName ?? addon.name
                                }
                            },
                            onDelete: {
                                if renamingAddonID == addon.id {
                                    renamingAddonID = nil
                                    renamingText = ""
                                }
                                removeAddon(at: index)
                            },
                            onMove: { up in
                                if renamingAddonID == addon.id {
                                    renamingAddonID = nil
                                    renamingText = ""
                                }
                                moveAddon(at: index, up: up)
                            }
                        )

                        if renamingAddonID == addon.id {
                            HStack(spacing: 14) {
                                SettingsTextFieldRow(
                                    title: L10n.string("tvos_settings_rename_addon", fallback: "Rename Add-on"),
                                    subtitle: L10n.string("tvos_settings_rename_addon_subtitle", fallback: "Custom title for this add-on"),
                                    placeholder: addon.name,
                                    text: $renamingText,
                                    fieldWidth: 500,
                                    onCommit: { saveRenamedAddon(at: index) }
                                )
                                AddonReorderButton(systemImage: "checkmark", disabled: false) {
                                    saveRenamedAddon(at: index)
                                }
                                AddonReorderButton(systemImage: "xmark", disabled: false) {
                                    renamingAddonID = nil
                                    renamingText = ""
                                }
                            }
                            .padding(.leading, 20)
                        }
                    }
                }

                let uncoveredAddons = Array(addons.enumerated()).filter { !isCoveredBySyncedAddon($0.element) }
                ForEach(Array(uncoveredAddons.enumerated()), id: \.element.element.id) { displayIndex, item in
                    let (originalIndex, addon) = item
                    AddonSettingsRow(
                        addon: addon,
                        accentColor: accentColor,
                        canMoveUp: displayIndex > 0,
                        canMoveDown: displayIndex < uncoveredAddons.count - 1,
                        onEnabledChange: { isEnabled in
                            setLocalAddonEnabled(at: originalIndex, isEnabled: isEnabled)
                        },
                        onDelete: {
                            removeLocalAddon(at: originalIndex)
                        },
                        onMove: { up in
                            let targetDisplayIndex = up ? displayIndex - 1 : displayIndex + 1
                            guard uncoveredAddons.indices.contains(targetDisplayIndex) else { return }
                            let targetOriginalIndex = uncoveredAddons[targetDisplayIndex].offset
                            moveLocalAddon(from: originalIndex, to: targetOriginalIndex)
                        }
                    )
                }
            }

            TrackingAddonsSettingsGroup(
                accentColor: accentColor,
                addonsSignature: streamAddonManifestURL + "\n" + streamAddonManifestURLs + "\n" + streamAddonManifestStates
            )
        }
        .task(id: "\(syncRefreshGeneration)\n\(streamAddonManifestURL)\n\(streamAddonManifestURLs)\n\(streamAddonManifestStates)") {
            await loadSyncedAddons()
        }
        .onReceive(NotificationCenter.default.publisher(for: NuvioSyncManager.homeContentSyncedNotification).receive(on: RunLoop.main)) { _ in
            syncRefreshGeneration &+= 1
        }
    }

    /// Reorders the configured manifests, rewrites the settings the repository
    /// reads (order = stream priority and Home row order), and pushes the new
    /// order to the account so the next sync pull can't revert it.
    private func moveAddon(at index: Int, up: Bool) {
        let target = up ? index - 1 : index + 1
        guard syncedAddons.indices.contains(index), syncedAddons.indices.contains(target) else { return }
        syncedAddons.swapAt(index, target)
        persistSyncedAddons()
    }

    private func setAddonEnabled(at index: Int, isEnabled: Bool) {
        guard syncedAddons.indices.contains(index) else { return }
        syncedAddons[index].isEnabled = isEnabled
        persistSyncedAddons()
    }

    /// Uninstalls the add-on: drops the manifest from the configured list rather
    /// than disabling it, and pushes the shortened list so the removal reaches
    /// the account instead of returning on the next pull.
    private func removeAddon(at index: Int) {
        guard syncedAddons.indices.contains(index) else { return }
        let removed = syncedAddons.remove(at: index)
        persistSyncedAddons(removedAddon: removed)
    }

    private func saveRenamedAddon(at index: Int) {
        guard syncedAddons.indices.contains(index) else { return }
        let trimmed = renamingText.trimmingCharacters(in: .whitespacesAndNewlines)
        syncedAddons[index].customName = trimmed.isEmpty ? nil : trimmed
        syncedAddons[index].name = trimmed.isEmpty
            ? (syncedAddons[index].manifestID ?? CinemetaCatalogRepository.streamAddonName(for: syncedAddons[index].url))
            : trimmed
        persistSyncedAddons()
        renamingAddonID = nil
        renamingText = ""
    }

    /// Finalizing the URL field is an add operation, not just a local settings
    /// edit. Canonicalize the complete list and notify sync immediately so the
    /// new add-on reaches the user's other devices.
    private func addAddonFromInput() {
        let editedProfileId = ProfileSettings.activeProfileID ?? ""
        guard let url = CinemetaCatalogRepository.normalizedManifestURL(from: addonURLInput) else { return }
        var preferences = CinemetaCatalogRepository.configuredStreamAddonPreferences
        let customName = addonNameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let nameToStore = customName.isEmpty ? nil : customName
        if let index = preferences.firstIndex(where: { $0.url == url.absoluteString }) {
            preferences[index].enabled = true
            if let nameToStore { preferences[index].name = nameToStore }
        } else {
            preferences.append(StreamAddonPreference(url: url.absoluteString, enabled: true, name: nameToStore))
        }
        let cinemetaURL = CinemetaCatalogRepository.cinemetaManifestURL
        if url.absoluteString.caseInsensitiveCompare(cinemetaURL) == .orderedSame {
            CinemetaCatalogRepository.setCinemetaDisabled(false)
            var deleted = Self.deletedLocalAddonIDs()
            deleted.remove("cinemeta")
            Self.setDeletedLocalAddonIDs(deleted)
        }

        CinemetaCatalogRepository.setConfiguredStreamAddonPreferences(preferences)
        streamAddonManifestURL = ProfileSettings.current.string(forKey: SettingsKey.streamAddonManifestURL) ?? ""
        streamAddonManifestURLs = ProfileSettings.current.string(forKey: SettingsKey.streamAddonManifestURLs) ?? ""
        streamAddonManifestStates = ProfileSettings.current.string(forKey: SettingsKey.streamAddonManifestStates) ?? ""
        addonURLInput = ""
        addonNameInput = ""
        NotificationCenter.default.post(
            name: NuvioSyncManager.addonOrderChangedNotification,
            object: preferences,
            userInfo: [NuvioSyncManager.addonEditedProfileIdUserInfoKey: editedProfileId]
        )
    }

    private func persistSyncedAddons(removedAddon: SyncedAddon? = nil) {
        let editedProfileId = ProfileSettings.activeProfileID ?? ""
        let preferences = syncedAddons.map {
            StreamAddonPreference(url: $0.url.absoluteString, enabled: $0.isEnabled, name: $0.customName)
        }
        var identities: [String: String] = [:]
        for addon in syncedAddons + [removedAddon].compactMap({ $0 }) {
            if let id = addon.manifestID { identities[addon.url.absoluteString] = id }
        }
        CinemetaCatalogRepository.setConfiguredStreamAddonPreferences(preferences, knownManifestIDs: identities)
        onSyncedAddonsChange?(syncedAddons)
        TVHomeCatalogOrder.setDisabledAddonSources(
            ids: Set(syncedAddons.filter { !$0.isEnabled }.compactMap(\.manifestID)),
            names: Set(
                syncedAddons
                    .filter { !$0.isEnabled }
                    .map { TVHomeCatalogOrder.normalizedAddonSourceName($0.name) }
            )
        )
        streamAddonManifestURL = ProfileSettings.current.string(forKey: SettingsKey.streamAddonManifestURL) ?? ""
        streamAddonManifestURLs = ProfileSettings.current.string(forKey: SettingsKey.streamAddonManifestURLs) ?? ""
        streamAddonManifestStates = ProfileSettings.current.string(forKey: SettingsKey.streamAddonManifestStates) ?? ""
        NotificationCenter.default.post(
            name: NuvioSyncManager.addonOrderChangedNotification,
            object: preferences,
            userInfo: [NuvioSyncManager.addonEditedProfileIdUserInfoKey: editedProfileId]
        )
    }

    /// Lists every configured/synced manifest immediately (named by host), then
    /// upgrades each row with the real name/version/description from its
    /// manifest as the fetches come back.
    private func loadSyncedAddons() async {
        let activeProfileID = ProfileSettings.activeProfileID
        let preferences = CinemetaCatalogRepository.configuredStreamAddonPreferences
        // Keep already-resolved names/descriptions (e.g. across a reorder) so
        // rows don't flash back to host-derived names.
        var resolved = preferences.compactMap { preference -> SyncedAddon? in
            guard let url = CinemetaCatalogRepository.normalizedManifestURL(from: preference.url) else { return nil }
            var addon = syncedAddons.first { $0.url == url } ?? SyncedAddon(url: url, isEnabled: preference.enabled, customName: preference.name)
            addon.isEnabled = preference.enabled
            if let prefName = preference.name?.trimmingCharacters(in: .whitespacesAndNewlines), !prefName.isEmpty {
                addon.customName = prefName
                addon.name = prefName
            }
            return addon
        }
        syncedAddons = resolved
        addons = Self.initialLocalAddons()
        onSyncedAddonsChange?(resolved)

        var pendingRowUpdates: [(addonID: String, addonName: String, additions: [TVHomeCatalogOrder.SnapshotRow])] = []

        for index in resolved.indices {
            guard !Task.isCancelled else { return }
            let manifest = await StremioManifest.fetch(from: resolved[index].url)
            guard !Task.isCancelled, ProfileSettings.activeProfileID == activeProfileID else { return }
            guard let manifest else {
                continue
            }
            resolved[index].apply(manifest)
            syncedAddons = resolved
            onSyncedAddonsChange?(resolved)
            if resolved[index].isEnabled,
               let addonID = manifest.id,
               addonID != CinemetaCatalogRepository.cinemetaAddonId {
                let rows = resolvedHomeRows(
                    manifest: manifest,
                    manifestURL: resolved[index].url,
                    addonID: addonID,
                    addonName: resolved[index].name
                )
                pendingRowUpdates.append((addonID: addonID, addonName: resolved[index].name, additions: rows))
            }
        }

        if !pendingRowUpdates.isEmpty, !Task.isCancelled, ProfileSettings.activeProfileID == activeProfileID {
            TVHomeCatalogOrder.batchReplaceSnapshotRows(pendingRowUpdates)
        }
    }

    /// Declaratively resolves the home catalog rows declared by an add-on's manifest,
    /// matching Android TV's architecture. Catalogs are registered into Settings immediately
    /// without blocking on live catalog item requests or failing on transient server outages.
    private func resolvedHomeRows(
        manifest: StremioManifest,
        manifestURL: URL,
        addonID: String,
        addonName: String
    ) -> [TVHomeCatalogOrder.SnapshotRow] {
        let catalogs = (manifest.catalogs ?? []).filter { catalog in
            catalog.eligibleForHome
                && (!catalog.requiresGenre || catalog.firstGenreOption != nil)
        }
        return catalogs.compactMap { catalog in
            snapshotRow(
                for: catalog,
                addonID: addonID,
                addonName: addonName,
                manifestURL: manifestURL.absoluteString
            )
        }
    }

    private func snapshotRow(
        for catalog: StremioManifestCatalog,
        addonID: String,
        addonName: String,
        manifestURL: String
    ) -> TVHomeCatalogOrder.SnapshotRow? {
        guard let type = catalog.type,
              let catalogID = catalog.id else { return nil }
        let settingsKey = TVHomeCatalogOrder.catalogSettingsKey(
            addonId: addonID,
            contentType: type,
            catalogId: catalogID
        )
        let customTitle = TVHomeCatalogOrder.customTitle(forCatalogKey: settingsKey)
        return TVHomeCatalogOrder.SnapshotRow(
            id: "addon_\(addonID)_\(type)_\(catalogID)",
            title: TVHomeCatalogOrder.catalogDisplayTitle(
                catalog.name ?? catalogID,
                contentType: type,
                showType: ProfileSettings.current.object(forKey: SettingsKey.homeCatalogShowType) as? Bool ?? true,
                addonName: addonName,
                customTitle: customTitle
            ),
            addonName: addonName,
            addonId: addonID,
            contentType: type,
            catalogId: catalogID,
            manifestURL: manifestURL,
            manifestShowInHome: catalog.showInHome,
            settingsKey: settingsKey
        )
    }

    /// Hides a built-in placeholder row when the account sync already provides
    /// the same addon (matched loosely by name/host, so the synced "Cinemeta"
    /// covers the built-in Cinemeta row instead of showing a duplicate).
    private func isCoveredBySyncedAddon(_ addon: AddonItem) -> Bool {
        Self.isCoveredBySyncedAddon(addon, sources: syncedAddons)
    }

    private static func isCoveredBySyncedAddon(_ addon: AddonItem, sources: [SyncedAddon]) -> Bool {
        let target = Self.normalizedAddonKey(addon.name)
        guard !target.isEmpty else { return false }
        return sources.contains { synced in
            Self.normalizedAddonKey(synced.name).contains(target)
                || Self.normalizedAddonKey(synced.url.host ?? "").contains(target)
        }
    }

    private static func normalizedAddonKey(_ value: String) -> String {
        value.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    static func deletedLocalAddonIDs() -> Set<String> {
        guard let data = ProfileSettings.current.data(forKey: SettingsKey.deletedLocalAddons),
              let list = try? JSONDecoder().decode([String].self, from: data) else {
            return []
        }
        return Set(list)
    }

    static func setDeletedLocalAddonIDs(_ ids: Set<String>) {
        guard let data = try? JSONEncoder().encode(Array(ids).sorted()) else { return }
        ProfileSettings.current.set(data, forKey: SettingsKey.deletedLocalAddons)
    }

    static func initialLocalAddons() -> [AddonItem] {
        let deleted = deletedLocalAddonIDs()
        let isCinemetaActive = CinemetaCatalogRepository.isCinemetaEnabled
        return AddonItem.defaults.compactMap { item in
            if deleted.contains(item.id) { return nil }
            var updated = item
            if item.id == "cinemeta" {
                if !isCinemetaActive && ProfileSettings.current.bool(forKey: SettingsKey.cinemetaDisabled) {
                    return nil
                }
                updated.isInstalled = isCinemetaActive
            }
            return updated
        }
    }

    static func configuredSyncedAddons() -> [SyncedAddon] {
        CinemetaCatalogRepository.configuredStreamAddonPreferences.compactMap { preference in
            guard let url = CinemetaCatalogRepository.normalizedManifestURL(from: preference.url) else { return nil }
            return SyncedAddon(url: url, isEnabled: preference.enabled)
        }
    }

    static func displayedRowCount(using syncedAddons: [SyncedAddon]) -> Int {
        let uncoveredLocalAddons = initialLocalAddons().filter {
            !isCoveredBySyncedAddon($0, sources: syncedAddons)
        }
        return syncedAddons.count + uncoveredLocalAddons.count
    }

    private func setLocalAddonEnabled(at index: Int, isEnabled: Bool) {
        let editedProfileId = ProfileSettings.activeProfileID ?? ""
        guard addons.indices.contains(index) else { return }
        addons[index].isInstalled = isEnabled
        let addon = addons[index]
        if addon.id == "cinemeta" {
            var preferences = CinemetaCatalogRepository.configuredStreamAddonPreferences
            let cinemetaURL = CinemetaCatalogRepository.cinemetaManifestURL
            if let idx = preferences.firstIndex(where: { $0.url.caseInsensitiveCompare(cinemetaURL) == .orderedSame }) {
                preferences[idx].enabled = isEnabled
            } else {
                preferences.append(StreamAddonPreference(url: cinemetaURL, enabled: isEnabled))
            }
            CinemetaCatalogRepository.setConfiguredStreamAddonPreferences(preferences)
            CinemetaCatalogRepository.setCinemetaDisabled(!isEnabled)
            streamAddonManifestStates = ProfileSettings.current.string(forKey: SettingsKey.streamAddonManifestStates) ?? ""
            NotificationCenter.default.post(
                name: NuvioSyncManager.addonOrderChangedNotification,
                object: preferences,
                userInfo: [NuvioSyncManager.addonEditedProfileIdUserInfoKey: editedProfileId]
            )
            NotificationCenter.default.post(
                name: TVHomeCatalogOrder.changedNotification,
                object: nil
            )
            NotificationCenter.default.post(
                name: TVHomeCatalogOrder.snapshotChangedNotification,
                object: nil
            )
        }
    }

    private func removeLocalAddon(at index: Int) {
        let editedProfileId = ProfileSettings.activeProfileID ?? ""
        guard addons.indices.contains(index) else { return }
        let addon = addons.remove(at: index)
        var deleted = Self.deletedLocalAddonIDs()
        deleted.insert(addon.id)
        Self.setDeletedLocalAddonIDs(deleted)
        if addon.id == "cinemeta" {
            var preferences = CinemetaCatalogRepository.configuredStreamAddonPreferences
            let cinemetaURL = CinemetaCatalogRepository.cinemetaManifestURL
            preferences.removeAll(where: { $0.url.caseInsensitiveCompare(cinemetaURL) == .orderedSame })
            CinemetaCatalogRepository.setConfiguredStreamAddonPreferences(preferences)
            CinemetaCatalogRepository.setCinemetaDisabled(true)
            AddonCatalogRemovalStore.removeBuiltInCinemeta(in: ProfileSettings.current)
            streamAddonManifestStates = ProfileSettings.current.string(forKey: SettingsKey.streamAddonManifestStates) ?? ""
            NotificationCenter.default.post(
                name: NuvioSyncManager.addonOrderChangedNotification,
                object: preferences,
                userInfo: [NuvioSyncManager.addonEditedProfileIdUserInfoKey: editedProfileId]
            )
            NotificationCenter.default.post(
                name: TVHomeCatalogOrder.changedNotification,
                object: nil
            )
            NotificationCenter.default.post(
                name: TVHomeCatalogOrder.snapshotChangedNotification,
                object: nil
            )
        }
        onSyncedAddonsChange?(syncedAddons)
    }

    private func moveLocalAddon(from source: Int, to target: Int) {
        guard addons.indices.contains(source), addons.indices.contains(target) else { return }
        addons.swapAt(source, target)
    }
}

/// One add-on synced from the account (or entered manually), shown in the
/// Add-ons section. Starts with just the manifest URL; name/version/description
/// arrive once the manifest is fetched.
struct SyncedAddon: Identifiable {
    let url: URL
    var name: String
    var customName: String?
    var manifestID: String?
    var version: String?
    var description: String?
    /// The add-on's own artwork from its manifest, shown in place of the generic
    /// sync glyph. Nil until the manifest lands, or when it declares neither a
    /// logo nor an icon.
    var logoURL: URL?
    var isEnabled: Bool

    var id: String { url.absoluteString }

    init(url: URL, isEnabled: Bool = true, customName: String? = nil) {
        self.url = url
        self.customName = customName
        let trimmedCustom = customName?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let trimmedCustom, !trimmedCustom.isEmpty {
            self.name = trimmedCustom
        } else {
            self.name = CinemetaCatalogRepository.streamAddonName(for: url)
        }
        self.manifestID = nil
        self.isEnabled = isEnabled
    }

    mutating func apply(_ manifest: StremioManifest) {
        manifestID = manifest.id
        if let customName = customName?.trimmingCharacters(in: .whitespacesAndNewlines), !customName.isEmpty {
            name = customName
        } else if let manifestName = manifest.name?.trimmingCharacters(in: .whitespacesAndNewlines),
           !manifestName.isEmpty {
            name = manifestName
        }
        version = manifest.version
        description = manifest.description
        logoURL = manifest.artworkURL(relativeTo: url)
    }

    var subtitle: String {
        let trimmed = description?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? (url.host ?? url.absoluteString) : trimmed
    }
}

private struct SyncedAddonSettingsRow: View {
    let addon: SyncedAddon
    let accentColor: Color
    var canMoveUp: Bool = false
    var canMoveDown: Bool = false
    var onEnabledChange: ((Bool) -> Void)? = nil
    var onRename: (() -> Void)? = nil
    var onDelete: (() -> Void)? = nil
    /// Called with `true` for up, `false` for down. nil hides the arrows.
    var onMove: ((Bool) -> Void)? = nil

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 14) {
            rowButton

            if let onRename {
                AddonReorderButton(systemImage: "pencil", disabled: false, action: onRename)
            }

            // The row itself toggles active/inactive, so a power button beside it
            // did the same job twice. Uninstall is what the row could not offer.
            if let onDelete {
                AddonReorderButton(systemImage: "trash", disabled: false, action: onDelete)
            }

            if let onMove {
                AddonReorderButton(systemImage: "chevron.up", disabled: !canMoveUp) {
                    onMove(true)
                }
                AddonReorderButton(systemImage: "chevron.down", disabled: !canMoveDown) {
                    onMove(false)
                }
            }
        }
    }

    private var rowButton: some View {
        Button(action: { onEnabledChange?(!addon.isEnabled) }) {
            SettingsRowShell(isFocused: isFocused, accentColor: accentColor) {
                addonArtwork

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(addon.name)
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundColor(addon.isEnabled ? .white : .white.opacity(0.46))
                            .lineLimit(1)
                        if let version = addon.version, !version.isEmpty {
                            Text("v\(version)")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(.white.opacity(0.4))
                        }
                        Text(L10n.string("tvos_settings_synced", fallback: "Synced"))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(accentColor)
                    }
                    Text(addon.subtitle)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.white.opacity(addon.isEnabled ? 0.56 : 0.36))
                        .lineLimit(2)
                }

                Spacer(minLength: 20)

                Text(addon.isEnabled ? L10n.string("settings_fusion_badge_url_active", fallback: "Active") : L10n.string("tvos_settings_disabled", fallback: "Disabled"))
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(addon.isEnabled ? .white.opacity(0.7) : .white.opacity(0.42))
                    .lineLimit(1)
            }
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused($isFocused)
        .focusEffectDisabledIfAvailable()
        .entryLockable()
    }

    /// The add-on's own logo once its manifest has been read, falling back to the
    /// sync glyph while that is in flight or for a manifest that ships no
    /// artwork. Logos are wordmarks as often as square icons, so this fits rather
    /// than fills — cropping a wordmark to a square makes it unreadable.
    private var addonArtwork: some View {
        Group {
            if let logoURL = addon.logoURL {
                AsyncImage(url: logoURL) { phase in
                    if let image = phase.image {
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                    } else {
                        fallbackGlyph
                    }
                }
            } else {
                fallbackGlyph
            }
        }
        .frame(width: 48, height: 48)
        .opacity(addon.isEnabled ? 1 : 0.42)
    }

    private var fallbackGlyph: some View {
        Image(systemName: "arrow.triangle.2.circlepath")
            .font(.system(size: 26))
            .foregroundColor(addon.isEnabled ? accentColor : .white.opacity(0.38))
    }
}

private struct AddonSettingsRow: View {
    let addon: AddonItem
    let accentColor: Color
    var canMoveUp: Bool = false
    var canMoveDown: Bool = false
    var onEnabledChange: ((Bool) -> Void)? = nil
    var onDelete: (() -> Void)? = nil
    var onMove: ((Bool) -> Void)? = nil

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 14) {
            rowButton

            if let onDelete {
                AddonReorderButton(systemImage: "trash", disabled: false, action: onDelete)
            }

            if let onMove {
                AddonReorderButton(systemImage: "chevron.up", disabled: !canMoveUp) {
                    onMove(true)
                }
                AddonReorderButton(systemImage: "chevron.down", disabled: !canMoveDown) {
                    onMove(false)
                }
            }
        }
    }

    private var rowButton: some View {
        Button(action: { onEnabledChange?(!addon.isInstalled) }) {
            SettingsRowShell(isFocused: isFocused, accentColor: accentColor) {
                Image(systemName: addon.logoSystemName)
                    .font(.system(size: 26))
                    .foregroundColor(addon.isInstalled ? accentColor : .white.opacity(0.38))
                    .frame(width: 48, height: 48)
                    .opacity(addon.isInstalled ? 1 : 0.42)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(addon.name)
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundColor(addon.isInstalled ? .white : .white.opacity(0.46))
                            .lineLimit(1)
                        if !addon.version.isEmpty {
                            Text("v\(addon.version)")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(.white.opacity(0.4))
                        }
                        Text(L10n.string("tvos_settings_synced", fallback: "Synced"))
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(accentColor)
                    }
                    Text(addon.description)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundColor(.white.opacity(addon.isInstalled ? 0.56 : 0.36))
                        .lineLimit(2)
                }

                Spacer(minLength: 20)

                Text(addon.isInstalled ? L10n.string("settings_fusion_badge_url_active", fallback: "Active") : L10n.string("tvos_settings_disabled", fallback: "Disabled"))
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(addon.isInstalled ? .white.opacity(0.7) : .white.opacity(0.42))
                    .lineLimit(1)
            }
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused($isFocused)
        .focusEffectDisabledIfAvailable()
        .entryLockable()
    }
}
