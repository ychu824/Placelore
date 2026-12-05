import Foundation

struct HeatPalette: Equatable {
    let edge: ThemeColor
    let fill: ThemeColor
    let text: ThemeColor
}

extension FlameIntensity {
    var palette: HeatPalette? {
        switch self {
        case .none: nil
        case .warm: HeatPalette(edge: .heatWarm, fill: .heatWarmFill, text: .heatWarmText)
        case .hot: HeatPalette(edge: .heatHot, fill: .heatHotFill, text: .heatHotText)
        case .blazing: HeatPalette(edge: .heatBlazing, fill: .heatBlazingFill, text: .heatBlazingText)
        }
    }
}

enum HeatMotion {
    static func pulses(_ intensity: FlameIntensity, reduceMotion: Bool, isOnScreen: Bool) -> Bool {
        intensity == .blazing && !reduceMotion && isOnScreen
    }
}
