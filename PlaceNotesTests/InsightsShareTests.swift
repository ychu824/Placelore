import XCTest
import SwiftData
import SwiftUI
import UniformTypeIdentifiers
@testable import PlaceNotes

@MainActor
final class InsightsShareTests: XCTestCase {

    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    /// The device's own: the time of day of a stay is read in it.
    private let calendar = Calendar.current
    private let en = Locale(identifier: "en_US")

    private func content(of report: MonthlyReport, _ language: String = "en") throws -> InsightsShareContent {
        InsightsShare.content(of: report, locale: en, bundle: try bundle(language))
    }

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

    private func bundle(_ language: String) throws -> Bundle {
        let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
        return try XCTUnwrap(Bundle(path: path))
    }

    private func moment(_ day: Int, _ hour: Int) -> Date {
        calendar.date(from: DateComponents(year: 2025, month: 11, day: day, hour: hour))!
    }

    /// The place is inserted before its stays are linked: iOS 17 traps when
    /// two models that are both in no context are linked.
    @discardableResult
    private func place(_ name: String, nickname: String? = nil, stays: [(day: Int, hour: Int, minutes: Int)]) -> Place {
        let place = Place(name: name, latitude: 37.78, longitude: -122.41)
        place.nickname = nickname
        context.insert(place)
        for stay in stays {
            let arrival = moment(stay.day, stay.hour)
            place.visits.append(
                Visit(arrivalDate: arrival, departureDate: arrival.addingTimeInterval(Double(stay.minutes) * 60), place: place)
            )
        }
        return place
    }

    private func report(_ places: [Place]) -> MonthlyReport {
        ReportGenerator.generateMonthlyReport(places: places, minStayMinutes: 10, referenceDate: moment(15, 12))
    }

    /// Three days running at the cafe, two mornings and an evening, and an
    /// afternoon at the office.
    private func novemberReport() -> MonthlyReport {
        report([
            place("Cafe", stays: [(3, 9, 60), (4, 9, 30), (5, 19, 45)]),
            place("Office", stays: [(10, 14, 20)]),
        ])
    }

    // MARK: - Tiles

    func testTheTilesAreThePlacesTheTimeTheNewPlacesAndTheStreak() throws {
        let tiles = InsightsShare.tiles(of: novemberReport(), locale: en, bundle: try bundle("en"))

        XCTAssertEqual(tiles.map(\.value), ["2", "2h 35m", "2", "3 days"])
        XCTAssertEqual(tiles.map(\.label), ["Places visited", "Time tracked", "New places", "Longest streak"])
        XCTAssertEqual(Set(tiles.map(\.symbol)).count, 4)
        XCTAssertFalse(tiles.contains { $0.symbol.isEmpty })
    }

    /// "2h 35m" is read aloud letter by letter, or as meters.
    func testTheTimeIsSpokenInWholeWords() throws {
        let tiles = InsightsShare.tiles(of: novemberReport(), locale: en, bundle: try bundle("en"))

        XCTAssertEqual(tiles.map(\.spokenValue), ["2", "2 hours, 35 minutes", "2", "3 days"])
    }

    func testAStreakOfOneDayIsWrittenAsOneDay() throws {
        let tiles = InsightsShare.tiles(of: report([place("Cafe", stays: [(3, 9, 60)])]), locale: en, bundle: try bundle("en"))

        XCTAssertEqual(tiles.last?.value, "1 day")
    }

    func testTheTilesAreWrittenInChinese() throws {
        let tiles = InsightsShare.tiles(of: novemberReport(), locale: Locale(identifier: "zh_Hans_CN"), bundle: try bundle("zh-Hans"))

        XCTAssertEqual(tiles.map(\.label), ["去过的地点", "记录时长", "新地点", "最长连续"])
        XCTAssertEqual(tiles.last?.value, "3 天")
    }

    // MARK: - The picture's content

