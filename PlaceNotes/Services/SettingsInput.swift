import Foundation

/// Reads a number typed into a settings field.
enum SettingsInput {
    /// A number outside `range` becomes the nearest value inside it, so what
    /// the person typed is never dropped without a trace; text that is not a
    /// number gives nil. Decimal digits from any keyboard count: `Int("３０")`
    /// and `Int("٣٠")` are both nil. Other numerals do not: 十 is ten, not a
    /// digit, and reading it as one turns 三十 into 40.
    static func clampedValue(_ text: String, in range: ClosedRange<Int>) -> Int? {
        var digits = Substring(text.trimmingCharacters(in: .whitespacesAndNewlines))
        let isNegative = digits.first == "-"
        if isNegative || digits.first == "+" {
            digits = digits.dropFirst()
        }
        guard !digits.isEmpty else { return nil }

        var value = 0
        var isTooLargeToHold = false
        for scalar in digits.unicodeScalars {
            guard scalar.properties.numericType == .decimal,
                  let digit = scalar.properties.numericValue.map({ Int($0) }) else { return nil }
            let (tens, tensOverflow) = value.multipliedReportingOverflow(by: 10)
            let (sum, sumOverflow) = tens.addingReportingOverflow(digit)
            if tensOverflow || sumOverflow {
                isTooLargeToHold = true
            } else {
                value = sum
            }
        }
        if isTooLargeToHold {
            return isNegative ? range.lowerBound : range.upperBound
        }
        return min(max(isNegative ? -value : value, range.lowerBound), range.upperBound)
    }
}
