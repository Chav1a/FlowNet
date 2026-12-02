import SwiftUI

/// Fork (FlowNet TV): the welcome screen, after the splash on a new install and from Settings →
/// Account → Change Account. It asks which account this Apple TV uses:
///
/// - **Nuvio Account** opens the existing Nuvio sign-in (QR, email, self-hosted server).
/// - **Local Account** continues without signing in, with every feature working from this Apple
///   TV's own storage (`FlowNetAccountMode.local`).
///
/// Two native buttons in a centered column; tvOS moves focus between them.
struct FlowNetWelcomeView: View {
    let onNuvioAccount: () -> Void
    let onLocalAccount: () -> Void

    enum Choice: Hashable {
        case nuvio
        case local
    }

    @FocusState private var focusedChoice: Choice?

    var body: some View {
        ZStack {
            FlowNetWelcomePalette.background.ignoresSafeArea()

            VStack(spacing: 0) {
                Text(L10n.string("flownet_welcome_title", fallback: "Welcome to FlowNet"))
                    .font(.system(size: 62, weight: .bold))
                    .foregroundStyle(FlowNetWelcomePalette.primaryText)

                Text(L10n.string("flownet_welcome_subtitle", fallback: "Choose your account."))
                    .font(.system(size: 30, weight: .regular))
                    .foregroundStyle(FlowNetWelcomePalette.secondaryText)
                    .padding(.top, 14)

                VStack(spacing: 28) {
                    Button(action: onNuvioAccount) { EmptyView() }
                        .buttonStyle(FlowNetAccountPillButtonStyle(choice: .nuvio))
                        .focused($focusedChoice, equals: .nuvio)

                    Button(action: onLocalAccount) { EmptyView() }
                        .buttonStyle(FlowNetAccountPillButtonStyle(choice: .local))
                        .focused($focusedChoice, equals: .local)
                }
                .padding(.top, 64)
                .focusSection()

                Text(L10n.string(
                    "flownet_welcome_footer",
                    fallback: "You can manage your account later in Settings."
                ))
                    .font(.system(size: 24, weight: .regular))
                    .foregroundStyle(FlowNetWelcomePalette.secondaryText)
                    .padding(.top, 56)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .defaultFocusIfAvailable($focusedChoice, .nuvio)
    }
}

/// The approved colours of the welcome screen.
enum FlowNetWelcomePalette {
    static let background = Color(hex: "#0C0D10")
    static let pill = Color(hex: "#191A1F")
    static let pillBorder = Color(hex: "#2C2D33")
    static let focusedPill = Color(hex: "#303137")
    static let focusedOutline = Color(hex: "#E8E8EC")
    static let primaryText = Color(hex: "#FFFFFF")
    static let secondaryText = Color(hex: "#92949E")
    static let focusedSecondaryText = Color(hex: "#B9BAC3")
    static let nuvioIconBackground = Color(hex: "#191A20")
    static let localIconBackground = Color(hex: "#292A30")
}

/// One account choice: a capsule with a round icon, the account's name and description, and a
/// chevron. Drawn by the button style so it follows the button's own focus.
private struct FlowNetAccountPillButtonStyle: ButtonStyle {
    let choice: FlowNetWelcomeView.Choice

    func makeBody(configuration: Configuration) -> some View {
        FlowNetAccountPill(choice: choice, isPressed: configuration.isPressed)
    }
}

private struct FlowNetAccountPill: View {
    let choice: FlowNetWelcomeView.Choice
    let isPressed: Bool
    @Environment(\.isFocused) private var isFocused

    private typealias Palette = FlowNetWelcomePalette

    var body: some View {
        HStack(spacing: 28) {
            icon
                .frame(width: 84, height: 84)

            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(Palette.primaryText)
                Text(subtitle)
                    .font(.system(size: 23, weight: .regular))
                    .foregroundStyle(isFocused ? Palette.focusedSecondaryText : Palette.secondaryText)
            }
            .lineLimit(1)

            Spacer(minLength: 24)

            Image(systemName: "chevron.right")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(isFocused ? Palette.focusedSecondaryText : Palette.secondaryText)
        }
        .padding(.leading, 24)
        .padding(.trailing, 44)
        .frame(width: 860, height: 132)
        .background(Capsule().fill(isFocused ? Palette.focusedPill : Palette.pill))
        .overlay(
            Capsule().strokeBorder(
                isFocused ? Palette.focusedOutline : Palette.pillBorder,
                lineWidth: isFocused ? 3 : 2
            )
        )
        .scaleEffect(isFocused ? (isPressed ? 1.01 : 1.04) : 1)
        .shadow(color: .black.opacity(isFocused ? 0.45 : 0), radius: 24, y: 12)
        .animation(.easeOut(duration: 0.18), value: isFocused)
        .animation(.easeOut(duration: 0.12), value: isPressed)
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        switch choice {
        case .nuvio: return FlowNetAccountMode.nuvio.title
        case .local: return FlowNetAccountMode.local.title
        }
    }

    private var subtitle: String {
        switch choice {
        case .nuvio:
            return L10n.string("flownet_welcome_nuvio_subtitle", fallback: "Synchronize across your devices.")
        case .local:
            return L10n.string("flownet_welcome_local_subtitle", fallback: "Continue without signing in.")
        }
    }

    @ViewBuilder
    private var icon: some View {
        switch choice {
        case .nuvio:
            // The Nuvio mark identifies the Nuvio Account service.
            ZStack {
                Circle().fill(Palette.nuvioIconBackground)
                Image("NuvioAccountMark")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 44, height: 44)
            }
        case .local:
            ZStack {
                Circle().fill(Palette.localIconBackground)
                Image(systemName: "person.fill")
                    .font(.system(size: 34, weight: .medium))
                    .foregroundStyle(Palette.primaryText)
            }
        }
    }
}
