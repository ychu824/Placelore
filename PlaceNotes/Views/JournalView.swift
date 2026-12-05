import SwiftUI

struct JournalView: View {
    @AppStorage("journalMode") private var mode = JournalMode.timeline
    @State private var shownModes: Set<JournalMode> = []

    var body: some View {
        ZStack {
            if isAlive(.timeline) {
                LogbookTimeline()
                    .keptAlive(shown: mode == .timeline)
            }
            if isAlive(.photos) {
                JournalPhotoFeed()
                    .keptAlive(shown: mode == .photos)
            }
        }
        .onChange(of: mode, initial: true) { _, mode in
            shownModes.insert(mode)
        }
        .background(.theme(.background))
        .navigationTitle(Text("tab.journal"))
        // A large title follows one scroll view, and there are two here:
        // behind Photos it kept the state the timeline had left it in.
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // The switch has to stay in reach while the status line scrolls
            // away, and its width is known. The date and the tracking status
            // are not: in the bar they hung it at large text sizes.
            ToolbarItemGroup(placement: .topBarTrailing) {
                Picker("View", selection: $mode) {
                    ForEach(JournalMode.allCases, id: \.self) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                NavigationLink {
                    SettingsView()
                } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel("Settings")
            }
        }
    }

    /// A mode is built the first time it shows and then kept, with its
    /// scroll position, behind the other.
    private func isAlive(_ candidate: JournalMode) -> Bool {
        mode == candidate || shownModes.contains(candidate)
    }
}
