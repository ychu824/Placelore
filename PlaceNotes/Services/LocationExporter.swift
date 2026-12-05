import Foundation
import SwiftData

/// Builds the raw-location CSV export for offline ST-DBSCAN analysis.
/// Columns match the dimension table in the project docs.
enum LocationExporter {
    static let csvHeader = "id,latitude,longitude,timestamp,horizontalAccuracy,speed,altitude,verticalAccuracy,course,filterStatus,motionActivity"

    private static let iso8601: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static func csvRow(for sample: RawLocationSample) -> String {
        let row: [String] = [
            sample.id.uuidString,
            "\(sample.latitude)",
            "\(sample.longitude)",
            iso8601.string(from: sample.timestamp),
            "\(sample.horizontalAccuracy)",
            "\(sample.speed)",
            sample.altitude.map { "\($0)" } ?? "",
            sample.verticalAccuracy.map { "\($0)" } ?? "",
            sample.course.map { "\($0)" } ?? "",
            sample.filterStatus,
            sample.motionActivity ?? ""
        ]
        return row.joined(separator: ",")
    }

    /// Fetches samples in batches so a month of high-frequency fixes is never
    /// materialized in one array, yielding between batches to keep the main
    /// actor responsive while the export builds. A batch that cannot be read
    /// fails the export: a file cut short would pass for a complete one.
    @MainActor
    static func exportCSV(from context: ModelContext, batchSize: Int = 5000) async throws -> Data {
        try await exportCSV(batchSize: batchSize) { try context.fetch($0) }
    }

    @MainActor
    static func exportCSV(
        batchSize: Int = 5000,
        fetch: (FetchDescriptor<RawLocationSample>) throws -> [RawLocationSample]
    ) async throws -> Data {
        var csv = Data(csvHeader.utf8)
        // Each batch starts at the last timestamp written, not at an offset:
        // a retention sweep between two batches deletes the oldest rows, and
        // an offset would then skip as many of the rows that follow.
        var lastTimestamp: Date?
        var writtenAtLastTimestamp = Set<UUID>()
        while true {
            var descriptor = FetchDescriptor<RawLocationSample>(sortBy: [SortDescriptor(\.timestamp)])
            if let lastTimestamp {
                descriptor.predicate = #Predicate { $0.timestamp >= lastTimestamp }
            }
            let limit = batchSize + writtenAtLastTimestamp.count
            descriptor.fetchLimit = limit
            let fetched = try fetch(descriptor)
            let batch = fetched.filter { !writtenAtLastTimestamp.contains($0.id) }
            for sample in batch {
                csv.append(0x0A)
                csv.append(contentsOf: csvRow(for: sample).utf8)
            }
            if let newest = batch.last?.timestamp {
                if newest != lastTimestamp {
                    writtenAtLastTimestamp.removeAll()
                }
                writtenAtLastTimestamp.formUnion(batch.filter { $0.timestamp == newest }.map(\.id))
                lastTimestamp = newest
            }
            if fetched.count < limit { break }
            await Task.yield()
        }
        return csv
    }
}
