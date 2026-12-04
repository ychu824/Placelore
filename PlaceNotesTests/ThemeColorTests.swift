import XCTest
import UIKit
@testable import PlaceNotes

final class ThemeColorTests: XCTestCase {

    private struct Expected {
        let light: UInt32
        let dark: UInt32
        var lightAlpha: CGFloat = 1
        var darkAlpha: CGFloat = 1
    }

    private let table: [ThemeColor: Expected] = [
        .background: Expected(light: 0xF2F2F7, dark: 0x0B1017),
        .surface: Expected(light: 0xFFFFFF, dark: 0x141B26),
        .fill: Expected(light: 0xEFEFF4, dark: 0x1B2431),
        .hairline: Expected(light: 0xE5E5EA, dark: 0x2A3648),
        .cardBorder: Expected(light: 0x000000, dark: 0x2A3648, lightAlpha: 0),
        .cardShadow: Expected(light: 0x000000, dark: 0x000000, lightAlpha: 0.05, darkAlpha: 0),
        .textPrimary: Expected(light: 0x1C1C1E, dark: 0xE8EDF4),
        .textSecondary: Expected(light: 0x5E5E66, dark: 0x9AA7B8),
        .accent: Expected(light: 0x0A64D2, dark: 0x6FD3FF),
        .accentSolid: Expected(light: 0x0A64D2, dark: 0x1F6FEB),
        .onAccent: Expected(light: 0xFFFFFF, dark: 0x07121C),
        .heatWarm: Expected(light: 0xF5A524, dark: 0xD9A441),
        .heatHot: Expected(light: 0xF97316, dark: 0xFF8A3D),
        .heatBlazing: Expected(light: 0xE5371B, dark: 0xFF5A3C),
        .heatWarmFill: Expected(light: 0xFFF3D6, dark: 0x1B1A14),
        .heatWarmText: Expected(light: 0x7A4A00, dark: 0xF2C879),
        .heatHotFill: Expected(light: 0xFFEAD9, dark: 0x21170F),
        .heatHotText: Expected(light: 0x9A3412, dark: 0xFFB884),
        .heatBlazingFill: Expected(light: 0xFFE0D9, dark: 0x2A1410),
        .heatBlazingText: Expected(light: 0x7A1A0C, dark: 0xFFC9BC),
    ]

    private func rgba(_ token: ThemeColor, _ style: UIUserInterfaceStyle) throws -> (hex: UInt32, alpha: CGFloat) {
        let color = try XCTUnwrap(token.uiColor, "no colour set named \(token.rawValue)")
            .resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        let hex = UInt32((r * 255).rounded()) << 16 | UInt32((g * 255).rounded()) << 8 | UInt32((b * 255).rounded())
        return (hex, a)
    }

    private func luminance(_ hex: UInt32) -> Double {
        func channel(_ value: UInt32) -> Double {
            let c = Double(value) / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(hex >> 16 & 0xFF) + 0.7152 * channel(hex >> 8 & 0xFF) + 0.0722 * channel(hex & 0xFF)
    }

    private func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        let (hi, lo) = (max(luminance(a), luminance(b)), min(luminance(a), luminance(b)))
        return (hi + 0.05) / (lo + 0.05)
    }

    func testEveryTokenHasAColourSet() {
        XCTAssertEqual(table.count, ThemeColor.allCases.count)
        for token in ThemeColor.allCases {
            XCTAssertNotNil(token.uiColor, "no colour set named \(token.rawValue)")
        }
    }

    func testAccentTokenIsTheAppWideAccent() {
        XCTAssertEqual(
            Bundle.main.object(forInfoDictionaryKey: "NSAccentColorName") as? String,
            ThemeColor.accent.rawValue
        )
    }

    func testTokensMatchTheSpecInLightAndDark() throws {
        for (token, expected) in table {
            let light = try rgba(token, .light)
            let dark = try rgba(token, .dark)
            XCTAssertEqual(light.alpha, expected.lightAlpha, accuracy: 0.005, "\(token) light alpha")
            XCTAssertEqual(dark.alpha, expected.darkAlpha, accuracy: 0.005, "\(token) dark alpha")
            if expected.lightAlpha > 0 { XCTAssertEqual(light.hex, expected.light, "\(token) light") }
            if expected.darkAlpha > 0 { XCTAssertEqual(dark.hex, expected.dark, "\(token) dark") }
        }
    }

    func testWhiteLabelsMeetContrastOnTheSolidAccent() throws {
        for style in [UIUserInterfaceStyle.light, .dark] {
            let ratio = contrast(0xFFFFFF, try rgba(.accentSolid, style).hex)
            XCTAssertGreaterThanOrEqual(ratio, 4.5, "white on accentSolid, style \(style.rawValue)")
        }
    }

    func testTextMeetsContrastOnEveryGround() throws {
        var pairs: [(ThemeColor, ThemeColor)] = [
            (.onAccent, .accent),
            (.heatWarmText, .heatWarmFill),
            (.heatHotText, .heatHotFill),
            (.heatBlazingText, .heatBlazingFill),
        ]
        for text in [ThemeColor.textPrimary, .textSecondary, .accent] {
            for ground in [ThemeColor.background, .surface, .fill] {
                pairs.append((text, ground))
            }
        }
        for style in [UIUserInterfaceStyle.light, .dark] {
            for (text, ground) in pairs {
                let ratio = contrast(try rgba(text, style).hex, try rgba(ground, style).hex)
                XCTAssertGreaterThanOrEqual(ratio, 4.5, "\(text) on \(ground), style \(style.rawValue)")
            }
        }
    }
}
