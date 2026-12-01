import SwiftUI

extension TopShelfSigningCheck {
    /// What this install's signing is missing for the Top Shelf, in a sentence the user can
    /// act on; nil when nothing is.
    var problemDescription: String? {
        switch problem {
        case nil:
            return nil
        case .extensionMissing:
            return L10n.string(
                "tvos_settings_topshelf_problem_extension_missing",
                fallback: "This install has no Top Shelf extension. Install again without removing app extensions."
            )
        case .appWithoutGroup(let profileGroups?) where !profileGroups.isEmpty:
            return L10n.format(
                "tvos_settings_topshelf_problem_group_not_signed",
                fallback: "The provisioning profile allows %@, but the app was not signed with it. Sign again with the profile's entitlements.",
                profileGroups.joined(separator: ", ")
            )
        case .appWithoutGroup:
            return L10n.format(
                "tvos_settings_topshelf_problem_no_group",
                fallback: "The app was signed without an App Group. Sign the app and its .topshelf extension with a profile that includes %@.",
                groupID
            )
        case .extensionWithoutGroup:
            return L10n.format(
                "tvos_settings_topshelf_problem_extension_group",
                fallback: "The Top Shelf extension's provisioning profile does not include %@. Sign the .topshelf extension with a profile that has it.",
                groupID
            )
        }
    }
}

/// What the Apple TV home screen shows for the app when it sits in the top row
/// of the Dock. Device-wide (one shelf per Apple TV), saved by
/// `TopShelfConfigurationStore`, which redraws the shelf on every change.
struct TopShelfSettingsGroup: View {
    let accentColor: Color
    @State private var configuration = TopShelfConfigurationStore.load()
    @State private var catalogs: [TopShelfFeedRow] = []
    @State private var backgroundStatus = TopShelfBackgroundRefresh.lastStatus

    private static let styleLabels: [TopShelfConfiguration.Style: (key: String, fallback: String)] = [
        .featuredCards: ("tvos_settings_topshelf_style_featured_cards", "Featured Card & Posters"),
        .carouselDetails: ("tvos_settings_topshelf_style_carousel_details", "Just Carousel"),
        .rows: ("tvos_settings_topshelf_style_rows", "Landscape Posters"),
        .posters: ("tvos_settings_topshelf_style_posters", "Posters"),
    ]

