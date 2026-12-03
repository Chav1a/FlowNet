import SwiftUI

enum LocalCollectionsExportFile {
    static let fileName = "nuvio-collections.json"
    static let storageDirectoryName = "collectionExports"

    static func write(_ data: Data, profileID: String) throws {
        guard LargePayloadStore.write(data, key: profileID, directory: storageDirectoryName, owner: profileID) else {
            throw CocoaError(.fileWriteUnknown)
        }
    }

    static func read(profileID: String) throws -> Data {
        var data: Data?
        let admitted = ProfileRetirement.commit(owner: profileID) {
            data = LargePayloadStore.read(key: profileID, directory: storageDirectoryName)
            return true
        } undo: {}
        guard admitted else { throw CocoaError(.fileReadNoPermission) }
        if let data { return data }
        // The old export has no owner metadata. Keep it available for explicit import.
        return try read()
    }

    static func primaryURL(fileManager: FileManager = .default, cachesDirectory: URL? = nil) -> URL {
        let directory = cachesDirectory ?? fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return directory.appendingPathComponent(fileName)
    }

    static func legacyDocumentsURL(fileManager: FileManager = .default, documentsDirectory: URL? = nil) -> URL? {
        (documentsDirectory ?? fileManager.urls(for: .documentDirectory, in: .userDomainMask).first)?
            .appendingPathComponent(fileName)
    }

    static func read(fileManager: FileManager = .default, cachesDirectory: URL? = nil, documentsDirectory: URL? = nil) throws -> Data {
        let primary = primaryURL(fileManager: fileManager, cachesDirectory: cachesDirectory)
        do {
            return try Data(contentsOf: primary)
        } catch {
            let nsError = error as NSError
            guard nsError.domain == NSCocoaErrorDomain,
                  nsError.code == CocoaError.fileReadNoSuchFile.rawValue,
                  let legacy = legacyDocumentsURL(fileManager: fileManager, documentsDirectory: documentsDirectory) else {
                throw error
            }
            return try Data(contentsOf: legacy)
        }
    }

    static func parse(_ data: Data) -> [[String: Any]]? {
        guard let object = try? JSONSerialization.jsonObject(with: data) else { return nil }
        if let rows = object as? [[String: Any]] {
            return rows.allSatisfy({ $0["id"] is String && $0["title"] is String }) ? rows : nil
        }
        if let wrapped = object as? [String: Any],
           let rows = wrapped["collections"] as? [[String: Any]],
           rows.allSatisfy({ $0["id"] is String && $0["title"] is String }) {
            return rows
        }
        return nil
    }
}

/// Settings → Layout → Collections: Android-style Export / Import / New entry
/// points, liquid-glass panels, and a full create/edit form. Edits mutate the
/// raw synced JSON so Android-only fields survive the round-trip.
struct CollectionsSettingsSection: View {
    let accentColor: Color
    let profileID: String

    @State private var collections: [[String: Any]] = []
    @State private var sidebarCollectionIDs: Set<String> = []
    @State private var disabledHomeCollectionIDs: Set<String> = []
    @State private var activeSheet: CollectionsSheet?
    @State private var statusToast: String?
    @State private var toastClearTask: Task<Void, Never>?

