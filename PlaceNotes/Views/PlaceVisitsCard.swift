import SwiftUI
import SwiftData

/// The latest stays of a place, on its screen, and the way to all of them.
struct PlaceVisitsCard: View {
    static let shownCount = 3

    let place: Place
    /// Handed in and not read here: on iOS 17 a stay added to the place
    /// tells no one, and a card given the same place again is not drawn
    /// again.
    let visits: [Visit]

    var body: some View {
        if !visits.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Spacing.small) {
                PlaceVisitsHeader(place: place, count: visits.count)

                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(visits.prefix(Self.shownCount).enumerated()), id: \.element.id) { index, visit in
                        if index > 0 {
                            Divider()
                        }
                        PlaceVisitRow(visit: visit)
                            .padding(.vertical, Theme.Spacing.small)
                    }
                }
                .padding(.horizontal, Theme.Spacing.cardPadding)
                .padding(.vertical, 4)
                .themeCard(radius: Theme.Radius.tile)
            }
        }
    }
}

private struct PlaceVisitsHeader: View {
    let place: Place
    let count: Int

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.small) {
                title
                Spacer(minLength: 0)
                seeAll
            }
            VStack(alignment: .leading, spacing: 0) {
                title
                seeAll
            }
        }
    }

    private var title: some View {
        Text("Visit history")
            .font(.headline)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private var seeAll: some View {
        if count > PlaceVisitsCard.shownCount {
            NavigationLink {
                PlaceVisitsList(place: place)
            } label: {
                Text("See all \(count)")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.theme(.accent))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// One stay: when it was, and how long.
struct PlaceVisitRow: View {
    let visit: Visit

    var body: some View {
        // A stay deleted elsewhere draws its row again before the list has
        // let go of it.
        if visit.isLive {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.small) {
                    when
                        .lineLimit(1)
                    Spacer(minLength: Theme.Spacing.small)
                    VisitDuration(visit: visit, cap: nil)
                }
                VStack(alignment: .leading, spacing: 2) {
                    when
                    VisitDuration(visit: visit, cap: nil)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }

    private var when: some View {
        Text(PlaceVisits.whenText(for: visit))
            .font(.subheadline)
            .foregroundStyle(.theme(.textPrimary))
    }
}

/// Every stay of a place, newest first.
struct PlaceVisitsList: View {
    let place: Place

    /// A stay deleted in another tab: the list is read again when its tab
    /// comes back.
    @State private var returns = 0

    var body: some View {
        PlaceVisitsYears(place: place, returns: returns)
            .background(.theme(.background))
            .navigationTitle("Visit history")
            .navigationBarTitleDisplayMode(.inline)
            .onReturnToScreen {
                returns += 1
            }
    }
}

/// Apart from the screen itself, which holds no query: the place's screen
/// builds this one each time it is drawn, a query built with it counts as
/// changed each time, and the two screens then draw each other without end.
private struct PlaceVisitsYears: View {
    let place: Place
    let returns: Int

    /// Read for its updates alone. On iOS 17 a stay added to the place, or
    /// deleted from it, tells no one, and the list would go on showing the
    /// stays it opened with.
    @Query private var stored: [Place]

    init(place: Place, returns: Int) {
        self.place = place
        self.returns = returns
        let id = place.persistentModelID
        _stored = Query(filter: #Predicate<Place> { $0.persistentModelID == id })
    }

    var body: some View {
        let _ = stored.count
        if place.isLive {
            List {
                ForEach(PlaceVisits.byYear(PlaceVisits.newestFirst(of: place))) { year in
                    Section {
                        ForEach(year.visits) { visit in
                            PlaceVisitRow(visit: visit)
                        }
                    } header: {
                        Text(year.title)
                    }
                    .themeListRow()
                }
            }
            .listStyle(.insetGrouped)
            .themeListGround()
        } else {
            ContentUnavailableView("Place unavailable", systemImage: "mappin.slash")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
