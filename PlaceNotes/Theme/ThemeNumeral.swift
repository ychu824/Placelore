import SwiftUI
import UIKit

enum ThemeNumeral {
    enum Weight { case medium, bold }

    static func postScriptName(_ weight: Weight) -> String {
        switch weight {
        case .medium: "SpaceGrotesk-Medium"
        case .bold: "SpaceGrotesk-Bold"
        }
    }

    static func baseSize(for style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: 34
        case .title: 28
        case .title2: 22
        case .title3: 20
        case .headline, .body: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        default: 17
        }
    }

    static let installed = FontAvailabilityCache { UIFont(name: $0, size: 12) != nil }

    static func font(_ style: Font.TextStyle, weight: Weight, isAvailable: (String) -> Bool) -> Font {
        let name = postScriptName(weight)
        guard isAvailable(name) else {
            return Font.system(style, design: .rounded).weight(weight == .bold ? .bold : .medium)
        }
        return Font.custom(name, size: baseSize(for: style), relativeTo: style)
    }
}

/// Asking UIKit whether a font is installed walks the font registry, and the
/// numeral font is requested on every render of every row that shows one.
final class FontAvailabilityCache: @unchecked Sendable {
    private let probe: (String) -> Bool
    private let lock = NSLock()
    private var known: [String: Bool] = [:]

    init(probe: @escaping (String) -> Bool) {
        self.probe = probe
    }

    func isAvailable(_ name: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if let answer = known[name] {
            return answer
        }
        let answer = probe(name)
        known[name] = answer
        return answer
    }
}

extension Font {
    static func themeNumeral(_ style: Font.TextStyle, weight: ThemeNumeral.Weight = .bold) -> Font {
        ThemeNumeral.font(style, weight: weight, isAvailable: ThemeNumeral.installed.isAvailable)
    }
}
