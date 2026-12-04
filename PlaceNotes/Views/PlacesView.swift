import SwiftUI

struct PlacesView: View {
    @State private var shell = PlacesShellState()
    @State private var searchText = ""
    @State private var isSearching = false
    @State private var showFilters = false
    @State private var filters = PlaceFilters()

    private var mode: Binding<PlacesMode> {
        Binding(get: { shell.mode }, set: { shell.select($0) })
    }

    var body: some View {
        ZStack {
            if shell.mapWasShown {
                FrequentPlacesMapView()
                    .shown(shell.mode == .map)
            }
            PlacesList(searchText: searchText, showFilters: showFilters, filters: $filters)
                .shown(shell.mode == .list)
        }
        .navigationTitle(Text("tab.places"))
        .navigationBarTitleDisplayMode(.inline)
        .searchable(
            text: $searchText,
            isPresented: $isSearching,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "Name, category, city, or state"
        )
        .onChange(of: isSearching) { _, active in
            if active {
                shell.searchBecameActive()
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if shell.mode == .list {
                    Button {
                        withAnimation {
                            showFilters.toggle()
                        }
                    } label: {
                        Image(systemName: filters.isActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                    }
                    .accessibilityLabel("Filters")
                }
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

private extension View {
    /// Keeps a mode's view alive while the other mode is on screen, so the
    /// map does not rebuild or lose its camera.
    func shown(_ isShown: Bool) -> some View {
        opacity(isShown ? 1 : 0)
            .allowsHitTesting(isShown)
            .accessibilityHidden(!isShown)
    }
}
