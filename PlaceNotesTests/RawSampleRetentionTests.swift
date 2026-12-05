import XCTest
import SwiftData
@testable import PlaceNotes

@MainActor
final class RawSampleRetentionTests: XCTestCase {

    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeContext() throws -> ModelContext {
        let container = try ModelContainer(
            for: Place.self, Visit.self, JournalEntry.self, CustomCategory.self,
            RawLocationSample.self, PredictionFeedback.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        return ModelContext(container)
    }

    private func insertSamples(daysAgo: [Double], into context: ModelContext) throws {
        for days in daysAgo {
            context.insert(RawLocationSample(
                latitude: 37.78,
                longitude: -122.41,
                timestamp: now.addingTimeInterval(-days * 86_400),
                horizontalAccuracy: 10,
                speed: 0,
                filterStatus: "accepted"
            ))
        }
        try context.save()
    }

    private func remaining(in context: ModelContext) throws -> [Double] {
        try context.fetch(FetchDescriptor<RawLocationSample>(sortBy: [SortDescriptor(\.timestamp)]))
            .map { (now.timeIntervalSince($0.timestamp) / 86_400).rounded() }
    }

    func testPurgeDeletesOnlySamplesOlderThanTheWindow() throws {
        let context = try makeContext()
        try insertSamples(daysAgo: [40, 31, 29, 0], into: context)

        let deleted = try RawSampleRetention.purge(in: context, olderThanDays: 30, now: now)

        XCTAssertEqual(deleted, 2)
        XCTAssertEqual(try remaining(in: context), [29, 0])
    }

    func testPurgeFollowsAShorterWindow() throws {
        let context = try makeContext()
        try insertSamples(daysAgo: [40, 31, 29, 0], into: context)

        XCTAssertEqual(try RawSampleRetention.purge(in: context, olderThanDays: 7, now: now), 3)
        XCTAssertEqual(try remaining(in: context), [0])
    }

    func testPurgeWithNothingStaleDeletesNothing() throws {
        let context = try makeContext()
        try insertSamples(daysAgo: [3, 0], into: context)

        XCTAssertEqual(try RawSampleRetention.purge(in: context, olderThanDays: 30, now: now), 0)
        XCTAssertEqual(try remaining(in: context), [3, 0])
    }

    func testASweepIsDueOnceADay() {
        XCTAssertTrue(RawSampleRetention.isSweepDue(lastSweep: nil, now: now))
        XCTAssertFalse(RawSampleRetention.isSweepDue(lastSweep: now.addingTimeInterval(-23 * 3600), now: now))
        XCTAssertTrue(RawSampleRetention.isSweepDue(lastSweep: now.addingTimeInterval(-25 * 3600), now: now))
        // A clock set back must not hold the sweep off for good.
        XCTAssertTrue(RawSampleRetention.isSweepDue(lastSweep: now.addingTimeInterval(3 * 86_400), now: now))
    }

    private struct PurgeFailure: Error {}

    func testStaleCountSaysHowManyAPeriodWouldDeleteAndDeletesNone() throws {
        let context = try makeContext()
        try insertSamples(daysAgo: [0.5, 3, 10, 40], into: context)

        XCTAssertEqual(try RawSampleRetention.staleCount(in: context, olderThanDays: 30, now: now), 1)
        XCTAssertEqual(try RawSampleRetention.staleCount(in: context, olderThanDays: 1, now: now), 3)
        XCTAssertEqual(try RawSampleRetention.staleCount(in: context, olderThanDays: 365, now: now), 0)
        XCTAssertEqual(try remaining(in: context).count, 4)
    }

    func testASweepThatFailsIsTriedAgainAtTheNextChance() throws {
        var sweep = RawSampleSweep()
        XCTAssertThrowsError(try sweep.runIfDue(now: now) { throw PurgeFailure() })

        XCTAssertEqual(try sweep.runIfDue(now: now.addingTimeInterval(30)) { 3 }, 3)
    }

    func testASweepThatWorkedWaitsADayForTheNext() throws {
        var sweep = RawSampleSweep()
        XCTAssertEqual(try sweep.runIfDue(now: now) { 0 }, 0)

        XCTAssertNil(try sweep.runIfDue(now: now.addingTimeInterval(3600)) { 5 })
        XCTAssertEqual(try sweep.runIfDue(now: now.addingTimeInterval(86_400)) { 2 }, 2)
    }
}
