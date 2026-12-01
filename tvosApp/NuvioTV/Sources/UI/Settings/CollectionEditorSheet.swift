import SwiftUI
import UIKit

/// Full create/edit sheet matching Android CollectionEditor essentials:
/// name, pin-to-top, focus glow, view mode, folders, and catalog sources.
struct CollectionEditorSheet: View {
    let accentColor: Color
    let existing: [String: Any]?
    var createsNew = false
    let onSave: ([String: Any]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var title: String = ""
    @State private var pinToTop = false
    @State private var focusGlowEnabled = true
    @State private var viewMode = "TABBED_GRID"
    @State private var showAllTab = true
    @State private var sidebarLayoutLocked = false
    @State private var folders: [[String: Any]] = []
    @State private var sourcePicker: FolderSourcePicker?

    private var isNew: Bool { existing == nil || createsNew }

    /// Which source-add/edit flow is open for a folder index (Android: Catalog / TMDB / Trakt / MDBList).
    private enum FolderSourcePicker: Identifiable {
        case catalogs(Int)
        case tmdb(folderIndex: Int, sourceIndex: Int?, initialSource: [String: Any]?)
        case trakt(folderIndex: Int, sourceIndex: Int?, initialSource: [String: Any]?)
        case mdblist(folderIndex: Int, sourceIndex: Int?, initialSource: [String: Any]?)

        var id: String {
            switch self {
            case .catalogs(let i):
                return "catalogs-\(i)"
            case .tmdb(let fi, let si, _):
                return "tmdb-\(fi)-\(si.map(String.init) ?? "new")"
            case .trakt(let fi, let si, _):
                return "trakt-\(fi)-\(si.map(String.init) ?? "new")"
            case .mdblist(let fi, let si, _):
                return "mdblist-\(fi)-\(si.map(String.init) ?? "new")"
            }
        }

        var folderIndex: Int {
            switch self {
            case .catalogs(let i): return i
            case .tmdb(let fi, _, _), .trakt(let fi, _, _), .mdblist(let fi, _, _): return fi
            }
        }
    }

    private let viewModes: [(id: String, label: String)] = [
        ("TABBED_GRID", "Tabs"),
        ("ROWS", "Rows"),
        ("FOLLOW_LAYOUT", "Follow layout")
    ]

    var body: some View {
        // Match LanguagePickerWindow (Preferred Subtitle / Preferred Audio): same
        // scrim, 900pt panel width, settingsGlass chrome, and footer layout.
        ZStack {
            Color.black.opacity(0.62)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 0) {
                // Fixed header — above scroll content (zIndex) so scrolled rows
                // never paint through the title.
                HStack(spacing: 18) {
                    Image(systemName: isNew ? "folder.badge.plus" : "folder.fill")
                        .font(.system(size: 38, weight: .semibold))
                        .foregroundColor(accentColor)
                        .frame(width: 58, height: 58)
                        .settingsGlass(shape: Circle(), isProminent: true)

                    VStack(alignment: .leading, spacing: 5) {
                        Text(isNew ? L10n.string("tvos_settings_new_collection", fallback: "New Collection") : L10n.string("tvos_settings_edit_collection", fallback: "Edit Collection"))
                            .font(.system(size: 34, weight: .bold))
                            .foregroundColor(.white)
                        Text(isNew
                             ? "Name the collection, pin it if you want, then add folders and catalogs."
                             : "Update folders, pin status, and catalog sources for this collection.")
                            .font(.system(size: 19, weight: .medium))
                            .foregroundColor(.white.opacity(0.58))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.bottom, 22)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.black.opacity(0.001)) // solid hit/layer for stacking
                .zIndex(2)

                // Clipped scroll region (same pattern as LanguagePickerWindow).
                // Do NOT use scrollClipDisabled — that let content bleed through
                // the header and Cancel/Create footer.
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        // Same glass search bar as the Search tab (magnifier +
                        // hidden UITextField + GlassCapsule), not a native TextField.
                        // Do not auto-focus / open the keyboard on present.
                        SettingsSearchStyleField(
                            text: $title,
                            placeholder: L10n.string("tvos_settings_collection_name", fallback: "Collection name"),
                            autoFocus: false
                        )

                        // Same row chrome as the rest of Settings (SettingsRowShell
                        // + focus outline) — avoids nested glass panels / double boxes.
                        SettingsToggleRow(
                            title: L10n.string("tvos_settings_pin_above_catalogs", fallback: "Pin above catalogs"),
                            subtitle: L10n.string("tvos_settings_show_this_collection_above_standard_home_rows", fallback: "Show this collection above standard Home rows"),
                            isOn: $pinToTop,
                            accentColor: accentColor,
                            enabled: !sidebarLayoutLocked
                        )

                        SettingsToggleRow(
                            title: L10n.string("tvos_settings_focus_glow", fallback: "Focus glow"),
                            subtitle: L10n.string("tvos_settings_soft_glow_around_focused_folder_cards_android", fallback: "Soft glow around focused folder cards (Android)"),
                            isOn: $focusGlowEnabled,
                            accentColor: accentColor,
                            enabled: !sidebarLayoutLocked
                        )

                        SettingsToggleRow(
                            title: L10n.string("tvos_settings_show_all_tab", fallback: "Show All tab"),
                            subtitle: L10n.string("tvos_settings_include_an_all_tab_when_browsing_folder_tabs", fallback: "Include an All tab when browsing folder tabs"),
                            isOn: $showAllTab,
                            accentColor: accentColor,
                            enabled: !sidebarLayoutLocked
                        )

                        VStack(alignment: .leading, spacing: 12) {
                            Text(L10n.string("tvos_settings_view_mode", fallback: "View mode"))
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(.white.opacity(0.55))
                            HStack(spacing: 12) {
                                ForEach(viewModes, id: \.id) { mode in
                                    CollectionChipButton(
                                        title: mode.label,
                                        isSelected: viewMode == mode.id
                                    ) {
                                        viewMode = mode.id
                                    }
                                }
                            }
                        }
                        .disabled(sidebarLayoutLocked)
                        .opacity(sidebarLayoutLocked ? 0.45 : 1)

                        if sidebarLayoutLocked {
                            Text(L10n.string(
                                "collection_sidebar_layout_locked",
                                fallback: "Turn off collection pages in sidebar to change these options. Sidebar pages use your Home layout."
                            ))
                            .font(.system(size: 17, weight: .medium))
                            .foregroundColor(.white.opacity(0.6))
                            .fixedSize(horizontal: false, vertical: true)
                        }

                        Divider().background(Color.white.opacity(0.1)).padding(.vertical, 2)

                        VStack(alignment: .leading, spacing: 14) {
                            HStack {
                                Text(L10n.string("tvos_settings_folders", fallback: "Folders"))
                                    .font(.system(size: 22, weight: .bold))
                                    .foregroundColor(.white)
                                Spacer()
                                CollectionsGlassButton(
                                    title: L10n.string("tvos_settings_add_folder", fallback: "Add folder"),
                                    systemImage: "plus",
                                    prominent: false,
                                    action: addFolder
                                )
                            }

                            if folders.isEmpty {
                                Text(L10n.string("tvos_settings_add_at_least_one_folder_then_attach_catalogs", fallback: "Add at least one folder, then attach catalogs."))
                                    .font(.system(size: 18, weight: .medium))
                                    .foregroundColor(.white.opacity(0.5))
                            }

                            ForEach(Array(folders.enumerated()), id: \.offset) { index, folder in
                                CollectionFolderEditorCard(
                                    folder: binding(forFolderAt: index),
                                    accentColor: accentColor,
                                    onAddCatalog: { sourcePicker = .catalogs(index) },
                                    onAddTmdb: { sourcePicker = .tmdb(folderIndex: index, sourceIndex: nil, initialSource: nil) },
                                    onAddTrakt: { sourcePicker = .trakt(folderIndex: index, sourceIndex: nil, initialSource: nil) },
                                    onAddMdbList: { sourcePicker = .mdblist(folderIndex: index, sourceIndex: nil, initialSource: nil) },
                                    onEditSource: { sourceIndex, source in editSource(source, inFolder: index, atSource: sourceIndex) },
                                    onDelete: { removeFolder(at: index) }
                                )
                            }
                        }
                    }
                    .padding(.top, 2)
                    // Room so the last focused control can scroll fully above footer.
                    .padding(.bottom, 36)
                    // Extra side inset so focus-scaled chips/buttons don't clip
                    // against the scroll/panel edges (Add folder, View mode, etc.).
                    .padding(.horizontal, 12)
                }
                .frame(maxHeight: 520)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .focusSection()
                .zIndex(0)

                // Fixed footer — sits above scroll so Cancel/Create never sit
                // under/over folder rows.
                HStack(spacing: 14) {
                    Spacer()
                    CollectionsGlassButton(title: L10n.string("action_cancel", fallback: "Cancel"), action: { dismiss() })
                    CollectionsGlassButton(
                        title: isNew ? L10n.string("library_list_create", fallback: "Create") : L10n.string("action_save", fallback: "Save"),
                        systemImage: isNew ? "plus" : "checkmark",
                        prominent: true,
                        disabled: !canSave,
                        action: save
                    )
                }
                .padding(.top, 22)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity)
                .background(Color.black.opacity(0.001))
                .zIndex(2)
            }
            // Wider side padding than Preferred Subtitle (34) so scaled controls
            // clear the rounded glass edge instead of getting clipped.
            .padding(.vertical, 34)
            .padding(.horizontal, 48)
            .frame(width: 900)
            .settingsGlass(shape: RoundedRectangle(cornerRadius: 34, style: .continuous), isProminent: true)
            .overlay(
                RoundedRectangle(cornerRadius: 34, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.20), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear(perform: loadExisting)
        .onReceive(NotificationCenter.default.publisher(for: CollectionSidebarPreferences.changedNotification).receive(on: RunLoop.main)) { _ in
            refreshSidebarLayoutLock()
        }
        .sheet(item: $sourcePicker) { picker in
            switch picker {
            case .catalogs(let index):
                CollectionCatalogPickerSheet(
                    collectionName: folderTitle(at: index),
                    selectedIds: selectedSourceIds(at: index),
                    onToggle: { option in toggleSource(option, at: index) }
                )
            case .tmdb(let folderIndex, let sourceIndex, let initial):
                CollectionTmdbSourceSheet(accentColor: accentColor, initialSource: initial) { payload in
                    saveSource(payload, inFolder: folderIndex, atSource: sourceIndex)
                }
            case .trakt(let folderIndex, let sourceIndex, let initial):
                CollectionTraktSourceSheet(accentColor: accentColor, initialSource: initial) { payload in
                    saveSource(payload, inFolder: folderIndex, atSource: sourceIndex)
                }
            case .mdblist(let folderIndex, let sourceIndex, let initial):
                CollectionMdbListSourceSheet(accentColor: accentColor, initialSource: initial) { payload in
                    saveSource(payload, inFolder: folderIndex, atSource: sourceIndex)
                }
            }
        }
    }

    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !folders.isEmpty
    }

    private func loadExisting() {
        refreshSidebarLayoutLock()
        guard let existing else {
            // Seed one empty folder (title is placeholder-only until the user types).
            folders = [Self.makeEmptyFolder(title: "")]
            return
        }
        title = (existing["title"] as? String) ?? ""
        pinToTop = (existing["pinToTop"] as? Bool) ?? false
        focusGlowEnabled = (existing["focusGlowEnabled"] as? Bool) ?? true
        viewMode = (existing["viewMode"] as? String) ?? "TABBED_GRID"
        showAllTab = (existing["showAllTab"] as? Bool) ?? true
        folders = (existing["folders"] as? [[String: Any]]) ?? []
        if folders.isEmpty {
            folders = [Self.makeEmptyFolder(title: "")]
        }
    }

    private func refreshSidebarLayoutLock() {
        guard #available(tvOS 18.0, *), !isNew,
              let id = existing?["id"] as? String else {
            sidebarLayoutLocked = false
            return
        }
        sidebarLayoutLocked = CollectionSidebarPreferences.collectionIDs(
            profileID: CollectionsStore.activeProfileId
        ).contains(id)
    }

    private static func makeEmptyFolder(title: String) -> [String: Any] {
        [
            "id": UUID().uuidString,
            "title": title,
            "tileShape": "SQUARE",
            "hideTitle": false,
            "focusGifEnabled": true,
            "sources": [[String: Any]]()
        ]
    }

    private func save() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !folders.isEmpty else { return }
        // If the only folder still has an empty title, inherit the collection name.
        var savedFolders = folders
        if savedFolders.count == 1 {
            let folderTitle = (savedFolders[0]["title"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if folderTitle.isEmpty {
                savedFolders[0]["title"] = trimmed
            }
        }
        var payload: [String: Any] = [
            "id": createsNew ? UUID().uuidString : ((existing?["id"] as? String) ?? UUID().uuidString),
            "title": trimmed,
            "pinToTop": pinToTop,
            "focusGlowEnabled": focusGlowEnabled,
            "viewMode": viewMode,
            "showAllTab": showAllTab,
            "folders": savedFolders
        ]
        if let backdrop = existing?["backdropImageUrl"] as? String {
            payload["backdropImageUrl"] = backdrop
        }
        for key in ["templateID", "templateVersion"] {
            if let value = existing?[key] {
                payload[key] = value
            }
        }
        onSave(payload)
        dismiss()
    }

    private func addFolder() {
        folders.append(Self.makeEmptyFolder(title: ""))
    }

    private func appendSource(_ source: [String: Any], at index: Int) {
        saveSource(source, inFolder: index, atSource: nil)
    }

    private func saveSource(_ source: [String: Any], inFolder folderIndex: Int, atSource sourceIndex: Int?) {
        guard folders.indices.contains(folderIndex) else { return }
        var sources = (folders[folderIndex]["sources"] as? [[String: Any]]) ?? []
        if let sourceIndex, sources.indices.contains(sourceIndex) {
            sources[sourceIndex] = source
        } else {
            sources.append(source)
        }
        folders[folderIndex]["sources"] = sources
    }

    private func editSource(_ source: [String: Any], inFolder folderIndex: Int, atSource sourceIndex: Int) {
        let provider = (source["provider"] as? String ?? "addon").lowercased()
        switch provider {
        case "tmdb":
            sourcePicker = .tmdb(folderIndex: folderIndex, sourceIndex: sourceIndex, initialSource: source)
        case "trakt":
            sourcePicker = .trakt(folderIndex: folderIndex, sourceIndex: sourceIndex, initialSource: source)
        case "mdblist":
            sourcePicker = .mdblist(folderIndex: folderIndex, sourceIndex: sourceIndex, initialSource: source)
        default:
            sourcePicker = .catalogs(folderIndex)
        }
    }

    private func removeFolder(at index: Int) {
        guard folders.indices.contains(index) else { return }
        folders.remove(at: index)
    }

    private func binding(forFolderAt index: Int) -> Binding<[String: Any]> {
        Binding(
            get: { folders.indices.contains(index) ? folders[index] : [:] },
            set: { newValue in
                guard folders.indices.contains(index) else { return }
                folders[index] = newValue
            }
        )
    }

    private func folderTitle(at index: Int) -> String {
        (folders[safe: index]?["title"] as? String) ?? "Folder"
    }

    private func selectedSourceIds(at index: Int) -> Set<String> {
        guard let folder = folders[safe: index] else { return [] }
        var ids = Set<String>()
        for source in (folder["sources"] as? [[String: Any]]) ?? [] {
            if let addonId = source["addonId"] as? String,
               let type = source["type"] as? String,
               let catalogId = source["catalogId"] as? String {
                ids.insert("\(addonId)_\(type)_\(catalogId)")
            }
        }
        return ids
    }

    private func toggleSource(_ option: AddonCatalogOption, at index: Int) {
        guard folders.indices.contains(index) else { return }
        var sources = (folders[index]["sources"] as? [[String: Any]]) ?? []
        let matches: ([String: Any]) -> Bool = { source in
            source["addonId"] as? String == option.addonId
                && source["type"] as? String == option.type
                && source["catalogId"] as? String == option.catalogId
        }
        if sources.contains(where: matches) {
            sources.removeAll(where: matches)
        } else {
            sources.append([
                "provider": "addon",
                "addonId": option.addonId,
                "type": option.type,
                "catalogId": option.catalogId,
                "title": option.catalogName
            ])
        }
        folders[index]["sources"] = sources
    }

}

