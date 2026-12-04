import SwiftUI
import SwiftData
import UIKit

struct HomeView: View {
    @EnvironmentObject var trackingViewModel: TrackingViewModel
    @EnvironmentObject var capture: CaptureRequester
    @Environment(\.modelContext) private var modelContext

    @Query(sort: \JournalEntry.date, order: .reverse)
    private var allEntries: [JournalEntry]

    /// Pull-to-capture gesture tracking. Nothing here is rendered, so it lives
    /// in a reference holder — keeping the per-frame scroll offset in
    /// value-type @State would re-evaluate the entire body (and rebuild the
    /// photo feed) on every scroll frame.
    private final class PullTracker {
        var offset: CGFloat = 0
        var peakProgress: Double = 0
        var hapticArmed = true
    }
    @State private var pull = PullTracker()

    @State private var selectedPhotoItem: HomePhotoItem?
    @State private var pendingPlaceID: PersistentIdentifier?

    @State private var showTrackingSheet = false

    private static let pullThreshold: CGFloat = 120
    private static let scrollSpaceName = "home-scroll"

    private var items: [HomePhotoItem] { HomePhotoFeed.flatten(allEntries) }

    var body: some View {
        NavigationStack {
            content
            .navigationBarHidden(true)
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
            .fullScreenCover(item: $selectedPhotoItem) { item in
                HomePhotoViewer(item: item, pendingPlaceID: $pendingPlaceID)
            }
            .navigationDestination(item: $pendingPlaceID) { placeID in
                if let place = modelContext.model(for: placeID) as? Place {
                    PlaceDetailView(place: place)
                } else {
                    Text("Place unavailable")
                }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        VStack(spacing: 12) {
            Spacer().frame(height: 36)
            trackingChip
            CurrentlyAtCard()
            ScrollView {
                GeometryReader { proxy in
                    Color.clear.preference(
                        key: HomeScrollOffsetKey.self,
                        value: proxy.frame(in: .named(Self.scrollSpaceName)).minY
                    )
                }
                .frame(height: 0)

                if items.isEmpty {
                    HomeEmptyState().frame(minHeight: 360)
                } else {
                    HomePhotoGrid(items: items, now: Date()) { item in
                        selectedPhotoItem = item
                    }
                    .padding(.horizontal, 4)
                }
            }
            .coordinateSpace(name: Self.scrollSpaceName)
            .onPreferenceChange(HomeScrollOffsetKey.self) { newOffset in
                handleScrollOffset(max(0, newOffset))
            }
        }
        .background(.theme(.background))
        .overlay(alignment: .bottomTrailing) { captureButton }
    }

    /// Always-visible fallback so a photo can be captured even when the Dynamic
    /// Island / Live Activity capture affordance isn't present (tracking paused,
    /// island collapsed, etc.). Mirrors the pull-to-capture gesture's behavior.
    @ViewBuilder
    private var captureButton: some View {
        Button {
            Task { await capture.request() }
        } label: {
            Image(systemName: "camera.fill")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.theme(.onAccent))
                .frame(width: 56, height: 56)
                .background(.theme(.accent), in: Circle())
                .shadow(radius: 4, y: 2)
        }
        .buttonStyle(.plain)
        .padding(.trailing, 20)
        .padding(.bottom, 16)
        .accessibilityLabel("Capture photo")
    }

    @ViewBuilder
    private var trackingChip: some View {
        Button { showTrackingSheet = true } label: {
            HStack(spacing: 6) {
                Image(systemName: chipIcon).foregroundStyle(chipColor)
                Text(trackingViewModel.statusText).font(.footnote.weight(.medium))
                if let remaining = trackingViewModel.pauseTimeRemainingText {
                    Text("·").foregroundStyle(.secondary)
                    Text(remaining).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().stroke(.theme(.hairline), lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }

    private var chipIcon: String {
        switch trackingViewModel.trackingManager.state.status {
        case .active: return "location.fill"
        case .paused: return "pause.circle.fill"
        case .disabled: return "location.slash"
        }
    }

    private var chipColor: Color {
        switch trackingViewModel.trackingManager.state.status {
        case .active: return .theme(.accent)
        case .paused: return .orange
        case .disabled: return .secondary
        }
    }

    private func handleScrollOffset(_ offset: CGFloat) {
        let old = PullProgress.progress(distance: pull.offset, threshold: Self.pullThreshold)
        let new = PullProgress.progress(distance: offset, threshold: Self.pullThreshold)
        pull.offset = offset
        guard new != old else { return }
        handleProgressChange(old: old, new: new)
    }

    private func handleProgressChange(old: Double, new: Double) {
        if PullProgress.didCrossThreshold(old: old, new: new), pull.hapticArmed {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            pull.hapticArmed = false
        } else if new < 1.0 {
            pull.hapticArmed = true
        }

        pull.peakProgress = max(pull.peakProgress, new)

        if pull.peakProgress >= 1.0,
           new < old,
           new < 1.0 {
            let peakAtRelease = pull.peakProgress
            pull.peakProgress = 0
            if peakAtRelease >= 1.0 {
                Task { await capture.request() }
            }
        }

        if new == 0 {
            pull.peakProgress = 0
        }
    }

    @ViewBuilder
    private var trackingSheet: some View {
        VStack(spacing: 16) {
            Text("Tracking").font(.title2.bold()).padding(.top, 16)
            if trackingViewModel.trackingManager.state.status == .disabled {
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

private struct HomeScrollOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}
