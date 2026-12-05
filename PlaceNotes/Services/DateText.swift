import Foundation

enum DateText {
    static func monthDay(_ date: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        date.formatted(style(locale, timeZone).month(.abbreviated).day())
    }

    static func dayAndTime(_ date: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        date.formatted(style(locale, timeZone).month(.abbreviated).day().hour().minute())
    }

    static func weekdayAndDay(_ date: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        date.formatted(style(locale, timeZone).weekday(.wide).month(.abbreviated).day())
    }

    /// The month in full: whether a voice reads "Dec" as December is up to
    /// the voice.
    static func spokenDay(_ date: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        date.formatted(style(locale, timeZone).weekday(.wide).month(.wide).day())
    }

    static func shortWeekdayAndDay(_ date: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        date.formatted(style(locale, timeZone).weekday(.abbreviated).month(.abbreviated).day())
    }

    static func dayMonthYear(_ date: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        date.formatted(style(locale, timeZone).month(.abbreviated).day().year())
    }

    static func spokenDayMonthYear(_ date: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        date.formatted(style(locale, timeZone).month(.wide).day().year())
    }

    /// The two times of one day, joined the way the language joins them.
    static func timeRange(_ start: Date, _ end: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        (start..<max(start, end)).formatted(
            Date.IntervalFormatStyle(date: .omitted, time: .shortened, locale: locale, timeZone: timeZone)
        )
    }

    /// Two moments on different days, each with its day.
    static func dayAndTimeRange(
        _ start: Date,
        _ end: Date,
        withYear: Bool,
        month: Date.IntervalFormatStyle.Symbol.Month = .abbreviated,
        locale: Locale = .current,
        timeZone: TimeZone = .current
    ) -> String {
        let days = Date.IntervalFormatStyle(locale: locale, timeZone: timeZone).month(month).day().hour().minute()
        return (start..<max(start, end)).formatted(withYear ? days.year() : days)
    }

    static func monthYear(_ date: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        date.formatted(style(locale, timeZone).month(.abbreviated).year())
    }

    static func fullMonthYear(_ date: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        date.formatted(style(locale, timeZone).month(.wide).year())
    }

    static func time(_ date: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        date.formatted(style(locale, timeZone).hour().minute())
    }

    static func month(_ date: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        date.formatted(style(locale, timeZone).month(.abbreviated))
    }

    static func shortWeekday(_ date: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        date.formatted(style(locale, timeZone).weekday(.abbreviated))
    }

    static func narrowWeekday(_ date: Date, locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        date.formatted(style(locale, timeZone).weekday(.narrow))
    }

    /// The day of the month as a bare number, in the locale's digits. The
    /// date format would add a suffix to it in some languages ("2日").
    static func dayNumber(_ date: Date, locale: Locale = .current, calendar: Calendar = .current) -> String {
        calendar.component(.day, from: date).formatted(.number.locale(locale))
    }

    private static func style(_ locale: Locale, _ timeZone: TimeZone) -> Date.FormatStyle {
        Date.FormatStyle(locale: locale, timeZone: timeZone)
    }
}
