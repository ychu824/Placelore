import XCTest

/// A chevron only says "this opens something", which the control's own
/// traits already tell VoiceOver; read out, it is noise after every row.
final class DecorativeGlyphTests: XCTestCase {

    func testChevronsAreHiddenFromVoiceOver() throws {
        let views = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("PlaceNotes/Views")
        guard FileManager.default.fileExists(atPath: views.path) else {
            throw XCTSkip("the sources are not on this machine")
        }
        let files = FileManager.default.enumerator(at: views, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
        var chevrons = 0
        var spoken: [String] = []
        for url in files where url.pathExtension == "swift" {
            let lines = try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n")
            for (index, line) in lines.enumerated() where line.contains("\"chevron.") {
                chevrons += 1
                let modifiers = lines[(index + 1)...].prefix { $0.trimmingCharacters(in: .whitespaces).hasPrefix(".") }
                if !([line] + modifiers).contains(where: { $0.contains(".accessibilityHidden(true)") }) {
                    spoken.append("\(url.lastPathComponent):\(index + 1)")
                }
            }
        }

        XCTAssertGreaterThan(chevrons, 0, "the scan found no chevron at all, so it checked nothing")
        XCTAssertEqual(spoken.sorted(), [])
    }

    func testRowsShareOneChevron() throws {
        let views = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("PlaceNotes/Views")
        guard FileManager.default.fileExists(atPath: views.path) else {
            throw XCTSkip("the sources are not on this machine")
        }
        let files = FileManager.default.enumerator(at: views, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
        let spelledOut = try files
            .filter { $0.pathExtension == "swift" }
            .filter { try String(contentsOf: $0, encoding: .utf8).contains("\"chevron.right\"") }
            .map(\.lastPathComponent)

        XCTAssertEqual(spelledOut, ["DisclosureChevron.swift"])
    }
}
