import SwiftUI
import SwiftData

/// One control for both modes: the filters narrow the list and the map
/// alike. Sort is the list's alone and the time range the map's, so each
/// mode offers its own.
struct PlacesFilterMenu: View {
    @Query private var places: [Place]

    @Binding var sort: PlaceSort
    @Binding var filters: PlaceFilters
    @Binding var range: MapTimeRange
    let mode: PlacesMode

    var body: some View {
        let options = PlaceFilters.options(for: places)

        Menu {
            switch mode {
            case .list:
                PlacesMenuChoice(title: "Sort", selection: $sort, name: \.title)
            case .map:
                PlacesMenuChoice(title: "Time range", selection: $range, name: \.title)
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
        .accessibilityLabel(label)
        // "On" and "Off" would read as a switch, which a menu is not.
        .accessibilityValue(filters.isActive ? Text("Filters on") : Text(verbatim: ""))
    }
}

extension PlacesFilterMenu {
    private var label: Text {
        switch mode {
        case .list: Text("Sort and filter")
        case .map: Text("Time range and filters")
        }
    }
}

/// One of a few, under a heading. An inline picker is that too, but a menu
/// gives it no heading, in a titled section or out of one.
private struct PlacesMenuChoice<Value: Hashable & CaseIterable>: View where Value.AllCases: RandomAccessCollection {
    let title: LocalizedStringKey
    @Binding var selection: Value
    let name: KeyPath<Value, LocalizedStringResource>

    var body: some View {
        Section(title) {
            ForEach(Value.allCases, id: \.self) { value in
                Toggle(isOn: $selection.isSelected(value)) {
                    Text(value[keyPath: name])
                }
            }
        }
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

extension Binding where Value: Equatable {
    /// Whether the value is this one, for a menu item that carries a
    /// checkmark. Turning it on chooses the value. Turning it off does
    /// nothing: one of the choices is always the chosen one.
    func isSelected(_ value: Value) -> Binding<Bool> {
        Binding<Bool>(
            get: { wrappedValue == value },
            set: { isOn in
                if isOn {
                    wrappedValue = value
                }
            }
        )
    }
}
