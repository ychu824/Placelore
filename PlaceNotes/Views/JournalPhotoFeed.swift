import SwiftUI
import SwiftData
import UIKit

struct JournalPhotoFeed: View {
    @EnvironmentObject var capture: CaptureRequester
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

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

    @State private var selectedPhotoItem: PhotoFeedItem?
    @State private var pendingPlaceID: PersistentIdentifier?
    /// What counts as new is measured from here. The feed is kept alive
    /// behind the timeline, so the moment is taken again on each return.
    @State private var now = Date()

    private static let pullThreshold: CGFloat = 120
    private static let scrollSpaceName = "journal-photo-scroll"

    var body: some View {
        let items = PhotoFeedItems.flatten(allEntries)
        ScrollView {
            GeometryReader { proxy in
                Color.clear.preference(
                    key: PhotoFeedScrollOffsetKey.self,
                    value: proxy.frame(in: .named(Self.scrollSpaceName)).minY
                )
            }
            .frame(height: 0)

            JournalStatusLine()
                .padding(.horizontal)

            if items.isEmpty {
                PhotoFeedEmptyState().frame(minHeight: 360)
            } else {
                PhotoFeedGrid(items: items, now: now) { item in
                    selectedPhotoItem = item
                }
                .padding(.horizontal, 4)
            }
        }
        .coordinateSpace(name: Self.scrollSpaceName)
        .onPreferenceChange(PhotoFeedScrollOffsetKey.self) { newOffset in
            handleScrollOffset(max(0, newOffset))
        }
        .onReturnToScreen {
            now = Date()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                now = Date()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in
            now = Date()
        }
        .fullScreenCover(item: $selectedPhotoItem) { item in
            PhotoFeedViewer(item: item, pendingPlaceID: $pendingPlaceID)
        }
        .navigationDestination(item: $pendingPlaceID) { placeID in
            if let place = modelContext.liveModel(Place.self, for: placeID) {
                PlaceDetailView(place: place)
            } else {
                ContentUnavailableView("Place unavailable", systemImage: "mappin.slash")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.theme(.background))
            }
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
}

private struct PhotoFeedScrollOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}
