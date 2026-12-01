import SwiftUI

struct AboutSettingsView: View {
    let accentColor: Color
    @EnvironmentObject private var releaseUpdateService: ReleaseUpdateService
    @EnvironmentObject private var atvloadlyService: AtvloadlyService
    @EnvironmentObject private var announcementService: AnnouncementService
    @State private var showingLicenses = false
    @State private var showingReleaseQR = false
    @State private var selectedAnnouncement: Announcement?
    @State private var showingSideloadUpdates = false

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            // Fork (FlowNet TV): the app's own name. See FORK.md.
            SettingsGroup(title: L10n.string("flownet_app_name", fallback: "FlowNet"), subtitle: L10n.string("tvos_settings_build_and_runtime_information", fallback: "Build and runtime information")) {
                SettingsInfoRow(title: L10n.string("tvos_settings_app_version", fallback: "App Version"), value: appVersion)
                SettingsInfoRow(
                    title: L10n.string("release_update_latest_version", fallback: "Latest Version"),
                    value: releaseUpdateService.latestStatus
                )
                if releaseUpdateService.isEnabled {
                    SettingsActionRow(
                        title: L10n.string("release_update_check_now", fallback: "Check Now"),
                        subtitle: atvloadlyService.isEnabled
                            ? L10n.string("release_update_check_now_atvloadly_subtitle", fallback: "Check GitHub now and install a newer version with atvloadly")
                            : L10n.string("release_update_check_now_subtitle", fallback: "Check GitHub for a newer version now"),
                        value: releaseUpdateService.isChecking
                            ? L10n.string("atvloadly_status_checking", fallback: "Checking…")
                            : L10n.string("release_update_check_now_value", fallback: "Check"),
                        accentColor: accentColor
                    ) {
                        Task { await checkNow() }
                    }
                    // The first focusable row of the pane when it's shown.
                    .settingsEntryAnchor()
                }
                SettingsToggleRow(
                    title: L10n.string("release_update_check_toggle", fallback: "Check for Updates"),
                    subtitle: L10n.string("flownet_release_update_check_toggle_subtitle", fallback: "Check GitHub for a newer FlowNet release"), // Fork (FlowNet TV)
                    isOn: Binding(
                        get: { releaseUpdateService.isEnabled },
                        set: {
                            releaseUpdateService.setEnabled($0)
                            if $0 {
                                Task { await releaseUpdateService.checkIfNeeded() }
                            }
                        }
                    ),
                    accentColor: accentColor
                )
                .settingsEntryAnchor(!releaseUpdateService.isEnabled)
                SettingsActionRow(
                    title: L10n.string("sideload_updates_title", fallback: "Sideload Updates"),
                    subtitle: L10n.string("sideload_updates_row_subtitle", fallback: "Install new versions with atvloadly on your network"),
                    value: atvloadlyService.isEnabled
                        ? L10n.string("sideload_updates_on", fallback: "atvloadly · On")
                        : L10n.string("sideload_updates_off", fallback: "Off"),
                    accentColor: accentColor
                ) {
                    showingSideloadUpdates = true
                }
                .sheet(isPresented: $showingSideloadUpdates) {
                    SideloadUpdatesSheet(accentColor: accentColor)
                        .environmentObject(atvloadlyService)
                        .modifier(ClearPresentationBackgroundIfAvailable())
                }
                if let release = releaseUpdateService.latestRelease {
                    SettingsActionRow(
                        title: L10n.string("release_update_details", fallback: "Release Details"),
                        subtitle: L10n.format("release_update_details_subtitle", fallback: "View version %@ release notes and QR code", release.displayVersion),
                        value: L10n.string("tvos_settings_view", fallback: "View"),
                        accentColor: accentColor
                    ) {
                        showingReleaseQR = true
                    }
                    .sheet(isPresented: $showingReleaseQR) {
                        ReleaseQRCodeSheet(release: release)
                    }
                }
                SettingsInfoRow(title: L10n.string("tvos_settings_playback_stack", fallback: "Playback Stack"), value: "AetherEngine / MPVKit")
                SettingsInfoRow(title: L10n.string("tvos_settings_catalog_protocol", fallback: "Catalog Protocol"), value: L10n.string("tvos_settings_stremio_compatible", fallback: "Stremio compatible"))
            }

