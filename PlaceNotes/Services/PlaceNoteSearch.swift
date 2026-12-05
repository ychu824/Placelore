import Foundation
import SwiftData

/// What a search was typed as, readied once for every text it is held
/// against.
struct SearchWords {
    /// To hold against a text as it was written: spaces as one each, and
    /// quote marks straight.
    let plain: String
    /// To hold against a text that was folded: without case, accents or
    /// width as well.
    let folded: String

    /// Nil for a search without words.
    init?(_ typed: String) {
        let plain = SearchText.straightened(SearchText.collapsingWhitespace(typed))
        guard !plain.isEmpty else { return nil }
        self.plain = plain
        self.folded = SearchText.folded(plain)
    }
}

/// What was written at each place, readied for a search. Folding a text
/// is what a search costs, and it is done here, when the entries change:
/// a keystroke then compares plain text.
struct PlaceNotes {
    struct Note {
        /// As it is quoted: runs of whitespace, line breaks among them, as
        /// one space each.
        let text: String
        /// As it is searched.
        let folded: String

        /// Nil for a text without words.
        init?(_ written: String) {
            let text = SearchText.collapsingWhitespace(written)
            guard !text.isEmpty else { return nil }
            self.text = text
            self.folded = SearchText.folded(SearchText.straightened(text))
        }
    }

    private var notes: [PersistentIdentifier: [Note]] = [:]

    init() {}

    /// The titles and the texts of the entries, by the place they are
    /// filed at, the newest entry first.
    init(_ entries: [JournalEntry]) {
        // The list can be drawn between a delete and the query's update.
        // The date is copied out: the sort reads it many times an entry.
        var dated: [(entry: JournalEntry, date: Date)] = []
        for entry in entries where entry.isLive {
            dated.append((entry, entry.date))
        }
        dated.sort { first, second in
            if first.date != second.date { return first.date > second.date }
            return first.entry.id.uuidString < second.entry.id.uuidString
        }
        for (entry, _) in dated {
            guard let place = entry.place, place.isLive else { continue }
            let written = [entry.title, entry.body].compactMap(Note.init)
            if !written.isEmpty {
                notes[place.persistentModelID, default: []].append(contentsOf: written)
            }
        }
    }

    subscript(place: PersistentIdentifier) -> [Note] {
        notes[place] ?? []
    }

    /// The first of `notes` that holds the words, cut to what stands
    /// around them.
    static func quote(in notes: [Note], holding words: SearchWords) -> NoteSnippet? {
        for note in notes where note.folded.range(of: words.folded, options: .literal) != nil {
            if let quote = NoteSnippet(of: note.text, around: words) {
                return quote
            }
        }
        return nil
    }
}

/// The words of a note that a search found, with what stands around them.
struct NoteSnippet: Equatable {
    struct Run: Equatable {
        let text: String
        let isFound: Bool
    }

    /// How much is quoted before the words found, and in all, in the width
    /// of a letter. The row has two lines for a quote, and the words found
    /// have to stand on them.
    static let lead = 16
    static let length = 90

    let before: String
    let match: String
    let after: String
    /// The note goes on before what is quoted, or after it.
    var isCutBefore = false
    var isCutAfter = false

    var text: String {
        (isCutBefore ? "…" : "") + spoken + (isCutAfter ? "…" : "")
    }

    /// Without the ellipses, which are there for the eye.
    var spoken: String { before + match + after }

    /// What is shown, in pieces: the words found, wherever they stand in
    /// the quote, and what is between them.
    var runs: [Run] {
        var runs = [Run(text: (isCutBefore ? "…" : "") + before, isFound: false), Run(text: match, isFound: true)]
        var rest = Substring(after)
        while let again = rest.range(of: match, options: SearchText.options), !again.isEmpty {
            runs.append(Run(text: String(rest[..<again.lowerBound]), isFound: false))
            runs.append(Run(text: String(rest[again]), isFound: true))
            rest = rest[again.upperBound...]
        }
        runs.append(Run(text: rest + (isCutAfter ? "…" : ""), isFound: false))
        return runs.filter { !$0.text.isEmpty }
    }
}

extension NoteSnippet {
    /// Nil when `text` does not hold the words.
    init?(of text: String, around words: SearchWords) {
        let plain = SearchText.straightened(text)
        guard let found = plain.range(of: words.plain, options: SearchText.options) else { return nil }
        // Straightening puts one mark where another was, so a place in
        // one text is the same place in the other.
        let lower = String.Index(utf16Offset: found.lowerBound.utf16Offset(in: plain), in: text)
        let upper = String.Index(utf16Offset: found.upperBound.utf16Offset(in: plain), in: text)
        let match = String(text[lower..<upper])
        // The words found are never cut: the lead gives way to them.
        let room = max(0, Self.length - SearchText.width(of: match))
        let before = SearchText.ending(of: text[..<lower], width: min(Self.lead, room))
        let after = SearchText.beginning(of: text[upper...], width: room - SearchText.width(of: before.text))
        self.init(
            before: before.text,
            match: match,
            after: after.text,
            isCutBefore: before.isCut,
            isCutAfter: after.isCut
        )
    }
}

