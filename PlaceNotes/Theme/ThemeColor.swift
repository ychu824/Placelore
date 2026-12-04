import SwiftUI
import UIKit

enum ThemeColor: String, CaseIterable {
    case background = "ThemeBackground"
    case surface = "ThemeSurface"
    case fill = "ThemeFill"
    case hairline = "ThemeHairline"
    case cardBorder = "ThemeCardBorder"
    case cardShadow = "ThemeCardShadow"
    case textPrimary = "ThemeTextPrimary"
    case textSecondary = "ThemeTextSecondary"
    case accent = "AccentColor"
    case onAccent = "ThemeOnAccent"
    case heatWarm = "ThemeHeatWarm"
    case heatHot = "ThemeHeatHot"
    case heatBlazing = "ThemeHeatBlazing"
    case heatWarmFill = "ThemeHeatWarmFill"
    case heatWarmText = "ThemeHeatWarmText"
    case heatHotFill = "ThemeHeatHotFill"
    case heatHotText = "ThemeHeatHotText"
    case heatBlazingFill = "ThemeHeatBlazingFill"
    case heatBlazingText = "ThemeHeatBlazingText"

    var color: Color { Color(rawValue) }
    var uiColor: UIColor? { UIColor(named: rawValue) }
}

extension ShapeStyle where Self == Color {
    static func theme(_ token: ThemeColor) -> Color { token.color }
}
