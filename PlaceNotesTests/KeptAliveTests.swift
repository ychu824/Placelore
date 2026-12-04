import SwiftUI
import XCTest
@testable import PlaceNotes

@MainActor
final class KeptAliveTests: XCTestCase {

    private final class Probe: ObservableObject {
        @Published var outerShown = true
        @Published var innerShown = true
        var returns = 0
    }

    private struct Harness: View {
        @ObservedObject var probe: Probe

        var body: some View {
            Color.clear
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
        await settle()
    }

    private func settle() async {
        try? await Task.sleep(for: .milliseconds(150))
    }

    private func waitForReturns(_ expected: Int, in probe: Probe) async {
        for _ in 0..<40 where probe.returns < expected {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    func testComingBackOnScreenRunsTheActionOnce() async {
        let probe = Probe()
        await show(probe)
        XCTAssertEqual(probe.returns, 0, "first appearance is not a return")

        probe.innerShown = false
        await settle()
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
        await settle()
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