/// Glass search-style field matching `SearchView.searchBar`: hidden UITextField
/// (no system white pill), optional magnifier + live text, clear, `GlassCapsule`.
struct SettingsSearchStyleField: View {
    @Binding var text: String
    var placeholder: String = L10n.string("nav_search", fallback: "Search")
    var autoFocus: Bool = false
    var showsClear: Bool = true
    /// When false, omits the magnifying-glass (e.g. folder title with an icon outside).
    var showsMagnifier: Bool = true
    var height: CGFloat = 86
    var fontSize: CGFloat = 30
    var horizontalPadding: CGFloat = 34

    @FocusState private var isFocused: Bool
    @State private var isEditing = false

    var body: some View {
        ZStack(alignment: .leading) {
            HiddenSettingsTextField(
                text: $text,
                isEditing: $isEditing
            )
            .frame(width: 1, height: 1)
            .offset(x: -4_000)
            .allowsHitTesting(false)

            Button {
                isFocused = true
                isEditing = true
            } label: {
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: height)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PosterCardButtonStyle())
            .focused($isFocused)
            .focusEffectDisabledIfAvailable()

            HStack(spacing: showsMagnifier ? 18 : 0) {
                if showsMagnifier {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: fontSize, weight: .semibold))
                        .foregroundColor(.white.opacity(0.7))
                }

