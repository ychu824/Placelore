import SwiftUI
import SwiftData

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
        let now = Date()
        if place.isLive {
            List {
                ForEach(PlaceVisits.byYear(PlaceVisits.newestFirst(of: place))) { year in
                    Section {
                        // By the store's own identifier: the `id` of a stay
                        // is read from the store, and a deleted one has
                        // none.
                        ForEach(year.visits, id: \.persistentModelID) { visit in
                            PlaceVisitRow(visit: visit, now: now)
                        }
                    } header: {
                        Text(year.title)
                            .logbookHeader()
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
