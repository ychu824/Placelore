import XCTest

/// A chevron only says "this row opens something", which the row's own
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
        var spoken: [String] = []
        for url in files where url.pathExtension == "swift" {
            let lines = try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n")
            for (index, line) in lines.enumerated() where line.contains("Image(systemName: \"chevron.right\")") {
                let modifiers = lines[(index + 1)...].prefix { $0.trimmingCharacters(in: .whitespaces).hasPrefix(".") }
                if !modifiers.contains(where: { $0.contains(".accessibilityHidden(true)") }) {
                    spoken.append("\(url.lastPathComponent):\(index + 1)")
                }
            }
        }

        XCTAssertEqual(spoken.sorted(), [])
    }
}