    var body: some View {
        SettingsGroup(
            title: L10n.string("tvos_settings_topshelf_group", fallback: "Top Shelf"),
            subtitle: L10n.string(
                "tvos_settings_topshelf_group_subtitle",
                fallback: "What the Apple TV home screen shows when FlowNet is in the top row of the Dock"
            )
        ) {
            if let problem = TopShelfSigningCheck.installed.problemDescription {
                SettingsInfoRow(
                    title: L10n.string("tvos_settings_topshelf_status", fallback: "Top Shelf"),
                    value: L10n.string("tvos_settings_topshelf_unavailable", fallback: "Unavailable")
                )
                SettingsInfoRow(
                    title: L10n.string("tvos_settings_topshelf_missing", fallback: "What's Missing"),
                    value: problem,
                    isDiagnostic: true
                )
            }

            SettingsInfoRow(
                title: L10n.string("tvos_settings_topshelf_source_settings", fallback: "Source Settings"),
                value: L10n.string(
                    "tvos_settings_topshelf_source_settings_hint",
                    fallback: "Continue Watching Source and Library Source are selected in Integrations."
                )
            )

            SettingsToggleRow(
                title: L10n.string("tvos_settings_topshelf_enabled", fallback: "Home Screen Cards"),
                subtitle: L10n.string(
                    "tvos_settings_topshelf_enabled_subtitle",
                    fallback: "Show dynamic cards above FlowNet on the Apple TV Home Screen"),
                isOn: Binding(
                    get: { configuration.isEnabled },
                    set: { enabled in
                        update { $0.isEnabled = enabled }
                    }),
                accentColor: accentColor
            )

            if configuration.isEnabled {
                SettingsToggleRow(
                    title: L10n.string("tvos_settings_topshelf_episode_labels", fallback: "Episode & Time Labels"),
                    subtitle: L10n.string("tvos_settings_topshelf_episode_labels_subtitle",
                                          fallback: "Show episode and time-left labels on Home Screen artwork"),
                    isOn: Binding(
                        get: { configuration.showsEpisodeLabels },
                        set: { show in update { $0.showsEpisodeLabels = show } }
                    ),
                    accentColor: accentColor
                )

                SettingsOptionRow(
                    title: L10n.string("tvos_settings_topshelf_style", fallback: "Style"),
                    subtitle: L10n.string(
                        "tvos_settings_topshelf_style_subtitle",
                        fallback: "A full-screen carousel, or rows of cards or posters"
                    ),
                    selection: Binding(
                        get: { configuration.style.rawValue },
                        set: { raw in
                            guard let style = TopShelfConfiguration.Style(rawValue: raw) else { return }
                            update { $0.style = style }
                        }
                    ),
                    options: TopShelfConfiguration.Style.allCases.map(\.rawValue),
                    accentColor: accentColor,
                    optionLabel: { raw in
                        guard let style = TopShelfConfiguration.Style(rawValue: raw),
                            let label = Self.styleLabels[style]
                        else { return raw }
                        return L10n.string(label.key, fallback: label.fallback)
                    }
                )

                if configuration.style.isCarousel {
                    SettingsToggleRow(
                        title: L10n.string("tvos_settings_topshelf_trailers", fallback: "Trailers"),
                        subtitle: L10n.string(
                            "tvos_settings_topshelf_trailers_subtitle",
                            fallback:
                                "Stay on a title and the carousel plays its trailer, in the best quality available"
                        ),
                        isOn: Binding(
                            get: { configuration.playsTrailers },
                            set: { isOn in update { $0.playsTrailers = isOn } }
                        ),
                        accentColor: accentColor
                    )
                }

                chipSection(
                    title: L10n.string("tvos_settings_topshelf_sources", fallback: "Content"),
                    subtitle: L10n.string(
                        "tvos_settings_topshelf_sources_subtitle",
                        fallback: "Choose any mix. The carousel shows up to 15 titles, a share from each."
                    )
                ) {
                    TopShelfChipButton(
                        title: L10n.string("home_continue_watching", fallback: "Continue Watching"),
                        isSelected: configuration.includesContinueWatching
                    ) { update { $0.includesContinueWatching.toggle() } }
                    if !configuration.mergesUpNext {
                        TopShelfChipButton(
                            title: L10n.string("cw_badge_next_up", fallback: "Up Next").capitalized,
                            isSelected: configuration.includesUpNext
                        ) { update { $0.includesUpNext.toggle() } }
                    }
                    TopShelfChipButton(
                        title: L10n.string("tvos_settings_topshelf_today", fallback: "Today"),
                        isSelected: configuration.includesToday
                    ) { update { $0.includesToday.toggle() } }
                    TopShelfChipButton(
                        title: L10n.string("nav_library", fallback: "Library"),
                        isSelected: configuration.includesLibrary
                    ) { update { $0.includesLibrary.toggle() } }
                }

                SettingsToggleRow(
                    title: L10n.string(
                        "tvos_settings_topshelf_merge_up_next", fallback: "Up Next in Continue Watching"),
                    subtitle: L10n.string(
                        "tvos_settings_topshelf_merge_up_next_subtitle",
                        fallback: "One row, in the order Home shows them"
                    ),
                    isOn: Binding(
                        get: { configuration.mergesUpNext },
                        set: { isOn in update { $0.mergesUpNext = isOn } }
                    ),
                    accentColor: accentColor
                )

                if configuration.includesUpNext {
                    SettingsToggleRow(
                        title: L10n.string(
                            "tvos_settings_topshelf_shuffle_up_next", fallback: "Shuffle Up Next"),
                        subtitle: L10n.string(
                            "tvos_settings_topshelf_shuffle_up_next_subtitle",
                            fallback: "Randomize the order of Up Next titles to surface different content"
                        ),
                        isOn: Binding(
                            get: { configuration.shufflesUpNext },
                            set: { isOn in
                                update { $0.shufflesUpNext = isOn }
                                ContinueWatchingStore.writeTopShelfFeed()
                            }
                        ),
                        accentColor: accentColor
                    )
                }

                if catalogs.isEmpty {
                    SettingsInfoRow(
                        title: L10n.string("tvos_settings_topshelf_catalogs", fallback: "Home Catalogs"),
                        value: L10n.string("tvos_settings_open_home_once", fallback: "Open Home once")
                    )
                } else {
                    chipSection(
                        title: L10n.string("tvos_settings_topshelf_catalogs", fallback: "Home Catalogs"),
                        subtitle: L10n.string(
                            "tvos_settings_topshelf_catalogs_subtitle",
                            fallback: "Shown in Home order. Until you choose, the first Home catalog."
                        )
                    ) {
                        ForEach(catalogs, id: \.id) { catalog in
                            TopShelfChipButton(
                                title: catalog.title ?? catalog.id,
                                isSelected: isCatalogSelected(catalog.id)
                            ) { toggleCatalog(catalog.id) }
                        }
                    }
                }
            }

            // When the system last let Nuvio refresh the catalogs in the background.
            SettingsInfoRow(
                title: L10n.string("tvos_settings_topshelf_background", fallback: "Background Refresh"),
                value: backgroundStatusText
            )
        }
        .onAppear(perform: loadCatalogs)
    }

