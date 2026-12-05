import SwiftUI

/// The date and the tracking status, as the first thing in each Journal
/// mode's scroll view, so they give their room back on scroll.
struct JournalStatusLine: View {
    @State private var showTrackingSheet = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let date = Text(DateText.weekdayAndDay(context.date))
                .font(.subheadline)
                .foregroundStyle(.theme(.textSecondary))
            let chip = TrackingChip { showTrackingSheet = true }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.Spacing.cardGap) {
                    date
                    Spacer(minLength: 0)
                    chip
                }
                VStack(alignment: .leading, spacing: 0) {
                    date
                    chip
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(isPresented: $showTrackingSheet) {
            TrackingSheet()
        }
    }
}