                Text(text.isEmpty ? placeholder : text)
                    .font(.system(size: fontSize, weight: .regular))
                    .foregroundColor(text.isEmpty ? .white.opacity(0.45) : .white)
                    .lineLimit(1)
                    .allowsHitTesting(false)

                Spacer(minLength: 0)

                if showsClear && !text.isEmpty {
                    Button {
                        text = ""
                        isFocused = true
                        isEditing = false
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: fontSize))
                            .foregroundColor(.white.opacity(0.55))
                    }
                    .buttonStyle(PosterCardButtonStyle())
                    .focusEffectDisabledIfAvailable()
                }
            }
        }
        .padding(.horizontal, horizontalPadding)
        .frame(height: height)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(GlassCapsule(focused: isFocused || isEditing))
        .onAppear {
            guard autoFocus else { return }
            DispatchQueue.main.async {
                isFocused = true
                isEditing = true
            }
        }
    }
}

/// Settings-style chip (same glass language as category pills / FilterChip).
/// Uses a flat fill + focus outline instead of nested `loginGlassCapsule`
/// so chips do not read as a second glass box inside the editor panel.
struct CollectionChipButton: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(textColor)
                .padding(.horizontal, 28)
                .frame(height: 52)
                .background(chipBackground, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(borderColor, lineWidth: focused ? AppFocusOutline.width : 1)
                )
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused($focused)
        .focusEffectDisabledIfAvailable()
        .scaleEffect(focused ? 1.05 : 1)
        .animation(.easeOut(duration: 0.12), value: focused)
        .animation(.easeOut(duration: 0.12), value: isSelected)
    }

    private var textColor: Color {
        if focused { return .black }
        return isSelected ? .white.opacity(0.96) : .white.opacity(0.85)
    }

    private var chipBackground: Color {
        if focused { return .white }
        return Color.white.opacity(isSelected ? 0.18 : 0.06)
    }

    private var borderColor: Color {
        if focused { return AppFocusOutline.color }
        return Color.white.opacity(isSelected ? 0.28 : 0.12)
    }
}

