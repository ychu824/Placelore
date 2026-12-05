import XCTest
import SwiftData
import SwiftUI
@testable import PlaceNotes

/// The list reads what was written at each place, and reads it again when
/// an entry changes. Each search here also finds a place by its name: a
/// list with a row in it is one that was drawn, and an empty one says no
/// more than a list still on its way.
@MainActor
final class PlacesNoteSearchScreenTests: XCTestCase {

    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    private var window: UIWindow?

    override func setUp() async throws {
        try await super.setUp()
        container = try ModelContainer(
            for: Place.self, Visit.self, JournalEntry.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    override func tearDown() async throws {
        window?.isHidden = true
        window = nil
        container = nil
        try await super.tearDown()
    }

    private func makePlace(_ name: String) -> Place {
        let place = Place(name: name, latitude: 37.78, longitude: -122.41)
        context.insert(place)
        let arrival = Date().addingTimeInterval(-3 * 86_400)
        place.visits.append(Visit(arrivalDate: arrival, departureDate: arrival.addingTimeInterval(86_400), place: place))
        return place
    }

    private func write(_ body: String, at place: Place) -> JournalEntry {
        let entry = JournalEntry(body: body)
        context.insert(entry)
        entry.place = place
        return entry
    }

    private func showList(searchingFor text: String, isSearching: Bool = false) -> UIViewController {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window = scene.map(UIWindow.init(windowScene:)) ?? UIWindow(frame: UIScreen.main.bounds)
        let host = UIHostingController(
            rootView: NavigationStack {
                PlacesList()
                    .environment(\.placesListQuery, PlacesListQuery(searchText: text, isSearching: isSearching))
            }
            .modelContainer(container)
            .environmentObject(AppSettings.shared)
        )
        window.rootViewController = host
        window.makeKeyAndVisible()
        self.window = window
        return host
    }

    private func wait(until isDone: () -> Bool) async {
        for _ in 0..<60 where !isDone() {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    private static func lists(in view: UIView) -> [UICollectionView] {
        ((view as? UICollectionView).map { [$0] } ?? []) + view.subviews.flatMap(lists(in:))
    }

    /// The rows on show, nil while there is no list at all.
    private static func rowCount(in host: UIViewController) -> Int? {
        guard let list = lists(in: host.view).first else { return nil }
        return (0..<list.numberOfSections).reduce(0) { $0 + list.numberOfItems(inSection: $1) }
    }

    func testAPlaceIsListedForWhatWasWrittenThere() async throws {
        let home = makePlace("Home")
        _ = makePlace("Office")
        _ = write("Baked sourdough with Ana", at: home)
        try context.save()

        let host = showList(searchingFor: "sourdough")
        await wait { Self.rowCount(in: host) == 1 }

        XCTAssertEqual(Self.rowCount(in: host), 1)
    }

    func testANoteEditedWhileTheListIsShownIsSearchedAsItNowReads() async throws {
        let home = makePlace("Home")
        _ = makePlace("Office")
        _ = makePlace("Ramen Bar")
        let entry = write("Baked sourdough with Ana", at: home)
        try context.save()
        let host = showList(searchingFor: "ramen")
        await wait { Self.rowCount(in: host) == 1 }
        XCTAssertEqual(Self.rowCount(in: host), 1, "nothing was written about ramen yet")

        entry.body = "Ramen night"
        try context.save()
        await wait { Self.rowCount(in: host) == 2 }

        XCTAssertEqual(Self.rowCount(in: host), 2)
    }

    func testANoteWrittenWhileTheListIsShownFindsItsPlace() async throws {
        let home = makePlace("Home")
        _ = makePlace("Office")
        _ = makePlace("Ramen Bar")
        try context.save()
        let host = showList(searchingFor: "ramen")
        await wait { Self.rowCount(in: host) == 1 }
        XCTAssertEqual(Self.rowCount(in: host), 1, "nothing was written about ramen yet")

        _ = write("Ramen night", at: home)
        try context.save()
        await wait { Self.rowCount(in: host) == 2 }

        XCTAssertEqual(Self.rowCount(in: host), 2)
    }

    func testANoteDeletedWhileTheListIsShownNoLongerFindsItsPlace() async throws {
        let home = makePlace("Home")
        _ = makePlace("Office")
        _ = makePlace("Sourdough Bakery")
        let entry = write("Baked sourdough with Ana", at: home)
        try context.save()
        let host = showList(searchingFor: "sourdough")
        await wait { Self.rowCount(in: host) == 2 }
        XCTAssertEqual(Self.rowCount(in: host), 2)

        JournalEntryDeletion.delete(entry, in: context)
        try context.save()
        await wait { Self.rowCount(in: host) == 1 }

        XCTAssertEqual(Self.rowCount(in: host), 1)
    }

    /// The notes are read from the moment the field is in use.
    func testASearchFieldInUseWithNothingTypedListsEveryPlace() async throws {
        let home = makePlace("Home")
        _ = makePlace("Office")
        _ = write("Baked sourdough with Ana", at: home)
        try context.save()

        let host = showList(searchingFor: "", isSearching: true)
        await wait { Self.rowCount(in: host) == 2 }

        XCTAssertEqual(Self.rowCount(in: host), 2)
    }

    func testWithoutASearchEveryPlaceIsListed() async throws {
        let home = makePlace("Home")
        _ = makePlace("Office")
        _ = write("Baked sourdough with Ana", at: home)
        try context.save()

        let host = showList(searchingFor: "")
        await wait { Self.rowCount(in: host) == 2 }

        XCTAssertEqual(Self.rowCount(in: host), 2)
    }
}
