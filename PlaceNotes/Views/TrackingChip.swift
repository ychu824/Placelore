import SwiftUI
import UIKit

struct TrackingChip: View {
    @EnvironmentObject var trackingViewModel: TrackingViewModel
    @State private var showTrackingSheet = false

    private var status: TrackingStatus {
        trackingViewModel.trackingManager.state.status
    }

    var body: some View {
        Button {
            showTrackingSheet = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon).foregroundStyle(color)
                Text(trackingViewModel.statusText)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.theme(.textPrimary))
                if let remaining = trackingViewModel.pauseTimeRemainingText {
                    Text("·").foregroundStyle(.secondary)
                    Text(remaining).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .lineLimit(1)
            .fixedSize()
            // A bar item wider than the bar sends the navigation bar into a
            // layout loop, so the chip stops growing where bar buttons do.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
        .buttonStyle(.plain)
        .accessibilityShowsLargeContentViewer()
        .sheet(isPresented: $showTrackingSheet) { trackingSheet }
        .alert("Location access needed", isPresented: Binding(
            get: { trackingViewModel.trackingManager.isPermissionDenied },
            set: { newValue in
                if !newValue { trackingViewModel.trackingManager.isPermissionDenied = false }
            }
        )) {
            Button("Open Settings") {
                trackingViewModel.trackingManager.isPermissionDenied = false
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("Cancel", role: .cancel) {
                trackingViewModel.trackingManager.isPermissionDenied = false
            }
        } message: {
            Text("Placelore can't track your location until you allow access in Settings → Placelore → Location.")
        }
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
        case .disabled: return .secondary
        }
    }

    @ViewBuilder
    private var trackingSheet: some View {
        VStack(spacing: 16) {
            Text("Tracking").font(.title2.bold()).padding(.top, 16)
            if status == .disabled {
                Button {
                    trackingViewModel.enable()
                    showTrackingSheet = false
                } label: {
                    Label("Enable Tracking", systemImage: "location.fill")
                        .frame(maxWidth: .infinity)
                        .themeProminentLabel()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            } else if trackingViewModel.trackingManager.state.isPaused {
                Button {
                    trackingViewModel.resume()
                    showTrackingSheet = false
                } label: {
                    Label("Resume", systemImage: "play.fill")
                        .frame(maxWidth: .infinity)
                        .themeProminentLabel()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            } else {
                VStack(spacing: 8) {
                    Text("Pause for…").font(.subheadline).foregroundStyle(.secondary)
                    HStack(spacing: 10) {
                        ForEach(PauseDuration.allCases, id: \.self) { duration in
                            Button(duration.label) {
                                trackingViewModel.pause(for: duration)
                                showTrackingSheet = false
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }
                Button(role: .destructive) {
                    trackingViewModel.disable()
                    showTrackingSheet = false
                } label: {
                    Label("Disable Tracking", systemImage: "location.slash.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
        }
        .padding()
        .presentationDetents([.height(260)])
    }
}
