import SwiftUI

extension View {
    func themeCard(radius: CGFloat = Theme.Radius.card) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(
            shape
                .fill(.theme(.surface))
                .shadow(color: .theme(.cardShadow), radius: 12, x: 0, y: 4)
        )
        .overlay(shape.strokeBorder(.theme(.cardBorder), lineWidth: 1))
    }

    func themeListGround() -> some View {
        scrollContentBackground(.hidden)
            .background(.theme(.background))
    }

    func themeListRow() -> some View {
        listRowBackground(Color.theme(.surface))
    }
}
