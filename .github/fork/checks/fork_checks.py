#!/usr/bin/env python3
"""FlowNet TV's lightweight checks, run before the expensive tvOS build and tests.

They need no Mac: they read the repository (and, for the comparisons with upstream, the upstream
release being built on, `UPSTREAM_REF`, default the fork's base e461311e). Run from the
repository root:

    UPSTREAM_REF=<ref> python3 -m unittest discover -s .github/fork/checks -p 'fork_checks.py' -v
"""
import hashlib
import json
import os
import plistlib
import re
import struct
import subprocess
import unittest

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
APP = os.path.join(ROOT, "tvosApp")
SETTINGS = "tvosApp/NuvioTV/Sources/UI/Settings/SettingsView.swift"
BUILT_IN = "tvosApp/NuvioTV/Sources/UI/Settings/BuiltInUsenetSettingsView.swift"
UPSTREAM_REF = os.environ.get("UPSTREAM_REF") or "e461311ea400b14c2146842e359affdce7ddfdc6"
BUNDLE_ID = "com.pyksel.nuviotvos"
APP_GROUP = "group.com.pyksel.nuviotvos"


def read(path):
    with open(os.path.join(ROOT, path), encoding="utf-8") as handle:
        return handle.read()


def git(*args):
    return subprocess.run(["git", "-C", ROOT, *args], check=True, capture_output=True, text=True).stdout


def png_size(path):
    with open(path, "rb") as handle:
        header = handle.read(26)
    assert header[:8] == b"\x89PNG\r\n\x1a\n", f"{path} is not a PNG"
    width, height = struct.unpack(">II", header[16:24])
    return width, height, header[25]  # colour type: 6 = RGBA


def region(text, start, end="\nprivate struct "):
    begin = text.index(start)
    stop = text.find(end, begin + len(start))
    return text[begin:stop if stop != -1 else len(text)]


def settings_identifiers(text):
    """Localization keys and literal titles of the Integrations page and the groups it hosts."""
    keys = set(re.findall(r'L10n\.(?:string|format)\(\s*"([^"]+)"', text))
    titles = set(re.findall(r'title:\s*"([^"]+)"', text))
    return keys | titles


class TechnicalIdentity(unittest.TestCase):
    def test_bundle_identifiers_are_unchanged(self):
        project = read("tvosApp/Project.swift")
        self.assertIn(f'let bundleID = "{BUNDLE_ID}"', project)
        self.assertIn('bundleId: "\\(bundleID).TopShelf"', project)
        self.assertIn("bundleId: bundleID,", project)

    def test_app_groups_are_unchanged(self):
        for path in ("tvosApp/NuvioTV/NuvioTV.entitlements", "tvosApp/TopShelf/TopShelf.entitlements"):
            with open(os.path.join(ROOT, path), "rb") as handle:
                entitlements = plistlib.load(handle)
            self.assertEqual(entitlements.get("com.apple.security.application-groups"), [APP_GROUP], path)

    def test_display_name_is_flownet_tv(self):
        with open(os.path.join(APP, "NuvioTV/Info.plist"), "rb") as handle:
            info = plistlib.load(handle)
        self.assertEqual(info["CFBundleDisplayName"], "FlowNet TV")
        self.assertEqual(info["CFBundleIdentifier"], "$(PRODUCT_BUNDLE_IDENTIFIER)")
        self.assertEqual(info["CFBundleShortVersionString"], "$(MARKETING_VERSION)")
        self.assertEqual(info["CFBundleVersion"], "$(CURRENT_PROJECT_VERSION)")

    def test_update_check_follows_flownet_releases(self):
        self.assertIn('static let repository = "Chav1a/FlowNetTV"',
                      read("tvosApp/NuvioTV/Sources/Core/Updates/FlowNetRelease.swift"))
        service = read("tvosApp/NuvioTV/Sources/Core/Updates/ReleaseUpdateService.swift")
        self.assertNotIn("bobsupra/NuvioTVOS", service)
        self.assertEqual(service.count("FlowNetRelease.repository"), 2)


