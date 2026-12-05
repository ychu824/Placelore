import SwiftUI
import SwiftData

/// One control for both modes: the filters narrow the list and the map
/// alike. Sort is the list's alone, so the map does not offer it.
struct PlacesFilterMenu: View {
    @Query private var places: [Place]

    @Binding var sort: PlaceSort
    @Binding var filters: PlaceFilters
    let showsSort: Bool

    var body: some View {
        let options = PlaceFilters.options(for: places)

        Menu {
            if showsSort {
                Section("Sort") {
                    Picker("Sort", selection: $sort) {
                        ForEach(PlaceSort.allCases, id: \.self) { sort in
                            Text(sort.title).tag(sort)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
            }

            Section("Filters") {
                PlacesFilterChoice(
                    title: "Category",
                    systemImage: "tag",
                    selection: $filters.category,
                    options: options.categories,
                    display: { PlaceCategorizer.localizedLabel(for: $0) }
                )
                PlacesFilterChoice(title: "City", systemImage: "building.2", selection: $filters.city, options: options.cities)
                PlacesFilterChoice(title: "State", systemImage: "map", selection: $filters.state, options: options.states)

                if filters.isActive {
                    Button("Clear filters", systemImage: "xmark.circle", role: .destructive) {
                        filters = PlaceFilters()
                    }
                }
            }
        } label: {
            Image(systemName: filters.isActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }
        .accessibilityLabel(showsSort ? Text("Sort and filter") : Text("Filters"))
        // "On" and "Off" would read as a switch, which a menu is not.
        .accessibilityValue(filters.isActive ? Text("Filters on") : Text(verbatim: ""))
    }
}

private struct PlacesFilterChoice: View {
    let title: LocalizedStringKey
    let systemImage: String
    @Binding var selection: String?
    let options: [String]
    var display: (String) -> String = { $0 }

    var body: some View {
        let listed = PlaceFilters.listed(options, selected: selection)

        Picker(selection: $selection) {
            Text("All").tag(String?.none)
            ForEach(listed, id: \.self) { option in
                Text(display(option)).tag(String?.some(option))
            }
        } label: {
            Label(title, systemImage: systemImage)
        }
        .pickerStyle(.menu)
        .disabled(listed.isEmpty)
    }
}
