import SwiftUI

// Fork (FlowNet TV): moved unchanged from the removed Nuvio sign-in screen (LoginView.swift), where
// the profile, settings and notice buttons borrowed them; renamed for what they draw.
extension View {
    /// Capsule chrome for profile and settings buttons and tabs: Liquid Glass on tvOS 26+,
    /// translucent white fill on older versions. `highlighted` renders the solid-white
    /// selected/focused state (pair it with black text); `prominent` brightens the resting state
    /// for the primary call-to-action.
    @ViewBuilder
    func glassCapsuleChrome(highlighted: Bool, prominent: Bool = false) -> some View {
        if #available(tvOS 26.0, *), AppleTVCapability.current.supportsLiquidGlass {
            glassEffect(
                highlighted
                    ? Glass.regular.tint(.white.opacity(0.92))
                    : prominent ? Glass.regular.tint(.white.opacity(0.75)) : Glass.regular,
                in: Capsule()
            )
        } else {
            background(
                highlighted
                    ? Color.white
                    : Color.white.opacity(prominent ? 0.92 : 0.12)
            )
            .clipShape(Capsule())
        }
    }

    /// Liquid Glass panel behind a card of controls, with a material fallback for tvOS < 26.
    @ViewBuilder
    func glassPanelChrome() -> some View {
        if #available(tvOS 26.0, *), AppleTVCapability.current.supportsLiquidGlass {
            glassEffect(.regular, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        } else {
            background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(Color.white.opacity(0.12), lineWidth: 1)
                )
        }
    }
}