            SettingsGroup(
                title: L10n.string("announcements_title", fallback: "Announcements"),
                subtitle: L10n.string("announcements_settings_subtitle", fallback: "Messages from the FlowNet maintainers")
            ) {
                SettingsInfoRow(
                    title: L10n.string("announcements_status", fallback: "Message Status"),
                    value: announcementService.status
                )
                SettingsToggleRow(
                    title: L10n.string("announcements_check_toggle", fallback: "Check for Announcements"),
                    subtitle: L10n.string("announcements_check_toggle_subtitle", fallback: "Check for notices from the FlowNet maintainers"),
                    isOn: Binding(
                        get: { announcementService.isEnabled },
                        set: {
                            announcementService.setEnabled($0)
                            if $0 {
                                Task { await announcementService.checkIfNeeded() }
                            }
                        }
                    ),
                    accentColor: accentColor
                )
                if let announcement = announcementService.firstActiveAnnouncement {
                    SettingsActionRow(
                        title: L10n.string("announcement_read_message", fallback: "Read Message"),
                        subtitle: announcement.title,
                        value: L10n.string("tvos_settings_view", fallback: "View"),
                        accentColor: accentColor
                    ) {
                        selectedAnnouncement = announcement
                    }
                }
            }
            .sheet(item: $selectedAnnouncement) { announcement in
                AppNoticeDetailsSheet(notice: .announcement(announcement))
            }

            SettingsGroup(
                title: L10n.string("about_licenses_attributions", fallback: "Open Source"),
                subtitle: L10n.string(
                    "about_licenses_attributions_subtitle",
                    fallback: "Data sources, acknowledgements, and open-source licenses"
                )
            ) {
                Text("This software uses SwiftUI, AetherEngine, MPVKit (libmpv), and Stremio-compatible catalog APIs.")
                    .font(.system(size: 21, weight: .medium))
                    .foregroundColor(.white.opacity(0.72))
                    .fixedSize(horizontal: false, vertical: true)

                SettingsActionRow(
                    title: L10n.string(
                        "about_licenses_attributions",
                        fallback: "Licenses & Attributions"
                    ),
                    subtitle: L10n.string("tvos_settings_open_source_components_and_data_providers", fallback: "Open-source components and data providers"),
                    value: L10n.string("tvos_settings_view", fallback: "View"),
                    accentColor: accentColor
                ) {
                    showingLicenses = true
                }
            }
        }
        .sheet(isPresented: $showingLicenses) {
            LicensesAttributionsSheet(accentColor: accentColor)
                .modifier(ClearPresentationBackgroundIfAvailable())
        }
    }

    /// Checks GitHub right away. A newer version is installed with atvloadly
    /// when it's on; otherwise its release page and QR code are shown.
    private func checkNow() async {
        await releaseUpdateService.checkIfNeeded(force: true)
        guard releaseUpdateService.isUpdateAvailable, let release = releaseUpdateService.latestRelease else { return }
        if atvloadlyService.isEnabled {
            await atvloadlyService.install(release: release)
        } else {
            showingReleaseQR = true
        }
    }

    private var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(version) (\(build))"
    }
}

/// Local attributions for components this tvOS build actually ships with.
/// Settings → About → Sideload Updates: installing NuvioTV updates with the
/// user's atvloadly server, the self-hosted signer many Apple TV users
/// sideload with. Everything here is off until "Use atvloadly" is turned on.
private struct SideloadUpdatesSheet: View {
    let accentColor: Color

