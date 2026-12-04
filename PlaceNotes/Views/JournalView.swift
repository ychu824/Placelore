import SwiftUI

struct JournalView: View {
    @AppStorage("journalMode") private var mode = JournalMode.timeline

    var body: some View {
        VStack(spacing: Theme.Spacing.cardGap) {
            VStack(alignment: .leading, spacing: 8) {
                dateLine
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
                TrackingChip()
            }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    SettingsView()
                } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("Settings")
            }
        }
    }

    private var dateLine: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            Text(DateText.weekdayAndDay(context.date))
                .font(.subheadline)
                .foregroundStyle(.theme(.textSecondary))
        }
    }
}
