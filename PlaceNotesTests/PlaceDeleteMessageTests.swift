import XCTest
@testable import PlaceNotes

final class PlaceDeleteMessageTests: XCTestCase {

    private func bundle(_ language: String) throws -> Bundle {
        let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
        return try XCTUnwrap(Bundle(path: path))
    }

    private func message(visits: Int, notes: Int, photos: Int, _ language: String) throws -> String {
        PlaceEditing.deleteMessage(
            name: "Home", visitCount: visits, noteCount: notes, photoCount: photos, bundle: try bundle(language)
        )
    }

    func testAPlaceWithStaysAloneCountsThem() throws {
        XCTAssertEqual(
            try message(visits: 1, notes: 0, photos: 0, "en"),
            "Delete \"Home\" and all 1 recorded visit? This cannot be undone."
        )
        XCTAssertEqual(
            try message(visits: 3, notes: 0, photos: 0, "zh-Hans"),
            "删除“Home”及其全部 3 条到访记录？此操作无法撤销。"
        )
    }

    func testTheNotesAndPhotosThatGoWithThePlaceAreNamed() throws {
        XCTAssertEqual(
            try message(visits: 3, notes: 12, photos: 30, "en"),
            "Delete \"Home\" and all 3 recorded visits? 12 notes and 30 photos will be deleted too. This cannot be undone."
        )
        XCTAssertEqual(
            try message(visits: 3, notes: 12, photos: 30, "zh-Hans"),
            "删除“Home”及其全部 3 条到访记录？12 条笔记和 30 张照片也会一并删除。此操作无法撤销。"
        )
    }

    func testNotesWithoutPhotosAreNamedAlone() throws {
        XCTAssertEqual(
            try message(visits: 1, notes: 1, photos: 0, "en"),
            "Delete \"Home\" and all 1 recorded visit? 1 note will be deleted too. This cannot be undone."
        )
    }

    func testAPlaceWithoutStaysDoesNotCountNone() throws {
        XCTAssertEqual(
            try message(visits: 0, notes: 12, photos: 1, "en"),
            "Delete \"Home\"? 12 notes and 1 photo will be deleted too. This cannot be undone."
        )
        XCTAssertEqual(
            try message(visits: 0, notes: 2, photos: 1, "zh-Hans"),
            "删除“Home”？2 条笔记和 1 张照片也会一并删除。此操作无法撤销。"
        )
    }

    func testAPlaceWithNothingIsJustDeleted() throws {
        XCTAssertEqual(try message(visits: 0, notes: 0, photos: 0, "en"), "Delete \"Home\"? This cannot be undone.")
        XCTAssertEqual(try message(visits: 0, notes: 0, photos: 0, "zh-Hans"), "删除“Home”？此操作无法撤销。")
    }
}