    @EnvironmentObject private var atvloadlyService: AtvloadlyService
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.amoled) private var amoled = false
    @AppStorage(SettingsKey.bodyColor) private var bodyColor = SettingsBackground.charcoal.rawValue
    @State private var serverDraft = ""
    @State private var showingDevices = false

    var body: some View {
        ZStack {
            Color.nuvioBackground(amoled: amoled, body: bodyColor)
                .ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 7) {
                        Text(L10n.string("sideload_updates_title", fallback: "Sideload Updates"))
                            .font(.system(size: 36, weight: .bold))
                            .foregroundColor(.white)

                        Text(L10n.string(
                            "sideload_updates_description",
                            fallback: "Install new FlowNet versions with atvloadly, the self-hosted signer on your network. FlowNet has to be linked to a source there (More → Track updates)."
                        ))
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(.white.opacity(0.62))
                        .fixedSize(horizontal: false, vertical: true)
                    }

                    SettingsGroup(
                        title: "atvloadly",
                        subtitle: L10n.string("atvloadly_settings_subtitle", fallback: "Your atvloadly server and how updates are installed")
                    ) {
                        SettingsToggleRow(
                            title: L10n.string("atvloadly_use", fallback: "Use atvloadly"),
                            subtitle: L10n.string("atvloadly_use_subtitle", fallback: "Show Install on the update notice and install from Check Now"),
                            isOn: Binding(
                                get: { atvloadlyService.isEnabled },
                                set: { atvloadlyService.setEnabled($0) }
                            ),
                            accentColor: accentColor
                        )
                        if atvloadlyService.isEnabled {
                            SettingsTextFieldRow(
                                title: L10n.string("atvloadly_server", fallback: "Server"),
                                subtitle: L10n.string("atvloadly_server_subtitle", fallback: "The address of your atvloadly"),
                                placeholder: "http://192.168.1.10:9000",
                                text: $serverDraft,
                                fieldWidth: 420,
                                onCommit: {
                                    atvloadlyService.setServerAddress(serverDraft)
                                    Task { await atvloadlyService.refresh() }
                                }
                            )
                            SettingsToggleRow(
                                title: L10n.string("atvloadly_auto_install", fallback: "Install Updates Automatically"),
                                subtitle: L10n.string(
                                    "atvloadly_auto_install_subtitle",
                                    fallback: "Off by default. Installs a new version from the Home screen after a 10-second countdown, never during playback. FlowNet closes while it updates."
                                ),
                                isOn: Binding(
                                    get: { atvloadlyService.installsAutomatically },
                                    set: { atvloadlyService.setInstallsAutomatically($0) }
                                ),
                                accentColor: accentColor
                            )
                            if atvloadlyService.entries.count > 1 {
                                SettingsActionRow(
                                    title: L10n.string("atvloadly_device", fallback: "Apple TV"),
                                    subtitle: L10n.string("atvloadly_device_subtitle", fallback: "atvloadly has FlowNet for several Apple TVs"),
                                    value: atvloadlyService.selectedEntry?.deviceLabel
                                        ?? L10n.string("atvloadly_device_choose", fallback: "Choose"),
                                    accentColor: accentColor
                                ) {
                                    showingDevices = true
                                }
                                .confirmationDialog(
                                    L10n.string("atvloadly_device", fallback: "Apple TV"),
                                    isPresented: $showingDevices
                                ) {
                                    ForEach(atvloadlyService.entries) { entry in
                                        Button("\(entry.deviceLabel) · \(entry.version)") {
                                            atvloadlyService.selectApp(id: entry.id)
                                        }
                                    }
                                }
                            }
                            SettingsActionRow(
                                title: L10n.string("atvloadly_status", fallback: "Status"),
                                subtitle: atvloadlyService.statusText,
                                value: L10n.string("atvloadly_status_refresh", fallback: "Refresh"),
                                accentColor: accentColor
                            ) {
                                Task { await atvloadlyService.refresh() }
                            }
                        }
                    }
                }
                .frame(width: 1_000, alignment: .leading)
                .padding(.horizontal, 52)
                .padding(.vertical, 38)
            }
            .focusSection()
        }
        .onExitCommand { dismiss() }
        .onAppear {
            serverDraft = atvloadlyService.serverAddress
            if atvloadlyService.isEnabled {
                Task { await atvloadlyService.refresh() }
            }
        }
        // Kept even if the keyboard is closed without Done.
        .onChange(of: serverDraft) { _, text in
            atvloadlyService.setServerAddress(text)
        }
    }
}