class AppIcon(unittest.TestCase):
    BRAND = os.path.join(APP, "NuvioTV/Images.xcassets/AppIcon.brandassets")

    def test_layered_icons_have_apples_sizes(self):
        expected = {
            "FlowNet App Icon.imagestack": {"content.png": (400, 240), "content@2x.png": (800, 480)},
            "FlowNet App Icon - App Store.imagestack": {"content.png": (1280, 768)},
        }
        for stack, files in expected.items():
            with open(os.path.join(self.BRAND, stack, "Contents.json"), encoding="utf-8") as handle:
                layers = [layer["filename"] for layer in json.load(handle)["layers"]]
            self.assertEqual(layers, ["Front.imagestacklayer", "Back.imagestacklayer"], stack)
            for layer in layers:
                for name, size in files.items():
                    width, height, colour = png_size(os.path.join(
                        self.BRAND, stack, layer, "Content.imageset", name))
                    self.assertEqual((width, height), size, f"{stack}/{layer}/{name}")
                    self.assertEqual(colour, 6, f"{stack}/{layer}/{name} should be RGBA")

    def test_top_shelf_images_have_apples_sizes(self):
        for imageset, sizes in {"Top Shelf Image.imageset": [(1920, 720), (3840, 1440)],
                                "Top Shelf Image Wide.imageset": [(2320, 720), (4640, 1440)]}.items():
            for name, size in zip(("content.png", "content@2x.png"), sizes):
                self.assertEqual(png_size(os.path.join(self.BRAND, imageset, name))[:2], size)

    def test_icon_is_flownets(self):
        # The FlowNet artwork, not upstream's: the generated front layer differs from upstream's.
        # The primary icon stack has its own name ("FlowNet App Icon"), so tvOS doesn't reuse an
        # icon it cached for upstream's "App Icon" under the same bundle identifier.
        layer = "Front.imagestacklayer/Content.imageset/content@2x.png"
        brand = "tvosApp/NuvioTV/Images.xcassets/AppIcon.brandassets"
        ours = git("rev-parse", f"HEAD:{brand}/FlowNet App Icon.imagestack/{layer}").strip()
        upstream = git("rev-parse", f"e461311ea400b14c2146842e359affdce7ddfdc6:{brand}/App Icon.imagestack/{layer}").strip()
        self.assertNotEqual(ours, upstream)
        self.assertFalse(os.path.exists(os.path.join(ROOT, brand, "App Icon.imagestack")))
        self.assertTrue(os.path.exists(os.path.join(ROOT, ".github/fork/branding/flownet-logo-source.png")))


# The localization keys of the Debrid and P2P BitTorrent groups, removed with those integrations
# (FORK.md, "Removed integrations"). Every other upstream Integrations setting must stay.
REMOVED_INTEGRATION_KEYS = {
    "tvos_integrations_debrid", "tvos_integrations_debrid_subtitle",
    "debrid_cloud_library", "debrid_cloud_library_description",
    "debrid_enable_title", "debrid_enable_subtitle",
    "debrid_resolve_with", "debrid_resolve_with_description", "debrid_connected",
    "tvos_settings_real_debrid", "tvos_settings_real_debrid_qr_subtitle",
    "tvos_settings_torbox", "tvos_settings_link_your_torbox_account_in_the_browser",
    "tvos_settings_premiumize",
    "tvos_settings_p2p_title", "tvos_settings_p2p_subtitle",
    "tvos_settings_p2p_enabled_title", "tvos_settings_p2p_enabled_subtitle",
    "tvos_settings_p2p_hide_stats_title", "tvos_settings_p2p_hide_stats_subtitle",
    "tvos_settings_p2p_cache_limit_title", "tvos_settings_p2p_cache_limit_subtitle",
    "tvos_settings_p2p_clear_cache_title", "tvos_settings_p2p_clear_cache_subtitle",
    "tvos_settings_p2p_consent_title", "tvos_settings_p2p_consent_enable",
    "tvos_settings_p2p_consent_cancel", "tvos_settings_p2p_consent_message",
}


