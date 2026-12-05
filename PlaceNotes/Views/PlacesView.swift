import SwiftUI

struct PlacesView: View {
    @State private var shell = PlacesShellState()

    private var mode: Binding<PlacesMode> {
        Binding(get: { shell.mode }, set: { shell.select($0) })
    }

    private var isSearching: Binding<Bool> {
        Binding(get: { shell.isSearching }, set: { shell.setSearching($0) })
    }

    var body: some View {
        ZStack {
            if shell.mapWasShown {
                FrequentPlacesMapView(filters: shell.filters, range: shell.mapRange)
                    .keptAlive(shown: shell.mode == .map)
                    .zIndex(shell.mode == .map ? 1 : 0)
            }
            PlacesList()
                .equatable()
                .environment(
                    \.placesListQuery,
                    PlacesListQuery(
                        searchText: shell.searchText,
                        sort: shell.sort,
                        filters: shell.filters,
                        isSearching: shell.isSearching
                    )
                )
                .keptAlive(shown: shell.mode == .list)
                .zIndex(shell.mode == .list ? 1 : 0)
        }
        .environment(\.clearPlaceFilters) { shell.filters = PlaceFilters() }
        .environment(\.showAllTimeOnMap) { shell.mapRange = .allTime }
        .navigationTitle(Text("tab.places"))
        .navigationBarTitleDisplayMode(.inline)
        .searchable(
            text: $shell.searchText,
            isPresented: isSearching,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "Places and notes"
        )
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                PlacesFilterMenu(
                    sort: $shell.sort,
                    filters: $shell.filters,
                    range: $shell.mapRange,
                    mode: shell.mode
                )
                Picker("View", selection: mode) {
                    ForEach(PlacesMode.allCases, id: \.self) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
            }
        }
    }
}
