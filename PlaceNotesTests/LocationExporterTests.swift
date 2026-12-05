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
}
