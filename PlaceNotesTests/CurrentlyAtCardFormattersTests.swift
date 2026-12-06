import XCTest
import CoreLocation
import SwiftData
@testable import PlaceNotes

final class CurrentlyAtCardFormattersTests: XCTestCase {

    override func setUpWithError() throws {
        try XCTSkipUnless(Bundle.main.preferredLocalizations.first == "en", "these expectations are the English copy")
    }

    private let base = Date(timeIntervalSince1970: 1_700_000_000)

    // Microsoft Building 109 / Overlake area
    private let placeLat = 47.6446
    private let placeLon = -122.1390

    private func fix(_ latitude: Double, _ longitude: Double, accuracy: CLLocationAccuracy = 5) -> CLLocation {
        CLLocation(
            coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
            altitude: 0, horizontalAccuracy: accuracy, verticalAccuracy: -1, timestamp: base
        )
    }

    func testIsUserAtPlaceTrueWhenUserLocationUnknown() {
        XCTAssertTrue(
            CurrentlyAtFormatter.isUserAtPlace(
                userLocation: nil,
                placeLatitude: placeLat,
                placeLongitude: placeLon
            )
        )
    }

    func testIsUserAtPlaceTrueWhenUserIsAtPlace() {
        let user = fix(placeLat, placeLon)
        XCTAssertTrue(
            CurrentlyAtFormatter.isUserAtPlace(
                userLocation: user,
                placeLatitude: placeLat,
                placeLongitude: placeLon
            )
        )
    }

    func testIsUserAtPlaceTrueWhenWithinThreshold() {
        // ~50m north of the place — well within the 150m default threshold.
        let user = fix(placeLat + 0.00045, placeLon)
        XCTAssertTrue(
            CurrentlyAtFormatter.isUserAtPlace(
                userLocation: user,
                placeLatitude: placeLat,
                placeLongitude: placeLon
            )
        )
    }

    func testIsUserAtPlaceFalseWhenBeyondThreshold() {
        // ~500m east of the place — well outside the 150m default threshold.
        let user = fix(placeLat, placeLon + 0.0067)
        XCTAssertFalse(
            CurrentlyAtFormatter.isUserAtPlace(
                userLocation: user,
                placeLatitude: placeLat,
                placeLongitude: placeLon
            )
        )
    }

    func testIsUserAtPlaceHonorsCustomThreshold() {
        // ~200m north — outside 150m default but inside an explicit 300m override.
        let user = fix(placeLat + 0.0018, placeLon)
        XCTAssertFalse(
            CurrentlyAtFormatter.isUserAtPlace(
                userLocation: user,
                placeLatitude: placeLat,
                placeLongitude: placeLon
            )
        )
        XCTAssertTrue(
            CurrentlyAtFormatter.isUserAtPlace(
                userLocation: user,
                placeLatitude: placeLat,
                placeLongitude: placeLon,
                thresholdMeters: 300
            )
        )
    }

    func testElapsedUnderOneMinuteIsZeroMinutes() {
        XCTAssertEqual(CurrentlyAtFormatter.elapsed(arrivalDate: base, now: base.addingTimeInterval(59)), "0m")
    }

    func testElapsedUnderAnHourIsMinutes() {
        XCTAssertEqual(CurrentlyAtFormatter.elapsed(arrivalDate: base, now: base.addingTimeInterval(59 * 60)), "59m")
    }

    func testElapsedPastAnHourIsHoursAndMinutes() {
        XCTAssertEqual(CurrentlyAtFormatter.elapsed(arrivalDate: base, now: base.addingTimeInterval(3600 + 720)), "1h 12m")
        XCTAssertEqual(CurrentlyAtFormatter.elapsed(arrivalDate: base, now: base.addingTimeInterval(23 * 3600 + 59 * 60)), "23h 59m")
    }

    func testElapsedOnTheHourDropsTheMinutes() {
        XCTAssertEqual(CurrentlyAtFormatter.elapsed(arrivalDate: base, now: base.addingTimeInterval(7200)), "2h")
    }

    func testElapsedForAnArrivalStillAheadIsZero() {
        XCTAssertEqual(CurrentlyAtFormatter.elapsed(arrivalDate: base, now: base.addingTimeInterval(-600)), "0m")
    }

    // MARK: - Meta line

    private let california = TimeZone(identifier: "America/Los_Angeles")!
    private let american = Locale(identifier: "en_US")

    func testMetaReadsCategoryThenArrivalThenPriorVisits() {
        let time = DateText.time(base, locale: american, timeZone: california)
        XCTAssertEqual(
            CurrentlyAtFormatter.meta(category: "Cafe", arrivalDate: base, priorVisitCount: 3, locale: american, timeZone: california),
            "Cafe · since \(time) · 3 prior visits"
        )
    }