    var body: some View {
        SettingsGroup(title: L10n.string("tmdb_collections_title", fallback: "Collections"), subtitle: L10n.string("tvos_settings_group_catalogs_into_folders_on_your_home_screen", fallback: "Group catalogs into folders on your home screen")) {
            CollectionsActionBar(
                accentColor: accentColor,
                canExport: !collections.isEmpty,
                onExport: exportCollections,
                onImport: { activeSheet = .importCollections },
                onTemplates: { activeSheet = .templates },
                onNew: { activeSheet = .editor(nil) }
            )

            if collections.isEmpty {
                Text(L10n.string("tvos_settings_no_collections_yet_use_new_collection_or_9375fe6e", fallback: "No collections yet. Use New Collection, or Import a JSON backup."))
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(.white.opacity(0.5))
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ForEach(Array(collections.enumerated()), id: \.offset) { index, collection in
                    CollectionSettingsRow(
                        name: (collection["title"] as? String) ?? "Untitled",
                        detail: detailText(for: collection),
                        isPinned: (collection["pinToTop"] as? Bool) ?? false,
                        canTogglePin: !usesSidebar(collection),
                        accentColor: accentColor,
                        onEdit: { activeSheet = .editor(index) },
                        onTogglePin: { togglePin(index) },
                        onDelete: { remove(index) }
                    )
                    if let id = collection["id"] as? String, !id.isEmpty {
                        SettingsToggleRow(
                            title: L10n.string("nav_home", fallback: "Home"),
                            subtitle: (collection["title"] as? String) ?? "Collection",
                            isOn: Binding(
                                get: { !disabledHomeCollectionIDs.contains(id) },
                                set: { enabled in
                                    guard let settings else { return }
                                    TVHomeCatalogOrder.setCollectionEnabled(id, isEnabled: enabled, in: settings)
                                    disabledHomeCollectionIDs = TVHomeCatalogOrder.disabledCollectionIds(in: settings)
                                    HomeContentRevision.shared.noteCatalogSettingsChanged()
                                }
                            ),
                            accentColor: accentColor
                        )
                        if #available(tvOS 18.0, *) {
                            SettingsToggleRow(
                                title: L10n.string("collection_home_sidebar_title", fallback: "Collection pages in sidebar"),
                                subtitle: L10n.string("collection_home_sidebar_subtitle", fallback: "Browse each collection folder with your Home layout. Your Home stays customizable."),
                                isOn: Binding(
                                    get: { sidebarCollectionIDs.contains(id) },
                                    set: { enabled in
                                        CollectionSidebarPreferences.setEnabled(enabled, collectionID: id, profileID: profileID)
                                        sidebarCollectionIDs = CollectionSidebarPreferences.collectionIDs(profileID: profileID)
                                    }
                                ),
                                accentColor: accentColor
                            )
                        }
                    }
                }
            }

            if let statusToast {
                Text(statusToast)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(accentColor)
                    .transition(.opacity)
            }
        }
        .onAppear(perform: reloadPlacement)
        .onReceive(NotificationCenter.default.publisher(for: CollectionsStore.changedNotification).receive(on: RunLoop.main)) { _ in
            reloadPlacement()
        }
        .onReceive(NotificationCenter.default.publisher(for: TVHomeCatalogOrder.changedNotification).receive(on: RunLoop.main)) { _ in
            reloadPlacement()
        }
        .onReceive(NotificationCenter.default.publisher(for: CollectionSidebarPreferences.changedNotification).receive(on: RunLoop.main)) { _ in
            reloadPlacement()
        }
        .sheet(item: $activeSheet) { sheet in
            Group {
                switch sheet {
                case .importCollections:
                    ImportCollectionsSheet(accentColor: accentColor, profileID: profileID) { imported in
                        importCollections(imported)
                    }
                case .templates:
                    CollectionTemplatesFlowSheet(accentColor: accentColor) { payload in
                        collections.append(payload)
                        CollectionsStore.saveLocalEdit(collections, profileID: profileID)
                        let title = (payload["title"] as? String) ?? "Collection"
                        showToast(title)
                    }
                case .editor(let index):
                    CollectionEditorSheet(
                        accentColor: accentColor,
                        existing: index.flatMap { collections[safe: $0] },
                        onSave: { payload in
                            if let index {
                                guard collections.indices.contains(index) else { return }
                                // Preserve unknown Android-only keys by merging onto the existing dict.
                                var merged = collections[index]
                                for (key, value) in payload { merged[key] = value }
                                collections[index] = merged
                            } else {
                                collections.append(payload)
                            }
                            CollectionsStore.saveLocalEdit(collections, profileID: profileID)
                        }
                    )
                }
            }
            // Let liquid glass frost over Settings instead of an opaque sheet plate.
            .modifier(ClearPresentationBackgroundIfAvailable())
        }
    }

    private var settings: UserDefaults? {
        let suite = ProfileSettings.store(for: profileID)
        return suite === UserDefaults.standard ? nil : suite
    }

    private func reloadPlacement() {
        collections = CollectionsStore.rawCollections(profileID: profileID)
        sidebarCollectionIDs = CollectionSidebarPreferences.collectionIDs(profileID: profileID)
        disabledHomeCollectionIDs = settings.map { TVHomeCatalogOrder.disabledCollectionIds(in: $0) } ?? []
    }

    private func detailText(for collection: [String: Any]) -> String {
        let folders = (collection["folders"] as? [[String: Any]]) ?? []
        let sourceCount = folders.reduce(0) { partial, folder in
            partial + (((folder["sources"] as? [[String: Any]])?.count) ?? 0)
                + (((folder["catalogSources"] as? [[String: Any]])?.count) ?? 0)
        }
        let folderText = "\(folders.count) folder\(folders.count == 1 ? "" : "s")"
        return "\(folderText) • \(sourceCount) catalog\(sourceCount == 1 ? "" : "s")"
    }

    private func exportCollections() {
        guard let data = try? JSONSerialization.data(
            withJSONObject: collections,
            options: [.prettyPrinted, .sortedKeys]
        ) else {
            showToast("Export failed")
            return
        }
        // tvOS has no general pasteboard/share sheet for arbitrary files in this
        // context — write a stable JSON export the Import flow can re-load.
        do {
            try LocalCollectionsExportFile.write(data, profileID: profileID)
            showToast("Exported on this Apple TV")
        } catch {
            showToast("Export failed: \(error.localizedDescription)")
        }
    }

    private func importCollections(_ imported: [[String: Any]]) {
        // Merge by id: imported wins on collision, existing keep unique entries.
        var byId: [String: [String: Any]] = [:]
        for row in collections {
            if let id = row["id"] as? String { byId[id] = row }
        }
        for row in imported {
            if let id = row["id"] as? String { byId[id] = row }
        }
        // Preserve order: existing first, then newly imported ids.
        var merged: [[String: Any]] = []
        var seen = Set<String>()
        for row in collections {
            guard let id = row["id"] as? String, let latest = byId[id], seen.insert(id).inserted else { continue }
            merged.append(latest)
        }
        for row in imported {
            guard let id = row["id"] as? String, let latest = byId[id], seen.insert(id).inserted else { continue }
            merged.append(latest)
        }
        collections = merged
        CollectionsStore.saveLocalEdit(collections, profileID: profileID)
        showToast("Imported \(imported.count) collection\(imported.count == 1 ? "" : "s")")
    }

    private func usesSidebar(_ collection: [String: Any]) -> Bool {
        guard #available(tvOS 18.0, *), let id = collection["id"] as? String else { return false }
        return sidebarCollectionIDs.contains(id)
    }

    private func togglePin(_ index: Int) {
        guard collections.indices.contains(index), !usesSidebar(collections[index]) else { return }
        let pinned = (collections[index]["pinToTop"] as? Bool) ?? false
        collections[index]["pinToTop"] = !pinned
        CollectionsStore.saveLocalEdit(collections, profileID: profileID)
    }

    private func remove(_ index: Int) {
        guard collections.indices.contains(index) else { return }
        collections.remove(at: index)
        CollectionsStore.saveLocalEdit(collections, profileID: profileID)
    }

    private func showToast(_ message: String) {
        toastClearTask?.cancel()
        withAnimation(.easeOut(duration: 0.2)) { statusToast = message }
        toastClearTask = Task {
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                withAnimation(.easeOut(duration: 0.2)) { statusToast = nil }
            }
        }
    }
}

