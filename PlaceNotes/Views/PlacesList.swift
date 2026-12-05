import SwiftUI
import SwiftData

struct PlacesList: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var places: [Place]
    @EnvironmentObject var settings: AppSettings

    let searchText: String
    let showFilters: Bool
    @Binding var filters: PlaceFilters

    private var availableCategories: [String] {
        Array(Set(places.compactMap(\.category))).sorted()
    }

    private var availableCities: [String] {
        Array(Set(places.compactMap(\.city))).sorted()
    }

    private var availableStates: [String] {
        Array(Set(places.compactMap(\.state))).sorted()
    }

    private var filteredPlaces: [Place] {
        let minStay = settings.minStayMinutes
        // Qualified stats are computed once per place up front — calling
        // qualifiedStayCount/totalQualifiedMinutes inside the sort comparator
        // re-filters the whole visit array on every comparison.
        return places
            .compactMap { place -> (place: Place, stays: Int, minutes: Int)? in
                let qualified = place.qualifiedStays(minMinutes: minStay)
                guard !qualified.isEmpty else { return nil }
                let minutes = qualified.reduce(0) { $0 + $1.durationMinutes }
                return (place, qualified.count, minutes)
            }
            .filter { entry in
                let place = entry.place
                if searchText.isEmpty { return true }
                let query = searchText.lowercased()
                return place.displayName.lowercased().contains(query)
                    || (place.name.lowercased().contains(query))
                    || (place.nickname?.lowercased().contains(query) ?? false)
                    || (place.category?.lowercased().contains(query) ?? false)
                    || (place.category.map { PlaceCategorizer.localizedLabel(for: $0).lowercased().contains(query) } ?? false)
                    || (place.city?.lowercased().contains(query) ?? false)
                    || (place.state?.lowercased().contains(query) ?? false)
            }
            .filter { entry in
                if let cat = filters.category { return entry.place.category == cat }
                return true
            }
            .filter { entry in
                if let city = filters.city { return entry.place.city == city }
                return true
            }
            .filter { entry in
                if let state = filters.state { return entry.place.state == state }
                return true
            }
            .sorted { ($0.stays, $0.minutes) > ($1.stays, $1.minutes) }
            .map(\.place)
    }

    var body: some View {
        VStack(spacing: 0) {
            if showFilters {
                filterBar
            }

            if filteredPlaces.isEmpty {
                Spacer()
                if searchText.isEmpty && !filters.isActive {
                    ContentUnavailableView(
                        "No Places Yet",
                        systemImage: "magnifyingglass",
                        description: Text("Visit places with tracking enabled to search them here.")
                    )
                } else {
                    ContentUnavailableView.search(text: searchText)
                }
                Spacer()
            } else {
                List(filteredPlaces, id: \.id) { place in
                    SearchPlaceRow(place: place, minStayMinutes: settings.minStayMinutes)
                        .themeListRow()
                }
                .listStyle(.insetGrouped)
                .contentMargins(.top, 8, for: .scrollContent)
                .themeListGround()
            }
        }
        .background(.theme(.background))
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                FilterChip(
                    title: "Category",
                    selection: $filters.category,
                    options: availableCategories,
                    display: { PlaceCategorizer.localizedLabel(for: $0) }
                )

                FilterChip(
                    title: "City",
                    selection: $filters.city,
                    options: availableCities
                )

                FilterChip(
                    title: "State",
                    selection: $filters.state,
                    options: availableStates
                )

                if filters.isActive {
                    Button("Clear") {
                        filters = PlaceFilters()
                    }
                    .font(.caption)
                    .foregroundStyle(.red)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
        .background(.theme(.background))
    }
}

private struct FilterChip: View {
    let title: LocalizedStringResource
    @Binding var selection: String?
    let options: [String]
    var display: (String) -> String = { $0 }

    var body: some View {
        Menu {
            Button("All") {
                selection = nil
            }
            ForEach(options, id: \.self) { option in
                Button {
                    selection = option
                } label: {
                    HStack {
                        Text(display(option))
                        if selection == option {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Group {
                    if let selection {
                        Text(display(selection))
                    } else {
                        Text(title)
                    }
                }
                .font(.caption)
                Image(systemName: "chevron.down")
                    .font(.caption2)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(selection != nil ? Color.theme(.accent).opacity(0.15) : Color.theme(.fill))
            .foregroundStyle(selection != nil ? Color.theme(.accent) : .primary)
            .clipShape(Capsule())
        }
    }
}

private struct SearchPlaceRow: View {
    let place: Place
    let minStayMinutes: Int

    var body: some View {
        HStack(spacing: 12) {
            if place.customEmoji != nil {
                Text(place.emoji)
                    .font(.title3)
                    .frame(width: 28)
            } else {
                Image(systemName: PlaceCategorizer.icon(for: place.category))
                    .font(.title3)
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 28)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(place.displayName)
                    .font(.body.weight(.medium))

                if place.nickname != nil {
                    Text(place.name)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }

                HStack(spacing: 6) {
                    if let category = place.category, !category.isEmpty {
                        Text(PlaceCategorizer.localizedLabel(for: category))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let city = place.city, let state = place.state {
                        Text("\(city), \(state)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if let city = place.city {
                        Text(city)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if let state = place.state {
                        Text(state)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 3) {
                Text("\(place.qualifiedStayCount(minMinutes: minStayMinutes)) visits")
                    .font(.subheadline.bold())
                    .foregroundStyle(Color.accentColor)
                Text(DurationText.short(minutes: place.totalQualifiedMinutes(minMinutes: minStayMinutes)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}
