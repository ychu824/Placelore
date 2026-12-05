import SwiftUI
import UIKit

struct TrackingChip: View {
    @EnvironmentObject private var trackingViewModel: TrackingViewModel
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            TrackingChipLabel(
                status: trackingViewModel.trackingManager.state.status,
                statusText: trackingViewModel.statusText,
                remainingText: trackingViewModel.pauseTimeRemainingText
            )
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityShowsLargeContentViewer()
    }
}

struct TrackingChipLabel: View {
    let status: TrackingStatus
    let statusText: String
    let remainingText: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            // Without a font of its own the symbol follows the device's
            // text size past the cap below, and outgrows the words.
            Image(systemName: icon)
                .font(.footnote.weight(.medium))
                .foregroundStyle(color)
            VStack(alignment: .leading, spacing: 1) {
                Text(statusText)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.theme(.textPrimary))
                if let remainingText {
                    Text(remainingText)
                        .font(.footnote)
                        .monospacedDigit()
                        .foregroundStyle(.theme(.textSecondary))
                }
            }
        }
        // A control beside the date, not body text: it stops growing where
        // the tab labels do and offers the large content viewer instead.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var icon: String {
        switch status {
        case .active: return "location.fill"
        case .paused: return "pause.circle.fill"
        case .disabled: return "location.slash"
        }
    }

    private var color: Color {
        switch status {
        case .active: return .theme(.accent)
        case .paused: return .orange
        case .disabled: return .theme(.textSecondary)
        }
    }
}

struct TrackingSheet: View {
    @EnvironmentObject private var trackingViewModel: TrackingViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var state: TrackingState {
        trackingViewModel.trackingManager.state
    }

    var body: some View {
        // The sheet is sized for the default text; large text needs more
        // room and a way to reach the last button.
        ViewThatFits(in: .vertical) {
            content
            ScrollView {
                content
            }
        }
        .presentationDetents(dynamicTypeSize.isAccessibilitySize ? [.medium, .large] : [.height(260)])
        .presentationBackground(Color.theme(.background))
    }

    @ViewBuilder
    private var pauseButtons: some View {
        ForEach(PauseDuration.allCases, id: \.self) { duration in
            Button(duration.label) {
                trackingViewModel.pause(for: duration)
                dismiss()
            }
            .buttonStyle(.bordered)
        }
    }

    private var content: some View {
        VStack(spacing: 16) {
            Text("Tracking").font(.title2.bold()).padding(.top, 16)
            if state.status == .disabled {
                Button {
                    trackingViewModel.enable()
                    dismiss()
                } label: {
                    Label("Enable Tracking", systemImage: "location.fill")
                        .frame(maxWidth: .infinity)
                        .themeProminentLabel()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            } else if state.isPaused {
                Button {
                    trackingViewModel.resume()
                    dismiss()
                } label: {
                    Label("Resume", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                        .themeProminentLabel()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            } else {
                VStack(spacing: 8) {
                    Text("Pause for…").font(.subheadline).foregroundStyle(.theme(.textSecondary))
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) {
                            pauseButtons
                        }
                        VStack(spacing: 10) {
                            pauseButtons
                        }
                    }
                }
                Button(role: .destructive) {
                    trackingViewModel.disable()
                    dismiss()
                } label: {
                    Label("Disable Tracking", systemImage: "location.slash.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
        }
        .padding()
    }
}

/// Lives on the shell so the alert shows whichever screen asked for tracking:
/// the chip's sheet, or the capture button on any tab.
private struct LocationAccessAlert: ViewModifier {
    @EnvironmentObject private var trackingViewModel: TrackingViewModel

    func body(content: Content) -> some View {
        content.alert("Location access needed", isPresented: Binding(
            get: { trackingViewModel.isLocationDenied },
            set: { isPresented in
                if !isPresented { trackingViewModel.dismissLocationDenied() }
            }
        )) {
            Button("Open Settings") {
                trackingViewModel.dismissLocationDenied()
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("Cancel", role: .cancel) {
                trackingViewModel.dismissLocationDenied()
            }
        } message: {
            Text("Placelore can't track your location until you allow access in Settings → Placelore → Location.")
        }
    }
}

extension View {
    func locationAccessAlert() -> some View {
        modifier(LocationAccessAlert())
    }
}