private enum CollectionsSheet: Identifiable {
    case importCollections
    case templates
    case editor(Int?)

    var id: String {
        switch self {
        case .importCollections: return "import"
        case .templates: return "templates"
        case .editor(let index): return "editor-\(index.map(String.init) ?? "new")"
        }
    }
}

extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

/// Export / Import / New Collection actions — same Liquid Glass chrome as the profile buttons.
private struct CollectionsActionBar: View {
    let accentColor: Color
    let canExport: Bool
    let onExport: () -> Void
    let onImport: () -> Void
    let onTemplates: () -> Void
    let onNew: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            CollectionsGlassButton(
                title: L10n.string("tvos_settings_export", fallback: "Export"),
                systemImage: "square.and.arrow.up",
                prominent: false,
                disabled: !canExport,
                action: onExport
            )
            CollectionsGlassButton(
                title: L10n.string("action_import", fallback: "Import"),
                systemImage: "square.and.arrow.down",
                prominent: false,
                disabled: false,
                action: onImport
            )
            CollectionsGlassButton(
                title: "Templates",
                systemImage: "rectangle.stack.badge.plus",
                prominent: false,
                disabled: false,
                action: onTemplates
            )
            CollectionsGlassButton(
                title: L10n.string("tvos_settings_new_collection", fallback: "New Collection"),
                systemImage: "plus",
                prominent: true,
                disabled: false,
                action: onNew
            )
        }
        .padding(28)
        .frame(maxWidth: .infinity, alignment: .center)
    }
}

