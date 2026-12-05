import SwiftUI

private struct ShowAllTimeOnMapKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
    /// From the environment and not among the map's arguments: a closure is
    /// never equal to the last one, and the map behind the list would be
    /// drawn again at every letter typed in the search.
    var showAllTimeOnMap: () -> Void {
        get { self[ShowAllTimeOnMapKey.self] }
        set { self[ShowAllTimeOnMapKey.self] = newValue }
    }
}

struct MapEmptyCard: View {
    @Environment(\.isOnScreen) private var isOnScreen
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.clearPlaceFilters) private var clearFilters
    @Environment(\.showAllTimeOnMap) private var showAllTime

    let emptiness: MapEmptiness

    /// The announcement starts again at every return to the screen, and a
    /// reason just heard is no news.
    @State private var announced: MapEmptiness?

    var body: some View {
        VStack(spacing: Theme.Spacing.cardGap) {
            // Over a map too short for all of it, the detail goes and the
            // button stays.
            ViewThatFits(in: .vertical) {
                MapEmptyWords(emptiness: emptiness, showsDetail: true)
                MapEmptyWords(emptiness: emptiness, showsDetail: false)
            }
            if let remedy = emptiness.remedy {
                CardActionButton(title: LocalizedStringKey(remedy.title.key), isProminent: true) {
                    switch remedy {
                    case .clearFilters: clearFilters()
                    case .showAllTime: showAllTime()
                    }
                }
            }
        }
        .padding(Theme.Spacing.cardPadding)
        .themeCard()
        // As the place card comes and goes: the round buttons above move
        // with it and do not pass through it.
        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
        .task(id: isOnScreen ? emptiness : nil) {
            await announce()
        }
    }

    private func announce() async {
        guard isOnScreen, emptiness != announced else { return }
        // On the way back the card still has what it said when it left;
        // the map's own read follows, and a change ends this wait.
        try? await Task.sleep(for: .milliseconds(500))
        guard !Task.isCancelled else { return }
        announced = emptiness
        var message = AttributedString(emptiness.announcement)
        // Over what VoiceOver says of the menu that emptied the map, as the
        // menu closes. It cannot be cut short either, for the few seconds
        // it takes.
        message.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(message).post()
    }
}

private struct MapEmptyWords: View {
    let emptiness: MapEmptiness
    let showsDetail: Bool

    var body: some View {
        VStack(spacing: 4) {
            Label {
                Text(emptiness.title)
            } icon: {
                Image(systemName: emptiness.symbolName)
                    .accessibilityHidden(true)
            }
            .font(.headline)
            .foregroundStyle(.theme(.textPrimary))

            if showsDetail, let detail = emptiness.detail {
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.theme(.textSecondary))
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
