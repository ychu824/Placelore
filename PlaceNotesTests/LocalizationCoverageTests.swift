import XCTest
@testable import PlaceNotes

/// Reads the sources next to this file. Text that is shown to the user has to
/// be in the string catalogue with a Simplified Chinese value, or it shows in
/// English in a Chinese interface.
final class LocalizationCoverageTests: XCTestCase {

    private struct Catalogue: Decodable {
        struct Entry: Decodable {
            let localizations: [String: Localization]?
        }
        struct Localization: Decodable {}
        let strings: [String: Entry]
    }

    /// What comes right before a string literal that is shown to the user.
    private static let openers: [String] = [
        #"(?<![A-Za-z_.])(?:Text|Label|Button|Toggle|Picker|Section|TextField|SecureField|NavigationLink|Stepper|ContentUnavailableView|LabeledContent|Menu|DisclosureGroup|ProgressView|Link|ShareLink|DatePicker)\(\s*""#,
        #"\.(?:navigationTitle|alert|confirmationDialog|accessibilityLabel|accessibilityHint|accessibilityValue)\(\s*(?:Text\()?""#,
        #"(?:prompt|message|description):\s*(?:Text\()?""#,
        #"String\(localized:\s*""#,
    ]

    /// Stands for an interpolation in a literal and for a format specifier in
    /// a catalogue key, so the two compare equal.
    private static let placeholder: Character = "\u{1}"