    func testThePictureNamesTheMonthAndRanksItsPlaces() throws {
        let report = novemberReport()

        let content = try content(of: report)

        XCTAssertEqual(content.month, report.month)
        XCTAssertFalse(content.month.isEmpty)
        XCTAssertEqual(content.tiles, InsightsShare.tiles(of: report, locale: en, bundle: try bundle("en")))
        XCTAssertEqual(content.topPlaces.map(\.name), ["Cafe", "Office"])
        XCTAssertEqual(content.topPlaces.map(\.detail), ["3 stays · 2h 15m", "1 stay · 20m"])
        XCTAssertEqual(content.topPlaces.first?.share, 1)
        XCTAssertEqual(try XCTUnwrap(content.topPlaces.last?.share), 1.0 / 3, accuracy: 0.001)
    }

    // MARK: - The list of top places

    func testTheListGivesEachPlaceItsStaysItsTimeAndItsShare() throws {
        let rows = InsightsShare.rows(of: novemberReport(), locale: en, bundle: try bundle("en"))

        XCTAssertEqual(rows.map(\.name), ["Cafe", "Office"])
        XCTAssertEqual(rows.map(\.stays), ["3 stays", "1 stay"])
        XCTAssertEqual(rows.map(\.time), ["2h 15m", "20m"])
        XCTAssertEqual(rows.first?.share, 1)
        XCTAssertEqual(try XCTUnwrap(rows.last?.share), 1.0 / 3, accuracy: 0.001)
        XCTAssertEqual(rows.map(\.id), rows.map(\.place.id))
    }

    /// "2h 15m" is read aloud letter by letter, or as meters.
    func testARowOfTheListIsSpokenInWholeWords() throws {
        let rows = InsightsShare.rows(of: novemberReport(), locale: en, bundle: try bundle("en"))

        XCTAssertEqual(rows.map(\.spoken), ["Cafe, 3 stays, 2 hours, 15 minutes", "Office, 1 stay, 20 minutes"])
    }

    func testThePictureCarriesItsHeadings() throws {
        let english = try content(of: novemberReport())
        let chinese = try content(of: novemberReport(), "zh-Hans")

        XCTAssertEqual(english.topPlacesTitle, "Top Places")
        XCTAssertEqual(english.timeOfDayTitle, "Visits by Time of Day")
        XCTAssertEqual(chinese.topPlacesTitle, "最常去的地点")
        XCTAssertEqual(chinese.timeOfDayTitle, "各时段到访")
    }

    func testAPlaceIsNamedAsTheReaderNamedIt() throws {
        let cafe = place("Blue Bottle Coffee", nickname: "Corner cafe", stays: [(3, 9, 60)])

        let content = try content(of: report([cafe]))

        XCTAssertEqual(content.topPlaces.map(\.name), ["Corner cafe"])
    }

    func testThePictureShowsAtMostFivePlaces() throws {
        let places = (1...7).map { place("Place \($0)", stays: Array(repeating: (3, 9, 30), count: $0)) }

        let content = try content(of: report(places))

        XCTAssertEqual(content.topPlaces.map(\.name), ["Place 7", "Place 6", "Place 5", "Place 4", "Place 3"])
    }

    func testThePictureCountsStaysByTimeOfDay() throws {
        let content = try content(of: novemberReport())

        XCTAssertEqual(content.timeOfDay.map(\.name), TimeOfDay.allCases.map(\.localizedName))
        XCTAssertEqual(content.timeOfDay.map(\.count), [2, 1, 1, 0])
        XCTAssertEqual(content.timeOfDay.map(\.share), [1, 0.5, 0.5, 0])
    }

    /// Too short to rank, and still stays: the tiles count them.
    func testAMonthOfShortStaysHasTilesAndNoTopPlaces() throws {
        let kiosk = place("Kiosk", stays: [(3, 9, 2), (4, 9, 3)])

        let content = try content(of: report([kiosk]))

        XCTAssertTrue(content.topPlaces.isEmpty)
        XCTAssertEqual(content.tiles.map(\.value), ["1", "5m", "1", "2 days"])
        XCTAssertEqual(content.timeOfDay.map(\.count), [2, 0, 0, 0])
    }

