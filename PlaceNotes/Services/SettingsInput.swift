import Foundation

/// Reads a number typed into a settings field.
enum SettingsInput {
    /// A number outside `range` becomes the nearest value inside it, so what
    /// the person typed is never dropped without a trace; text that is not a
    /// number gives nil. Digits from any keyboard count: `Int("３０")` and
    /// `Int("٣٠")` are both nil.
    static func clampedValue(_ text: String, in range: ClosedRange<Int>) -> Int? {
        var digits = Substring(text.trimmingCharacters(in: .whitespacesAndNewlines))
        let isNegative = digits.first == "-"
        if isNegative || digits.first == "+" {
            digits = digits.dropFirst()
        }
        guard !digits.isEmpty else { return nil }

        var value = 0
        for character in digits {
            guard let digit = character.wholeNumberValue else { return nil }
            let (tens, tensOverflow) = value.multipliedReportingOverflow(by: 10)
            let (sum, sumOverflow) = tens.addingReportingOverflow(digit)
            if tensOverflow || sumOverflow {
                return isNegative ? range.lowerBound : range.upperBound
            }
            value = sum
        }
        return min(max(isNegative ? -value : value, range.lowerBound), range.upperBound)
    }
}
