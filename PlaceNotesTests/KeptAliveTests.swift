import SwiftUI
import XCTest
@testable import PlaceNotes

@MainActor
final class KeptAliveTests: XCTestCase {

    private final class Probe: ObservableObject {
        @Published var outerShown = true
        @Published var innerShown = true
        var returns = 0
        var renderedOnScreen: Bool?
    }

    private struct Reporter: View {
        @Environment(\.isOnScreen) private var isOnScreen
        let probe: Probe

        var body: some View {
            let _ = probe.renderedOnScreen = isOnScreen
            Color.clear
        }
    }

    private struct Harness: View {
        @ObservedObject var probe: Probe

        var body: some View {
            Reporter(probe: probe)
                .onReturnToScreen { probe.returns += 1 }
                .keptAlive(shown: probe.innerShown)
                .keptAlive(shown: probe.outerShown)
        }
    }

    private var window: UIWindow?

    override func tearDown() async throws {
        window?.isHidden = true
        window = nil
        try await super.tearDown()
    }

    private func show(_ probe: Probe) async {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window = scene.map(UIWindow.init(windowScene:)) ?? UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = UIHostingController(rootView: Harness(probe: probe))
        window.makeKeyAndVisible()
        self.window = window
        await waitUntilRendered(onScreen: true, in: probe)
    }

    /// Waits for SwiftUI to have drawn the state, so a flip back cannot
    /// coalesce with it on a slow machine.
    private func waitUntilRendered(onScreen expected: Bool, in probe: Probe) async {
        for _ in 0..<100 where probe.renderedOnScreen != expected {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    private func settle() async {
        try? await Task.sleep(for: .milliseconds(150))
    }

    private func waitForReturns(_ expected: Int, in probe: Probe) async {
        for _ in 0..<100 where probe.returns < expected {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    func testComingBackOnScreenRunsTheActionOnce() async {
        let probe = Probe()
        await show(probe)
        XCTAssertEqual(probe.returns, 0, "first appearance is not a return")

        probe.innerShown = false
        await waitUntilRendered(onScreen: false, in: probe)
        XCTAssertEqual(probe.renderedOnScreen, false)
        XCTAssertEqual(probe.returns, 0, "leaving is not a return")

        probe.innerShown = true
        await waitForReturns(1, in: probe)
        await settle()
        XCTAssertEqual(probe.returns, 1)
    }

    func testAScreenBehindAHiddenParentReturnsOnlyWhenTheParentShows() async {
        let probe = Probe()
        await show(probe)

        probe.outerShown = false
        await waitUntilRendered(onScreen: false, in: probe)
        XCTAssertEqual(probe.renderedOnScreen, false)
        probe.innerShown = false
        await settle()
        probe.innerShown = true
        await settle()
        XCTAssertEqual(probe.returns, 0, "still behind the hidden parent")

        probe.outerShown = true
        await waitForReturns(1, in: probe)
        await settle()
        XCTAssertEqual(probe.returns, 1)
    }
}