    private var backgroundStatusText: String {
        guard let status = backgroundStatus else {
            return L10n.string("tvos_settings_topshelf_background_never", fallback: "Not yet")
        }
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        formatter.doesRelativeDateFormatting = true
        var parts = [formatter.string(from: status.date)]
        if status.rows > 0 {
            parts.append(
                String(
                    format: L10n.string("tvos_settings_topshelf_background_rows", fallback: "catalogs: %d"),
                    status.rows))
        }
        if !status.complete {
            parts.append(L10n.string("tvos_settings_topshelf_background_partial", fallback: "incomplete"))
        }
        return parts.joined(separator: " · ")
    }

    private func chipSection<Chips: View>(
        title: String,
        subtitle: String,
        @ViewBuilder chips: () -> Chips
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundColor(.white)
                Text(subtitle)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(.white.opacity(0.56))
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) { chips() }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 6)
            }
            .focusSection()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
        .animation(.easeInOut(duration: 0.2), value: configuration)
    }

    private func isCatalogSelected(_ id: String) -> Bool {
        if let ids = configuration.catalogRowIDs { return ids.contains(id) }
        return id == catalogs.first?.id
    }

    private func toggleCatalog(_ id: String) {
        var selected = configuration.catalogRowIDs ?? catalogs.prefix(1).map(\.id)
        if let index = selected.firstIndex(of: id) {
            selected.remove(at: index)
        } else {
            selected.append(id)
        }
        // Home order; a chosen catalog missing from Home right now stays chosen.
        let offered = catalogs.map(\.id)
        let ordered = offered.filter(selected.contains) + selected.filter { !offered.contains($0) }
        update { $0.catalogRowIDs = ordered }
    }

    private func update(_ change: (inout TopShelfConfiguration) -> Void) {
        var next = configuration
        change(&next)
        next.starringLabel = L10n.string("details_cast", fallback: "Cast")
        next.directorLabel = L10n.string("details_director", fallback: "Director")
        configuration = next
        TopShelfConfigurationStore.save(next)
        TopShelfBackgroundRefresh.schedule()
        TopShelfLibraryFeed.write()
    }

    private func loadCatalogs() {
        configuration = TopShelfConfigurationStore.load()
        backgroundStatus = TopShelfBackgroundRefresh.lastStatus
        catalogs = TopShelfFeedStore.read(.catalog)?.catalogRows ?? []
        TopShelfLibraryFeed.prefetchRemoteLibraryIfNeeded()
    }
}

/// A Top Shelf source chip whose state reads at a glance on a TV: a green check and
/// tint when on, an empty circle and dimmed text when off, both kept while focused.
private struct TopShelfChipButton: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    @FocusState private var focused: Bool
    private static let onColor = Color(red: 0.19, green: 0.78, blue: 0.48)

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundColor(iconColor)
                Text(title)
                    .font(.system(size: 22, weight: isSelected ? .bold : .semibold))
                    .foregroundColor(textColor)
            }
            .padding(.leading, 18)
            .padding(.trailing, 26)
            .frame(height: 52)
            .background(chipBackground, in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(borderColor, lineWidth: focused ? AppFocusOutline.width : (isSelected ? 2 : 1))
            )
        }
        .buttonStyle(PosterCardButtonStyle())
        .focused($focused)
        .focusEffectDisabledIfAvailable()
        .scaleEffect(focused ? 1.05 : 1)
        .animation(.easeOut(duration: 0.12), value: focused)
        .animation(.easeOut(duration: 0.12), value: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var iconColor: Color {
        if isSelected { return Self.onColor }
        return focused ? .black.opacity(0.45) : .white.opacity(0.4)
    }

    private var textColor: Color {
        if focused { return .black }
        return isSelected ? .white : .white.opacity(0.5)
    }

    private var chipBackground: Color {
        if focused { return .white }
        return isSelected ? Self.onColor.opacity(0.28) : Color.white.opacity(0.04)
    }

    private var borderColor: Color {
        if focused { return AppFocusOutline.color }
        return isSelected ? Self.onColor.opacity(0.9) : Color.white.opacity(0.15)
    }
}
