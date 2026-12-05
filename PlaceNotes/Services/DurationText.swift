import Foundation

enum DurationText {
    static func short(minutes: Int, bundle: Bundle = .main) -> String {
        let total = max(0, minutes)
        let hours = total / 60
        let remainder = total % 60
        guard hours > 0 else {
            return String(localized: "\(remainder)m", bundle: bundle)
        }
        return remainder > 0
            ? String(localized: "\(hours)h \(remainder)m", bundle: bundle)
            : String(localized: "\(hours)h", bundle: bundle)
    }

    /// The same span in whole words, for VoiceOver: "1h 12m" is read out
    /// letter by letter, or as meters.
    static func spoken(minutes: Int, locale: Locale = .current) -> String {
        Duration.seconds(max(0, minutes) * 60).formatted(
            .units(allowed: [.hours, .minutes], width: .wide).locale(locale)
        )
    }
}
