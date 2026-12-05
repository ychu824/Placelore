import SwiftUI
import SwiftData

struct PlacesList: View {
    @Query private var places: [Place]
    @EnvironmentObject private var settings: AppSettings

    let searchText: String
    let sort: PlaceSort
    @Binding var filters: PlaceFilters

    @State private var editRequest: PlaceEditRequest?

    var body: some View {
        let listed = PlaceCatalog.items(from: places, minStayMinutes: settings.minStayMinutes)
        let shown = PlaceCatalog.sorted(
            listed.filter { filters.matches($0.place) && PlaceCatalog.matches($0.place, query: searchText) },
            by: sort
        )

        Group {
            if listed.isEmpty {
                ContentUnavailableView(
                    "No Places Yet",
                    systemImage: "mappin.slash",
                    description: Text("Places you stay at or take a photo at are listed here.")
                )
            } else if shown.isEmpty {
                PlacesListNoMatch(searchText: searchText, filters: $filters)
            } else {
                List(shown) { item in
                    NavigationLink {
                        PlaceDetailView(place: item.place)
                    } label: {
                        PlaceListRow(item: item)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button {
                            editRequest = PlaceEditRequest(.delete, item.place)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                        .tint(.red)

                        Button {
                            editRequest = PlaceEditRequest(.rename, item.place)
                        } label: {
                            Label("Rename", systemImage: "pencil")
                        }
                        .tint(Color.theme(.accentSolid))

                        Button {
                            editRequest = PlaceEditRequest(.recategorize, item.place)
                        } label: {
                            Label("Category", systemImage: "tag")
                        }
                        .tint(Color(.systemGray))
                    }
                    .themeListRow()
                }
                .listStyle(.insetGrouped)
                .contentMargins(.top, Theme.Spacing.small, for: .scrollContent)
                .themeListGround()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.theme(.background))
        .placeEditing($editRequest)
    }
}

private struct PlacesListNoMatch: View {
    let searchText: String
    @Binding var filters: PlaceFilters

    private var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        if isSearching && !filters.isActive {
            ContentUnavailableView.search(text: searchText)
        } else {
            ContentUnavailableView {
                Label("No Matching Places", systemImage: "line.3.horizontal.decrease.circle")
            } description: {
                Text("No place matches the filters that are on.")
            } actions: {
                Button("Clear filters") {
                    filters = PlaceFilters()
                }
            }
        }
    }
}

private struct PlaceListRow: View {
    let item: PlaceListItem

    var body: some View {
        PlaceRowLayout(glyph: PlaceGlyph(place: item.place)) {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.place.displayName)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.theme(.textPrimary))

                if item.place.displayName != item.place.name {
                    Text(item.place.name)
                        .font(.caption2)
                        .foregroundStyle(.theme(.textSecondary))
                }

                PlaceSubtitle(category: item.place.category, location: item.place.cityAndState)
            }
        } trailing: { alignment in
            VStack(alignment: alignment, spacing: 4) {
                Text("\(item.visitCount) visits")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.theme(.accent))
                HeatChip(intensity: FlameIntensity(visitCount: item.visitCount))
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}
