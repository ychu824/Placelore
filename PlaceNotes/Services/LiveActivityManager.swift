import Foundation
import SwiftData
import Combine
import ActivityKit
import os

private let logger = Logger(subsystem: "dev.placelore.app", category: "LiveActivityManager")

/// Drives the capture Live Activity that lives in the Dynamic Island / Lock
/// Screen. It mirrors tracking state: a single activity is kept alive while
/// tracking is `.active` and ended otherwise.
///
/// Note: iOS only ever surfaces one app's Live Activity in the Dynamic Island at
/// a time, so while another app (e.g. an airline boarding pass) is occupying the
/// island ours yields to it and is shown on the Lock Screen instead. The in-app
/// capture button on the tab bar remains the always-available fallback.
///
/// All tracking-state callbacks are delivered on the main run loop via the
/// Combine subscription below, so ActivityKit mutations stay on the main thread.
final class LiveActivityManager {

    private var cancellable: AnyCancellable?

    private let defaults: UserDefaults
    private static let shownStayKey = "liveActivityShownStay"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func observe(_ trackingManager: TrackingManager) {
        cancellable = trackingManager.$state
            .map(\.status)
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] status in
                self?.sync(status: status)
            }
        sync(status: trackingManager.state.status)
    }

    /// The stay on show, by its own identifier and kept with the settings:
    /// the island outlives the app, and is followed after a relaunch.
    private var shownStay: UUID? {
        get { defaults.string(forKey: Self.shownStayKey).flatMap(UUID.init(uuidString:)) }
        set { defaults.set(newValue?.uuidString, forKey: Self.shownStayKey) }
    }
    /// What was last sent of it; nil after a relaunch, when the first
    /// follow sends it again.
    private var shownState: CaptureActivityAttributes.ContentState?
    /// The updates in the order they were sent: each waits for the one
    /// before, or a later name could be overwritten by an earlier one.
    private var sending: Task<Void, Never>?

    private func forgetShownStay() {
        shownStay = nil
        shownState = nil
    }

    /// Shows the stay's place in the island without restarting the
    /// activity, as the Now-at card in Journal does: name, emoji, arrival
    /// and earlier visits. Then follows it: see `followShownStay(in:)`.
    @MainActor
    func show(_ visit: Visit) {
        guard let state = Self.state(for: visit) else { return }
        shownStay = visit.id
        shownState = state
        send(state)
    }

    /// The stay on show can be moved to another place, and its place
    /// renamed, after it was shown: the island would keep the old name
    /// until the next stay.
    @MainActor
    func followShownStay(in context: ModelContext) {
        if let state = change(in: context) {
            send(state)
        }
    }

    /// What to send of the stay on show, or nil when that is what was sent
    /// last. A stay that is gone is taken off the island, once.
    @MainActor
    func change(in context: ModelContext) -> CaptureActivityAttributes.ContentState? {
        guard let id = shownStay else { return nil }
        var descriptor = FetchDescriptor<Visit>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        let found: [Visit]
        do {
            found = try context.fetch(descriptor)
        } catch {
            logger.error("Reading the stay on show failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
        guard let visit = found.first, let state = Self.state(for: visit) else {
            forgetShownStay()
            return CaptureActivityAttributes.ContentState(placeName: nil)
        }
        guard state != shownState else { return nil }
        shownState = state
        return state
    }

    static func state(for visit: Visit) -> CaptureActivityAttributes.ContentState? {
        guard visit.isLive, let place = visit.place, place.isLive else { return nil }
        return CaptureActivityAttributes.ContentState(
            placeName: place.displayName,
            placeEmoji: place.emoji,
            arrivalDate: visit.arrivalDate,
            priorVisitCount: place.priorVisitCount
        )
    }

    @MainActor
    private func send(_ state: CaptureActivityAttributes.ContentState) {
        guard let activity = Activity<CaptureActivityAttributes>.activities.first else { return }
        let previous = sending
        sending = Task {
            await previous?.value
            await activity.update(ActivityContent(state: state, staleDate: nil))
        }
    }

    func sync(status: TrackingStatus) {
        // The island ends, and the one that starts again shows no place.
        if status != .active {
            forgetShownStay()
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        switch status {
        case .active:
            startIfNeeded()
        case .paused, .disabled:
            endAll()
        }
    }

    private func startIfNeeded() {
        guard Activity<CaptureActivityAttributes>.activities.isEmpty else { return }
        let attributes = CaptureActivityAttributes(startedAt: Date())
        let state = CaptureActivityAttributes.ContentState(placeName: nil)
        do {
            _ = try Activity.request(
                attributes: attributes,
                content: ActivityContent(state: state, staleDate: nil),
                pushType: nil
            )
            // A new island shows no place: one dismissed while the app was
            // away must not take up the stay the old one showed.
            forgetShownStay()
            logger.info("Capture Live Activity started")
        } catch {
            logger.error("Failed to start Live Activity: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func endAll() {
        let active = Activity<CaptureActivityAttributes>.activities
        guard !active.isEmpty else { return }
        Task {
            for activity in active {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            logger.info("Capture Live Activity ended")
        }
    }
}
