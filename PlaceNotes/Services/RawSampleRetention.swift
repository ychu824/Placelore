import Foundation
import SwiftData

/// Raw GPS samples are kept for a set number of days and then deleted.
enum RawSampleRetention {
    static let sweepInterval: TimeInterval = 24 * 3600

    static func cutoff(days: Int, now: Date, calendar: Calendar = .current) -> Date {
        calendar.date(byAdding: .day, value: -days, to: now) ?? now.addingTimeInterval(-Double(days) * 86_400)
    }

    static func isSweepDue(lastSweep: Date?, now: Date) -> Bool {
        guard let lastSweep else { return true }
        // The distance either way: a clock set back must not hold the sweep
        // off until it catches up.
        return abs(now.timeIntervalSince(lastSweep)) >= sweepInterval
    }

    /// How many samples a period would delete, so a shorter one can be
    /// confirmed before anything is gone.
    @MainActor
    static func staleCount(in context: ModelContext, olderThanDays days: Int, now: Date = Date()) throws -> Int {
        let cutoff = cutoff(days: days, now: now)
        return try context.fetchCount(FetchDescriptor<RawLocationSample>(predicate: #Predicate { $0.timestamp < cutoff }))
    }

    /// Deletes in one batch: loading hundreds of thousands of stale rows to
    /// delete them one by one would stall the main actor.
    @MainActor
    @discardableResult
    static func purge(in context: ModelContext, olderThanDays days: Int, now: Date = Date()) throws -> Int {
        let cutoff = cutoff(days: days, now: now)
        let predicate = #Predicate<RawLocationSample> { $0.timestamp < cutoff }
        let staleCount = try context.fetchCount(FetchDescriptor(predicate: predicate))
        guard staleCount > 0 else { return 0 }
        try context.delete(model: RawLocationSample.self, where: predicate)
        try context.save()
        return staleCount
    }
}

/// Remembers the last sweep that worked: one that failed is tried again at
/// the next chance, not a day later.
struct RawSampleSweep {
    private(set) var lastSuccess: Date?

    mutating func runIfDue(now: Date, purge: () throws -> Int) throws -> Int? {
        guard RawSampleRetention.isSweepDue(lastSweep: lastSuccess, now: now) else { return nil }
        let deleted = try purge()
        lastSuccess = now
        return deleted
    }
}
