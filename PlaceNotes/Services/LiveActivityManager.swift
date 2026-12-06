import Foundation
import SwiftData
import CoreLocation
import Combine
import ActivityKit
import os

private let logger = Logger(subsystem: "dev.placelore.app", category: "LiveActivityManager")

/// Drives the capture Live Activity that lives in the Dynamic Island / Lock
/// Screen. A single activity is kept alive while tracking is `.active` and
/// ended otherwise, and it shows the stay the Now-at card in Journal shows,
/// read again at each save of the store. A change of where the user is
/// reaches it at the next save: raw samples are saved every ten fixes.
///
/// Note: iOS only ever surfaces one app's Live Activity in the Dynamic Island at
/// a time, so while another app (e.g. an airline boarding pass) is occupying the
/// island ours yields to it and is shown on the Lock Screen instead. The in-app
/// capture button on the tab bar remains the always-available fallback.
@MainActor
final class LiveActivityManager {
    typealias State = CaptureActivityAttributes.ContentState

    private var cancellable: AnyCancellable?

    /// What the island should show now.
    private let currentState: () -> State

    init(currentState: @escaping () -> State) {
        self.currentState = currentState
    }

    /// The manager the app runs: the island reads the stay from this store
    /// and where the user is from `location`, again at each of the `saves`.
    static func following(
        _ context: ModelContext,
        location: @escaping () -> CLLocation?,
        saves: AnyPublisher<Void, Never> = StoreSaves.publisher,
        now: @escaping () -> Date = Date.init
    ) -> LiveActivityManager {
        let manager = LiveActivityManager {
            currentState(in: context, userLocation: location(), now: now())
        }
        manager.followSaves(saves)
        return manager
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

    /// What was last sent; nil when nothing is known to be on show.
    private var shownState: State?
    /// The updates in the order they were sent: each waits for the one
    /// before, or a later name could be overwritten by an earlier one.
    private var sending: Task<Void, Never>?

    /// The stay the Now-at card in Journal shows, read from the store: a
    /// stay moved to another place, a renamed place, a stay that ended or is
    /// gone are all seen as they are now.
    static func currentState(in context: ModelContext, userLocation: CLLocation?, now: Date) -> State {
        let open = FetchDescriptor<Visit>(predicate: #Predicate { $0.departureDate == nil })
        let openVisits: [Visit]
        do {
            openVisits = try context.fetch(open)
        } catch {
            logger.error("Reading the open stays failed: \(error.localizedDescription, privacy: .public)")
            openVisits = []
        }
        guard let stay = CurrentlyAtFormatter.currentStay(among: openVisits, userLocation: userLocation, now: now),
              let place = stay.place
        else { return State(placeName: nil) }
        return State(
            placeName: place.displayName,
            placeEmoji: place.emoji,
            arrivalDate: stay.arrivalDate,
            priorVisitCount: place.priorVisitCount
        )
    }

    /// What a new island starts with: it is on show from then on.
    func startingState() -> State {
        let state = currentState()
        shownState = state
        return state
    }

    private var savesSubscription: AnyCancellable?

    /// Follows the store from here, not from a screen: after iOS launches
    /// the app in the background no screen is there to pass the saves on,
    /// and the island kept a place the user had left.
    func followSaves(_ saves: AnyPublisher<Void, Never>) {
        savesSubscription = saves.sink { [weak self] in
            self?.follow()
        }
    }

    /// Sends what changed on the island since it was last sent.
    func follow() {
        if let state = change() {
            send(state)
        }
    }

    /// What to send, or nil when that is what is on show.
    func change() -> State? {
        let state = currentState()
        guard state != shownState else { return nil }
        shownState = state
        return state
    }

    func sync(status: TrackingStatus) {
        if status != .active {
            shownState = nil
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
        guard Activity<CaptureActivityAttributes>.activities.isEmpty else {
            // Already running: one that outlived the app shows what it
            // showed then; this one, when tracking reports its state again,
            // is only brought up to date.
            follow()
            return
        }
        let attributes = CaptureActivityAttributes(startedAt: Date())
        let state = startingState()
        do {
            _ = try Activity.request(
                attributes: attributes,
                content: ActivityContent(state: state, staleDate: nil),
                pushType: nil
            )
            logger.info("Capture Live Activity started")
        } catch {
            logger.error("Failed to start Live Activity: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func send(_ state: State) {
        guard let activity = Activity<CaptureActivityAttributes>.activities.first else { return }
        let previous = sending
        sending = Task {
            await previous?.value
            await activity.update(ActivityContent(state: state, staleDate: nil))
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