/// Folder create/edit card matching Android `FolderEditorContent` field order:
/// title → cover (none/emoji/image) → focus GIF → hero backdrop/video/logo →
/// tile shape → hide title → catalogs (addon / TMDB / Trakt).
private struct CollectionFolderEditorCard: View {
    @Binding var folder: [String: Any]
    let accentColor: Color
    let onAddCatalog: () -> Void
    let onAddTmdb: () -> Void
    let onAddTrakt: () -> Void
    let onAddMdbList: () -> Void
    let onEditSource: (Int, [String: Any]) -> Void
    let onDelete: () -> Void

    private enum CoverMode: String, CaseIterable, Identifiable {
        case none = "None"
        case emoji = "Emoji"
        case image = "Image URL"
        var id: String { rawValue }
    }

    private let coverEmojis = ["📁", "🎬", "⭐", "🔥", "💎", "🎮", "📺", "🚀", "❤️", "🎵", "🍿", "🏆"]

    /// Matches Preferred Subtitle / LanguagePickerWindow panel radius.
    private let cardRadius: CGFloat = 34

    /// Dictionary subscripts on `Binding<[String: Any]>` do not write back
    /// (value-type copy). Always assign a full replacement dictionary.
    private func updateFolder(_ mutate: (inout [String: Any]) -> Void) {
        var copy = folder
        mutate(&copy)
        folder = copy
    }

