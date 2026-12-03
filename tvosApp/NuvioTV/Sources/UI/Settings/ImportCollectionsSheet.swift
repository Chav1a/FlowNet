import SwiftUI

struct ImportCollectionsSheet: View {
    let accentColor: Color
    let profileID: String
    let onImport: ([[String: Any]]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var mode: ImportMode = .file
    @State private var loadedRows: [[String: Any]]?
    @State private var urlText = ""
    @State private var errorMessage: String?
    @State private var isLoading = false
    @State private var statusNote: String?

    private enum ImportMode: String, CaseIterable, Identifiable {
        case file = "From export file"
        case url = "From URL"
        var id: String { rawValue }
    }

    var body: some View {
        ZStack {
            Color.tvBackground.ignoresSafeArea()

            VStack(alignment: .leading, spacing: 24) {
                Text(L10n.string("tvos_settings_import_collections", fallback: "Import Collections"))
                    .font(.system(size: 40, weight: .bold))
                    .foregroundColor(.white)

                Text(L10n.string("tvos_settings_import_a_nuvio_collections_json_export_s_e61b6e41", fallback: "Import a Nuvio collections JSON export (same format as Android). Use a prior Apple TV export, or host the JSON and fetch by URL."))
                    .font(.system(size: 22, weight: .regular))
                    .foregroundColor(.white.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 12) {
                    ForEach(ImportMode.allCases) { item in
                        CollectionChipButton(
                            title: item.rawValue,
                            isSelected: mode == item
                        ) {
                            mode = item
                            errorMessage = nil
                            statusNote = nil
                            if item == .file { loadLocalExport() }
                        }
                    }
                }

                Group {
                    switch mode {
                    case .file:
                        VStack(alignment: .leading, spacing: 14) {
                            Text(L10n.string("tvos_settings_looks_for_export_on_this_apple_tv", fallback: "Looks for the collections export saved on this Apple TV."))
                                .font(.system(size: 18, weight: .medium))
                                .foregroundColor(.white.opacity(0.55))
                                .fixedSize(horizontal: false, vertical: true)

                            CollectionsGlassButton(
                                title: L10n.string("tvos_settings_reload_export_file", fallback: "Reload export file"),
                                systemImage: "arrow.clockwise",
                                action: loadLocalExport
                            )
                        }
                    case .url:
                        VStack(alignment: .leading, spacing: 14) {
                            TextField("https://…/nuvio-collections.json", text: $urlText)
                                .font(.system(size: 22, weight: .medium))
                                .padding(.horizontal, 24)
                                .frame(height: 58)
                                .modifier(GlassCapsule(focused: false))

                            if isLoading {
                                ProgressView().tint(.white)
                            } else {
                                CollectionsGlassButton(
                                    title: L10n.string("tvos_settings_fetch_url", fallback: "Fetch URL"),
                                    systemImage: "arrow.down.circle",
                                    prominent: true,
                                    disabled: urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                                    action: { Task { await fetchURL() } }
                                )
                            }
                        }
                    }
                }

                if let loadedRows {
                    Text(
                        L10n.format(
                            loadedRows.count == 1
                                ? "tvos_settings_ready_to_import_one"
                                : "tvos_settings_ready_to_import_many",
                            fallback: loadedRows.count == 1
                                ? "Ready to import %d collection"
                                : "Ready to import %d collections",
                            loadedRows.count
                        )
                    )
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(Color(red: 0.49, green: 1.0, blue: 0.61))
                } else if let statusNote {
                    Text(statusNote)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(.white.opacity(0.55))
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(.system(size: 19, weight: .medium))
                        .foregroundColor(Color(red: 1.0, green: 0.43, blue: 0.43))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.red.opacity(0.18))
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                Spacer(minLength: 8)

                Divider().background(Color.white.opacity(0.1))

                HStack(spacing: 14) {
                    CollectionsGlassButton(title: L10n.string("action_cancel", fallback: "Cancel"), action: { dismiss() })
                    CollectionsGlassButton(
                        title: L10n.string("action_import", fallback: "Import"),
                        systemImage: "square.and.arrow.down",
                        prominent: true,
                        disabled: loadedRows == nil,
                        action: {
                            if let loadedRows {
                                onImport(loadedRows)
                                dismiss()
                            }
                        }
                    )
                }
            }
            .padding(40)
            .frame(maxWidth: 900, maxHeight: 780)
            .glassPanelChrome()
        }
        .onAppear { loadLocalExport() }
    }

    private func loadLocalExport() {
        statusNote = nil
        do {
            let data = try LocalCollectionsExportFile.read(profileID: profileID)
            guard let rows = LocalCollectionsExportFile.parse(data) else {
                loadedRows = nil
                errorMessage = "Export file is not valid collections JSON"
                return
            }
            loadedRows = rows
            statusNote = nil
            errorMessage = nil
        } catch {
            loadedRows = nil
            let nsError = error as NSError
            if nsError.domain == NSCocoaErrorDomain && nsError.code == CocoaError.fileReadNoSuchFile.rawValue {
                statusNote = "No export file found yet. Use Export first, or switch to From URL."
                errorMessage = nil
            } else {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func fetchURL() async {
        let trimmed = urlText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed) else {
            errorMessage = "Invalid URL"
            return
        }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                errorMessage = "HTTP \(http.statusCode)"
                return
            }
            guard let rows = LocalCollectionsExportFile.parse(data) else {
                errorMessage = "URL did not return valid collections JSON"
                loadedRows = nil
                return
            }
            loadedRows = rows
            statusNote = nil
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

}
