import SwiftUI

struct JournalView: View {
    @AppStorage("journalMode") private var mode = JournalMode.timeline
    @State private var showTrackingSheet = false

    var body: some View {
        VStack(spacing: Theme.Spacing.cardGap) {
            VStack(alignment: .leading, spacing: Theme.Spacing.small) {
                statusLine
                Picker("View", selection: $mode) {
                    ForEach(JournalMode.allCases, id: \.self) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
            }
            .padding(.horizontal)

            switch mode {
            case .timeline:
                CurrentlyAtCard()
                LogbookTimeline()
            case .photos:
                JournalPhotoFeed()
            }
        }
        .background(.theme(.background))
        .navigationTitle(Text("tab.journal"))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    SettingsView()
                } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("Settings")
            }
        }
        .sheet(isPresented: $showTrackingSheet) {
            TrackingSheet()
        }
    }

    // The tracking status grows with a paused countdown and with the text
    // size. A bar item wider than its bar either loops the bar's layout or
    // drops into an overflow menu, taking the gear with it, so the status
    // sits in the content and only the gear is in the bar.
    private var statusLine: some View {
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
        // Both were drawn as bar items, which do not scale at all; pinned
        // above the timeline they stop growing where the tab labels do.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}