    private func stringBinding(_ key: String) -> Binding<String> {
        Binding(
            get: { (folder[key] as? String) ?? "" },
            set: { newValue in
                updateFolder { dict in
                    // Title stays as "" (placeholder mode); other empty optionals drop the key.
                    if key == "title" {
                        dict[key] = newValue
                        return
                    }
                    let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmed.isEmpty {
                        dict.removeValue(forKey: key)
                    } else {
                        dict[key] = trimmed
                    }
                }
            }
        )
    }

    private func boolBinding(_ key: String, default defaultValue: Bool) -> Binding<Bool> {
        Binding(
            get: { (folder[key] as? Bool) ?? defaultValue },
            set: { newValue in updateFolder { $0[key] = newValue } }
        )
    }

    private var tileShape: CollectionTileShape {
        CollectionTileShape.fromStored(folder["tileShape"] as? String)
    }

    private var sources: [[String: Any]] {
        (folder["sources"] as? [[String: Any]]) ?? []
    }

    private var coverMode: CoverMode {
        // Non-nil key = that mode, even when the value is still empty (placeholder).
        if folder["coverImageUrl"] != nil { return .image }
        if folder["coverEmoji"] != nil { return .emoji }
        return .none
    }

    private var coverImageBinding: Binding<String> {
        Binding(
            get: { (folder["coverImageUrl"] as? String) ?? "" },
            // Keep the key (even empty) so Image URL mode stays selected.
            set: { newValue in updateFolder { $0["coverImageUrl"] = newValue } }
        )
    }

