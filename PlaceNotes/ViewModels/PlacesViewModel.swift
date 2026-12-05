import Foundation
import Observation
import SwiftData
import os

/// What every read of the places reads first, and the next read changes.
@Observable
private final class ReadMark {
    var count = 0
}

@MainActor
final class PlacesViewModel: ObservableObject {
    @Published private(set) var monthlyPlaces: [PlaceRanking] = []
    /// The places the map draws, as they were at the last refresh. Reading
    /// them goes through every place's stays and entries, which is too
    /// much for every move of the camera with hundreds of places.
    @Published private(set) var mapRankings: [PlaceRanking] = []
    /// A place, a stay or an entry that the last refresh read has changed
    /// since.
    @Published private(set) var isOutOfDate = false

    private static let logger = Logger(subsystem: "dev.placelore.app", category: "PlacesViewModel")

    private let settings: AppSettings
    private let readMark = ReadMark()
    private var refreshCount = 0
    private var countsAtRefresh: StoreCounts?
    private var readAt: Date?

    var minStayMinutes: Int { settings.minStayMinutes }

    init(settings: AppSettings = .shared) {
        self.settings = settings
    }

    func refresh(
        places: [Place],
        filters: PlaceFilters = PlaceFilters(),
        range: MapTimeRange = .month,
        in context: ModelContext,
        now: Date = Date()
    ) {
        refreshCount += 1
        let refresh = refreshCount
        let minStayMinutes = settings.minStayMinutes
        // Ends the listening of the read before this one. Nothing else
        // does: left alone it listens on, to every stay it read, until one
        // of them changes.
        readMark.count += 1
        let read = withObservationTracking {
            _ = readMark.count
            let monthly = MapTimeRange.month.start(before: now).map { start in
                ReportGenerator.frequentPlaces(from: places, since: start, minStayMinutes: minStayMinutes)
            } ?? []
            let onMap = MapPlaces.rankings(
                places: places,
                monthly: monthly,
                filters: filters,
                range: range,
                minStayMinutes: minStayMinutes,
                now: now
            )
            return (monthly: monthly, onMap: onMap)
        } onChange: { [weak self] in
            // Called before the change is made, and once.
            Task { @MainActor in
                self?.noteChange(since: refresh)
            }
        }
        monthlyPlaces = read.monthly
        mapRankings = read.onMap
        isOutOfDate = false
        countsAtRefresh = Self.counts(in: context)
        readAt = now
    }

    /// Whether the last refresh has missed something. Not every change is
    /// announced: iOS 17 does not tell a place of a stay or an entry given
    /// to it from the other side, which is how both are recorded (seen on
    /// 17.2). The store's counts show those. And a day later the last 30
    /// days are other days.
    func isBehind(_ context: ModelContext, now: Date = Date()) -> Bool {
        guard !isOutOfDate, let countsAtRefresh, let readAt else { return true }
        guard Calendar.current.isDate(readAt, inSameDayAs: now) else { return true }
        return Self.counts(in: context) != countsAtRefresh
    }

    /// A refresh made in the meantime has read the change already, or was
    /// itself what ended this listening.
    private func noteChange(since refresh: Int) {
        guard refresh == refreshCount else { return }
        isOutOfDate = true
    }

    private struct StoreCounts: Equatable {
        let stays: Int
        let entries: Int
    }

    /// Nil when the store cannot be counted, which leaves the map behind:
    /// it is then read at every move of the camera, as it was before.
    private static func counts(in context: ModelContext) -> StoreCounts? {
        do {
            return StoreCounts(
                stays: try context.fetchCount(FetchDescriptor<Visit>()),
                entries: try context.fetchCount(FetchDescriptor<JournalEntry>())
            )
        } catch {
            logger.error("Counting stays and entries failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}
