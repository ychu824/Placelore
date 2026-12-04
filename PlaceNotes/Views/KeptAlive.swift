import SwiftUI

private struct IsOnScreenKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    /// False while a screen is kept alive behind another tab or mode.
    var isOnScreen: Bool {
        get { self[IsOnScreenKey.self] }
        set { self[IsOnScreenKey.self] = newValue }
    }
}

private struct ReturnToScreen: ViewModifier {
    @Environment(\.isOnScreen) private var isOnScreen
    let action: () -> Void

    func body(content: Content) -> some View {
        content.onChange(of: isOnScreen) { _, isOnScreen in
            if isOnScreen {
                action()
            }
        }
    }
}

extension View {
    /// Hides the view without tearing it down, so it keeps its scroll
    /// position, navigation stack and map camera while something else shows.
    func keptAlive(shown isShown: Bool) -> some View {
        opacity(isShown ? 1 : 0)
            .allowsHitTesting(isShown)
            .accessibilityHidden(!isShown)
            .transformEnvironment(\.isOnScreen) { $0 = $0 && isShown }
    }

    /// A kept-alive screen never re-appears, so `onAppear` and `task` do not
    /// run again when it comes back; refresh here instead.
    func onReturnToScreen(perform action: @escaping () -> Void) -> some View {
        modifier(ReturnToScreen(action: action))
    }
}
