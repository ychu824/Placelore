import SwiftUI
import XCTest
@testable import PlaceNotes

@MainActor
final class TabRootTests: XCTestCase {

    private final class Probe: ObservableObject {
        @Published var popRequest = 0
        @Published var isPushed = false
    }

    private struct Harness: View {
        @ObservedObject var probe: Probe

        var body: some View {
            TabRoot(popRequest: probe.popRequest) {
                Text("Root")
                    .navigationDestination(isPresented: $probe.isPushed) {
                        Text("Pushed")
                    }
            }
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
            return stack != nil
        }
        try? await Task.sleep(for: .milliseconds(200))
        return stack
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
        for _ in 0..<80 where !condition() {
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

        probe.isPushed = true
        await wait { stack.viewControllers.count == 2 }
        XCTAssertEqual(stack.viewControllers.count, 2)

        probe.popRequest += 1
        await wait { stack.viewControllers.count == 1 && !probe.isPushed }
        XCTAssertEqual(stack.viewControllers.count, 1)
        XCTAssertFalse(probe.isPushed, "the binding that pushed the screen follows the pop")
    }
}
