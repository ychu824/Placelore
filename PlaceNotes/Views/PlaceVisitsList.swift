import SwiftUI
import SwiftData

struct PlaceVisitsList: View {
    @Environment(\.isOnScreen) private var isOnScreen
    @Environment(\.scenePhase) private var scenePhase
    let place: Place

    /// A stay deleted in another tab, and a year that ended: the list is
    /// read again when its tab comes back, the app does, or the day
    /// changes.
    @State private var redraws = 0

    var body: some View {
        PlaceVisitsYears(place: place, redraws: redraws)
            .background(.theme(.background))
            .navigationTitle("Visit history")
            .navigationBarTitleDisplayMode(.inline)
            .onReturnToScreen {
                redraws += 1
            }
            // A stay of this year is written without its year, and the
            // year can end while the list is open or the app is away.
            .onChange(of: scenePhase) { _, phase in
                if phase == .active, isOnScreen {
                    redraws += 1
                }
            }
            .onReceive(DayChanges.publisher) { _ in
                if isOnScreen {
                    redraws += 1
                }
            }
    }
}

/// Apart from the screen itself, which holds no query: the place's screen
/// builds this one each time it is drawn, a query built with it counts as
/// changed each time, and the two screens then draw each other without end.
private struct PlaceVisitsYears: View {
    let place: Place
    let redraws: Int

    /// Read for its updates alone. On iOS 17 a stay added to the place, or
    /// deleted from it, tells no one, and the list would go on showing the
    /// stays it opened with.
    @Query private var stored: [Place]

    init(place: Place, redraws: Int) {
        self.place = place
        self.redraws = redraws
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
