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

    private enum Root {
        case text
        case list
        case filterBarAboveList
        case hiddenListBehindShownList
    }

    private struct Harness: View {
        @ObservedObject var probe: Probe
        var kind = Root.text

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
            switch kind {
            case .text:
                Text("Root")
            case .list:
                rows
            case .filterBarAboveList:
                VStack(spacing: 0) {
                    // Keeps the bar off the top edge, where it would grow
                    // under the navigation bar.
                    Text("Search").frame(height: 44)
                    ScrollView(.horizontal) {
                        HStack {
                            ForEach(0..<40, id: \.self) { Text("Chip \($0)") }
                        }
                        .frame(height: 40)
                    }
                    rows
                }
            case .hiddenListBehindShownList:
                ZStack {
                    rows.keptAlive(shown: false)
                    rows.keptAlive(shown: true)
                }
            }
        }

        private var rows: some View {
            List(0..<200, id: \.self) { Text("Row \($0)") }
        }
    }

    private var window: UIWindow?

    override func tearDown() async throws {
        window?.isHidden = true
        window = nil
        try await super.tearDown()
    }

    private func show(_ probe: Probe, _ kind: Root = .text) async -> UINavigationController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window = scene.map(UIWindow.init(windowScene:)) ?? UIWindow(frame: UIScreen.main.bounds)
        let host = UIHostingController(rootView: Harness(probe: probe, kind: kind))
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

    private static func scrollViews(in view: UIView) -> [UIScrollView] {
        (view as? UIScrollView).map { [$0] } ?? [] + view.subviews.flatMap(scrollViews(in:))
    }

    private static func scrollView(in view: UIView) -> UIScrollView? {
        scrollViews(in: view).first
    }

    /// The scroll views under the stack's root, once `count` of them have
    /// laid out their content.
    private func settledScrollViews(_ count: Int, in stack: UINavigationController) async throws -> [UIScrollView] {
        var found: [UIScrollView] = []
        await wait {
            found = Self.scrollViews(in: stack.view).filter { $0.contentSize.height > 2_000 || $0.contentSize.width > 1_000 }
            return found.count == count
        }
        XCTAssertEqual(found.count, count)
        return found
    }

    private static func top(of scrollView: UIScrollView) -> CGFloat {
        -scrollView.adjustedContentInset.top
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
        let shown = await show(probe, .list)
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

    func testAPopRequestScrollsTheListAndNotTheFilterBarAboveIt() async throws {
        let probe = Probe()
        let shown = await show(probe, .filterBarAboveList)
        let stack = try XCTUnwrap(shown)
        let found = try await settledScrollViews(2, in: stack)
        let bar = try XCTUnwrap(found.first { $0.contentSize.width > 1_000 })
        let list = try XCTUnwrap(found.first { $0.contentSize.height > 2_000 })
        bar.setContentOffset(CGPoint(x: 300, y: 0), animated: false)
        list.setContentOffset(CGPoint(x: 0, y: Self.top(of: list) + 900), animated: false)

        probe.popRequest += 1
        await wait { abs(list.contentOffset.y - Self.top(of: list)) < 1 }

        XCTAssertEqual(list.contentOffset.y, Self.top(of: list), accuracy: 1)
        XCTAssertEqual(bar.contentOffset.x, 300, accuracy: 1)
    }

    func testAPopRequestLeavesAHiddenListWhereItWasLeft() async throws {
        let probe = Probe()
        let shown = await show(probe, .hiddenListBehindShownList)
        let stack = try XCTUnwrap(shown)
        let lists = try await settledScrollViews(2, in: stack)
        // Subviews are in drawing order, so the hidden list comes first.
        let hidden = lists[0]
        let visible = lists[1]
        for list in lists {
            list.setContentOffset(CGPoint(x: 0, y: Self.top(of: list) + 900), animated: false)
        }

        probe.popRequest += 1
        await wait { abs(visible.contentOffset.y - Self.top(of: visible)) < 1 }

        XCTAssertEqual(visible.contentOffset.y, Self.top(of: visible), accuracy: 1)
        XCTAssertEqual(hidden.contentOffset.y, Self.top(of: hidden) + 900, accuracy: 1)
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
