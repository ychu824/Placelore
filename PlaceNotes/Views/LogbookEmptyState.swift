import SwiftUI

/// Its own view so that the tracking state, which changes every second
/// while paused, redraws this and not the list it sits in.
struct LogbookEmptyState: View {
    @EnvironmentObject private var trackingViewModel: TrackingViewModel

    var body: some View {
        VStack(spacing: Theme.Spacing.cardGap) {
            // Its own action slot stretches a button to the height of the
            // row it is given; the button sits under it instead.
            ContentUnavailableView(
                "No Visits Yet",
                systemImage: "book.closed",
                description: Text("Your logbook will fill up as you visit places with tracking enabled.")
            )
            .fixedSize(horizontal: false, vertical: true)

            if trackingViewModel.trackingManager.state.status == .disabled {
                Button {
                    trackingViewModel.enable()
                } label: {
                    Label("Enable Tracking", systemImage: "location.fill")
                        .themeProminentLabel()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
        }
    }
}
