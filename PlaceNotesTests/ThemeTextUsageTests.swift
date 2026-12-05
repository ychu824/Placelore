import XCTest

/// Text on the system's greys ignores the palette, and the tertiary grey is
/// too faint to read: about 1.7:1 on a light ground.
final class ThemeTextUsageTests: XCTestCase {

    private struct Line {
        let file: String
        let number: Int
        let text: String
    }

    private func viewLines() throws -> [[Line]] {
        let views = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("PlaceNotes/Views")
        guard FileManager.default.fileExists(atPath: views.path) else {
            throw XCTSkip("the sources are not on this machine")
        }
        let files = FileManager.default.enumerator(at: views, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
        return try files.filter { $0.pathExtension == "swift" }.map { url in
            try String(contentsOf: url, encoding: .utf8)
                .components(separatedBy: "\n")
                .enumerated()
                .map { Line(file: url.lastPathComponent, number: $0.offset + 1, text: $0.element.trimmingCharacters(in: .whitespaces)) }
        }
    }

    func testNoViewUsesTheSystemPrimaryOrSecondaryStyle() throws {
        let banned = ["foregroundStyle(.primary", "foregroundColor(.primary", "foregroundStyle(.secondary", "foregroundColor(.secondary"]
        let found = try viewLines().joined().filter { line in banned.contains { line.text.contains($0) } }

        XCTAssertEqual(found.map { "\($0.file):\($0.number)" }, [])
    }

    func testTertiaryIsKeptForGlyphsAndSeparators() throws {
        // A placeholder is as faint as the system's own, in the field above it.
        let placeholders = ["Text(\"Write about your experience…\")"]
        var found: [String] = []
        for file in try viewLines() {
            for (index, line) in file.enumerated() where line.text.contains("foregroundStyle(.tertiary)") {
                let owner = file[..<index].last { $0.text.hasPrefix("Text(") || $0.text.hasPrefix("Image(") || $0.text.hasPrefix("Label(") }
                let text = owner?.text ?? ""
                if text.hasPrefix("Image(") || text == "Text(\"·\")" || placeholders.contains(text) {
                    continue
                }
                found.append("\(line.file):\(line.number) \(text)")
            }
        }

        XCTAssertEqual(found, [])
    }
}
