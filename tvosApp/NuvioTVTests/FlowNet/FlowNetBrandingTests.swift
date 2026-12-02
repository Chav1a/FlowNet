import UIKit
import XCTest
@testable import NuvioTV

/// Fork (FlowNet TV): Settings > Appearance > App Style > App Icon, and FlowNet's own branding.
final class FlowNetBrandingTests: XCTestCase {
    func testTheIconChoiceStaysOutOfSettingsSync() {
        // The icon belongs to this Apple TV, not to the synced settings.
        XCTAssertFalse(SettingsKey.all.contains(FlowNetBranding.appIconKey))
        XCTAssertFalse(SettingsKey.deviceLocal.contains(FlowNetBranding.appIconKey))
    }

    func testTheInheritedNuvioStylingSettingsAreGone() {
        // Nuvio Branding, Nuvio Icon Sidebar and Continue Watching Perish Animation: a value an
        // earlier build stored is never read or synced again.
        let removed = [
            "nuvio.tv.device.nuvioBranding",
            "nuvio.tv.settings.layout.useNuvioRail",
            "nuvio.tv.settings.appearance.continueWatchingPerishAnimation"
        ]
        for key in removed {
            XCTAssertFalse(SettingsKey.all.contains(key), key)
            XCTAssertFalse(SettingsKey.deviceLocal.contains(key), key)
        }
    }

    func testAnUnknownSavedIconFallsBackToOriginal() {
        withSavedValue(for: FlowNetBranding.appIconKey) { defaults in
            defaults.set("no-such-icon", forKey: FlowNetBranding.appIconKey)
            XCTAssertEqual(FlowNetBranding.appIcon, .original)
            defaults.set(NuvioAppIcon.copper.rawValue, forKey: FlowNetBranding.appIconKey)
            XCTAssertEqual(FlowNetBranding.appIcon, .copper)
        }
    }

    func testTheDesktopAppsSixIconsInItsOrder() {
        XCTAssertEqual(
            NuvioAppIcon.allCases.map(\.label),
            ["Original", "Arctic Blue", "Emerald", "Rose Gold", "Copper", "Graphite"]
        )
    }

    func testEveryNuvioIconIsBuiltAsAnAlternateIcon() {
        // The asset catalog compiler lists each alternate icon it built here,
        // from ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES in Project.swift:
        // keyed by name, or as a plain list of names.
        let icons = Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any]
        let built: Set<String>
        switch icons?["CFBundleAlternateIcons"] {
        case let names as [String]: built = Set(names)
        case let byName as [String: Any]: built = Set(byName.keys)
        default: built = []
        }
        // Fork (FlowNet TV): Original is the primary icon itself; the other five are alternates.
        XCTAssertNil(NuvioAppIcon.original.alternateIconName)
        XCTAssertEqual(built, Set(NuvioAppIcon.allCases.compactMap(\.alternateIconName)))
        XCTAssertEqual(built.count, 5)
        XCTAssertTrue(built.allSatisfy { $0.hasPrefix("FlowNetIcon") })
        // The app's own icon stays the primary one.
        let primary = icons?["CFBundlePrimaryIcon"]
        XCTAssertNotNil(primary)
        XCTAssertFalse(String(describing: primary ?? "").contains("FlowNetIcon"))
    }

    func testThePreviewsAndFlowNetArtworkShipWithTheApp() {
        for icon in NuvioAppIcon.allCases {
            XCTAssertNotNil(UIImage(named: icon.previewImageName), icon.previewImageName)
        }
        // The Nuvio mark on the welcome screen's Nuvio Account button.
        XCTAssertNotNil(UIImage(named: "NuvioAccountMark"))
        // Nuvio Branding's artwork is gone.
        XCTAssertNil(UIImage(named: "NuvioWordmark"))
        XCTAssertNil(Bundle.main.path(forResource: "NuvioLaunchBanner", ofType: "png"))
        // The FlowNet splash drawn over the first second.
        XCTAssertNotNil(UIImage(named: "SplashScreenLegacy"))
    }

    private func withSavedValue(for key: String, _ body: (UserDefaults) -> Void) {
        let defaults = UserDefaults.standard
        let saved = defaults.object(forKey: key)
        defer {
            if let saved {
                defaults.set(saved, forKey: key)
            } else {
                defaults.removeObject(forKey: key)
            }
        }
        body(defaults)
    }
}