class IntegrationsNavigation(unittest.TestCase):
    def setUp(self):
        self.text = read(SETTINGS)
        self.view = region(self.text, "private struct IntegrationSettingsView: View {")

    def test_every_retained_upstream_setting_is_still_reachable(self):
        upstream_text = git("show", f"{UPSTREAM_REF}:{SETTINGS}")
        upstream_view = region(upstream_text, "private struct IntegrationSettingsView: View {")
        missing = settings_identifiers(upstream_view) - settings_identifiers(self.view)
        self.assertEqual(missing - REMOVED_INTEGRATION_KEYS, set(),
                         "Integrations settings missing beyond the removed integrations")
        # Every group upstream's page hosts is still hosted.
        for section in re.findall(r"\b(\w+SettingsSection)\(accentColor", upstream_view):
            self.assertIn(f"{section}(accentColor", self.view, section)

    def test_usenet_comes_first_and_takes_the_entry_focus(self):
        overview = self.view[self.view.index("private func integrationsPane"):]
        overview = overview[overview.index("if pane == .overview {"):]
        first_card = overview[:overview.index("showingUsenetSettings = true")]
        self.assertIn('"usenet_group_title", fallback: "Usenet"', first_card)
        self.assertIn("isEntryAnchor: true", first_card)
        self.assertEqual(self.view.count("isEntryAnchor: true"), 1)
        order = ["showingUsenetSettings = true", "showingAddonsSettings = true", "showingPluginsSettings = true",
                 "showingTrackingSettings = true", "showingMetadataSettings = true",
                 "showingMediaServerSettings = true", "showingSurpriseMeOptions = true",
                 "showingAISubtitleOptions = true"]
        positions = [self.view.index(marker) for marker in order]
        self.assertEqual(positions, sorted(positions), "Integrations overview order")

    def test_each_submenu_shows_its_pane_with_its_sheets(self):
        for pane, flag in (("usenet", "showingUsenetSettings"), ("tracking", "showingTrackingSettings"),
                           ("metadata", "showingMetadataSettings"), ("mediaServers", "showingMediaServerSettings")):
            self.assertIn(f".fullScreenCover(isPresented: ${flag}", self.view, pane)
            self.assertEqual(self.view.count(f"integrationsPane(.{pane})"), 1, pane)
        # Each sheet is attached exactly once, inside the submenu whose rows open it.
        helpers = {"trackingPresentations": ["showingTraktLogin", "showingTraktSettings", "showingSimklLogin",
                                             "showingSimklSettings", "showingMdbListLogin", "showingMdbListSettings",
                                             "showingWeTrakrLogin", "showingWeTrakrSettings", "showingTrackingAddons"],
                   "metadataPresentations": ["showingTmdbOptions", "showingAniListOptions", "showingMdbListOptions"]}
        for helper, flags in helpers.items():
            body = region(self.view, f"private func {helper}", "\n    }\n")
            for flag in flags:
                self.assertEqual(self.view.count(f".sheet(isPresented: ${flag}") + self.view.count(f".sheet(item: ${flag}"), 1, flag)
                self.assertIn(f"${flag}", body, f"{flag} belongs to {helper}")
        # The pane wrappers balance: every `if pane == …` group is closed.
        pane_function = region(self.view, "private func integrationsPane", "\n    var body: some View {")
        self.assertEqual(pane_function.count("{") - pane_function.count("}"), 0)

    def test_newznab_indexers_naming_is_presentation_only(self):
        usenet = region(self.text, "private struct UsenetSettingsSection: View {")
        self.assertIn('fallback: "Newznab Indexers"', usenet)
        self.assertIn("BuiltInUsenetSettingsSheet(accentColor: accentColor)", usenet)
        built_in = read(BUILT_IN)
        self.assertIn('fallback: "Newznab Indexers"', built_in)
        self.assertIn("struct BuiltInUsenetSettingsSheet", built_in)


class NewznabIndexersScreen(unittest.TestCase):
    def setUp(self):
        self.text = read(BUILT_IN)

    def test_screens_use_the_theme_background(self):
        self.assertNotRegex(self.text, r"Color\.black\.opacity\(")
        self.assertEqual(self.text.count("Color.nuvioBackground(amoled: amoled, body: bodyColor)"), 2)

    def test_qr_code_is_scrolled_into_view(self):
        self.assertIn(".id(Self.phoneCodeID)", self.text)
        self.assertIn("scroller.scrollTo(Self.phoneCodeID, anchor: .bottom)", self.text)
        # QR generation stays in the model, outside `body`.
        self.assertEqual(self.text.count("CIFilter.qrCodeGenerator()"), 1)


