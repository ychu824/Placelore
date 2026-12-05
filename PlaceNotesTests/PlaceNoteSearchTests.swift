import XCTest
import SwiftData
@testable import PlaceNotes

@MainActor
final class PlaceNoteSearchTests: XCTestCase {

    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    private let now = Date(timeIntervalSince1970: 1_780_000_000)

    override func setUp() {
        super.setUp()
        container = try! ModelContainer(
            for: Place.self, Visit.self, JournalEntry.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    override func tearDown() {
        container = nil
        super.tearDown()
    }

    private func makePlace(_ name: String, category: String? = nil) -> Place {
        let place = Place(name: name, latitude: 37.77, longitude: -122.42, category: category)
        context.insert(place)
        let arrival = now.addingTimeInterval(-86_400)
        place.visits.append(Visit(arrivalDate: arrival, departureDate: arrival.addingTimeInterval(3600), place: place))
        return place
    }

    @discardableResult
    private func write(_ body: String, title: String = "", at place: Place?, daysAgo: Double = 1) -> JournalEntry {
        let entry = JournalEntry(title: title, body: body, date: now.addingTimeInterval(-daysAgo * 86_400))
        context.insert(entry)
        entry.place = place
        return entry
    }

    private func snippet(in notes: [String], query: String) -> NoteSnippet? {
        guard let words = SearchWords(query) else { return nil }
        return PlaceNotes.quote(in: notes.compactMap(PlaceNotes.Note.init), holding: words)
    }

    private func notes(_ entries: [JournalEntry], at place: Place) -> [String] {
        PlaceNotes(entries)[place.persistentModelID].map(\.text)
    }

    private func shown(_ places: [Place], _ entries: [JournalEntry], query: String, filters: PlaceFilters = PlaceFilters()) -> [PlaceListItem] {
        let items = PlaceCatalog.items(from: places, minStayMinutes: 10, now: now)
        return PlaceCatalog.shown(items, notes: PlaceNotes(entries), query: query, filters: filters, sort: .hottest)
    }

    // MARK: - Which places a search finds

    func testAPlaceIsFoundByWhatWasWrittenThere() {
        let home = makePlace("Home")
        let office = makePlace("Office")
        let entry = write("Baked sourdough with Ana", at: home)

        let found = shown([home, office], [entry], query: "sourdough")

        XCTAssertEqual(found.map(\.place.name), ["Home"])
        XCTAssertEqual(found.first?.quote, NoteSnippet(before: "Baked ", match: "sourdough", after: " with Ana"))
    }

    /// The row says why it is there by its name: quoting a note under it
    /// would say it twice, on every row of a search for two letters.
    func testAPlaceFoundByItsNameQuotesNoNote() {
        let bakery = makePlace("Tartine Bakery")
        let entry = write("The bakery was closed", at: bakery)

        let found = shown([bakery], [entry], query: "bakery")

        XCTAssertEqual(found.map(\.place.name), ["Tartine Bakery"])
        XCTAssertNil(found.first?.quote)
    }

    func testTheTitleOfAnEntryIsSearchedToo() {
        let home = makePlace("Home")
        let entry = write("We stayed up late.", title: "Birthday dinner", at: home)

        XCTAssertEqual(shown([home], [entry], query: "birthday").first?.quote?.text, "Birthday dinner")
        XCTAssertEqual(shown([home], [entry], query: "stayed up").first?.quote?.text, "We stayed up late.")
    }

    func testTheNewestEntryThatHoldsTheWordsIsQuoted() {
        let home = makePlace("Home")
        let entries = [
            write("Pizza night, the old oven", at: home, daysAgo: 30),
            write("Pizza again, the new oven", at: home, daysAgo: 2),
            write("Nothing about food", at: home, daysAgo: 1),
        ]

        XCTAssertEqual(shown([home], entries, query: "pizza").first?.quote?.text, "Pizza again, the new oven")
    }

    func testANoteOfOnePlaceDoesNotFindAnother() {
        let home = makePlace("Home")
        let office = makePlace("Office")
        let entries = [write("Sourdough", at: home), write("Standup", at: office)]

        XCTAssertEqual(shown([home, office], entries, query: "standup").map(\.place.name), ["Office"])
    }

    func testTheFiltersStillNarrowWhatANoteFinds() {
        let park = makePlace("Dolores", category: "Park")
        let cafe = makePlace("Sightglass", category: "Cafe")
        let entries = [write("Picnic with sourdough", at: park), write("Sourdough toast", at: cafe)]

        let found = shown([park, cafe], entries, query: "sourdough", filters: PlaceFilters(category: "Cafe"))

        XCTAssertEqual(found.map(\.place.name), ["Sightglass"])
    }

    func testAPlaceIsFoundByItsNameHoweverItsApostropheIsTyped() {
        let grocer = makePlace("Trader Joe’s")
        let diner = makePlace("Mel's Diner")

        XCTAssertEqual(shown([grocer, diner], [], query: "joe's").map(\.place.name), ["Trader Joe’s"])
        XCTAssertEqual(shown([grocer, diner], [], query: "mel’s").map(\.place.name), ["Mel's Diner"])
    }

    /// A row that comes out of one search can go into the next.
    func testAQuoteLeftOnARowIsDroppedWhenItsPlaceIsFoundByName() throws {
        let home = makePlace("Home")
        let notes = PlaceNotes([write("Baked sourdough", at: home)])
        let items = PlaceCatalog.items(from: [home], minStayMinutes: 10, now: now)
        let quoted = PlaceCatalog.shown(items, notes: notes, query: "sourdough", filters: PlaceFilters(), sort: .hottest)
        XCTAssertNotNil(quoted.first?.quote)

        let named = PlaceCatalog.shown(quoted, notes: notes, query: "home", filters: PlaceFilters(), sort: .hottest)

        XCTAssertEqual(named.count, 1)
        XCTAssertNil(named.first?.quote)
    }

    func testABlankSearchQuotesNoNote() {
        let home = makePlace("Home")
        let entry = write("Baked sourdough", at: home)

        let found = shown([home], [entry], query: "  ")

        XCTAssertEqual(found.map(\.place.name), ["Home"])
        XCTAssertNil(found.first?.quote)
    }

    // MARK: - Which notes are read

    func testTheNotesOfAPlaceRunNewestFirstTitleBeforeText() {
        let home = makePlace("Home")
        let entries = [
            write("older text", title: "Older title", at: home, daysAgo: 9),
            write("newer text", at: home, daysAgo: 1),
        ]

        XCTAssertEqual(notes(entries, at: home), ["newer text", "Older title", "older text"])
    }

    func testEntriesOfOneMomentKeepOneOrder() {
        let home = makePlace("Home")
        let first = write("One", at: home, daysAgo: 3)
        let second = write("Two", at: home, daysAgo: 3)

        XCTAssertEqual(notes([first, second], at: home), notes([second, first], at: home))
        XCTAssertEqual(notes([first, second], at: home).sorted(), ["One", "Two"])
    }

    /// A photo is an entry too, with nothing written.
    func testAnEntryWithoutWordsIsNotRead() {
        let home = makePlace("Home")
        let photo = JournalEntry(title: " ", body: "\n", photoAssetIdentifiers: ["a.jpg"])
        context.insert(photo)
        photo.place = home

        XCTAssertEqual(notes([photo], at: home), [])
    }

    /// The place a search opens lists the entries filed at it, and no others.
    func testAnEntryOfNoPlaceIsNotReadAtThePlaceOfItsStay() {
        let office = makePlace("Office")
        let entry = write("Sourdough", at: nil)
        entry.visit = office.visits.first

        XCTAssertEqual(notes([entry], at: office), [])
    }

    func testAnEntryOfAPlaceBeingDeletedIsNotRead() throws {
        let home = makePlace("Home")
        let entry = write("Sourdough", at: home)
        try context.save()

        context.delete(home)

        XCTAssertEqual(notes([entry], at: home), [])
    }

    /// The list can be drawn between a delete and the query's update.
    func testAnEntryBeingDeletedIsNotRead() throws {
        let home = makePlace("Home")
        let kept = write("Kept note", at: home, daysAgo: 2)
        let going = write("Going note", at: home, daysAgo: 1)
        try context.save()

        context.delete(going)
        XCTAssertEqual(notes([kept, going], at: home), ["Kept note"])

        try context.save()
        XCTAssertEqual(notes([kept, going], at: home), ["Kept note"])
    }

    // MARK: - What is quoted

    func testTheWordsFoundAreQuotedAsTheyWereWritten() {
        let found = snippet(in: ["Crème Brûlée at the café"], query: "creme brulee")

        XCTAssertEqual(found, NoteSnippet(before: "", match: "Crème Brûlée", after: " at the café"))
    }

    func testANoteInChineseIsFound() {
        let found = snippet(in: ["今天和朋友吃了火锅，很开心"], query: "火锅")

        XCTAssertEqual(found, NoteSnippet(before: "今天和朋友吃了", match: "火锅", after: "，很开心"))
    }

    /// What a Chinese or Japanese keyboard types in full-width mode.
    func testFullWidthLettersFindANote() {
        XCTAssertEqual(snippet(in: ["Sourdough day"], query: "ｓｏｕｒ")?.match, "Sour")
    }

    func testLineBreaksInANoteAreQuotedAsSpaces() {
        let found = snippet(in: ["First line\nthen pizza\n\n  and a walk"], query: "pizza")

        XCTAssertEqual(found?.text, "First line then pizza and a walk")
    }

    private let longNote = "We got up early and walked all the way across the park to the sourdough stand, where the queue went around the corner and half way down the next street."

    /// A few words lead up to the words found: a row has two lines, and
    /// the words have to be on them.
    func testALongNoteIsCutAroundTheWordsFound() throws {
        let found = try XCTUnwrap(snippet(in: [longNote], query: "sourdough"))

        XCTAssertEqual(found.before, "the park to the ")
        XCTAssertTrue(found.isCutBefore)
        XCTAssertEqual(found.match, "sourdough")
        XCTAssertEqual(found.after, " stand, where the queue went around the corner and half way down")
        XCTAssertTrue(found.isCutAfter)
    }

    func testACutNoteIsShownWithAnEllipsisWhereItGoesOn() throws {
        let found = try XCTUnwrap(snippet(in: [longNote], query: "sourdough"))

        XCTAssertEqual(found.text, "…the park to the sourdough stand, where the queue went around the corner and half way down…")
        XCTAssertLessThanOrEqual(found.text.count, NoteSnippet.length + 2)
    }

    func testACutDoesNotBeginOrEndInTheMiddleOfAWord() throws {
        let note = "Yesterday we wandered everywhere searching for the bakery that everybody in the whole neighbourhood keeps recommending to us lately and to everybody else."
        let found = try XCTUnwrap(snippet(in: [note], query: "bakery"))

        XCTAssertEqual(found.before, "for the ")
        XCTAssertEqual(found.after, " that everybody in the whole neighbourhood keeps recommending to us lately")
    }

    func testACutThatFallsBetweenTwoWordsKeepsTheWordAfterIt() throws {
        let found = try XCTUnwrap(snippet(in: ["Yesterday we wandered everywhere looking for the bakery."], query: "bakery"))

        XCTAssertEqual(found.before, "looking for the ")
        XCTAssertTrue(found.isCutBefore)
        XCTAssertEqual(found.after, ".")
        XCTAssertFalse(found.isCutAfter)
    }

    /// Chinese has no spaces to cut at, and a character of it is as wide
    /// as two letters: half as many fit on the row.
    func testALongNoteWithoutSpacesIsCutByItsWidth() throws {
        let note = String(repeating: "山", count: 50) + "火锅" + String(repeating: "水", count: 80)
        let found = try XCTUnwrap(snippet(in: [note], query: "火锅"))

        XCTAssertEqual(found.before, String(repeating: "山", count: NoteSnippet.lead / 2))
        XCTAssertEqual(found.after, String(repeating: "水", count: (NoteSnippet.length - NoteSnippet.lead - 4) / 2))
        XCTAssertTrue(found.isCutBefore)
        XCTAssertTrue(found.isCutAfter)
    }

    func testTheWordsFoundDeepInAChineseNoteStandNearTheStartOfTheQuote() throws {
        let note = "昨天下午我们一家人沿着河边散步走了很久，最后在这家店吃了火锅，味道很好"
        let found = try XCTUnwrap(snippet(in: [note], query: "火锅"))

        XCTAssertEqual(found.before, "最后在这家店吃了")
        XCTAssertEqual(found.after, "，味道很好")
    }

    func testLettersAndWideCharactersAreMeasuredTogether() throws {
        let note = String(repeating: "山", count: 20) + "abcd" + "火锅"
        let found = try XCTUnwrap(snippet(in: [note], query: "火锅"))

        XCTAssertEqual(found.before, String(repeating: "山", count: 6) + "abcd")
    }

    func testAnEmojiIsNotCutInTwoAndCountsAsWide() throws {
        let note = String(repeating: "👨‍👩‍👧", count: 20) + "pizza"
        let found = try XCTUnwrap(snippet(in: [note], query: "pizza"))

        XCTAssertEqual(found.before, String(repeating: "👨‍👩‍👧", count: 8))
    }

    /// A word of Chinese is not held back for the space after it.
    func testWideCharactersBeforeASpaceAreNotDroppedAsHalfAWord() throws {
        let note = String(repeating: "山", count: 20) + " the pizza"
        let found = try XCTUnwrap(snippet(in: [note], query: "pizza"))

        XCTAssertEqual(found.before, String(repeating: "山", count: 5) + " the ")
    }

    // MARK: - How a quote is shown and read

    func testEveryPlaceTheWordsStandInAQuoteIsMarked() throws {
        let found = try XCTUnwrap(snippet(in: ["Pizza night, pizza again"], query: "pizza"))

        XCTAssertEqual(found.runs, [
            NoteSnippet.Run(text: "Pizza", isFound: true),
            NoteSnippet.Run(text: " night, ", isFound: false),
            NoteSnippet.Run(text: "pizza", isFound: true),
            NoteSnippet.Run(text: " again", isFound: false),
        ])
    }

    func testThePiecesOfAQuoteMakeUpWhatIsShown() throws {
        let found = try XCTUnwrap(snippet(in: [longNote], query: "sourdough"))

        XCTAssertEqual(found.runs.map(\.text).joined(), found.text)
        XCTAssertEqual(found.runs.filter(\.isFound).map(\.text), ["sourdough"])
        XCTAssertEqual(found.runs.first?.text, "…the park to the ")
    }

    /// The ellipses are for the eye.
    func testAQuoteIsReadAloudWithoutItsEllipses() throws {
        let found = try XCTUnwrap(snippet(in: [longNote], query: "sourdough"))

        XCTAssertEqual(found.spoken, "the park to the sourdough stand, where the queue went around the corner and half way down")
    }

    /// The quote shows a line break as a space, and what is shown can be
    /// typed.
    func testWordsAreFoundAcrossWhateverSpaceIsBetweenThem() {
        let cases: [(note: String, query: String, match: String)] = [
            ("pizza\nnight", "pizza night", "pizza night"),
            ("Dinner\u{00A0}with Ana", "dinner with", "Dinner with"),
            ("Dinner\twith Ana", "dinner with", "Dinner with"),
            ("pizza  night", "pizza night", "pizza night"),
            ("pizza night", "pizza  night", "pizza night"),
            ("今天\u{3000}吃火锅", "今天 吃", "今天 吃"),
        ]
        for (note, query, match) in cases {
            XCTAssertEqual(snippet(in: [note], query: query)?.match, match, "\(note.debugDescription) for \(query.debugDescription)")
        }
    }

    /// A keyboard curls the apostrophe in a note, and may not in a search.
    func testAnApostropheIsFoundHoweverItIsTyped() {
        XCTAssertEqual(snippet(in: ["We didn’t stay long"], query: "didn't")?.match, "didn’t")
        XCTAssertEqual(snippet(in: ["We didn't stay long"], query: "didn’t")?.match, "didn't")
        XCTAssertEqual(snippet(in: ["The “best” ramen in town"], query: "\"best\"")?.match, "“best”")
    }

    func testEveryWhitespaceThereIsReadsAsOneSpace() {
        let whitespace = (0...0x3000).compactMap(Unicode.Scalar.init).filter(\.properties.isWhitespace)
        XCTAssertEqual(whitespace.count, 25)
        for scalar in whitespace {
            let space = String(Character(scalar))
            XCTAssertEqual(
                SearchText.collapsingWhitespace("\(space)a\(space)\(space)b\(space)"),
                "a b",
                "U+" + String(scalar.value, radix: 16)
            )
        }
    }

    /// Each of these begins, in its bytes, as a whitespace does.
    func testWhatIsNotWhitespaceIsKeptAsItIs() {
        let kept = [
            "a\u{0084}b", "a\u{0086}b", "a\u{00A1}b", "a\u{1681}b", "a\u{200B}b", "a\u{2027}b",
            "a\u{202A}b", "a\u{2030}b", "a\u{2060}b", "a\u{3001}b", "今天。", "…", "é", "🍞",
        ]
        for text in kept {
            XCTAssertEqual(SearchText.collapsingWhitespace(text), text, text.debugDescription)
        }
    }

    func testOnlyCurlyQuoteMarksAreStraightened() {
        XCTAssertEqual(SearchText.straightened("‘a’ “b”"), "'a' \"b\"")
        for text in ["…", "—", "\u{201A}", "\u{201B}", "\u{201E}", "\u{2039}", "今天。", "a\u{2010}b", "plain"] {
            XCTAssertEqual(SearchText.straightened(text), text, text.debugDescription)
        }
    }

    /// A place in the straightened text is taken for the same place in
    /// the text as written.
    func testAStraightenedTextKeepsItsLength() {
        for text in ["We didn’t stay", "“今天”吃‘火锅’", "🍞 ‘bread’ 🍞", "’"] {
            XCTAssertEqual(SearchText.straightened(text).utf16.count, text.utf16.count, text)
        }
    }

    /// A file name on a Mac spells a Korean syllable in its parts.
    func testAHangulSyllableWrittenInItsPartsIsFound() {
        let inParts = "\u{1112}\u{1161}\u{11AB}\u{1100}\u{1173}\u{11AF}"
        XCTAssertEqual(snippet(in: ["\(inParts) 식당"], query: "한글")?.match, inParts)
        XCTAssertEqual(snippet(in: ["한글 식당"], query: inParts)?.match, "한글")
    }

    func testAnAccentWrittenAsALetterAndAMarkIsFound() {
        XCTAssertEqual(snippet(in: ["Cafe\u{0301} au lait"], query: "café")?.match, "Cafe\u{0301}")
        XCTAssertEqual(snippet(in: ["Café au lait"], query: "cafe\u{0301} au")?.match, "Café au")
        XCTAssertEqual(snippet(in: ["Café au lait"], query: "cafe")?.match, "Café")
    }

    func testSpacesAroundTheSearchAreNotSearchedFor() {
        XCTAssertEqual(snippet(in: ["Sourdough day"], query: "  sourdough \n")?.match, "Sourdough")
    }

    func testAMatchAtTheStartOrTheEndOfANoteIsNotShownAsCut() throws {
        let atTheStart = try XCTUnwrap(snippet(in: ["Sourdough day"], query: "sourdough"))
        XCTAssertEqual(atTheStart.before, "")
        XCTAssertFalse(atTheStart.isCutBefore)

        let atTheEnd = try XCTUnwrap(snippet(in: ["Day of sourdough"], query: "sourdough"))
        XCTAssertEqual(atTheEnd.after, "")
        XCTAssertFalse(atTheEnd.isCutAfter)
        XCTAssertEqual(atTheEnd.text, "Day of sourdough")
    }

    /// The words found are never cut: the lead gives way to them.
    func testASearchAsLongAsAQuoteLeavesNoRoomAroundIt() throws {
        let phrase = String(longNote.dropFirst(20).prefix(95))
        let found = try XCTUnwrap(snippet(in: [longNote], query: phrase))

        XCTAssertEqual(found.match, phrase)
        XCTAssertEqual(found.before, "")
        XCTAssertTrue(found.isCutBefore)
        XCTAssertEqual(found.after, "")
        XCTAssertTrue(found.isCutAfter)
    }

    func testAShortNoteIsQuotedWhole() {
        XCTAssertEqual(snippet(in: ["  Sourdough day  "], query: "day")?.text, "Sourdough day")
    }

    func testNoNoteIsQuotedWhenNoneHoldsTheWords() {
        XCTAssertNil(snippet(in: ["Sourdough", "Pizza"], query: "ramen"))
        XCTAssertNil(snippet(in: [], query: "ramen"))
        XCTAssertNil(snippet(in: ["Sourdough"], query: " "))
    }
}
