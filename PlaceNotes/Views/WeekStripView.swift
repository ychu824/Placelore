import SwiftUI

/// The calendar week as seven days in a row. A dot says how many stays
/// arrived on a day, and the day opens its route.
struct WeekStripView: View {
    let days: [WeekStripDay]
    let onSelect: (Date) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(days) { day in
                WeekStripCell(day: day) {
                    onSelect(day.date)
                }
            }
        }
        .padding(Theme.Spacing.small)
        .themeCard()
        // Seven columns share the width. Past this size a column on a narrow
        // phone no longer holds the weekday and a two-digit day.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

private struct WeekStripCell: View {
    let day: WeekStripDay
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                ViewThatFits(in: .horizontal) {
                    Text(DateText.shortWeekday(day.date))
                    Text(DateText.narrowWeekday(day.date))
                }
                .font(.caption2.weight(.semibold))
                .textCase(.uppercase)
                .lineLimit(1)
                .foregroundStyle(.theme(.textSecondary))

                Text(DateText.dayNumber(day.date))
                    // Bold counts as large text, which the dark circle needs
                    // under its number.
                    .font(.themeNumeral(.callout, weight: day.isToday ? .bold : .medium))
                    .foregroundStyle(.theme(day.isToday ? .onAccent : .textPrimary))
                    .padding(4)
                    .frame(minWidth: 32, minHeight: 32)
                    .background {
                        if day.isToday {
                            Circle().fill(.theme(.accentSolid))
                        }
                    }

                WeekStripDot(level: day.level)
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
            // A plain button does not dim itself while disabled.
            .opacity(day.isFuture ? 0.45 : 1)
        }
        .buttonStyle(.plain)
        .disabled(day.isFuture)
        .accessibilityLabel(Text(verbatim: WeekStrip.spokenLabel(for: day)))
        .accessibilityValue(day.isFuture ? Text(verbatim: "") : Text("\(day.stayCount) stays"))
        .accessibilityHint(day.isFuture ? Text(verbatim: "") : Text("Opens the route for this day"))
    }
}

private struct WeekStripDot: View {
    let level: WeekStripDay.Level

    private var diameter: CGFloat {
        switch level {
        case .empty: 0
        case .few: 6
        case .many: 10
        }
    }

    var body: some View {
        Circle()
            .fill(.theme(.accent))
            .frame(width: diameter, height: diameter)
            // The largest dot's room for every day, so the row keeps its
            // height. From the top, so every dot is as far from its number.
            .frame(width: 10, height: 10, alignment: .top)
            .accessibilityHidden(true)
    }
}