enum SearchText {
    static let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]

    /// Folded once, a text is compared as it stands: `options` applied at
    /// every comparison cost fifteen times as much over a long journal.
    static func folded(_ text: String) -> String {
        text.folding(options: options, locale: nil).precomposedStringWithCanonicalMapping
    }

    /// Runs of whitespace, line breaks among them, as one space each, and
    /// none at either end. Read by the byte: this goes through every note
    /// there is, and by the character a long journal took ten times as long.
    static func collapsingWhitespace(_ text: String) -> String {
        var text = text
        return text.withUTF8 { bytes in
            var collapsed: [UInt8] = []
            collapsed.reserveCapacity(bytes.count)
            var isAfterSpace = true
            var index = 0
            while index < bytes.count {
                let length = whitespaceLength(in: bytes, at: index)
                if length == 0 {
                    collapsed.append(bytes[index])
                    isAfterSpace = false
                    index += 1
                } else {
                    if !isAfterSpace { collapsed.append(space) }
                    isAfterSpace = true
                    index += length
                }
            }
            if collapsed.last == space {
                collapsed.removeLast()
            }
            return String(decoding: collapsed, as: UTF8.self)
        }
    }

    private static let space: UInt8 = 0x20

    /// How many bytes of whitespace begin at `index`, none for anything
    /// else: the characters Unicode lists as White_Space, in UTF-8.
    private static func whitespaceLength(in bytes: UnsafeBufferPointer<UInt8>, at index: Int) -> Int {
        let first = bytes[index]
        if first == space || (0x09...0x0D).contains(first) { return 1 }
        guard first >= 0xC2, index + 1 < bytes.count else { return 0 }
        let second = bytes[index + 1]
        if first == 0xC2 { return second == 0x85 || second == 0xA0 ? 2 : 0 }
        guard index + 2 < bytes.count else { return 0 }
        switch (first, second, bytes[index + 2]) {
        case (0xE1, 0x9A, 0x80), (0xE2, 0x81, 0x9F), (0xE3, 0x80, 0x80):
            return 3
        case (0xE2, 0x80, 0x80...0x8A), (0xE2, 0x80, 0xA8...0xA9), (0xE2, 0x80, 0xAF):
            return 3
        default:
            return 0
        }
    }

    /// A keyboard curls the quote marks of a note, and may not those of a
    /// search. Each is one mark in place of one, which `NoteSnippet`
    /// counts on.
    static func straightened(_ text: String) -> String {
        var copy = text
        let straightened: String? = copy.withUTF8 { bytes in
            // Every curly mark begins with this byte, and most texts have none.
            guard bytes.contains(0xE2) else { return nil }
            var straight: [UInt8] = []
            straight.reserveCapacity(bytes.count)
            var index = 0
            while index < bytes.count {
                if bytes[index] == 0xE2, index + 2 < bytes.count, bytes[index + 1] == 0x80,
                   let mark = straightMark(for: bytes[index + 2]) {
                    straight.append(mark)
                    index += 3
                } else {
                    straight.append(bytes[index])
                    index += 1
                }
            }
            return String(decoding: straight, as: UTF8.self)
        }
        return straightened ?? text
    }

    private static func straightMark(for third: UInt8) -> UInt8? {
        switch third {
        case 0x98, 0x99: return 0x27
        case 0x9C, 0x9D: return 0x22
        default: return nil
        }
    }

    /// A Chinese, Japanese or Korean character, or an emoji, takes the
    /// room of two letters.
    static func width(of character: Character) -> Int {
        guard let scalar = character.unicodeScalars.first?.value else { return 0 }
        return scalar >= 0x2E80 || (0x1100...0x11FF).contains(scalar) ? 2 : 1
    }

    static func width(of text: String) -> Int {
        text.reduce(0) { $0 + width(of: $1) }
    }

    /// Whether a cut at `index` parts two letters of one word. Wide
    /// characters are written without spaces, and have no word to keep whole.
    private static func isInsideAWord(_ text: Substring, at index: String.Index) -> Bool {
        guard index > text.startIndex, index < text.endIndex else { return false }
        return [text[text.index(before: index)], text[index]].allSatisfy { !$0.isWhitespace && width(of: $0) == 1 }
    }

    /// The end of `text` that fits in `width`, from the start of a word
    /// when one starts in its first half. Only that end is read: the text
    /// can be a long one.
    static func ending(of text: Substring, width: Int) -> (text: String, isCut: Bool) {
        var start = text.endIndex
        var used = 0
        while start > text.startIndex {
            let previous = text.index(before: start)
            used += self.width(of: text[previous])
            if used > width { break }
            start = previous
        }
        guard start > text.startIndex else { return (String(text), false) }
        var kept = text[start...]
        if isInsideAWord(text, at: start),
           let space = kept.firstIndex(where: \.isWhitespace),
           kept.distance(from: kept.startIndex, to: space) < kept.count / 2 {
            kept = kept[space...]
        }
        return (String(kept.drop(while: \.isWhitespace)), true)
    }

    /// The start of `text` that fits in `width`, to the end of a word when
    /// one ends in its second half.
    static func beginning(of text: Substring, width: Int) -> (text: String, isCut: Bool) {
        var end = text.startIndex
        var used = 0
        while end < text.endIndex {
            used += self.width(of: text[end])
            if used > width { break }
            end = text.index(after: end)
        }
        guard end < text.endIndex else { return (String(text), false) }
        var kept = text[..<end]
        if isInsideAWord(text, at: end),
           let space = kept.lastIndex(where: \.isWhitespace),
           kept.distance(from: kept.startIndex, to: space) > kept.count / 2 {
            kept = kept[..<space]
        }
        while kept.last?.isWhitespace == true {
            kept.removeLast()
        }
        return (String(kept), true)
    }
}
