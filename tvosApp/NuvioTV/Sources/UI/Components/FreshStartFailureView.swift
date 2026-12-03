import SwiftUI

/// Setup recovery stays outside profile settings and localization until storage
/// authority has been established.
struct FreshStartFailureView: View {
    let failure: FlowNetFreshStart.Failure
    let retry: () -> Void

    private var message: String {
        switch failure {
        case .storageUnavailable:
            return "FlowNet couldn't access its setup or retirement records. Retry to check storage again."
        case .inconsistentEvidence:
            return "FlowNet couldn't verify which installation data is safe to use. Your data has been kept. Retry after the expected records are available."
        case .cleanupIncomplete:
            return "FlowNet hasn't finished clearing data from the earlier installation. Retry to continue setup."
        }
    }

    var body: some View {
        VStack(spacing: 28) {
            Text("FlowNet couldn't finish setting up")
                .font(.title2.weight(.semibold))
            Text(message)
                .font(.body)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 1200)
            if case .cleanupIncomplete(let reasons) = failure {
                Text(reasons.prefix(3).joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Button("Retry", action: retry)
        }
        .padding(80)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
        .foregroundStyle(.white)
    }
}
