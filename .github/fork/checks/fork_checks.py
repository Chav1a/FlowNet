#!/usr/bin/env python3
"""FlowNet TV's lightweight checks, run before the expensive tvOS build and tests.

They need no Mac: they read the repository (and, for the settings comparison, the upstream
release being built on, `UPSTREAM_REF`, default the fork's base e461311e). Run from the
repository root:

    UPSTREAM_REF=<ref> python3 -m unittest discover -s .github/fork/checks -p 'fork_checks.py' -v
"""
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


class IntegrationsNavigation(unittest.TestCase):
    def setUp(self):
        self.text = read(SETTINGS)
        self.view = region(self.text, "private struct IntegrationSettingsView: View {")

    def test_every_upstream_setting_is_still_reachable(self):
        upstream_text = git("show", f"{UPSTREAM_REF}:{SETTINGS}")
        upstream_view = region(upstream_text, "private struct IntegrationSettingsView: View {")
        missing = settings_identifiers(upstream_view) - settings_identifiers(self.view)
        self.assertEqual(missing, set(), "Integrations settings missing after the reorganization")
        # Every group upstream's page hosts is still hosted.
        for section in re.findall(r"\b(\w+SettingsSection)\(accentColor", upstream_view):
            self.assertIn(f"{section}(accentColor", self.view, section)
        for card in ("AIOStreamsHostSummaryCard(accentColor: accentColor)",):
            self.assertIn(card, self.view)

    def test_usenet_comes_first_and_takes_the_entry_focus(self):
        overview = self.view[self.view.index("private func integrationsPane"):]
        overview = overview[overview.index("if pane == .overview {"):]
        first_card = overview[:overview.index("showingUsenetSettings = true")]
        self.assertIn('"usenet_group_title", fallback: "Usenet"', first_card)
        self.assertIn("isEntryAnchor: true", first_card)
        self.assertEqual(self.view.count("isEntryAnchor: true"), 1)
        order = ["showingUsenetSettings = true", "showingAddonsSettings = true", "showingPluginsSettings = true",
                 "showingTrackingSettings = true", "showingMetadataSettings = true", "showingDebridSettings = true",
                 "AIOStreamsHostSummaryCard(accentColor: accentColor)", "showingMediaServerSettings = true",
                 "showingSurpriseMeOptions = true", "showingAISubtitleOptions = true"]
        positions = [self.view.index(marker) for marker in order]
        self.assertEqual(positions, sorted(positions), "Integrations overview order")

    def test_each_submenu_shows_its_pane_with_its_sheets(self):
        for pane, flag in (("usenet", "showingUsenetSettings"), ("tracking", "showingTrackingSettings"),
                           ("metadata", "showingMetadataSettings"), ("debrid", "showingDebridSettings"),
                           ("mediaServers", "showingMediaServerSettings")):
            self.assertIn(f".fullScreenCover(isPresented: ${flag}", self.view, pane)
            self.assertEqual(self.view.count(f"integrationsPane(.{pane})"), 1, pane)
        # Each sheet is attached exactly once, inside the submenu whose rows open it.
        helpers = {"trackingPresentations": ["showingTraktLogin", "showingTraktSettings", "showingSimklLogin",
                                             "showingSimklSettings", "showingMdbListLogin", "showingMdbListSettings",
                                             "showingWeTrakrLogin", "showingWeTrakrSettings", "showingTrackingAddons"],
                   "metadataPresentations": ["showingTmdbOptions", "showingAniListOptions", "showingMdbListOptions"],
                   "debridPresentations": ["debridAccountToConnect"]}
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

    def test_build_settings_stay_out_of_project_swift(self):
        xcconfig = read(".github/fork/Fork.xcconfig")
        self.assertIn("SWIFT_ENABLE_BATCH_MODE = NO", xcconfig)
        upstream_project = git("show", f"{UPSTREAM_REF}:tvosApp/Project.swift")
        self.assertEqual(read("tvosApp/Project.swift"), upstream_project)


if __name__ == "__main__":
    unittest.main()