    func testMetaLeavesOutAMissingCategory() {
        let time = DateText.time(base, locale: american, timeZone: california)
        for category in [nil, "", "  "] as [String?] {
            XCTAssertEqual(
                CurrentlyAtFormatter.meta(category: category, arrivalDate: base, priorVisitCount: 0, locale: american, timeZone: california),
                "since \(time) · First visit here"
            )
        }
    }

    // MARK: - Current stay

    @MainActor
    private func makeOpenStay(in container: ModelContainer, arrivedBefore now: Date, by seconds: TimeInterval, placed: Bool = true) -> Visit {
        let stay = Visit(arrivalDate: now.addingTimeInterval(-seconds))
        container.mainContext.insert(stay)
        if placed {
            let place = Place(name: "Cafe", latitude: placeLat, longitude: placeLon)
            container.mainContext.insert(place)
            place.visits.append(stay)
        }
        return stay
    }

    @MainActor
    private func makeContainer() throws -> ModelContainer {
        try ModelContainer(
            for: Place.self, Visit.self, JournalEntry.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    @MainActor
    func testTheCurrentStayIsTheNewestOpenOne() throws {
        let container = try makeContainer()
        let newest = makeOpenStay(in: container, arrivedBefore: base, by: 600)
        let older = makeOpenStay(in: container, arrivedBefore: base, by: 7200)

        let found = CurrentlyAtFormatter.currentStay(among: [older, newest], userLocation: nil, now: base)

        XCTAssertEqual(found?.id, newest.id)
    }

    /// An older stay still open is one the tracker lost, even when the
    /// newest cannot be the current one.
    @MainActor
    func testAnOlderOpenStayDoesNotStandInForTheNewest() throws {
        let container = try makeContainer()
        let older = makeOpenStay(in: container, arrivedBefore: base, by: 7200)
        let newestElsewhere = makeOpenStay(in: container, arrivedBefore: base, by: 600, placed: false)

        XCTAssertNil(CurrentlyAtFormatter.currentStay(among: [older, newestElsewhere], userLocation: nil, now: base))
    }

    func testSpokenElapsedSpellsOutTheUnits() {
        let spoken = CurrentlyAtFormatter.spokenElapsed(
            arrivalDate: base, now: base.addingTimeInterval(72 * 60), locale: american
        )
        XCTAssertTrue(spoken.contains("1 hour"), spoken)
        XCTAssertTrue(spoken.contains("12 minutes"), spoken)
    }

    func testSpokenElapsedUnderAnHourHasNoHours() {
        let spoken = CurrentlyAtFormatter.spokenElapsed(
            arrivalDate: base, now: base.addingTimeInterval(59 * 60 + 30), locale: american
        )
        XCTAssertEqual(spoken, "59 minutes")
    }

    func testSpokenElapsedIsInThePersonsLanguage() {
        let spoken = CurrentlyAtFormatter.spokenElapsed(
            arrivalDate: base, now: base.addingTimeInterval(72 * 60), locale: Locale(identifier: "zh_Hans_CN")
        )
        XCTAssertTrue(spoken.contains("小时"), spoken)
        XCTAssertTrue(spoken.contains("分钟"), spoken)
    }

    @MainActor
    func testAStayOpenForTwoDaysIsNotCurrent() throws {
        let container = try makeContainer()
        let stale = makeOpenStay(in: container, arrivedBefore: base, by: 48 * 3600)
        let fresh = makeOpenStay(in: container, arrivedBefore: base, by: 48 * 3600 - 1)

        XCTAssertNil(CurrentlyAtFormatter.currentStay(among: [stale], userLocation: nil, now: base))
        XCTAssertEqual(CurrentlyAtFormatter.currentStay(among: [fresh], userLocation: nil, now: base)?.id, fresh.id)
    }

    /// A fix says the user has left only when, wrong by all its accuracy,
    /// it is still too far: one noisy fix took the card off for a moment.
    func testANoisyFixDoesNotSayTheUserHasLeft() {
        // ~200m north, give or take 300m.
        let user = fix(placeLat + 0.0018, placeLon, accuracy: 300)
        XCTAssertTrue(CurrentlyAtFormatter.isUserAtPlace(userLocation: user, placeLatitude: placeLat, placeLongitude: placeLon))
    }

    /// Far enough to be sure even so: a phone on the subway after leaving.
    func testANoisyFixFarEnoughSaysTheUserHasLeft() {
        // ~2km east, give or take 500m.
        let user = fix(placeLat, placeLon + 0.0268, accuracy: 500)
        XCTAssertFalse(CurrentlyAtFormatter.isUserAtPlace(userLocation: user, placeLatitude: placeLat, placeLongitude: placeLon))
    }

    /// All of the accuracy is allowed for, no more: ~200m away, ±40m is
    /// too far, ±60m may be at the place.
    func testTheWholeAccuracyIsAllowedForAndNoMore() {
        let place = CLLocation(latitude: placeLat, longitude: placeLon)
        let north = placeLat + 0.0018
        let distance = fix(north, placeLon).distance(from: place)
        XCTAssertEqual(distance, 200, accuracy: 5)

        XCTAssertFalse(CurrentlyAtFormatter.isUserAtPlace(userLocation: fix(north, placeLon, accuracy: distance - 150 - 10), placeLatitude: placeLat, placeLongitude: placeLon))
        XCTAssertTrue(CurrentlyAtFormatter.isUserAtPlace(userLocation: fix(north, placeLon, accuracy: distance - 150 + 10), placeLatitude: placeLat, placeLongitude: placeLon))
    }

    func testAFixWithNoAccuracySaysNothing() {
        let user = fix(placeLat, placeLon + 0.0067, accuracy: -1)
        XCTAssertTrue(CurrentlyAtFormatter.isUserAtPlace(userLocation: user, placeLatitude: placeLat, placeLongitude: placeLon))
    }

    @MainActor
    func testAStayTheUserHasWalkedAwayFromIsNotCurrent() throws {
        let container = try makeContainer()
        let stay = makeOpenStay(in: container, arrivedBefore: base, by: 600)
        let near = fix(placeLat + 0.00045, placeLon)
        let far = fix(placeLat, placeLon + 0.0067)

        XCTAssertEqual(CurrentlyAtFormatter.currentStay(among: [stay], userLocation: near, now: base)?.id, stay.id)
        XCTAssertNil(CurrentlyAtFormatter.currentStay(among: [stay], userLocation: far, now: base))
    }

    @MainActor
    func testAStayWithoutAPlaceIsNotCurrent() throws {
        let container = try makeContainer()
        let stay = makeOpenStay(in: container, arrivedBefore: base, by: 600, placed: false)

        XCTAssertNil(CurrentlyAtFormatter.currentStay(among: [stay], userLocation: nil, now: base))
    }

    @MainActor
    func testThereIsNoCurrentStayWithoutOpenStays() {
        XCTAssertNil(CurrentlyAtFormatter.currentStay(among: [], userLocation: nil, now: base))
    }

    func testPriorVisitsZeroReadsFirstVisit() {
        XCTAssertEqual(CurrentlyAtFormatter.priorVisits(0), "First visit here")
    }

    func testPriorVisitsOneIsSingular() {
        XCTAssertEqual(CurrentlyAtFormatter.priorVisits(1), "1 prior visit")
    }

    func testPriorVisitsManyIsPlural() {
        XCTAssertEqual(CurrentlyAtFormatter.priorVisits(22), "22 prior visits")
    }

    func testPriorVisitsNegativeClampsToFirst() {
        XCTAssertEqual(CurrentlyAtFormatter.priorVisits(-1), "First visit here")
    }

    // MARK: - Live Activity (Dynamic Island) content state

    func testActivityTitleFallsBackToAppNameWhenNoPlace() {
        let state = CaptureActivityAttributes.ContentState(placeName: nil)
        XCTAssertEqual(state.title, "Placelore")
    }

    func testActivityTitleUsesNameWhenEmojiMissing() {
        let state = CaptureActivityAttributes.ContentState(placeName: "Blue Bottle")
        XCTAssertEqual(state.title, "Blue Bottle")
    }

    func testActivityTitleCombinesEmojiAndName() {
        let state = CaptureActivityAttributes.ContentState(placeName: "Blue Bottle", placeEmoji: "☕️")
        XCTAssertEqual(state.title, "☕️ Blue Bottle")
    }

    func testActivityPriorVisitsTextMirrorsCard() {
        XCTAssertEqual(CaptureActivityAttributes.ContentState(placeName: "X", priorVisitCount: 0).priorVisitsText, "First visit here")
        XCTAssertEqual(CaptureActivityAttributes.ContentState(placeName: "X", priorVisitCount: 1).priorVisitsText, "1 prior visit")
        XCTAssertEqual(CaptureActivityAttributes.ContentState(placeName: "X", priorVisitCount: 7).priorVisitsText, "7 prior visits")
    }

    func testActivityPriorVisitsTextClampsNegative() {
        XCTAssertEqual(CaptureActivityAttributes.ContentState(placeName: "X", priorVisitCount: -3).priorVisitsText, "First visit here")
    }
}
