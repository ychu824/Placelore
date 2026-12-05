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
        var rows = 0

        var body: some View {
            TabRoot(popRequest: probe.popRequest) {
                root
                    .navigationDestination(isPresented: $probe.isPushed) {
                        Pushed(probe: probe)
                            .onReturnToScreen { probe.returns += 1 }
                    }
            }
            .keptAlive(shown: probe.isShown)
        }

        @ViewBuilder
        private var root: some View {
            if rows > 0 {
                List(0..<rows, id: \.self) { Text("Row \($0)") }
            } else {
                Text("Root")
            }
        }
    }

    private var window: UIWindow?

    override func tearDown() async throws {
        window?.isHidden = true
        window = nil
        try await super.tearDown()
    }

    private func show(_ probe: Probe, rows: Int = 0) async -> UINavigationController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window = scene.map(UIWindow.init(windowScene:)) ?? UIWindow(frame: UIScreen.main.bounds)
        let host = UIHostingController(rootView: Harness(probe: probe, rows: rows))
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

    private static func scrollView(in view: UIView) -> UIScrollView? {
        if let scrollView = view as? UIScrollView {
            return scrollView
        }
        for subview in view.subviews {
            if let scrollView = scrollView(in: subview) {
                return scrollView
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
        let homeIndicator = try XCTUnwrap(window).safeAreaInsets.bottom
        await wait { stack.additionalSafeAreaInsets.bottom == FloatingTabBar.contentInset(homeIndicator: homeIndicator) }
        XCTAssertEqual(stack.additionalSafeAreaInsets.bottom, FloatingTabBar.contentInset(homeIndicator: homeIndicator))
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

    func testAPopRequestAtTheRootScrollsItsListToTheTop() async throws {
        let probe = Probe()
        let shown = await show(probe, rows: 200)
        let stack = try XCTUnwrap(shown)
        var list: UIScrollView?
        await wait {
            list = Self.scrollView(in: stack.view)
            return (list?.contentSize.height ?? 0) > 2_000
        }
        let scrollView = try XCTUnwrap(list)
        let top = -scrollView.adjustedContentInset.top
        scrollView.setContentOffset(CGPoint(x: 0, y: top + 900), animated: false)
        scrollView.layoutIfNeeded()
        XCTAssertEqual(scrollView.contentOffset.y, top + 900, accuracy: 1)

        probe.popRequest += 1
        await wait { abs(scrollView.contentOffset.y - (-scrollView.adjustedContentInset.top)) < 1 }

        XCTAssertEqual(scrollView.contentOffset.y, -scrollView.adjustedContentInset.top, accuracy: 1)
        XCTAssertTrue(Self.isSettled(stack, count: 1))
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