    /// The report is kept while its tab is behind another one, and a place
    /// can be deleted there.
    func testAPlaceDeletedSinceTheReportWasBuiltIsLeftOutOfThePicture() throws {
        let cafe = place("Cafe", stays: [(3, 9, 60), (4, 9, 30)])
        let office = place("Office", stays: [(10, 14, 20)])
        try context.save()
        let report = report([cafe, office])

        context.delete(cafe)
        try context.save()

        XCTAssertEqual(try content(of: report).topPlaces.map(\.name), ["Office"])
        let rows = InsightsShare.rows(of: report, locale: en, bundle: try bundle("en"))
        XCTAssertEqual(rows.map(\.name), ["Office"])
        XCTAssertTrue(rows.allSatisfy(\.place.isLive))
    }

    func testThePictureIsNamedAfterItsMonth() throws {
        let report = novemberReport()

        let content = try content(of: report)

        XCTAssertEqual(content.fileName, "Placelore \(report.month).png")
    }

    // MARK: - The picture

    private func picture(_ scheme: ColorScheme, of report: MonthlyReport? = nil) throws -> InsightsShareImage {
        InsightsShareImage(
            content: try content(of: report ?? novemberReport()),
            colorScheme: scheme
        )
    }

    private func pixel(_ image: UIImage, x: Int, y: Int) throws -> [UInt8] {
        let source = try XCTUnwrap(image.cgImage)
        var bytes = [UInt8](repeating: 0, count: 4)
        let context = try XCTUnwrap(CGContext(
            data: &bytes, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(source, in: CGRect(x: -x, y: y - source.height + 1, width: source.width, height: source.height))
        return bytes
    }

    func testThePictureIsDrawnAtItsWidth() throws {
        let image = try XCTUnwrap(try picture(.light).render(scale: 2))

        XCTAssertEqual(image.size.width, InsightsShareImage.width, accuracy: 0.5)
        XCTAssertEqual(image.cgImage?.width, Int(InsightsShareImage.width) * 2)
        XCTAssertGreaterThan(image.size.height, 300)
    }

    func testThePictureIsDrawnInTheGivenAppearance() throws {
        let light = try XCTUnwrap(try picture(.light).render(scale: 1))
        let dark = try XCTUnwrap(try picture(.dark).render(scale: 1))

        let lightCorner = try pixel(light, x: 3, y: 3)
        let darkCorner = try pixel(dark, x: 3, y: 3)

        XCTAssertEqual(lightCorner[3], 255, "the ground is opaque")
        XCTAssertEqual(darkCorner[3], 255, "the ground is opaque")
        XCTAssertGreaterThan(Int(lightCorner[0]) + Int(lightCorner[1]) + Int(lightCorner[2]), 600, "\(lightCorner)")
        XCTAssertLessThan(Int(darkCorner[0]) + Int(darkCorner[1]) + Int(darkCorner[2]), 200, "\(darkCorner)")
    }

    func testThePictureIsAPNG() throws {
        let data = try XCTUnwrap(try picture(.light).pngData())

        XCTAssertEqual(Array(data.prefix(4)), [0x89, 0x50, 0x4E, 0x47])
    }

    /// As the share sheet gets it: through the representation, to a file.
    /// The system could add the type's extension to a name that has it.
    func testThePictureIsHandedOverAsAPNGFileNamedAfterItsMonth() async throws {
        guard #available(iOS 18.2, *) else {
            throw XCTSkip("a test cannot ask a transferable for its data before iOS 18.2")
        }
        let picture = try picture(.light)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let data = try await picture.exported(as: .png)
        let file = try await picture.export(to: folder, contentType: .png)

        XCTAssertEqual(Array(data.prefix(4)), [0x89, 0x50, 0x4E, 0x47])
        XCTAssertEqual(picture.suggestedFilename, picture.content.fileName)
        XCTAssertEqual(file.lastPathComponent, picture.content.fileName)
        XCTAssertEqual(try Data(contentsOf: file), data)
    }

    func testAMonthWithoutTopPlacesIsStillDrawn() throws {
        let short = report([place("Kiosk", stays: [(3, 9, 2)])])

        let image = try XCTUnwrap(try picture(.light, of: short).render(scale: 1))

        XCTAssertGreaterThan(image.size.height, 200)
    }
}