private struct LicensesAttributionsSheet: View {
    let accentColor: Color
    @Environment(\.dismiss) private var dismiss
    @FocusState private var closeFocused: Bool

    private struct LicenseEntry: Identifiable {
        let id: String
        let title: String
        let body: String
        let license: String
    }

    private let appEntries: [LicenseEntry] = [
        // Fork (FlowNet TV): this fork's own entry; upstream's follows unchanged. See FORK.md.
        LicenseEntry(
            id: "flownet",
            title: "FlowNet",
            body: "An independently maintained Apple TV media player, originally forked from NuvioTVOS (github.com/bobsupra/NuvioTVOS), with built-in Newznab indexer support. Thanks to the original Nuvio developers, the NuvioTVOS developers and all contributors. Not affiliated with Nuvio. Source code: github.com/Chav1a/FlowNet",
            license: "GPL-3.0"
        ),
        LicenseEntry(
            id: "nuvio",
            title: L10n.string("tvos_settings_nuviotv", fallback: "NuvioTV"),
            body: "Native Apple TV app for browsing Stremio-compatible catalogs and playing streams.",
            license: "GPL-3.0"
        ),
        LicenseEntry(
            id: "bro-iptv",
            title: "Bro IPTV Player",
            body: Self.licenseText(named: "BroIPTV-LICENSE", fallback: "Copyright (c) 2026 Mikhail Demidov. See the included MIT license."),
            license: "MIT"
        ),
        LicenseEntry(
            id: "open-iptv",
            title: "OpenIPTV",
            body: Self.licenseText(named: "OpenIPTV-LICENSE", fallback: "Copyright (c) 2026 Paulo Batista. See the included MIT license."),
            license: "MIT"
        )
    ]

    private static func licenseText(named name: String, fallback: String) -> String {
        guard let url = Bundle.main.url(forResource: name, withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return fallback }
        return text
    }

    private let dataEntries: [LicenseEntry] = [
        LicenseEntry(
            id: "tmdb",
            title: L10n.string("mdblist_tmdb_title", fallback: "TMDB"),
            body: "Optional metadata enrichment. This product uses the TMDB API but is not endorsed or certified by TMDB.",
            license: "TMDB API Terms"
        ),
        LicenseEntry(
            id: "trakt",
            title: L10n.string("mdblist_trakt_title", fallback: "Trakt"),
            body: "Optional watch progress, history, and recommendations when a Trakt account is linked.",
            license: "Trakt API Terms"
        ),
        LicenseEntry(
            id: "cinemeta",
            title: L10n.string("tvos_settings_cinemeta_stremio", fallback: "Cinemeta / Stremio"),
            body: "Default catalog and metadata endpoints using the Stremio-compatible add-on protocol.",
            license: "Stremio add-on protocol"
        ),
        LicenseEntry(
            id: "mdblist",
            title: L10n.string("tvos_settings_mdblist", fallback: "MDBList"),
            body: "Optional multi-source rating badges when an API key is configured.",
            license: "MDBList Terms"
        ),
        LicenseEntry(
            id: "anilist",
            title: "AniList",
            body: "Broadcast days and times of Japanese anime in the calendar, and the anime airing lists in Add shows. Data from anilist.co.",
            license: "AniList API Terms of Use"
        ),
        LicenseEntry(
            id: "arm-server",
            title: "arm-server",
            body: "Matches AniList anime to their TMDB and IMDb ids for the calendar (arm.haglund.dev, built on anime-offline-database).",
            license: "ODbL 1.0 (data)"
        ),
        LicenseEntry(
            id: "tvmaze",
            title: "TVmaze",
            body: "Broadcast times of series episodes in the calendar, when Exact air times is on. Data from tvmaze.com.",
            license: "CC BY-SA 4.0"
        ),
        LicenseEntry(
            id: "stream-badge-marks",
            title: "Stream badge marks",
            body: "The Dolby, DTS, HDR10+ and Blu-ray Disc marks and the streaming service logos on Nuvio Badges, from Wikimedia Commons. The DTS:X mark is by CinemaLover24680, changed to a single color. The 4K Ultra HD and HEVC marks are drawn for the app. All marks are trademarks of their owners and only name a stream's format or the service it came from.",
            license: "CC BY-SA 4.0 (DTS:X), public domain (others)"
        )
    ]

