import SwiftUI
import XCTest
@testable import PlaceNotes

@MainActor
final class TabBarScrimTests: XCTestCase {

    private final class Probe: ObservableObject {
        @Published var isShown = true
    }

    private struct Harness: View {
        @ObservedObject var probe: Probe
        let chrome: TabBarChrome

        var body: some View {
            Color.clear
                .hidesTabBarScrim()
                .keptAlive(shown: probe.isShown)
                .environment(\.tabBarChrome, chrome)
        }
    }

    private var window: UIWindow?

    override func tearDown() async throws {
        window?.isHidden = true
        window = nil
        try await super.tearDown()
    }

    private func wait(until condition: () -> Bool) async {
        for _ in 0..<100 where !condition() {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    func testAMapScreenHidesTheScrimOnlyWhileItsTabIsShown() async {
        let probe = Probe()
        let chrome = TabBarChrome()
        XCTAssertTrue(chrome.showsScrim)

        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window = scene.map(UIWindow.init(windowScene:)) ?? UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = UIHostingController(rootView: Harness(probe: probe, chrome: chrome))
        window.makeKeyAndVisible()
        self.window = window

        await wait { !chrome.showsScrim }
        XCTAssertFalse(chrome.showsScrim, "a map on screen hides the scrim")

        probe.isShown = false
        await wait { chrome.showsScrim }
        XCTAssertTrue(chrome.showsScrim, "another tab gets the scrim back")

        probe.isShown = true
        await wait { !chrome.showsScrim }
        XCTAssertFalse(chrome.showsScrim, "coming back to the map hides it again")
    }
}
