import SwiftUI

// Fork (FlowNet TV): Home when it has loaded without a single row, as after removing every add-on.
// Every other state of Home gives tvOS something to focus (the loading anchor, the error view's
// Retry, the rows' cards). With nothing, selecting Home collapsed the sidebar onto an empty screen
// and focus had nowhere to go: the remote could no longer reach the sidebar, the top bar, Settings
// or the profile switcher. Like upstream's error view, this message takes focus itself, so Back,
// Left and Up reach the navigation as usual. It uses upstream's own `home_no_catalog_addons` text.
//
// When the add-on behind Home's rows is removed while one of their cards has focus, the refresh
// takes the rows away under it. A removed card reports no blur, so Home kept it as focused (and its
// title as the backdrop), and tvOS had nothing to move focus to: Home then hands focus to this
// message, as it hands it to its loading view (`requestLoadingFocus`).
struct TVHomeNoCatalogsView: View {
    var focus: FocusState<Bool>.Binding
    var onAppear: () -> Void = {}

    /// Main Home only (collection tabs have their own states), once loading and errors are over,
    /// with no row at all: a loading row's cards can hold focus, so a row of any kind counts.
    /// [sections] is read last, and only then: Home's rows are not worked out again while it loads.
    nonisolated static func isShown(isMainHome: Bool, isLoading: Bool, hasError: Bool,
                                    sections: @autoclosure () -> [TVHomeSection]) -> Bool {
        isMainHome && !isLoading && !hasError && !sections().contains(where: \.hasContent)
    }

    /// Whether the message takes focus when it appears: only when Home's rows had it, so their
    /// removal left it nowhere. Opening an already empty Home leaves focus where it is (the
    /// sidebar or top bar), as before.
    nonisolated static func takesFocus(focusedCardID: String?, focusedMetaID: String?) -> Bool {
        focusedCardID != nil || focusedMetaID != nil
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
        .focused(focus)
        .onAppear(perform: onAppear)
    }
}
