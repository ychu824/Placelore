import SwiftUI

/// Softens whatever scrolls behind the floating bar, so rows do not show
/// through the gaps around it.
struct TabBarScrim: View {
    var body: some View {
        Rectangle()
            .fill(.ultraThinMaterial)
            .mask {
                LinearGradient(
                    stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.5)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct TabBarChromeKey: EnvironmentKey {
    static let defaultValue: TabBarChrome? = nil
}

extension EnvironmentValues {
    var tabBarChrome: TabBarChrome? {
        get { self[TabBarChromeKey.self] }
        set { self[TabBarChromeKey.self] = newValue }
    }
}

private struct HidesTabBarScrim: ViewModifier {
    @Environment(\.tabBarChrome) private var chrome
    @Environment(\.isOnScreen) private var isOnScreen
    @State private var screen = UUID()
    @State private var isTopOfItsStack = false

    func body(content: Content) -> some View {
        content
            .onAppear {
                isTopOfItsStack = true
                chrome?.setScrimHidden(isOnScreen, by: screen)
            }
            .onDisappear {
                isTopOfItsStack = false
                chrome?.setScrimHidden(false, by: screen)
            }
            // A kept-alive screen with another pushed over it still hears its
            // tab come back, and the scrim then belongs to the screen on top.
            .onChange(of: isOnScreen) { _, isOnScreen in
                chrome?.setScrimHidden(isOnScreen && isTopOfItsStack, by: screen)
            }
    }
}

extension View {
    /// For screens that are a map edge to edge: the scrim would blur the
    /// bottom of the map for no row to soften.
    func hidesTabBarScrim() -> some View {
        modifier(HidesTabBarScrim())
    }
}
