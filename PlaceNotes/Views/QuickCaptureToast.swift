import SwiftUI

struct QuickCaptureToast: View {
    let payload: QuickCaptureViewModel.ToastPayload
    let onUndo: () -> Void
    let onSplit: () -> Void
    let onDismiss: () -> Void

    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverRunning

    /// Four seconds end before VoiceOver has read the toast out, let alone
    /// reached its button.
    static func lifetime(isVoiceOverRunning: Bool) -> Duration {
        .seconds(isVoiceOverRunning ? 12 : 4)
    }

    private var message: String {
        payload.kind == .merged
            ? String(localized: "Added to \(payload.placeName)")
            : String(localized: "Logged at \(payload.placeName)")
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: payload.kind == .merged ? "link.badge.plus" : "checkmark.circle.fill")
                .foregroundStyle(.green)

            Text(message)
                .font(.subheadline.bold())

            Spacer()

            Button(payload.kind == .merged ? "Split" : "Undo") {
                payload.kind == .merged ? onSplit() : onUndo()
            }
            .buttonStyle(.borderless)
            .font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .shadow(radius: 4, y: 2)
        .padding(.horizontal, 16)
        .onAppear {
            AccessibilityNotification.Announcement(message).post()
        }
        .task(id: payload) {
            do {
                try await Task.sleep(for: Self.lifetime(isVoiceOverRunning: isVoiceOverRunning))
            } catch {
                return
            }
            onDismiss()
        }
    }
}
