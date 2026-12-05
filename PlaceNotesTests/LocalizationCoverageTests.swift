import XCTest
@testable import PlaceNotes

/// Reads the sources next to this file. Text that is shown to the user has to
/// be in the string catalogue with a Simplified Chinese value, or it shows in
/// English in a Chinese interface.
///
/// The scan knows text by where it stands: the first argument of a view or
/// modifier that takes text, an argument whose label says it is text, and the
/// body of anything typed `LocalizedStringKey` or `LocalizedStringResource`.
/// It cannot tell an `Int` from a `String` inside an interpolation, so a key
/// with the wrong specifier type gets past it, and so does a plain `String`
/// that is handed to a view through a variable.
final class LocalizationCoverageTests: XCTestCase {

    private struct Catalogue: Decodable {
        struct Entry: Decodable {
            let localizations: [String: Localization]?
        }
        struct Localization: Decodable {}
        let strings: [String: Entry]
    }

    /// Calls whose first argument is text shown to the user.
    private static let callOpeners: [String] = [
        #"(?<![A-Za-z_.])(?:Text|Label|Button|Toggle|Picker|Section|TextField|SecureField|NavigationLink|Stepper|ContentUnavailableView|LabeledContent|Menu|DisclosureGroup|ProgressView|Link|ShareLink|DatePicker)\("#,
        #"\.(?:navigationTitle|alert|confirmationDialog|accessibilityLabel|accessibilityHint|accessibilityValue)\("#,
        #"(?<![A-Za-z_])(?:prompt|message|description|title|displayName|accessibilityLabel|placeholder):"#,
        #"String\(localized:"#,
    ]

    /// Declarations whose body holds text because of their type.
    private static let typedBody = #"(?::|->)\s*LocalizedString(?:Key|Resource)\s*\{"#

    /// Stands for an interpolation in a literal and for a format specifier in
    /// a catalogue key, so the two compare equal.
    private static let placeholder: Character = "\u{1}"

