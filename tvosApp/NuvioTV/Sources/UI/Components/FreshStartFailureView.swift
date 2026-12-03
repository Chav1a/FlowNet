import SwiftUI

/// Fork (FlowNet TV): shown instead of the app when the one-time clean slate couldn't remove the
/// data of an earlier build (`FlowNetFreshStart`). It reads no settings or profiles, so nothing
/// obsolete is used; FlowNet tries again the next time it opens. English only: localization reads
/// the settings this screen must not touch.
struct FreshStartFailureView: View {
    let reasons: [String]

    var body: some View {
        VStack(spacing: 28) {
            Text("FlowNet couldn't finish setting up")
                .font(.title2.weight(.semibold))
            Text("Data from an earlier version of FlowNet couldn't be removed from this Apple TV, so FlowNet doesn't open yet. Close FlowNet and open it again; it tries again each time it opens.")
                .font(.body)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 1200)
            Text(reasons.prefix(3).joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(80)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
        .foregroundStyle(.white)
    }
}
