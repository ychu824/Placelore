import SwiftUI

/// The system draws a white label on `.borderedProminent`, which is unreadable
/// on the light dark-mode accent.
private struct ThemeProminentLabel: ViewModifier {
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        content.foregroundStyle(isEnabled ? AnyShapeStyle(Color.theme(.onAccent)) : AnyShapeStyle(.tertiary))
    }
}

extension View {
    func themeProminentLabel() -> some View {
        modifier(ThemeProminentLabel())
    }
}