    private var repository: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    }

    private func sourceFiles(in folders: [String]) throws -> [URL] {
        try folders.flatMap { folder -> [URL] in
            let root = repository.appendingPathComponent(folder)
            guard FileManager.default.fileExists(atPath: root.path) else {
                throw XCTSkip("the sources are not on this machine")
            }
            let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
            return files.filter { $0.pathExtension == "swift" }
        }
    }

    private func catalogueKeys(_ path: String) throws -> (all: Set<String>, chinese: Set<String>) {
        let file = repository.appendingPathComponent(path)
        guard FileManager.default.fileExists(atPath: file.path) else {
            throw XCTSkip("the sources are not on this machine")
        }
        let catalogue = try JSONDecoder().decode(Catalogue.self, from: Data(contentsOf: file))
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

    /// Reads a Swift string literal whose opening quote has just been passed,
    /// and says where it ends. `Delete \"\(name)\" and all \(count) visits"`
    /// becomes the key form of `Delete "%@" and all %lld visits`. An
    /// interpolation can hold brackets and string literals of its own.
    static func readLiteral(_ characters: Substring) -> (key: String, end: Substring.Index)? {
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

        func readUnicodeScalar() -> Character? {
            guard index < characters.endIndex, characters[index] == "{" else { return nil }
            advance()
            var digits = ""
            while index < characters.endIndex, characters[index] != "}" {
                digits.append(characters[index])
                advance()
            }
            guard index < characters.endIndex else { return nil }
            advance()
            return UInt32(digits, radix: 16).flatMap(Unicode.Scalar.init).map(Character.init)
        }

        while index < characters.endIndex {
            let character = characters[index]
            advance()
            if character == "\"" {
                // A literal can also carry specifiers of its own, for `String(format:)`.
                return (keyForm(ofCatalogueKey: result), index)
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
            case "r": result.append("\r")
            case "0": result.append("\0")
            case "u":
                guard let scalar = readUnicodeScalar() else { return nil }
                result.append(scalar)
            default: result.append(escaped)
            }
        }
        return nil
    }

    static func keyForm(ofLiteralBody body: String) -> String? {
        readLiteral(Substring(body))?.key
    }

    /// The literals of one argument, read from just after its opening bracket
    /// or label: `"Save"` gives one, `isMerged ? "Split" : "Undo"` gives two.
    /// A labelled argument (`verbatim:`, `action:`) is not text, and neither
    /// is a literal inside a nested call or a closure.
    static func literals(inArgument source: Substring) -> [String] {
        if source.range(of: #"^\s*[A-Za-z_][A-Za-z0-9_]*\s*:"#, options: .regularExpression) != nil {
            return []
        }
        var found: [String] = []
        var depth = 0
        var index = source.startIndex
        while index < source.endIndex {
            let character = source[index]
            index = source.index(after: index)
            switch character {
            case "(", "[", "{":
                depth += 1
            case ")", "]", "}":
                guard depth > 0 else { return found }
                depth -= 1
            case ",":
                if depth == 0 { return found }
            case "\"":
                if source[index...].hasPrefix("\"\"") { return found }
                guard let literal = readLiteral(source[index...]) else { return found }
                if depth == 0 { found.append(literal.key) }
                index = literal.end
            default:
                break
            }
        }
        return found
    }

    /// Every literal up to the brace that closes a body whose opening brace
    /// has just been passed.
    static func literals(inBody source: Substring) -> [String] {
        var found: [String] = []
        var depth = 1
        var index = source.startIndex
        while index < source.endIndex, depth > 0 {
            let character = source[index]
            index = source.index(after: index)
            switch character {
            case "{": depth += 1
            case "}": depth -= 1
            case "\"":
                guard let literal = readLiteral(source[index...]) else { return found }
                found.append(literal.key)
                index = literal.end
            default: break
            }
        }
        return found
    }

    static func textLiterals(in source: String) throws -> [String] {
        let code = source
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces).hasPrefix("//") ? "" : String($0) }
            .joined(separator: "\n")
        let whole = NSRange(code.startIndex..., in: code)
        var found: [String] = []
        for opener in callOpeners {
            for match in try NSRegularExpression(pattern: opener).matches(in: code, range: whole) {
                guard let range = Range(match.range, in: code) else { continue }
                found += literals(inArgument: code[range.upperBound...])
            }
        }
        for match in try NSRegularExpression(pattern: typedBody).matches(in: code, range: whole) {
            guard let range = Range(match.range, in: code) else { continue }
            found += literals(inBody: code[range.upperBound...])
        }
        return found.filter { $0.contains(where: \.isLetter) }
    }

    private func assertCovered(sources folders: [String], catalogue path: String, minimum: Int) throws {
        var found: [(key: String, file: String)] = []
        for file in try sourceFiles(in: folders) {
            let source = try String(contentsOf: file, encoding: .utf8)
            found += try Self.textLiterals(in: source).map { ($0, file.lastPathComponent) }
        }
        XCTAssertGreaterThan(found.count, minimum, "the scan stopped finding text in \(folders)")
        let chinese = Set(try catalogueKeys(path).chinese.map(Self.keyForm(ofCatalogueKey:)))
        let missing = found.filter { !chinese.contains($0.key) }
        let report = Set(missing.map { "\($0.file): \($0.key)" }).sorted().joined(separator: "\n")
        XCTAssertTrue(missing.isEmpty, "no Simplified Chinese for:\n\(report)")
    }

    func testEveryTextLiteralInTheAppHasAChineseEntry() throws {
        try assertCovered(sources: ["PlaceNotes"], catalogue: "PlaceNotes/Localizable.xcstrings", minimum: 200)
    }

    func testEveryTextLiteralInTheLiveActivityHasAChineseEntry() throws {
        // The attributes file is compiled into both targets, and each target
        // looks its strings up in its own catalogue.
        try assertCovered(
            sources: ["PlaceCaptureWidget", "PlaceNotes/LiveActivity"],
            catalogue: "PlaceCaptureWidget/Localizable.xcstrings",
            minimum: 5
        )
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
        XCTAssertEqual(literal(#"Settings \u{2192} Placelore")"#), key("Settings → Placelore"))
        XCTAssertNotEqual(literal(#"Delete Place")"#), literal(#"Delete Place?")"#))
        XCTAssertNil(literal("never closed"))
    }

    func testTheScanSeesTextWhereverItStands() throws {
        func found(_ source: String) throws -> [String] { try Self.textLiterals(in: source).sorted() }

        XCTAssertEqual(try found(#"Text("Save")"#), ["Save"])
        XCTAssertEqual(try found("ContentUnavailableView(\n    \"No Places Yet\",\n    systemImage: \"map\"\n)"), ["No Places Yet"])
        XCTAssertEqual(try found(#"Button(isMerged ? "Split" : "Undo") { undo() }"#), ["Split", "Undo"])
        XCTAssertEqual(try found(#".navigationTitle(entry == nil ? "New Entry" : "Edit Entry")"#), ["Edit Entry", "New Entry"])
        XCTAssertEqual(try found(#"PlacesFilterChoice(title: "City", systemImage: "map", selection: $city)"#), ["City"])
        XCTAssertEqual(try found(#"String(localized: "Saving photo…", bundle: bundle)"#), ["Saving photo…"])
        XCTAssertEqual(
            try found("var title: LocalizedStringResource {\n    switch self {\n    case .list: return \"List\"\n    case .map: \"Map\"\n    }\n}"),
            ["List", "Map"]
        )
    }

    func testTheScanLeavesOutWhatIsNotText() throws {
        func found(_ source: String) throws -> [String] { try Self.textLiterals(in: source) }

        XCTAssertEqual(try found(#"Text(verbatim: "Placelore")"#), [])
        XCTAssertEqual(try found(#"Button(action: { log("tapped") }) { icon }"#), [])
        XCTAssertEqual(try found(#"Text(DateText.format(date, "yMMMd"))"#), [])
        XCTAssertEqual(try found(#"Image(systemName: "gearshape")"#), [])
        XCTAssertEqual(try found(#"// Text("Old copy")"#), [])
        XCTAssertEqual(try found(#"Text("\(count)")"#), [])
    }
}