class Privacy(unittest.TestCase):
    def test_private_instructions_are_not_tracked(self):
        tracked = git("ls-files").splitlines()
        for path in tracked:
            self.assertFalse(path == "CLAUDE.local.md" or path.startswith(".claude/"), path)

    def test_no_signing_material_is_tracked(self):
        tracked = git("ls-files").splitlines()
        for path in tracked:
            self.assertFalse(re.search(r"\.(p12|mobileprovision|cer|pem|key)$", path), path)
        self.assertNotIn("tvosApp/Configurations/Signing.local.xcconfig", tracked)


class Workflows(unittest.TestCase):
    def test_repository_references(self):
        for name in ("fork-ci.yml", "fork-release.yml"):
            text = read(f".github/workflows/{name}")
            self.assertNotIn("Chav1a/NuvioTVOS", text, name)
            self.assertIn("github.repository == 'Chav1a/FlowNetTV'", text, name)
        release = read(".github/workflows/fork-release.yml")
        self.assertIn("UPSTREAM: bobsupra/NuvioTVOS", release)
        self.assertIn("cron:", release)

    def test_readme_merge_protection_stays_narrow(self):
        rules = [line for line in read(".gitattributes").splitlines() if line and not line.startswith("#")]
        self.assertEqual(rules, ["/README.md merge=fork-readme"])

    def test_approved_mpvkit_manifest(self):
        manifest = read("MPVKit/Package.swift").encode()
        self.assertEqual(hashlib.sha256(manifest).hexdigest(),
                         "36f629e68ec8ed0d8c7963e726b40edb6beffc261b196cfba86789cf399f130c")

    def test_project_swift_differs_from_upstream_only_by_the_documented_changes(self):
        xcconfig = read(".github/fork/Fork.xcconfig")
        self.assertIn("SWIFT_ENABLE_BATCH_MODE = NO", xcconfig)
        upstream = git("show", f"{UPSTREAM_REF}:tvosApp/Project.swift").splitlines()
        ours = read("tvosApp/Project.swift").splitlines()
        # Upstream lines FlowNet TV removes: LibTorrent, NodeMobile and the AIOStreams installer
        # with their comments (FORK.md, "Removed integrations").
        removed = {
            '        // AIOStreams in Nuvio (AIOStreamsHost): the installer and starter, as a',
            '        // folder. AIOStreams itself is downloaded from its official image.',
            '        .folderReference(path: "NuvioTV/AIOInstaller"),',
            '        .package(product: "LibTorrent"),',
            '        // Node.js 24 for tvOS (nodejs-mobile), for AIOStreams: Vendor/NodeMobile.',
            '        .package(product: "NodeMobile"),',
            '            "FRAMEWORK_SEARCH_PATHS": ["$(inherited)", "$(SRCROOT)/../Vendor/LibTorrent"],',
            '            "HEADER_SEARCH_PATHS": ["$(inherited)", "$(SRCROOT)/../Vendor/LibTorrent"],',
            '        .local(path: "../Vendor/LibTorrent"),',
            '        .local(path: "../Vendor/NodeMobile"),',
        }
        added = {
            '        // Fork (FlowNet TV): no AIOStreams installer (built-in AIOStreams removed). See FORK.md.',
            '        // Fork (FlowNet TV): no LibTorrent (native P2P removed) and no NodeMobile (only AIOStreams',
            '        // used it). See FORK.md.',
            '        // Fork (FlowNet TV): the license texts and third-party notices shipped in the app. See FORK.md.',
            '        "NuvioTV/Resources/FlowNetLicenses/*.txt",',
        }
        self.assertEqual({line for line in upstream if line in removed}, removed,
                         "Upstream changed the lines FlowNet TV removes; review Project.swift (FORK.md)")
        self.assertEqual([line for line in upstream if line not in removed],
                         [line for line in ours if line not in added],
                         "Project.swift differs from upstream beyond the documented changes")


