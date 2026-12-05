import XCTest
import SwiftData
@testable import PlaceNotes

@MainActor
final class LocationExporterTests: XCTestCase {

    private struct ReadFailure: Error {}

    private func makeContext(samples: Int) throws -> ModelContext {
        let container = try ModelContainer(
            for: Place.self, Visit.self, JournalEntry.self, CustomCategory.self,
            RawLocationSample.self, PredictionFeedback.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container)
        for index in 0..<samples {
            context.insert(RawLocationSample(
                latitude: 37.0 + Double(index),
                longitude: -122,
                timestamp: Date(timeIntervalSince1970: 1_800_000_000 + Double(index)),
                horizontalAccuracy: 10,
                speed: 0,
                filterStatus: "accepted"
            ))
        }
        try context.save()
        return context
    }

    private func lines(_ data: Data) -> [String] {
        String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
    }

    func testExportReadsEveryBatchInOrder() async throws {
        let context = try makeContext(samples: 5)

        let exported = lines(try await LocationExporter.exportCSV(from: context, batchSize: 2))

        XCTAssertEqual(exported.first, LocationExporter.csvHeader)
        XCTAssertEqual(exported.count, 6)
        XCTAssertEqual(exported.dropFirst().map { $0.split(separator: ",")[1] }, ["37.0", "38.0", "39.0", "40.0", "41.0"])
    }

    func testExportOfAnEmptyStoreIsJustTheHeader() async throws {
        let context = try makeContext(samples: 0)
        let exported = lines(try await LocationExporter.exportCSV(from: context))
        XCTAssertEqual(exported, [LocationExporter.csvHeader])
    }

    func testABatchThatCannotBeReadFailsTheExportInsteadOfCuttingItShort() async throws {
        let context = try makeContext(samples: 5)
        var reads = 0

        do {
            let data = try await LocationExporter.exportCSV(batchSize: 2) { descriptor in
                reads += 1
                if reads == 2 { throw ReadFailure() }
                return try context.fetch(descriptor)
            }
            XCTFail("a failed read produced a file of \(lines(data).count) lines")
        } catch is ReadFailure {
            XCTAssertEqual(reads, 2)
        }
    }

    private func latitudes(_ data: Data) -> [String] {
        lines(data).dropFirst().map { String($0.split(separator: ",")[1]) }
    }

    func testRowsDeletedWhileTheExportRunsDoNotHideLaterRows() async throws {
        let context = try makeContext(samples: 6)
        var reads = 0

        let data = try await LocationExporter.exportCSV(batchSize: 2) { descriptor in
            reads += 1
            if reads == 2 {
                // The retention sweep runs between two batches.
                let oldest = try context.fetch(FetchDescriptor<RawLocationSample>(sortBy: [SortDescriptor(\.timestamp)]))
                oldest.prefix(2).forEach { context.delete($0) }
                try context.save()
            }
            return try context.fetch(descriptor)
        }

        XCTAssertEqual(latitudes(data), ["37.0", "38.0", "39.0", "40.0", "41.0", "42.0"])
    }

    func testSamplesSharingATimestampAreEachExportedOnce() async throws {
        let context = try makeContext(samples: 0)
        let shared = Date(timeIntervalSince1970: 1_800_000_100)
        let timestamps = [shared.addingTimeInterval(-1), shared, shared, shared, shared.addingTimeInterval(1)]
        for (index, timestamp) in timestamps.enumerated() {
            context.insert(RawLocationSample(
                latitude: 50.0 + Double(index),
                longitude: -122,
                timestamp: timestamp,
                horizontalAccuracy: 10,
                speed: 0,
                filterStatus: "accepted"
            ))
        }
        try context.save()

        let exported = latitudes(try await LocationExporter.exportCSV(from: context, batchSize: 2))

        XCTAssertEqual(exported.sorted(), ["50.0", "51.0", "52.0", "53.0", "54.0"])
        XCTAssertEqual(exported.first, "50.0")
        XCTAssertEqual(exported.last, "54.0")
    }
}
