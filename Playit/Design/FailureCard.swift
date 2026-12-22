import SwiftUI

/// Stands where a video or a picture would be that cannot be opened: what is
/// wrong, why, and what to do about it.
struct FailureCard: View {
    let title: String
    let reason: String
    let buttonTitle: String
    let buttonIdentifier: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle").font(AppTypography.title2)
                .accessibilityHidden(true)
            Text(title).font(AppTypography.headline)
            Text(reason).font(AppTypography.caption)
            Button(buttonTitle, action: action).buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier(buttonIdentifier)
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(Theme.text)
        .padding(24).glass(RoundedRectangle(cornerRadius: 18, style: .continuous), darkness: 0.55)
        .padding(24)
    }
}
