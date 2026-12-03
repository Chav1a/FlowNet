#!/usr/bin/env python3
"""FlowNet's lightweight checks, run before the expensive tvOS build and tests.

They need no Mac and nothing outside this repository: the comparisons with NuvioTVOS use the
fork's base commit e461311e in its history (`UPSTREAM_REF` names another commit of it). Run from
the repository root:

    python3 -m unittest discover -s .github/fork/checks -p 'fork_checks.py' -v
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
# Settings was one file at the fork base; FlowNet splits it by pane (2026-12). UPSTREAM_SETTINGS is
# the fork base's file, SETTINGS_DIR the folder that holds the same code now.
UPSTREAM_SETTINGS = "tvosApp/NuvioTV/Sources/UI/Settings/SettingsView.swift"
SETTINGS_DIR = "tvosApp/NuvioTV/Sources/UI/Settings"
INTEGRATIONS = SETTINGS_DIR + "/IntegrationSettingsView.swift"
ABOUT = SETTINGS_DIR + "/AboutSettingsView.swift"
BUILT_IN = "tvosApp/NuvioTV/Sources/UI/Settings/BuiltInUsenetSettingsView.swift"
UPSTREAM_REF = os.environ.get("UPSTREAM_REF") or "e461311ea400b14c2146842e359affdce7ddfdc6"
BUNDLE_ID = "chav1a.flownet"
APP_GROUP = "group.chav1a.flownet"


def read(path):
    with open(os.path.join(ROOT, path), encoding="utf-8") as handle:
        return handle.read()


# The settings models and stores that moved out of SettingsView.swift into Core with the split.
SETTINGS_CORE = [
    "tvosApp/NuvioTV/Sources/Core/Settings/SettingsKey.swift",
    "tvosApp/NuvioTV/Sources/Core/Subtitles/SubtitleStyle.swift",
    "tvosApp/NuvioTV/Sources/Core/Subtitles/SubtitleLanguagePreferences.swift",
    "tvosApp/NuvioTV/Sources/Core/Subtitles/AISubtitleSettings.swift",
    "tvosApp/NuvioTV/Sources/Core/Addons/StremioManifest.swift",
]


def settings_source():
    """The Settings sources and the models split out of them: what SettingsView.swift held at the fork base."""
    names = sorted(name for name in os.listdir(os.path.join(ROOT, SETTINGS_DIR)) if name.endswith(".swift"))
    return "".join(read(path) for path in [f"{SETTINGS_DIR}/{name}" for name in names] + SETTINGS_CORE)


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
    """FlowNet's own identity (since 1.0.1), so it installs beside NuvioTVOS and FlowNet TV 1.0.0."""

    def plist(self, path):
        with open(os.path.join(APP, path), "rb") as handle:
            return plistlib.load(handle)

    def test_bundle_identifiers(self):
        project = read("tvosApp/Project.swift")
        self.assertIn(f'let bundleID = "{BUNDLE_ID}"', project)
        self.assertIn('bundleId: "\\(bundleID).TopShelf"', project)
        self.assertIn("bundleId: bundleID,", project)

    def test_app_groups_and_icloud_store(self):
        for path in ("NuvioTV/NuvioTV.entitlements", "TopShelf/TopShelf.entitlements"):
            self.assertEqual(self.plist(path).get("com.apple.security.application-groups"), [APP_GROUP], path)
        self.assertEqual(self.plist("NuvioTV/NuvioTV.entitlements")["com.apple.developer.ubiquity-kvstore-identifier"],
                         f"$(TeamIdentifierPrefix){BUNDLE_ID}")

    def test_display_names(self):
        info = self.plist("NuvioTV/Info.plist")
        self.assertEqual(info["CFBundleDisplayName"], "FlowNet")
        self.assertEqual(info["CFBundleIdentifier"], "$(PRODUCT_BUNDLE_IDENTIFIER)")
        self.assertEqual(info["CFBundleShortVersionString"], "$(MARKETING_VERSION)")
        self.assertEqual(info["CFBundleVersion"], "$(CURRENT_PROJECT_VERSION)")
        self.assertEqual(self.plist("TopShelf/Info.plist")["CFBundleDisplayName"], "FlowNet Top Shelf")

    def test_url_schemes_and_background_task(self):
        info = self.plist("NuvioTV/Info.plist")
        schemes = [scheme for kind in info["CFBundleURLTypes"] for scheme in kind["CFBundleURLSchemes"]]
        # FlowNet's own scheme; Nuvio's and Stremio's add-on links; never NuvioTVOS's internal one.
        self.assertEqual(schemes, ["flownet", "nuvio", "com.nuvio.app.tv", "stremio"])
        self.assertEqual(info["BGTaskSchedulerPermittedIdentifiers"], [f"{BUNDLE_ID}.topshelf.refresh"])
        self.assertIn(f'static let taskIdentifier = "{BUNDLE_ID}.topshelf.refresh"',
                      read("tvosApp/NuvioTV/Sources/Core/TopShelf/TopShelfBackgroundRefresh.swift"))
        self.assertIn('components.scheme = "flownet"', read("tvosApp/NuvioTV/Sources/Core/TopShelf/TopShelfFeed.swift"))
        self.assertIn('static let scheme = "flownet"', read("tvosApp/NuvioTV/Sources/Models/PlayerModels.swift"))

    def test_no_inherited_identifier_is_left(self):
        for path in git("ls-files", "tvosApp/NuvioTV", "tvosApp/TopShelf", "tvosApp/Project.swift").splitlines():
            if path.endswith((".png", ".jpg", ".car", ".onnx", ".bin")):
                continue
            with open(os.path.join(ROOT, path), "rb") as handle:
                self.assertNotIn(b"com.pyksel", handle.read(), path)

    def test_alternate_icons_are_flownets(self):
        project = read("tvosApp/Project.swift")
        names = re.search(r'"ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES": "([^"]+)"', project).group(1).split()
        self.assertEqual(names, ["FlowNetIconArcticBlue", "FlowNetIconEmerald", "FlowNetIconRoseGold",
                                 "FlowNetIconCopper", "FlowNetIconGraphite"])
        assets = os.path.join(APP, "NuvioTV/Images.xcassets")
        for name in names:
            for scale, size in (("content.png", (400, 240)), ("content@2x.png", (800, 480))):
                for layer in ("Front", "Back"):
                    self.assertEqual(png_size(os.path.join(assets, f"{name}.imagestack", f"{layer}.imagestacklayer",
                                                           "Content.imageset", scale))[:2], size, name)
        for variant in ("Original", "ArcticBlue", "Emerald", "RoseGold", "Copper", "Graphite"):
            self.assertTrue(os.path.exists(os.path.join(assets, f"FlowNetIconPreview{variant}.imageset", "preview.png")))
            tile = f"player_flownet_{variant.lower()}"
            self.assertTrue(os.path.exists(os.path.join(assets, f"{tile}.imageset", f"{tile}.png")))
        self.assertFalse([name for name in os.listdir(assets) if name.startswith(("NuvioIcon", "player_nuvio"))])

    def test_announcements_come_from_flownet(self):
        service = read("tvosApp/NuvioTV/Sources/Core/Announcements/AnnouncementService.swift")
        self.assertIn("raw.githubusercontent.com/\\(FlowNetRelease.repository)/main/announcements.json", service)
        self.assertNotIn("bobsupra", service)
        feed = json.loads(read("announcements.json"))
        self.assertEqual(feed["schemaVersion"], 1)
        self.assertIsInstance(feed["announcements"], list)

    def test_update_check_follows_flownet_releases(self):
        self.assertIn('static let repository = "Chav1a/FlowNet"',
                      read("tvosApp/NuvioTV/Sources/Core/Updates/FlowNetRelease.swift"))
        service = read("tvosApp/NuvioTV/Sources/Core/Updates/ReleaseUpdateService.swift")
        self.assertNotIn("bobsupra/NuvioTVOS", service)
        self.assertEqual(service.count("FlowNetRelease.repository"), 2)