    private var coverEmojiBinding: Binding<String> {
        Binding(
            get: { (folder["coverEmoji"] as? String) ?? "" },
            // Keep the key so Emoji mode stays selected while empty.
            set: { newValue in updateFolder { $0["coverEmoji"] = newValue } }
        )
    }

    private func setCoverMode(_ mode: CoverMode) {
        updateFolder { dict in
            switch mode {
            case .none:
                dict.removeValue(forKey: "coverImageUrl")
                dict.removeValue(forKey: "coverEmoji")
            case .emoji:
                dict.removeValue(forKey: "coverImageUrl")
                // Don't prefill emoji as "real" text — leave empty until user picks.
                if dict["coverEmoji"] == nil {
                    dict["coverEmoji"] = ""
                }
            case .image:
                dict.removeValue(forKey: "coverEmoji")
                if dict["coverImageUrl"] == nil {
                    dict["coverImageUrl"] = ""
                }
            }
        }
    }

    private func sourceLabel(_ source: [String: Any]) -> String {
        let provider = (source["provider"] as? String ?? "addon").lowercased()
        switch provider {
        case "tmdb":
            let title = (source["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let type = source["tmdbSourceType"] as? String ?? "TMDB"
            if let title, !title.isEmpty {
                return L10n.format("tvos_settings_tmdb_title", fallback: "TMDB · %@", title)
            }
            return L10n.format("tvos_settings_tmdb_type", fallback: "TMDB · %@", type)
        case "trakt":
            let title = (source["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let title, !title.isEmpty {
                return L10n.format("tvos_settings_trakt_title", fallback: "Trakt · %@", title)
            }
            if let id = source["traktListId"] {
                return L10n.format("tvos_settings_trakt_list_id", fallback: "Trakt · list %@", "\(id)")
            }
            return L10n.string("tvos_settings_trakt_list", fallback: "Trakt list")
        case "mdblist":
            let title = (source["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let title, !title.isEmpty {
                return L10n.format("tvos_settings_mdblist_title", fallback: "MDBList · %@", title)
            }
            if let slug = (source["mdblistSlug"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !slug.isEmpty {
                return L10n.format("tvos_settings_mdblist_slug", fallback: "MDBList · %@", slug)
            }
            if let id = source["mdblistId"] {
                return L10n.format("tvos_settings_mdblist_id", fallback: "MDBList · list %@", "\(id)")
            }
            return L10n.string("tvos_settings_mdblist_list", fallback: "MDBList")
        default:
            let catalogId = source["catalogId"] as? String ?? "catalog"
            let type = (source["type"] as? String ?? "").capitalized
            let addon = source["addonId"] as? String ?? "addon"
            return type.isEmpty ? "\(addon) · \(catalogId)" : "\(type) · \(catalogId)"
        }
    }

    private func removeSource(at index: Int) {
        updateFolder { dict in
            var list = (dict["sources"] as? [[String: Any]]) ?? []
            guard list.indices.contains(index) else { return }
            list.remove(at: index)
            dict["sources"] = list
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .center, spacing: 14) {
                // Same glass search bar as collection title — empty placeholder, no seed text.
                SettingsSearchStyleField(
                    text: stringBinding("title"),
                    placeholder: L10n.string("tvos_settings_folder_title", fallback: "Folder title"),
                    showsMagnifier: true,
                    height: 64,
                    fontSize: 24,
                    horizontalPadding: 24
                )

                CollectionsGlassButton(
                    title: L10n.string("tvos_settings_remove", fallback: "Remove"),
                    systemImage: "trash",
                    action: onDelete
                )
            }

            // MARK: Cover — None / Emoji / Image URL
            labeledSection("Cover") {
                HStack(spacing: 12) {
                    ForEach(CoverMode.allCases) { mode in
                        CollectionChipButton(
                            title: mode == .emoji && coverMode == .emoji
                                ? {
                                    let e = (folder["coverEmoji"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                                    return e.isEmpty ? "Emoji" : "\(e) Emoji"
                                }()
                                : mode.rawValue,
                            isSelected: coverMode == mode
                        ) {
                            setCoverMode(mode)
                        }
                    }
                }

                if coverMode == .image {
                    SettingsSearchStyleField(
                        text: coverImageBinding,
                        placeholder: L10n.string("tvos_settings_image_url", fallback: "Image URL"),
                        height: 58,
                        fontSize: 20,
                        horizontalPadding: 22
                    )
                }

                if coverMode == .emoji {
                    SettingsSearchStyleField(
                        text: coverEmojiBinding,
                        placeholder: L10n.string("tvos_settings_type_or_pick_an_emoji", fallback: "Type or pick an emoji"),
                        showsMagnifier: false,
                        height: 58,
                        fontSize: 22,
                        horizontalPadding: 22
                    )
                    // Dedicated emoji chips — CollectionChipButton was clipping/hiding glyphs.
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(coverEmojis, id: \.self) { emoji in
                                CollectionEmojiChip(
                                    emoji: emoji,
                                    isSelected: (folder["coverEmoji"] as? String) == emoji
                                ) {
                                    updateFolder { $0["coverEmoji"] = emoji }
                                }
                            }
                        }
                        .padding(.vertical, 4)
                        .padding(.horizontal, 2)
                    }
                }
            }

            // MARK: Focus GIF
            labeledSection("Focus GIF") {
                SettingsSearchStyleField(
                    text: stringBinding("focusGifUrl"),
                    placeholder: L10n.string("tvos_settings_gif_animated_image_url_optional", fallback: "GIF / animated image URL (optional)"),
                    height: 58,
                    fontSize: 20,
                    horizontalPadding: 22
                )
                SettingsToggleRow(
                    title: L10n.string("tvos_settings_play_focus_gif", fallback: "Play focus GIF"),
                    subtitle: L10n.string("tvos_settings_show_the_gif_when_this_folder_card_is_focused", fallback: "Show the GIF when this folder card is focused"),
                    isOn: boolBinding("focusGifEnabled", default: true),
                    accentColor: accentColor
                )
            }

            // MARK: Modern Home hero fields (Android parity)
            labeledSection("Hero Backdrop (Modern Home)") {
                SettingsSearchStyleField(
                    text: stringBinding("heroBackdropUrl"),
                    placeholder: L10n.string("tvos_settings_custom_hero_backdrop_url_optional", fallback: "Custom hero backdrop URL (optional)"),
                    height: 58,
                    fontSize: 20,
                    horizontalPadding: 22
                )
            }

            labeledSection("Hero Video (Modern Home)") {
                SettingsSearchStyleField(
                    text: stringBinding("heroVideoUrl"),
                    placeholder: L10n.string("tvos_settings_custom_hero_video_url_optional", fallback: "Custom hero video URL (optional)"),
                    height: 58,
                    fontSize: 20,
                    horizontalPadding: 22
                )
            }

            labeledSection("Title Logo (Modern Home)") {
                SettingsSearchStyleField(
                    text: stringBinding("titleLogoUrl"),
                    placeholder: L10n.string("tvos_settings_custom_title_logo_url_optional", fallback: "Custom title logo URL (optional)"),
                    height: 58,
                    fontSize: 20,
                    horizontalPadding: 22
                )
            }

            // MARK: Tile shape (existing)
            labeledSection("Tile shape") {
                HStack(spacing: 12) {
                    ForEach(CollectionTileShape.allCases) { shape in
                        CollectionChipButton(
                            title: shape.label,
                            isSelected: tileShape == shape
                        ) {
                            updateFolder { $0["tileShape"] = shape.rawValue }
                        }
                    }
                }
                CollectionTileShapePreview(shape: tileShape)
            }

            // MARK: Hide title
            SettingsToggleRow(
                title: L10n.string("tvos_settings_hide_title", fallback: "Hide title"),
                subtitle: L10n.string("tvos_settings_hide_the_folder_name_on_the_home_card", fallback: "Hide the folder name on the Home card"),
                isOn: boolBinding("hideTitle", default: false),
                accentColor: accentColor
            )

            // MARK: Catalogs — Android: Add Catalog / TMDB / Trakt
            labeledSection("Catalogs") {
                if sources.isEmpty {
                    Text(L10n.string("tvos_settings_no_sources_yet", fallback: "No sources yet"))
                        .font(.system(size: 17, weight: .medium))
                        .foregroundColor(.white.opacity(0.45))
                } else {
                    VStack(spacing: 10) {
                        ForEach(Array(sources.enumerated()), id: \.offset) { index, source in
                            HStack(spacing: 12) {
                                Text(sourceLabel(source))
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                Spacer(minLength: 8)
                                CollectionsGlassButton(
                                    title: L10n.string("tvos_settings_edit", fallback: "Edit"),
                                    systemImage: "pencil",
                                    action: { onEditSource(index, source) }
                                )
                                CollectionsGlassButton(
                                    title: L10n.string("tvos_settings_remove", fallback: "Remove"),
                                    systemImage: "xmark",
                                    action: { removeSource(at: index) }
                                )
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .settingsGlass(
                                shape: RoundedRectangle(cornerRadius: 18, style: .continuous),
                                isProminent: false
                            )
                        }
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        CollectionsGlassButton(
                            title: L10n.string("tvos_settings_add_catalog", fallback: "Add Catalog"),
                            systemImage: "plus",
                            action: onAddCatalog
                        )
                        CollectionsGlassButton(
                            title: L10n.string("tvos_settings_add_tmdb_source", fallback: "Add TMDB Source"),
                            systemImage: "plus",
                            action: onAddTmdb
                        )
                        CollectionsGlassButton(
                            title: L10n.string("tvos_settings_add_trakt_list", fallback: "Add Trakt List"),
                            systemImage: "plus",
                            action: onAddTrakt
                        )
                        CollectionsGlassButton(
                            title: L10n.string("tvos_settings_add_mdblist", fallback: "Add MDBList"),
                            systemImage: "plus",
                            action: onAddMdbList
                        )
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .padding(22)
        .settingsGlass(shape: RoundedRectangle(cornerRadius: cardRadius, style: .continuous), isProminent: false)
        .overlay(
            RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.20), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func labeledSection<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.white.opacity(0.55))
            content()
        }
    }
}

/// Circular emoji picker chip — large glyph, no capsule clipping of emoji.
private struct CollectionEmojiChip: View {
    let emoji: String
    let isSelected: Bool
    let action: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        Button(action: action) {
            Text(emoji)
                .font(.system(size: 30))
                .frame(width: 58, height: 58)
                .background(
                    Circle().fill(focused ? Color.white : Color.white.opacity(isSelected ? 0.22 : 0.10))
                )
                .overlay(
                    Circle()
                        .strokeBorder(
                            focused ? AppFocusOutline.color : Color.white.opacity(isSelected ? 0.45 : 0.16),
                            lineWidth: focused ? AppFocusOutline.width : 1
                        )
                )
                .scaleEffect(focused ? 1.08 : 1)
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused($focused)
        .focusEffectDisabledIfAvailable()
        .animation(.easeOut(duration: 0.12), value: focused)
        .animation(.easeOut(duration: 0.12), value: isSelected)
    }
}

/// Small outline of poster / landscape / square so tile shape choice is visible.
private struct CollectionTileShapePreview: View {
    let shape: CollectionTileShape

    private var previewHeight: CGFloat { 72 }
    private var previewWidth: CGFloat { previewHeight * CGFloat(shape.aspectRatio) }

    var body: some View {
        HStack(spacing: 14) {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(0.12))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.35), lineWidth: 1.5)
                )
                .frame(width: previewWidth, height: previewHeight)
                .animation(.easeOut(duration: 0.16), value: shape)

            Text(shape.label)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.white.opacity(0.7))
            Spacer()
        }
        .padding(.top, 4)
    }
}
