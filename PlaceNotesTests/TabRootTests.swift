import SwiftUI
import XCTest
@testable import PlaceNotes

@MainActor
final class TabRootTests: XCTestCase {

    private final class Probe: ObservableObject {
        @Published var popRequest = 0
        @Published var isPushed = false
        @Published var isShown = true
        var pushedOnScreen: Bool?
        var returns = 0
    }

    private struct Pushed: View {
        @Environment(\.isOnScreen) private var isOnScreen
        let probe: Probe

        var body: some View {
            let _ = probe.pushedOnScreen = isOnScreen
            Text("Pushed")
        }
    }

    private struct Harness: View {
        @ObservedObject var probe: Probe

        var body: some View {
            TabRoot(popRequest: probe.popRequest) {
                Text("Root")
                    .navigationDestination(isPresented: $probe.isPushed) {
                        Pushed(probe: probe)
                            .onReturnToScreen { probe.returns += 1 }
                    }
            }
            .keptAlive(shown: probe.isShown)
        }
    }

    private var window: UIWindow?

    override func tearDown() async throws {
        window?.isHidden = true
        window = nil
        try await super.tearDown()
    }

    private func show(_ probe: Probe) async -> UINavigationController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window = scene.map(UIWindow.init(windowScene:)) ?? UIWindow(frame: UIScreen.main.bounds)
        let host = UIHostingController(rootView: Harness(probe: probe))
        window.rootViewController = host
        window.makeKeyAndVisible()
        self.window = window
        var stack: UINavigationController?
        await wait {
            stack = Self.navigationController(in: host)
            return stack?.viewIfLoaded?.window != nil
        }
        return stack
    }

    private static func isSettled(_ stack: UINavigationController, count: Int) -> Bool {
        stack.viewControllers.count == count && stack.transitionCoordinator == nil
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

    private func wait(until condition: () -> Bool) async {
        for _ in 0..<200 where !condition() {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    func testEveryScreenInTheStackClearsTheFloatingBar() async throws {
        let shown = await show(Probe())
        let stack = try XCTUnwrap(shown)
        XCTAssertEqual(stack.additionalSafeAreaInsets.bottom, FloatingTabBar.height + 8)
    }

    func testAPopRequestReturnsAPushedStackToItsRoot() async throws {
        let probe = Probe()
        let shown = await show(probe)
        let stack = try XCTUnwrap(shown)

        let root = stack.viewControllers.first

        probe.isPushed = true
        await wait { Self.isSettled(stack, count: 2) }
        XCTAssertTrue(Self.isSettled(stack, count: 2), "the push never finished")

        probe.popRequest += 1
        await wait { Self.isSettled(stack, count: 1) && !probe.isPushed }
        XCTAssertTrue(Self.isSettled(stack, count: 1), "the pop never finished")
        XCTAssertTrue(stack.topViewController === root)
        XCTAssertFalse(probe.isPushed, "the binding that pushed the screen follows the pop")
    }

    func testAPopRequestAtTheRootChangesNothing() async throws {
        let probe = Probe()
        let shown = await show(probe)
        let stack = try XCTUnwrap(shown)
        let root = stack.viewControllers.first

        probe.popRequest += 1
        try? await Task.sleep(for: .milliseconds(300))

        XCTAssertTrue(Self.isSettled(stack, count: 1))
        XCTAssertTrue(stack.topViewController === root)
    }

    func testAPushedScreenReturnsWhenItsTabComesBack() async throws {
        let probe = Probe()
        let shown = await show(probe)
        let stack = try XCTUnwrap(shown)

        probe.isPushed = true
        await wait { Self.isSettled(stack, count: 2) && probe.pushedOnScreen == true }
        XCTAssertEqual(probe.pushedOnScreen, true, "the push never finished")

        probe.isShown = false
        await wait { probe.pushedOnScreen == false }
        XCTAssertEqual(probe.pushedOnScreen, false, "a pushed screen has to learn its tab went behind another")
        XCTAssertEqual(probe.returns, 0, "leaving is not a return")

        probe.isShown = true
        await wait { probe.returns == 1 }
        try? await Task.sleep(for: .milliseconds(150))
        XCTAssertEqual(probe.returns, 1)
    }
}
