import SwiftUI
import XCTest
@testable import PlaceNotes

@MainActor
final class FloatingTabBarHitTests: XCTestCase {

    private struct Harness: View {
        var body: some View {
            List(0..<200, id: \.self) { Text("Row \($0)") }
                .overlay(alignment: .bottom) {
                    FloatingTabBar(selection: .journal, canCapture: true, onTap: { _ in }, onCapture: {})
                }
        }
    }

    private var window: UIWindow?

    override func tearDown() async throws {
        window?.isHidden = true
        window = nil
        try await super.tearDown()
    }

    private func show() async throws -> UIWindow {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let window = scene.map(UIWindow.init(windowScene:)) ?? UIWindow(frame: UIScreen.main.bounds)
        window.rootViewController = UIHostingController(rootView: Harness())
        window.makeKeyAndVisible()
        self.window = window
        for _ in 0..<100 where Self.list(in: window)?.visibleCells.isEmpty != false {
            try await Task.sleep(for: .milliseconds(50))
        }
        return window
    }

    private static func list(in view: UIView) -> UICollectionView? {
        if let list = view as? UICollectionView {
            return list
        }
        for subview in view.subviews {
            if let list = list(in: subview) {
                return list
            }
        }
        return nil
    }

    private static func isInsideAList(_ view: UIView?) -> Bool {
        var current = view
        while let candidate = current {
            if candidate is UICollectionView {
                return true
            }
            current = candidate.superview
        }
        return false
    }

    func testATapAboveTheBarReachesTheRows() async throws {
        let window = try await show()
        let point = CGPoint(x: window.bounds.midX, y: window.bounds.midY)

        XCTAssertTrue(Self.isInsideAList(window.hitTest(point, with: nil)))
    }

    func testATapBetweenTheTabsAndTheCaptureButtonStopsAtTheBar() async throws {
        let window = try await show()
        let barMidY = window.bounds.maxY - window.safeAreaInsets.bottom - FloatingTabBar.height / 2
        let gap = CGPoint(x: window.bounds.maxX - 20 - 56 - 6, y: barMidY)

        XCTAssertFalse(Self.isInsideAList(window.hitTest(gap, with: nil)))
    }

    /// The margin outside the bar is where a back swipe starts; the bar must
    /// not claim it.
    func testATapInTheMarginBesideTheBarReachesWhatIsBehind() async throws {
        let window = try await show()
        let barMidY = window.bounds.maxY - window.safeAreaInsets.bottom - FloatingTabBar.height / 2

        for x in [8, window.bounds.maxX - 8] {
            let margin = CGPoint(x: x, y: barMidY)
            XCTAssertTrue(Self.isInsideAList(window.hitTest(margin, with: nil)), "x = \(x)")
        }
    }
}