class RemovedIntegrations(unittest.TestCase):
    """Native P2P, Real-Debrid, TorBox, Premiumize and the built-in AIOStreams stay removed.

    These check the actual gates, files and build inputs, not generic words: "torrent",
    "magnet" and "debrid" remain in shared stream models, add-on metadata and attribution."""

    def test_removed_binaries_and_runtimes_are_absent(self):
        tracked = git("ls-files").splitlines()
        for prefix in ("Vendor/LibTorrent/", "Vendor/NodeMobile/", "tvosApp/NuvioTV/AIOInstaller/"):
            self.assertFalse([p for p in tracked if p.startswith(prefix)], prefix)
        for path in ("tvosApp/NuvioTV/AIOCrashNotes.h",
                     "tvosApp/NuvioTV/Sources/Core/Torrent/TorrentSession.swift",
                     "tvosApp/NuvioTV/Sources/Core/Debrid/RealDebridResolver.swift",
                     "tvosApp/NuvioTV/Sources/Core/Debrid/TorboxResolver.swift",
                     "tvosApp/NuvioTV/Sources/Core/Debrid/PremiumizeResolver.swift",
                     "tvosApp/NuvioTV/Sources/Core/Cloud/TorboxCloudLibrary.swift",
                     "tvosApp/NuvioTV/Sources/Core/Cloud/PremiumizeCloudLibrary.swift"):
            self.assertNotIn(path, tracked, path)
        self.assertFalse([p for p in tracked if re.search(r"(?i)libtorrent|TorrentEngine\.(a|h)$|\.xcframework/.*torrent", p)])
        project = read("tvosApp/Project.swift")
        for needle in ('product: "LibTorrent"', "Vendor/LibTorrent", 'product: "NodeMobile"',
                       "Vendor/NodeMobile", "NuvioTV/AIOInstaller"):
            self.assertNotIn(needle, project, needle)
        bridging = read("tvosApp/NuvioTV/NuvioTV-Bridging-Header.h")
        self.assertNotIn('#import "TorrentEngine.h"', bridging)
        self.assertNotIn('#import "AIOCrashNotes.h"', bridging)

    def test_no_source_reaches_a_torrent_engine_or_node(self):
        for path in git("ls-files", "tvosApp/*.swift", "tvosApp/*.h", "tvosApp/*.m").splitlines():
            text = read(path)
            self.assertNotRegex(text, r"\bTK(Session|Torrent|File|Stats)[A-Za-z]*\b", path)
            self.assertNotRegex(text, r"import\s+(NodeMobile|LibTorrent)\b", path)
            self.assertNotRegex(text, r"\bnode_start\b|NodeMobile\.", path)

    def test_no_source_calls_a_removed_debrid_api(self):
        hosts = r"api\.real-debrid\.com|api\.torbox\.app|premiumize\.me/(api|token)|www\.premiumize\.me"
        for path in git("ls-files", "tvosApp/*.swift").splitlines():
            self.assertNotRegex(read(path), hosts, path)

    def test_gates_keep_the_integrations_off(self):
        torrent = read("tvosApp/NuvioTV/Sources/Core/Torrent/TorrentSettings.swift")
        self.assertRegex(torrent, r"static func isEnabled\(store: UserDefaults = ProfileSettings\.current\) -> Bool \{\s*false\s*\}")
        engine = read("tvosApp/NuvioTV/Sources/Core/Torrent/TorrentEngineManager.swift")
        self.assertRegex(engine, r"\) async throws -> URL \{\s*throw TorrentEngineError\.failedToStart\s*\}")
        provider = read("tvosApp/NuvioTV/Sources/Core/Debrid/DebridProvider.swift")
        self.assertRegex(provider, r"var hasResolver: Bool \{\s*false\s*\}")
        resolver = read("tvosApp/NuvioTV/Sources/Core/Debrid/DebridResolver.swift")
        self.assertRegex(resolver, r"private func provider\(for kind: DebridProviderKind\) -> DebridProvider\? \{\s*nil\s*\}")
        cloud = read("tvosApp/NuvioTV/Sources/Core/Cloud/CloudLibraryService.swift")
        self.assertIn("var isAvailable: Bool { false }", cloud)
        self.assertIn("var connectedProviders: [ConnectedCloudProvider] { [] }", cloud)
        cache = read("tvosApp/NuvioTV/Sources/Core/Debrid/LocalDebridService.swift")
        self.assertNotIn("URLRequest", cache)
        aio = read("tvosApp/NuvioTV/Sources/Core/AIO/AIOStreamsHost.swift")
        self.assertIn("func startIfWanted() {}", aio)
        self.assertIn("static var isServingAddon: Bool { false }", aio)
        for forbidden in ("Process(", "URLSession", "posix_spawn", "dlopen", "NWListener"):
            self.assertNotIn(forbidden, aio, forbidden)
        sync = read("tvosApp/NuvioTV/Sources/Core/AIO/AIOSettingsSync.swift")
        self.assertRegex(sync, r"backup: \[String: Any\]\?\n    \) -> \[String: Any\]\? \{\s*existing\s*\}")

    def test_removed_settings_and_tiles_are_absent(self):
        settings = read(SETTINGS)
        view = region(settings, "private struct IntegrationSettingsView: View {")
        for needle in ("AIOStreamsHostSummaryCard", "showingDebridSettings", "DebridDeviceAuthorizationSheet",
                       "PremiumizeApiKeySheet", "p2pToggleBinding", "tvos_settings_p2p_title"):
            self.assertNotIn(needle, view, needle)
        for needle in ("struct AIOStreamsHostSheet", "struct AIOStreamsHostSummaryCard",
                       "struct DebridDeviceAuthorizationSheet", "struct PremiumizeApiKeySheet",
                       'title: "Through AIOStreams"', "tvos_settings_p2p_consent_enable"):
            self.assertNotIn(needle, settings, needle)
        details = read("tvosApp/NuvioTV/Sources/UI/Details/DetailsScreen.swift")
        self.assertNotIn("tvos_settings_p2p_consent_enable", details)
        self.assertNotIn("TorrentSettings.setEnabled(true)", details)
        self.assertIn('"flownet_torrent_source_unsupported"', details)


