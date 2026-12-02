import SwiftUI
import UIKit
import os

private let brandingLog = Logger(subsystem: "chav1a.flownet", category: "branding")

/// Fork (FlowNet TV): Settings > Appearance > App Style > App Icon, the FlowNet logo in six
/// colourways. The choice belongs to this Apple TV, not to a profile or the account: the icon
/// belongs to the app. It lives in the standard defaults, outside settings sync.
///
/// FlowNet always uses its own splash, welcome, sign-in and profile loading screens; the
/// inherited Nuvio Branding switch (`nuvio.tv.device.nuvioBranding`) is gone, and a value left
/// by an earlier build is ignored.
enum FlowNetBranding {
    /// Unchanged from earlier builds, so the chosen icon is kept.
    static let appIconKey = "nuvio.tv.device.appIcon"

    static var appIcon: NuvioAppIcon {
        NuvioAppIcon(rawValue: UserDefaults.standard.string(forKey: appIconKey) ?? "") ?? .original
    }

    /// Puts the Home Screen icon in line with the chosen icon. tvOS shows its own notice when the
    /// icon changes.
    @MainActor
    static func applyIcon() {
        let app = UIApplication.shared
        guard app.supportsAlternateIcons else { return }
        let wanted: String? = appIcon.alternateIconName
        guard app.alternateIconName != wanted else { return }
        app.setAlternateIconName(wanted) { error in
            if let error {
                brandingLog.error("App icon change failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}

/// The app icons: the same six colourways the Nuvio desktop app offers. Fork (FlowNet TV): drawn
/// from the FlowNet logo (`.github/fork/branding/make-icon-variants.ps1`); Original is the
/// primary icon, the other five are alternate icons.
enum NuvioAppIcon: String, CaseIterable, Identifiable {
    case original
    case arcticBlue = "arctic_blue"
    case emerald
    case roseGold = "rose_gold"
    case copper
    case graphite

    var id: String { rawValue }

    var label: String {
        switch self {
        case .original: return L10n.string("tvos_app_icon_original", fallback: "Original")
        case .arcticBlue: return L10n.string("tvos_app_icon_arctic_blue", fallback: "Arctic Blue")
        case .emerald: return L10n.string("tvos_app_icon_emerald", fallback: "Emerald")
        case .roseGold: return L10n.string("tvos_app_icon_rose_gold", fallback: "Rose Gold")
        case .copper: return L10n.string("tvos_app_icon_copper", fallback: "Copper")
        case .graphite: return L10n.string("tvos_app_icon_graphite", fallback: "Graphite")
        }
    }

    private var assetSuffix: String {
        switch self {
        case .original: return "Original"
        case .arcticBlue: return "ArcticBlue"
        case .emerald: return "Emerald"
        case .roseGold: return "RoseGold"
        case .copper: return "Copper"
        case .graphite: return "Graphite"
        }
    }

    /// The icon's name in the asset catalog, nil for the primary icon. Project.swift lists every
    /// name in `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES`.
    var alternateIconName: String? { self == .original ? nil : "FlowNetIcon\(assetSuffix)" }

    var previewImageName: String { "FlowNetIconPreview\(assetSuffix)" }
}

/// The splash over the app's first second: the FlowNet wordmark fitted to the screen on the
/// splash background, as the launch screen shows it, faded out once the app is drawn.
struct LaunchSplashOverlay: View {
    @State private var visible = true

    var body: some View {
        if visible {
            ZStack {
                Color("SplashScreenBackground")
                Image("SplashScreenLegacy")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .transition(.opacity)
            .task {
                try? await Task.sleep(for: .seconds(1.2))
                withAnimation(.easeOut(duration: 0.35)) { visible = false }
            }
        }
    }
}
