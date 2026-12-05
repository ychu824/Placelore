import SwiftUI
import SwiftData

/// The foot of a map: its round buttons, and under them the card of the
/// place whose pin is selected.
struct MapFoot<Controls: View, Rest: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let place: Place?
    let onOpen: (Place) -> Void
    let onAddNote: (Place) -> Void
    let onClose: () -> Void
    @ViewBuilder let controls: Controls
    /// What the foot holds while no place is selected.
    @ViewBuilder let rest: Rest

    init(
        place: Place?,
        onOpen: @escaping (Place) -> Void,
        onAddNote: @escaping (Place) -> Void,
        onClose: @escaping () -> Void,
        @ViewBuilder controls: () -> Controls,
        @ViewBuilder rest: () -> Rest
    ) {
        self.place = place
        self.onOpen = onOpen
        self.onAddNote = onAddNote
        self.onClose = onClose
        self.controls = controls()
        self.rest = rest()
    }

    /// The card, or what the foot holds without one, has the height the map
    /// leaves it. Past this size it does not fit over the map of a small
    /// phone, and the round buttons above it grow into what the map shows.
    private static var largestCardText: DynamicTypeSize { .accessibility2 }

    var body: some View {
        // The place can be deleted while its pin is selected.
        let shown = place.flatMap { $0.isLive ? $0 : nil }
        VStack(spacing: Theme.Spacing.cardGap) {
            HStack(alignment: .bottom) {
                // A tap on the map closes the card too, but not for VoiceOver,
                // and not for a place picked from a cluster's list: it has no
                // pin of its own for the map to deselect.
                if shown != nil {
                    MapRoundButton(systemImage: "xmark", label: "Close place card", action: onClose)
                        .transition(.opacity)
                }
                Spacer(minLength: 0)
                controls
            }
            .padding(.horizontal, 4)
            .dynamicTypeSize(...Self.largestCardText)

            if let shown {
                PlaceCard(place: shown, onOpen: { onOpen(shown) }, onAddNote: { onAddNote(shown) })
                    .dynamicTypeSize(...Self.largestCardText)
                    .accessibilityAction(.escape, onClose)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            } else {
                rest
                    .dynamicTypeSize(...Self.largestCardText)
            }
        }
        .padding(.horizontal, Theme.Spacing.cardGap)
        .padding(.bottom, Theme.Spacing.cardGap)
        // Never taller than the room there is: a foot that outgrew it would
        // be centred on it, with its last button under the tab bar.
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .bottom)
        .animation(.snappy(duration: 0.25), value: shown?.persistentModelID)
    }
}

extension MapFoot where Rest == EmptyView {
    init(
        place: Place?,
        onOpen: @escaping (Place) -> Void,
        onAddNote: @escaping (Place) -> Void,
        onClose: @escaping () -> Void,
        @ViewBuilder controls: () -> Controls
    ) {
        self.init(place: place, onOpen: onOpen, onAddNote: onAddNote, onClose: onClose, controls: controls) {
            EmptyView()
        }
    }
}

struct MapRoundButton: View {
    let systemImage: String
    let label: LocalizedStringKey
    var isSelected = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(.theme(.accent))
                // One size of circle, whatever the symbol.
                .frame(minWidth: 24, minHeight: 24)
                .padding(12)
                .background(
                    Circle()
                        .fill(.theme(.surface))
                        .shadow(color: .theme(.cardShadow), radius: 12, x: 0, y: 4)
                )
                .overlay(Circle().strokeBorder(.theme(.cardBorder), lineWidth: 1))
        }
        .accessibilityLabel(Text(label))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