class LegalNotices(unittest.TestCase):
    def test_license_is_upstreams(self):
        self.assertEqual(read("LICENSE"), git("show", f"{UPSTREAM_REF}:LICENSE"))

    def test_public_legal_documents_exist(self):
        for path in ("NOTICE.md", "THIRD_PARTY_NOTICES.md", "LEGAL.md", "PRIVACY.md"):
            self.assertTrue(os.path.exists(os.path.join(ROOT, path)), path)
        readme = read("README.md")
        for path in ("LEGAL.md", "PRIVACY.md", "NOTICE.md", "THIRD_PARTY_NOTICES.md"):
            self.assertIn(path, readme, path)

    def test_license_texts_ship_in_the_app(self):
        folder = os.path.join(APP, "NuvioTV/Resources/FlowNetLicenses")
        for name in ("GPL-3.0.txt", "LGPL-3.0.txt", "LGPL-2.1.txt", "Apache-2.0.txt",
                     "AetherEngine-LICENSE.txt", "THIRD_PARTY_NOTICES.txt"):
            self.assertTrue(os.path.exists(os.path.join(folder, name)), name)
        self.assertEqual(read("tvosApp/NuvioTV/Resources/FlowNetLicenses/GPL-3.0.txt"), read("LICENSE"))
        self.assertIn('"NuvioTV/Resources/FlowNetLicenses/*.txt"', read("tvosApp/Project.swift"))
        notices = read("tvosApp/NuvioTV/Resources/FlowNetLicenses/THIRD_PARTY_NOTICES.txt")
        for component in ("AetherEngine", "FFmpeg", "libmpv", "OpenSSL", "MoltenVK", "FreeType",
                          "HarfBuzz", "libass", "dav1d", "uavs3d", "SwiftSoup", "supabase-swift", "Inter"):
            self.assertIn(component, notices, component)


if __name__ == "__main__":
    unittest.main()
