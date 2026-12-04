import SwiftUI

struct JournalView: View {
    @AppStorage("journalMode") private var mode = JournalMode.timeline
    @EnvironmentObject var capture: CaptureRequester

    var body: some View {
        VStack(spacing: Theme.Spacing.cardGap) {
            Picker("View", selection: $mode) {
                ForEach(JournalMode.allCases, id: \.self) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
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
            if #available(iOS 26.0, *) {
                ToolbarItem(placement: .topBarLeading) { dateLine }
                    .sharedBackgroundVisibility(.hidden)
            } else {
                ToolbarItem(placement: .topBarLeading) { dateLine }
            }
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
        .overlay(alignment: .bottomTrailing) { captureButton }
    }

    private var dateLine: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            Text(DateText.weekdayAndDay(context.date))
                .font(.caption)
                .foregroundStyle(.theme(.textSecondary))
                .fixedSize()
        }
    }

    private var captureButton: some View {
        Button {
            Task { await capture.request() }
        } label: {
            Image(systemName: "camera.fill")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.theme(.onAccent))
                .frame(width: 56, height: 56)
                .background(.theme(.accent), in: Circle())
                .shadow(radius: 4, y: 2)
        }
        .buttonStyle(.plain)
        .padding(.trailing, 20)
        .padding(.bottom, 16)
        .accessibilityLabel("Capture photo")
    }
}