    private var repository: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    }

    private func sourceFiles(in folder: String) throws -> [URL] {
        let root = repository.appendingPathComponent(folder)
        guard FileManager.default.fileExists(atPath: root.path) else {
            throw XCTSkip("the sources are not on this machine")
        }
        let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
        return files.filter { $0.pathExtension == "swift" }
    }

    private func catalogueKeys(_ path: String) throws -> (all: Set<String>, chinese: Set<String>) {
        let data = try Data(contentsOf: repository.appendingPathComponent(path))
        let catalogue = try JSONDecoder().decode(Catalogue.self, from: data)
        let chinese = catalogue.strings.filter { $0.value.localizations?["zh-Hans"] != nil }.keys
        return (Set(catalogue.strings.keys), Set(chinese))
    }

    static func keyForm(ofCatalogueKey key: String) -> String {
        key.replacingOccurrences(
            of: #"%(?:\d+\$)?[-+0#]*\d*(?:\.\d+)?(?:lld|ld|d|@|lf|f)"#,
            with: String(placeholder),
            options: .regularExpression
        )
    }

    /// Reads a Swift string literal whose opening quote has just been passed.
    /// `Delete \"\(name)\" and all \(count) visits"` becomes the key form of
    /// `Delete "%@" and all %lld visits`. An interpolation can hold brackets
    /// and string literals of its own.
    static func keyForm<Characters: Collection<Character>>(ofLiteralBody characters: Characters) -> String? {
        var result = ""
        var index = characters.startIndex
        func advance() { index = characters.index(after: index) }

        func skipLiteral() {
            while index < characters.endIndex {
                let character = characters[index]
                advance()
                if character == "\\" {
                    guard index < characters.endIndex else { return }
                    let escaped = characters[index]
                    advance()
                    if escaped == "(" { skipInterpolation() }
                } else if character == "\"" {
                    return
                }
            }
        }

        func skipInterpolation() {
            var depth = 1
            while index < characters.endIndex, depth > 0 {
                let character = characters[index]
                advance()
                switch character {
                case "(": depth += 1
                case ")": depth -= 1
                case "\"": skipLiteral()
                default: break
                }
            }
        }

        while index < characters.endIndex {
            let character = characters[index]
            advance()
            if character == "\"" {
                // A literal can also carry specifiers of its own, for `String(format:)`.
                return keyForm(ofCatalogueKey: result)
            }
            guard character == "\\" else {
                result.append(character)
                continue
            }
            guard index < characters.endIndex else { return nil }
            let escaped = characters[index]
            advance()
            switch escaped {
            case "(":
                skipInterpolation()
                result.append(placeholder)
            case "n": result.append("\n")
            case "t": result.append("\t")
            default: result.append(escaped)
            }
        }
        return nil
    }

    private func literals(in files: [URL]) throws -> [(key: String, file: String)] {
        let expressions = try Self.openers.map { try NSRegularExpression(pattern: $0) }
        var found: [(String, String)] = []
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            for line in source.split(separator: "\n", omittingEmptySubsequences: false) {
                let line = String(line)
                guard !line.trimmingCharacters(in: .whitespaces).hasPrefix("//") else { continue }
                let range = NSRange(line.startIndex..., in: line)
                for expression in expressions {
                    for match in expression.matches(in: line, range: range) {
                        guard let opener = Range(match.range, in: line),
                              let key = Self.keyForm(ofLiteralBody: line[opener.upperBound...]),
                              key.contains(where: \.isLetter) else { continue }
                        found.append((key, file.lastPathComponent))
                    }
                }
            }
        }
        return found
    }

    private func assertCovered(sources folder: String, catalogue path: String, minimum: Int) throws {
        let found = try literals(in: sourceFiles(in: folder))
        XCTAssertGreaterThan(found.count, minimum, "the scan stopped finding text in \(folder)")
        let chinese = Set(try catalogueKeys(path).chinese.map(Self.keyForm(ofCatalogueKey:)))
        let missing = found.filter { !chinese.contains($0.key) }
        let report = Set(missing.map { "\($0.file): \($0.key)" }).sorted().joined(separator: "\n")
        XCTAssertTrue(missing.isEmpty, "no Simplified Chinese for:\n\(report)")
    }

    func testEveryTextLiteralInTheAppHasAChineseEntry() throws {
        try assertCovered(sources: "PlaceNotes", catalogue: "PlaceNotes/Localizable.xcstrings", minimum: 150)
    }

    func testEveryTextLiteralInTheLiveActivityHasAChineseEntry() throws {
        try assertCovered(sources: "PlaceCaptureWidget", catalogue: "PlaceCaptureWidget/Localizable.xcstrings", minimum: 3)
    }

    func testEveryCatalogueKeyHasAChineseValue() throws {
        for path in ["PlaceNotes/Localizable.xcstrings", "PlaceCaptureWidget/Localizable.xcstrings"] {
            let keys = try catalogueKeys(path)
            let untranslated = keys.all.subtracting(keys.chinese).filter { $0.contains(where: \.isLetter) }
            XCTAssertEqual(untranslated.sorted(), [], path)
        }
    }

    func testALiteralReadsAsItsCatalogueKey() {
        func literal(_ body: String) -> String? { Self.keyForm(ofLiteralBody: body) }
        func key(_ key: String) -> String { Self.keyForm(ofCatalogueKey: key) }

        XCTAssertEqual(
            literal(#"Delete \"\(place.displayName)\" and all \(place.visits.count) recorded visits?", more)"#),
            key(#"Delete "%@" and all %lld recorded visits?"#)
        )
        XCTAssertEqual(
            literal(#"Resumes in \(hours)h \(minutes, specifier: "%02lld")m", bundle: bundle)"#),
            key("Resumes in %lldh %02lldm")
        )
        XCTAssertEqual(
            literal(#"Change from \"\(visit.place?.displayName ?? String(localized: "Unknown Place"))\"?")"#),
            key(#"Change from "%@"?"#)
        )
        XCTAssertEqual(literal(#"\(count) days")"#), key("%lld days"))
        XCTAssertEqual(literal(#"First line.\n\nSet to \(value) min.")"#), key("First line.\n\nSet to %lld min."))
        XCTAssertNotEqual(literal(#"Delete Place")"#), literal(#"Delete Place?")"#))
        XCTAssertNil(literal("never closed"))
    }
}