    // Fork (FlowNet TV): versions and licenses of the components FlowNet TV ships, verified
    // against its source; full texts and notices are in the app (THIRD_PARTY_NOTICES.txt and the
    // license files beside it). See THIRD_PARTY_NOTICES.md.
    private let playbackEntries: [LicenseEntry] = [
        LicenseEntry(
            id: "aetherengine",
            title: "AetherEngine 7.66.0",
            body: "Primary playback engine, Copyright (C) 2026 Vincent Herbst. Source: github.com/superuser404notfound/AetherEngine/tree/7.66.0; the patched copy FlowNet builds is Vendor/AetherEngine in its source (github.com/Chav1a/FlowNet).",
            license: "LGPL-3.0 + App Store exception"
        ),
        LicenseEntry(
            id: "aether-ffmpeg",
            title: "FFmpegBuild 3.15.0 (AetherLib*)",
            body: "Dynamically linked, relinkable FFmpeg n8.1.3 libraries used by AetherEngine, built without GPL or nonfree components, with dav1d, zimg and libzvbi. Build script, patches and record: Vendor/FFmpegBuild in FlowNet's source; github.com/superuser404notfound/FFmpegBuild/tree/3.15.0.",
            license: "LGPL-2.1-or-later; dav1d BSD-2; zimg WTFPL"
        ),
        LicenseEntry(
            id: "swift-ass-renderer",
            title: "SwiftAssRenderer",
            body: "Renders authored ASS/SSA subtitles during AetherEngine playback, with libass, FreeType, HarfBuzz and FriBidi. Portions of this software are copyright (C) The FreeType Project (www.freetype.org). All rights reserved. Source: github.com/mihai8804858/swift-ass-renderer.",
            license: "MIT; libass ISC; FreeType License; HarfBuzz MIT; FriBidi LGPL-2.1"
        ),
        LicenseEntry(
            id: "mpvkit",
            title: L10n.string("tvos_settings_mpvkit_libmpv", fallback: "MPVKit / libmpv"),
            body: "One-way compatibility fallback for dual-URL media, audio controls, ASS Scale, and streams AetherEngine cannot open. MPVKit 1.0.0, LGPL build (not MPVKit-GPL), with mpv 0.41.0 built without its GPL parts. Source: github.com/mpvkit/MPVKit.",
            license: "LGPL-2.1-or-later (libmpv); LGPL-3.0 (MPVKit)"
        ),
        LicenseEntry(
            id: "ffmpeg",
            title: L10n.string("tvos_settings_ffmpeg_via_mpvkit", fallback: "FFmpeg (via MPVKit)"),
            body: "FFmpeg n8.1.2 (LGPL-3.0-or-later) and the libraries of MPVKit's build: OpenSSL 3.3.5, GnuTLS, Nettle, GMP, libass, FreeType, FriBidi, HarfBuzz, libunibreak, libplacebo, MoltenVK, shaderc, Little CMS, libdovi, dav1d, uavs3d, libbluray and uchardet. Build recipes: github.com/mpvkit.",
            license: "LGPL-2.1-or-later / LGPL-3.0-or-later; Apache-2.0; MIT, BSD, ISC, zlib, FreeType"
        ),
        LicenseEntry(
            id: "audio-decoders",
            title: "LibDovi, LibTrueHD, SMBClient",
            body: "Dolby Vision metadata (dovi_tool), Dolby TrueHD / Atmos decoding (truehdd) and SMB access used by AetherEngine. Sources: github.com/superuser404notfound/LibDovi, github.com/superuser404notfound/LibTrueHD, github.com/kishikawakatsumi/SMBClient.",
            license: "MIT; Apache-2.0 (truehd, oamd)"
        ),
        LicenseEntry(
            id: "swift-packages",
            title: "Swift packages and ported code",
            body: "supabase-swift Realtime with swift-http-types, swift-clocks, swift-concurrency-extras, xctest-dynamic-overlay and swift-issue-reporting; SwiftSoup; SwiftNZB (ported into the Usenet client, Copyright (c) 2026 Valentin Lehmann); crypto-js (Copyright (c) 2009-2013 Jeff Mott, Copyright (c) 2013-2016 Evan Vosberg).",
            license: "MIT; Apache-2.0 (swift-http-types)"
        ),
        LicenseEntry(
            id: "fonts-models",
            title: "Inter typeface, face models",
            body: "Inter by The Inter Project Authors; SFace and YuNet models from OpenCV Zoo.",
            license: "SIL OFL 1.1 (Inter); Apache-2.0 (SFace); MIT (YuNet)"
        ),
        LicenseEntry(
            id: "license-texts",
            title: "License texts and source",
            body: "Full license texts and every component's notices are included in this app (GPL-3.0.txt, LGPL-3.0.txt, LGPL-2.1.txt, Apache-2.0.txt, AetherEngine-LICENSE.txt, THIRD_PARTY_NOTICES.txt). Source records, RELINKING.md, build scripts and NOTICE.md, THIRD_PARTY_NOTICES.md, LEGAL.md and PRIVACY.md: github.com/Chav1a/FlowNet.",
            license: "GPL-3.0"
        ),
        LicenseEntry(
            id: "apple-media",
            title: "Apple media frameworks",
            body: "AVFoundation, VideoToolbox, Core Media, and AudioToolbox system APIs used by AetherEngine's native and hardware-accelerated paths.",
            license: "Apple system frameworks"
        )
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.string("tvos_settings_licenses_attributions", fallback: "Licenses & Attributions"))
                        .font(.system(size: 36, weight: .bold))
                        .foregroundColor(.white)
                    Text(L10n.string("tvos_settings_components_used_by_this_tvos_build", fallback: "Components used by this tvOS build"))
                        .font(.system(size: 20, weight: .medium))
                        .foregroundColor(.white.opacity(0.62))
                }
                Spacer(minLength: 24)
                Button(action: { dismiss() }) {
                    Text(L10n.string("action_close", fallback: "Close"))
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(closeFocused ? .black : .white)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 16)
                        .background(
                            Capsule(style: .continuous)
                                .fill(closeFocused ? accentColor : Color.white.opacity(0.12))
                        )
                }
                .buttonStyle(PosterCardButtonStyle())
                .focused($closeFocused)
                .focusEffectDisabledIfAvailable()
            }
            .padding(.horizontal, 40)
            .padding(.top, 36)
            .padding(.bottom, 20)

            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    licenseSection(title: L10n.string("tvos_settings_app", fallback: "App"), entries: appEntries)
                    licenseSection(title: L10n.string("tvos_settings_data_services", fallback: "Data & services"), entries: dataEntries)
                    licenseSection(title: L10n.string("settings_playback", fallback: "Playback"), entries: playbackEntries)
                }
                .padding(.horizontal, 40)
                .padding(.bottom, 48)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.black.opacity(0.55).ignoresSafeArea())
        .onAppear { closeFocused = true }
    }

    @ViewBuilder
    private func licenseSection(title: String, entries: [LicenseEntry]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.system(size: 24, weight: .bold))
                .foregroundColor(.white.opacity(0.9))

            ForEach(entries) { entry in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(entry.title)
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundColor(.white)
                        Spacer(minLength: 16)
                        Text(entry.license)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(accentColor)
                            .lineLimit(2)
                            .multilineTextAlignment(.trailing)
                    }
                    Text(entry.body)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundColor(.white.opacity(0.68))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(22)
                .frame(maxWidth: .infinity, alignment: .leading)
                .settingsGlass(shape: RoundedRectangle(cornerRadius: 22, style: .continuous), isProminent: false)
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
                )
            }
        }
    }
}