class AppIcon(unittest.TestCase):
    BRAND = os.path.join(APP, "NuvioTV/Images.xcassets/AppIcon.brandassets")

    def test_layered_icons_have_apples_sizes(self):
        expected = {
            "App Icon.imagestack": {"content.png": (400, 240), "content@2x.png": (800, 480)},
            "App Icon - App Store.imagestack": {"content.png": (1280, 768)},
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
        path = "tvosApp/NuvioTV/Images.xcassets/AppIcon.brandassets/App Icon.imagestack/Front.imagestacklayer/Content.imageset/content@2x.png"
        ours = git("rev-parse", f"HEAD:{path}").strip()
        upstream = git("rev-parse", f"e461311ea400b14c2146842e359affdce7ddfdc6:{path}").strip()
        self.assertNotEqual(ours, upstream)
        self.assertTrue(os.path.exists(os.path.join(ROOT, ".github/fork/branding/flownet-logo-source.png")))


# The localization keys of the Debrid and P2P BitTorrent groups, removed with those integrations
# (FORK.md, "Removed integrations"). Every other upstream Integrations setting must stay.
REMOVED_INTEGRATION_KEYS = {
    # Nuvio Sync's scrobble choice, removed with Nuvio Sync (FORK.md, "Independence").
    "tvos_settings_nuvio_sync_scrobble",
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
        self.view = region(read(INTEGRATIONS), "struct IntegrationSettingsView: View {")

    def test_every_retained_upstream_setting_is_still_reachable(self):
        upstream_text = git("show", f"{UPSTREAM_REF}:{UPSTREAM_SETTINGS}")
        upstream_view = region(upstream_text, "private struct IntegrationSettingsView: View {")
        missing = settings_identifiers(upstream_view) - settings_identifiers(self.view)
        self.assertEqual(missing - REMOVED_INTEGRATION_KEYS, set(),
                         "Integrations settings missing beyond the removed integrations")
        # Every group upstream's page hosts is still hosted.
        for section in re.findall(r"\b(\w+SettingsSection)\(accentColor", upstream_view):
            self.assertIn(f"{section}(accentColor", self.view, section)

    def test_usenet_comes_first_and_takes_the_entry_focus(self):
        overview = self.view[self.view.index("private var overviewPane"):]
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
        # One switch over the pane: each case shows its own builder, and the pane builders balance.
        pane_function = region(self.view, "private func integrationsPane", "\n    var body: some View {")
        for case in ("case .overview: overviewPane", "case .usenet: UsenetSettingsSection(accentColor: accentColor)",
                     "case .tracking: trackingPane", "case .metadata: metadataPane",
                     "case .mediaServers: mediaServersPane"):
            self.assertEqual(pane_function.count(case), 1, case)
        self.assertNotIn("if pane ==", pane_function)
        self.assertEqual(pane_function.count("{") - pane_function.count("}"), 0)

    def test_newznab_indexers_naming_is_presentation_only(self):
        usenet = region(read(SETTINGS_DIR + "/UsenetSettingsSection.swift"), "struct UsenetSettingsSection: View {")
        self.assertIn('fallback: "Newznab Indexers"', usenet)
        self.assertIn("BuiltInUsenetSettingsSheet(accentColor: accentColor, profileID: model.profileID)", usenet)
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
    WORKFLOWS = ("fork-ci.yml", "fork-release.yml")

    def load(self, name):
        import yaml  # PyYAML, preinstalled on GitHub's Ubuntu runners
        workflow = yaml.safe_load(read(f".github/workflows/{name}"))
        # YAML 1.1 reads the `on` key as true.
        return workflow, workflow.get("on", workflow.get(True))

    def test_only_flownet_workflows(self):
        self.assertEqual(sorted(os.listdir(os.path.join(ROOT, ".github/workflows"))), sorted(self.WORKFLOWS))

    def test_repository_references(self):
        for name in self.WORKFLOWS:
            text = read(f".github/workflows/{name}")
            self.assertNotIn("Chav1a/NuvioTVOS", text, name)
            self.assertIn("github.repository == 'Chav1a/FlowNet'", text, name)
            # Independent: no workflow fetches, merges or watches NuvioTVOS.
            self.assertNotIn("github.com/bobsupra/NuvioTVOS.git", text, name)
            self.assertNotIn("repos/bobsupra", text, name)
            self.assertIsNone(re.search(r"git merge(?!-base)", text), name)
            self.assertNotIn("schedule", self.load(name)[1], name)

    def test_releases_are_manual_tested_and_approved(self):
        workflow, triggers = self.load("fork-release.yml")
        self.assertEqual(set(triggers), {"workflow_dispatch"})
        jobs = workflow["jobs"]
        self.assertEqual(jobs["ci"]["uses"], "./.github/workflows/fork-ci.yml")
        publish = jobs["publish"]
        self.assertEqual(publish["environment"], "flownet-release")
        self.assertEqual(set(publish["needs"]), {"prepare", "ci"})
        # Only after a passing build and test: no status function overrides the default success().
        for condition in (publish["if"], jobs["ci"]["if"]):
            self.assertFalse(re.search(r"always\(\)|failure\(\)|cancelled\(\)", condition), condition)
        steps = "\n".join(step.get("run", "") for step in publish["steps"])
        self.assertIn("required_reviewers", steps)
        self.assertIn("""jq '.can_admins_bypass')" = "false" ]""", steps)
        self.assertIn('sha256sum "$ipa"', steps)
        self.assertNotIn("--prerelease", steps)
        self.assertIn("--latest", steps)

    def test_ci_runs_the_full_gate_unless_asked_for_checks_only(self):
        workflow, triggers = self.load("fork-ci.yml")
        self.assertNotIn("checks_only", triggers["workflow_call"].get("inputs", {}))
        for job in ("build", "test"):
            self.assertIn("!inputs.checks_only", workflow["jobs"][job]["if"])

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
        # Upstream lines FlowNet removes: LibTorrent, NodeMobile and the AIOStreams installer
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
            # Nuvio Branding's launch banner (FORK.md, "App Style").
            '        "NuvioTV/NuvioLaunchBanner.png",',
            # The note on NuvioTV/AppDelegate.swift, which was never compiled (@main is in
            # NuvioTVApp.swift) and was removed (FORK.md, "Source tree").
            '    // NuvioTV/AppDelegate.swift is deliberately NOT globbed. It carries',
            '    // @UIApplicationMain while NuvioTVApp.swift carries @main; compiling both',
            '    // is a duplicate-entry-point error. The pbxproj excluded it the same way.',
            # supabase-swift, which only Nuvio Sync used (FORK.md, "Independence").
            '        .package(product: "Realtime"),',
            '        .package(url: "https://github.com/supabase/supabase-swift.git", .exact("2.55.4")),',
        }
        # Upstream lines FlowNet replaces: its own identity and icons (FORK.md, "What FlowNet changes").
        replaced = {
            'let bundleID = "com.pyksel.nuviotvos"': 'let bundleID = "chav1a.flownet"',
            '            // Settings > Look > Appearance > App Icon: the six Nuvio icons, used':
                "            // Settings > Look > Appearance > App Icon: Fork (FlowNet TV) FlowNet's five alternate",
            '            // while Nuvio Branding is on (`NuvioAppIcon`).':
                "            // icons (`NuvioAppIcon`); Original is the primary icon.",
            '            "ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES": "NuvioIconOriginal NuvioIconArcticBlue NuvioIconEmerald NuvioIconRoseGold NuvioIconCopper NuvioIconGraphite",':
                '            "ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES": "FlowNetIconArcticBlue FlowNetIconEmerald FlowNetIconRoseGold FlowNetIconCopper FlowNetIconGraphite",',
        }
        added = {
            '        // Fork (FlowNet TV): no AIOStreams installer (built-in AIOStreams removed). See FORK.md.',
            '        // Fork (FlowNet TV): no LibTorrent (native P2P removed) and no NodeMobile (only AIOStreams',
            '        // used it). See FORK.md.',
            '        // Fork (FlowNet TV): the license texts and third-party notices shipped in the app. See FORK.md.',
            '        "NuvioTV/Resources/FlowNetLicenses/*.txt",',
        }
        self.assertEqual({line for line in upstream if line in removed}, removed,
                         "The fork base lacks the lines FlowNet removes; review Project.swift (FORK.md)")
        self.assertEqual({line for line in upstream if line in replaced}, set(replaced),
                         "The fork base lacks the lines FlowNet replaces; review Project.swift (FORK.md)")
        self.assertEqual([replaced.get(line, line) for line in upstream if line not in removed],
                         [line for line in ours if line not in added],
                         "Project.swift differs from the fork base beyond the documented changes")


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

    def test_removed_integration_code_stays_removed(self):
        # Since 2026-11-30 the switched-off stubs are gone too (FORK.md, "Removed integrations").
        tracked = git("ls-files").splitlines()
        core = "tvosApp/NuvioTV/Sources/Core/"
        for path in ("Torrent/TorrentEngineManager.swift", "Torrent/TorrentSettings.swift",
                     "Debrid/DebridResolver.swift", "Debrid/LocalDebridService.swift",
                     "Debrid/DebridStreamPresentation.swift", "AIO/AIOSettingsSync.swift",
                     "Plugins/PluginAIOBridge.swift", "Cloud/CloudLibraryService.swift",
                     "Cloud/CloudLibraryModels.swift"):
            self.assertNotIn(core + path, tracked, path)
        provider = read(core + "Debrid/DebridProvider.swift")
        for gone in ("protocol DebridProvider", "DebridFileSelection", "DebridRequest", "hasResolver"):
            self.assertNotIn(gone, provider, gone)
        # The debrid Cloud Library is gone with its screen, Library tab and playback origin.
        for path in ("tvosApp/NuvioTV/Sources/UI/Cloud/CloudLibraryView.swift",
                     "tvosApp/NuvioTV/Sources/ViewModels/CloudLibraryViewModel.swift"):
            self.assertNotIn(path, tracked, path)
        app = read("tvosApp/NuvioTV/Sources/NuvioTVApp.swift")
        self.assertNotIn("case cloudLibrary", app)
        self.assertNotRegex(read("tvosApp/NuvioTV/Sources/UI/Library/LibraryView.swift"), r"\bcase cloud\b")
        aio = read(core + "AIO/AIOStreamsHost.swift")
        for forbidden in ("Process(", "URLSession", "posix_spawn", "dlopen", "NWListener", "UserDefaults"):
            self.assertNotIn(forbidden, aio, forbidden)

    def test_saved_values_stay_compatible(self):
        core = "tvosApp/NuvioTV/Sources/Core/"
        # A leftover local address of the built-in AIOStreams is skipped, never asked.
        streams = read("tvosApp/NuvioTV/Sources/Data/Repository/StreamsRepository.swift")
        self.assertIn("if AIOStreamsHost.isAIOAddon(url) { continue }", streams)
        # Stored debrid values stay readable; plugin records keep their field.
        self.assertIn("enum DebridCredentials", read(core + "Debrid/DebridDeviceAuthorization.swift"))
        self.assertIn("var throughAIO: Bool?", read(core + "Plugins/PluginModels.swift"))
        # Turning the plugins on or off still reloads Home's catalogs.
        self.assertIn("forName: PluginStore.catalogsChangedNotification", read(core + "HomeContentRevision.swift"))
        self.assertIn("Self.announceCatalogsChanged()", read(core + "Plugins/PluginStore.swift"))

    def test_removed_settings_and_tiles_are_absent(self):
        settings = settings_source()
        view = region(read(INTEGRATIONS), "struct IntegrationSettingsView: View {")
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


class ProfilesAndAppStyle(unittest.TestCase):
    """Independent local profiles without any account, the one-time clean slate, App Style and the
    About section. Nuvio Account, Nuvio sync and Watch Party are removed (2026-12-02)."""

    def test_nuvio_account_sync_and_watch_party_stay_removed(self):
        tracked = git("ls-files").splitlines()
        sources = "tvosApp/NuvioTV/Sources/"
        for prefix in (sources + "Core/Auth/", sources + "UI/Auth/", sources + "Core/Party/", sources + "UI/Party/"):
            self.assertFalse([p for p in tracked if p.startswith(prefix)], prefix)
        for path in ("Core/Accounts/FlowNetAccountMode.swift", "Core/Accounts/LocalAccountArchive.swift",
                     "Core/Sync/NuvioSyncService.swift", "Core/Sync/ProviderCredentialSync.swift",
                     "Core/Usenet/UsenetSettingsSync.swift", "UI/Player/PlayerWatchPartyPanel.swift"):
            self.assertNotIn(sources + path, tracked, path)
        swift = [p for p in tracked if p.endswith(".swift") and p.startswith("tvosApp/")]
        for path in swift:
            text = read(path)
            for gone in ("api.nuvio.tv", "AuthManager", "NuvioSyncManager", "NuvioAPIClient", "LocalAccountArchive",
                         "FlowNetAccountMode", "WatchPartyService", "WatchPartyAppOwner", "AvatarCatalogStore",
                         "get_avatar_catalog", "import Realtime"):
                self.assertNotIn(gone, text, f"{path}: {gone}")
        project = read("tvosApp/Project.swift")
        self.assertNotIn("supabase", project)
        self.assertNotIn('"Realtime"', project)
        self.assertNotIn("supabase-swift", read("tvosApp/.package.resolved"))

    def test_the_app_opens_on_independent_profiles(self):
        app = read("tvosApp/NuvioTV/Sources/NuvioTVApp.swift")
        start = region(app, "    private static func start()", "\n    }\n")
        self.assertIn("FlowNetFreshStart.appEnvironment().map(FlowNetFreshStart.runIfNeeded)", start)
        self.assertLess(start.index("return blockStartup(failure)"), start.index("sweepRetiredProfiles()"))
        self.assertIn('NSClassFromString("XCTestCase") == nil', start)
        blocked = region(app, "    private static func blockStartup(", "\n    }\n")
        self.assertIn("FlowNetFreshStart.launchFailure = failure", blocked)
        self.assertIn("self.launchFailure = Self.start()", app)
        self.assertNotIn("case login", app)
        resolve = region(app, "    private func resolveInitialScreenIfNeeded() {", "\n    }\n")
        self.assertIn("activeScreen = .profileSelection", resolve)
        fresh = read("tvosApp/NuvioTV/Sources/Core/Accounts/FlowNetFreshStart.swift")
        # The clean slate never reaches iCloud Keychain or iCloud key-value data: every Keychain query
        # names device-only items, and the completion marker is written only after verified cleanup.
        self.assertEqual(fresh.count("kSecAttrSynchronizable as String: kCFBooleanFalse"), 2)
        self.assertNotIn("kSecAttrSynchronizable as String: kCFBooleanTrue", fresh)
        self.assertNotIn("kSecAttrSynchronizableAny", fresh)
        self.assertNotIn("NSUbiquitousKeyValueStore", fresh)
        self.assertLess(fresh.index("guard failures.isEmpty else"), fresh.index("defaults.set(true, forKey: markerKey)"))

    def test_profile_ownership_invariants_are_enforced_in_the_source(self):
        models = read("tvosApp/NuvioTV/Sources/DomainModels.swift")
        delete = region(models, "    public func deleteProfile(id: String) throws {", "\n    }\n")
        self.assertIn("guard id != Profile.mainID else { throw ProfileManagerError.mainProfileProtected }", delete)
        self.assertIn("ProfileDataEraser.erase(profileID: id)", delete)
        # The retirement is the durable commit point: recorded before the list changes or data goes.
        self.assertLess(delete.index("guard ProfileRetirement.retire(id) else"), delete.index("saveProfiles(profiles)"))
        self.assertLess(delete.index("guard ProfileRetirement.retire(id) else"), delete.index("ProfileDataEraser.erase(profileID: id)"))
        create = region(models, "    public func createProfile(input: CreateProfileInput) throws -> Profile {", "\n    }\n")
        self.assertIn("let id = UUID().uuidString", create)
        for gone in ("nextProfileId", "usesPrimaryAddons", "usesPrimaryPlugins", "guestPlaceholder", "isAdmin"):
            self.assertNotIn(gone, models, gone)
        settings = read("tvosApp/NuvioTV/Sources/Models/CatalogModels.swift")
        for gone in ("seedNewProfile", "seedFromGlobalIfNeeded"):
            self.assertNotIn(gone, settings, gone)
        # The transitional iCloud Settings Sync stays off until the independent one (Phase 6): its
        # keys hold what earlier builds wrote for a Nuvio or Local Account. Every path checks
        # isActive; Newznab credentials never enter its key-value payload.
        icloud = read("tvosApp/NuvioTV/Sources/Core/Sync/ICloudSettingsSyncManager.swift")
        self.assertIn("var isActive: Bool { false }", icloud)
        self.assertEqual(icloud.count("guard isActive"), 3)
        self.assertNotIn("iCloudSyncEnabled", read("tvosApp/NuvioTV/Sources/UI/Settings/AccountSettingsView.swift"))
        newznab = read("tvosApp/NuvioTV/Sources/Core/Usenet/BuiltIn/NewznabCloudSync.swift")
        self.assertNotIn("NSUbiquitousKeyValueStore", newznab)
        self.assertIn("kSecAttrSynchronizable as String: kCFBooleanTrue", newznab)

    def test_inherited_styling_features_are_gone(self):
        settings = settings_source()
        for needle in ("Nuvio Android TV Styling", "settings_nuvio_rail", "useNuvioRail", "Perish",
                       "continueWatchingPerishAnimation", "tvos_settings_nuvio_branding", "NuvioBranding",
                       "SettingsPageGroup", "nuvioRailExitCount"):
            self.assertNotIn(needle, settings, needle)
        self.assertIn('"flownet_appearance_app_style", fallback: "App Style"', settings)
        style = region(settings, "            // Fork (FlowNet TV): App Style", "            SettingsGroup(\n                title: L10n.string(\"tvos_appearance_focus_outline\"")
        self.assertEqual(style.count("SettingsAppIconRow("), 1)
        self.assertNotIn("SettingsToggleRow(", style)
        app = read("tvosApp/NuvioTV/Sources/NuvioTVApp.swift")
        for needle in ("TVNuvioRail", "nuvioRail", "CardDisintegration", "NuvioLoginView", "ProfileLoadingSplash",
                       "nuvioBranding"):
            self.assertNotIn(needle, app, needle)
        for path in ("tvosApp/NuvioTV/Sources/UI/Components/CardDisintegration.swift",
                     "tvosApp/NuvioTV/Sources/UI/Auth/NuvioLoginView.swift",
                     "tvosApp/NuvioTV/Sources/UI/Branding/ProfileLoadingSplash.swift",
                     "tvosApp/NuvioTV/NuvioLaunchBanner.png",
                     "tvosApp/NuvioTV/Images.xcassets/NuvioWordmark.imageset"):
            self.assertFalse(os.path.exists(os.path.join(ROOT, path)), path)
        catalog = json.loads(read("tvosApp/NuvioTV/Resources/AppLanguageCatalog.json"))
        for language, table in catalog.items():
            for key in ("tvos_settings_engine_core", "tvos_settings_pure_swift", "auth_continue_without_account"):
                self.assertNotIn(key, table, f"{language}: {key}")
            self.assertFalse([k for k in table if k.startswith("party_")], f"{language}: Watch Party strings")

    def test_about_keeps_its_rows_without_engine_core(self):
        about = region(read(ABOUT), "struct AboutSettingsView: View {")
        self.assertNotIn("Engine Core", about)
        self.assertNotIn("Pure Swift", about)
        self.assertIn('value: "AetherEngine / MPVKit"', about)
        self.assertIn('"tvos_settings_stremio_compatible", fallback: "Stremio compatible"', about)

    def test_settings_and_discovery_share_built_in_usenet_readiness(self):
        built_in = read("tvosApp/NuvioTV/Sources/UI/Settings/BuiltInUsenetSettingsView.swift")
        self.assertIn(".readiness(hasProviders:", region(built_in, "    private var readiness: String {", "\n    }\n"))

    def test_phone_page_session_is_bound_to_its_profile_and_network(self):
        page = read("tvosApp/NuvioTV/Sources/Core/Usenet/BuiltIn/BuiltInUsenetPhonePage.swift")
        authorized = region(page, "    private func authorized(", "\n    }\n")
        self.assertIn("contextGeneration == ProfileContextGeneration.generation", authorized)
        self.assertIn("constantTimeEqual", authorized)
        self.assertIn("UIApplication.didEnterBackgroundNotification", page)
        self.assertIn("ProfileContextGeneration.changedNotification", page)
        self.assertIn("Self.isLocalNetworkPeer(host)", region(page, "    private func accept(", "\n    }\n"))
        # The QR link carries the address and the session key, nothing stored.
        self.assertIn('URL(string: "http://\\(host):\\(port)/?t=\\(self.key)")', page)
        api = read("tvosApp/NuvioTV/Sources/Core/Usenet/BuiltIn/BuiltInUsenetPhoneAPI.swift")
        self.assertIn("hasKey = !indexer.apiKey.isEmpty", api)

    def test_no_active_reference_to_the_old_repository_name(self):
        # The published v1.0.0 notes are history; this check names the old repository itself.
        allowed = {"release/flownet/v1.0.0.md", ".github/fork/checks/fork_checks.py"}
        found = subprocess.run(["git", "-C", ROOT, "grep", "-l", "Chav1a/FlowNet" + "TV", "--", "."],
                               capture_output=True, text=True).stdout.splitlines()
        self.assertEqual(set(found) - allowed, set())


class SourceTree(unittest.TestCase):
    """The inherited parts FlowNet doesn't build or use stay out of the tree (FORK.md, "Source tree").
    They remain in Git history, and NOTICE.md keeps their attribution."""

    def test_inherited_mobile_and_backend_trees_stay_removed(self):
        tracked = git("ls-files").splitlines()
        for prefix in ("composeApp/", "iosApp/", "gradle/", "supabase/", "Vendor/__pycache__/"):
            self.assertFalse([p for p in tracked if p.startswith(prefix)], prefix)
        for path in ("build.gradle.kts", "settings.gradle.kts", "gradle.properties", "gradlew",
                     "scripts/run-mobile.sh", "scripts/deploy_trakt_function.sh",
                     "tvosApp/sentry.properties"):
            self.assertNotIn(path, tracked, path)
        self.assertFalse([p for p in tracked if p.endswith(".pyc")])
        # Only FlowNet's own release notes are kept; NuvioTVOS's are in history.
        self.assertFalse([p for p in tracked if p.startswith("release/") and not p.startswith("release/flownet/")])

    def test_attribution_for_the_removed_mobile_code_stays(self):
        notice = read("NOTICE.md")
        self.assertIn("Nuvio Mobile", notice)
        self.assertIn("Git history", notice)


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
                          "HarfBuzz", "libass", "dav1d", "uavs3d", "SwiftSoup", "Inter"):
            self.assertIn(component, notices, component)


if __name__ == "__main__":
    unittest.main()
