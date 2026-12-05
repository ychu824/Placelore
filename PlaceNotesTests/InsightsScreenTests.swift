import XCTest
import SwiftData
import SwiftUI
@testable import PlaceNotes

/// The screen builds its report when it appears. Hung on a view that is not
/// there while the report is missing, that never ran: the tab stayed blank
/// for anyone who opened it after the app had become active.
@MainActor
final class InsightsScreenTests: XCTestCase {

    private var container: ModelContainer!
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

    private func show() -> UIViewController {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window = scene.map(UIWindow.init(windowScene:)) ?? UIWindow(frame: UIScreen.main.bounds)
        let host = UIHostingController(
            rootView: NavigationStack { InsightsView() }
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

    private static func scrollViews(in view: UIView) -> [UIScrollView] {
        ((view as? UIScrollView).map { [$0] } ?? []) + view.subviews.flatMap(scrollViews(in:))
    }

    private static func navigationController(in controller: UIViewController) -> UINavigationController? {
        if let stack = controller as? UINavigationController {
            return stack
        }
        for child in controller.children {
            if let stack = navigationController(in: child) {
                return stack
            }
        }
        return nil
    }

    private static func title(in host: UIViewController) -> String? {
        navigationController(in: host)?.topViewController?.navigationItem.title
    }

    func testAMonthWithStaysIsDrawnTheFirstTimeTheScreenIsShown() async throws {
        let place = Place(name: "Cafe", latitude: 37.78, longitude: -122.41)
        container.mainContext.insert(place)
        let arrival = Date().addingTimeInterval(-1800)
        place.visits.append(Visit(arrivalDate: arrival, departureDate: arrival.addingTimeInterval(1200), place: place))
        try container.mainContext.save()

        let host = show()
        await wait { !Self.scrollViews(in: host.view).isEmpty }

        XCTAssertFalse(Self.scrollViews(in: host.view).isEmpty, "the month's figures are not on the screen")
        XCTAssertEqual(Self.title(in: host), "Insights")
    }

    func testAScreenWithoutStaysIsDrawnTheFirstTimeItIsShown() async throws {
        let host = show()
        await wait { Self.title(in: host) == "Insights" }

        XCTAssertEqual(Self.title(in: host), "Insights")
    }
}