/// Settings-style capsule button — flat glass fill + focus outline (matches
/// settings pills / FilterChip) so nested glass panels don't double-box.
struct CollectionsGlassButton: View {
    let title: String
    var systemImage: String? = nil
    var prominent: Bool = false
    var disabled: Bool = false
    let action: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let systemImage { Image(systemName: systemImage) }
                Text(title)
            }
            .font(.system(size: 22, weight: .semibold))
            .foregroundColor(foreground)
            .padding(.horizontal, 26)
            .frame(height: 58)
            .frame(minWidth: 180)
            .background(chipBackground, in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(borderColor, lineWidth: focused ? AppFocusOutline.width : 1)
            )
            .opacity(disabled ? 0.5 : 1)
            .scaleEffect(focused && !disabled ? 1.03 : 1)
        }
        .buttonStyle(PosterCardButtonStyle())
        .disabled(disabled)
        .focused($focused)
        .focusEffectDisabledIfAvailable()
        .animation(.easeOut(duration: 0.12), value: focused)
        .entryLockable()
    }

    private var foreground: Color {
        if focused || prominent { return .black }
        return .white.opacity(0.9)
    }

    private var chipBackground: Color {
        if focused { return .white }
        if prominent { return Color.white.opacity(0.88) }
        return Color.white.opacity(0.08)
    }

    private var borderColor: Color {
        if focused { return AppFocusOutline.color }
        return Color.white.opacity(prominent ? 0.20 : 0.14)
    }
}

private struct CollectionSettingsRow: View {
    let name: String
    let detail: String
    let isPinned: Bool
    var canTogglePin = true
    let accentColor: Color
    let onEdit: () -> Void
    let onTogglePin: () -> Void
    let onDelete: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 14) {
            Button(action: onEdit) {
                SettingsRowShell(isFocused: isFocused, accentColor: accentColor) {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 24))
                        .foregroundColor(accentColor)
                        .frame(width: 48, height: 48)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(name)
                                .font(.system(size: 22, weight: .semibold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            if isPinned {
                                Text(L10n.string("tvos_settings_pinned", fallback: "PINNED"))
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(accentColor)
                            }
                        }
                        Text(
                            L10n.format(
                                "tvos_settings_detail_click_to_edit",
                                fallback: "%@ — click to edit",
                                detail
                            )
                        )
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.white.opacity(0.56))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 20)
                }
            }
            .buttonStyle(PosterCardButtonStyle())
            .focused($isFocused)
            .focusEffectDisabledIfAvailable()
            .entryLockable()

            AddonReorderButton(systemImage: isPinned ? "pin.slash" : "pin", disabled: !canTogglePin, action: onTogglePin)
            AddonReorderButton(systemImage: "trash", disabled: false, action: onDelete)
        }
    }
}
