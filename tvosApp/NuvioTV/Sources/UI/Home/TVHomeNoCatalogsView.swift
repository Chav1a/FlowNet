import SwiftUI

// Fork (FlowNet TV): Home when it has loaded without a single row, as after removing every add-on.
// Every other state of Home gives tvOS something to focus (the loading anchor, the error view's
// Retry, the rows' cards). With nothing, selecting Home collapsed the sidebar onto an empty screen
// and focus had nowhere to go: the remote could no longer reach the sidebar, the top bar, Settings
// or the profile switcher. Like upstream's error view, this message takes focus itself, so Back,
// Left and Up reach the navigation as usual. It uses upstream's own `home_no_catalog_addons` text.
struct TVHomeNoCatalogsView: View {
    /// Main Home only (collection tabs have their own states), once loading and errors are over,
    /// with no row at all: a loading row's cards can hold focus, so a row of any kind counts.
    /// [sections] is read last, and only then: Home's rows are not worked out again while it loads.
    nonisolated static func isShown(isMainHome: Bool, isLoading: Bool, hasError: Bool,
                                    sections: @autoclosure () -> [TVHomeSection]) -> Bool {
        isMainHome && !isLoading && !hasError && !sections().contains(where: \.hasContent)
    }

    var body: some View {
        Text(L10n.string(
            "home_no_catalog_addons",
            fallback: "No catalog addons installed. Install a catalog addon to see content."
        ))
        .font(.title3)
        .foregroundColor(.white.opacity(0.68))
        .padding(.leading, TVLayout.contentLeading)
        .frame(maxWidth: .infinity, minHeight: 560, alignment: .leading)
        .focusable(true)
    }
}
