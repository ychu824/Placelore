import XCTest
import Combine
@testable import PlaceNotes

@MainActor
final class DayChangesTests: XCTestCase {

    /// SwiftUI cannot tell a publisher made again at each drawing from the
    /// last one, and subscribes again: a new day heard just before is lost
    /// on its way to the main thread, and the screen keeps yesterday.
    func testTheNewDayIsOnePublisherForTheAppsLife() {
        let first = box(of: DayChanges.publisher)
        let second = box(of: DayChanges.publisher)
        XCTAssertNotNil(first)
        XCTAssertTrue(first === second)
    }

    /// The system posts the new day on a thread of its own; the screens
    /// that hear it change what they draw.
    func testANewDayPostedOffTheMainThreadIsHeardOnIt() async throws {
        let heard = expectation(description: "the new day is heard")
        heard.assertForOverFulfill = false
        var onMain = true
        let listening = DayChanges.publisher.sink {
            onMain = onMain && Thread.isMainThread
            heard.fulfill()
        }

        await Task.detached {
            XCTAssertFalse(Thread.isMainThread)
            NotificationCenter.default.post(name: .NSCalendarDayChanged, object: nil)
        }.value

        await fulfillment(of: [heard], timeout: 2)
        listening.cancel()
        XCTAssertTrue(onMain)
    }

    /// A publisher made inside `.onReceive` that hops to the main thread is
    /// the same trap, wherever it is written.
    func testNoScreenMakesAHoppingPublisherAtEachDrawing() throws {
        let sources = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("PlaceNotes")
        guard FileManager.default.fileExists(atPath: sources.path) else {
            throw XCTSkip("the sources are not on this machine")
        }
        let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
        var listeners = 0
        var madeEachTime: [String] = []
        for url in files where url.pathExtension == "swift" {
            let lines = try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n")
            for (index, line) in lines.enumerated() where line.contains(".onReceive(") {
                listeners += 1
                if line.contains(".receive(on:") {
                    madeEachTime.append("\(url.lastPathComponent):\(index + 1)")
                }
            }
        }

        XCTAssertGreaterThan(listeners, 0, "the scan found no listener at all, so it checked nothing")
        XCTAssertEqual(madeEachTime.sorted(), [])
    }

    private func box(of publisher: AnyPublisher<Void, Never>) -> AnyObject? {
        Mirror(reflecting: publisher).children.first { $0.label == "box" }.map { $0.value as AnyObject }
    }
}
