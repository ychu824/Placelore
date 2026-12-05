import SwiftUI
import SwiftData

/// What the person typed and chose, which decides the rows on show but not
/// the figures of any place.
struct PlacesListQuery: Equatable {
    var searchText = ""
    var sort = PlaceSort.hottest
    var filters = PlaceFilters()
    /// The search field is in use, with or without text in it yet.
    var isSearching = false

    var hasSearchText: Bool {
        searchText.contains { !$0.isWhitespace }
    }

    /// From the moment the field is in use, so that the first letter
    /// typed does not wait for the notes to be read.
    var readsNotes: Bool { isSearching || hasSearchText }
}

private struct PlacesListQueryKey: EnvironmentKey {
    static let defaultValue = PlacesListQuery()
}

private struct ClearPlaceFiltersKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
    var placesListQuery: PlacesListQuery {
        get { self[PlacesListQueryKey.self] }
        set { self[PlacesListQueryKey.self] = newValue }
    }

    var clearPlaceFilters: () -> Void {
        get { self[ClearPlaceFiltersKey.self] }
        set { self[ClearPlaceFiltersKey.self] = newValue }
    }
}

/// Reads every stay of every place for the figures, which takes a moment
/// on a long history (a fifth of a second for 3,000 stays on iOS 17). It
/// therefore takes nothing from the screen above it, not even a binding,
/// which counts as changed whenever the state it comes from does: the
/// search text, the sort and the filters reach the rows through the
/// environment, and a keystroke does not pay for the figures.
struct PlacesList: View, Equatable {
    @Query private var places: [Place]
    @Query(filter: #Predicate<Visit> { $0.departureDate == nil }) private var openVisits: [Visit]
    @EnvironmentObject private var settings: AppSettings

    /// A stay still open grows long enough to be listed by the clock alone,
    /// which draws nothing again. A return to the screen does.
    @State private var returns = 0

    nonisolated static func == (lhs: PlacesList, rhs: PlacesList) -> Bool {
        true
    }

    var body: some View {
        let _ = returns
        PlacesListNotes(
            listed: PlaceCatalog.items(from: places, minStayMinutes: settings.minStayMinutes, now: Date())
        )
        .onReturnToScreen {
            if !openVisits.isEmpty {
                returns += 1
            }
        }
    }
}

/// Reads what was written at the places, for a search and only during
/// one. It stands between the figures and the rows: a note written or
/// changed does not pay for the figures, and a keystroke pays for neither,
/// since all this takes from the query is whether there is a search.
private struct PlacesListNotes: View {
    @Environment(\.placesListQuery.readsNotes) private var readsNotes
    @Query private var entries: [JournalEntry]

    let listed: [PlaceListItem]

    var body: some View {
        PlacesListRows(listed: listed, notes: readsNotes ? PlaceNotes(entries) : PlaceNotes())
    }
}

private struct PlacesListRows: View {
    @Environment(\.placesListQuery) private var query

    let listed: [PlaceListItem]
    let notes: PlaceNotes

    @State private var editRequest: PlaceEditRequest?

    private var searchText: String { query.searchText }

    var body: some View {
        let shown = PlaceCatalog.shown(listed, notes: notes, query: searchText, filters: query.filters, sort: query.sort)

        Group {
            if listed.isEmpty {
                ContentUnavailableView(
                    "No Places Yet",
                    systemImage: "mappin.slash",
                    description: Text("Places you stay at or take a photo at are listed here.")
                )
            } else if shown.isEmpty {
                PlacesListNoMatch(searchText: searchText, hasFilters: query.filters.isActive)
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
    @Environment(\.clearPlaceFilters) private var clearFilters

    let searchText: String
    let hasFilters: Bool

    private var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        if isSearching && !hasFilters {
            ContentUnavailableView.search(text: searchText)
        } else {
            ContentUnavailableView {
                Label("No Matching Places", systemImage: "line.3.horizontal.decrease.circle")
            } description: {
                // With both on, clearing the filters alone may not be enough.
                if isSearching {
                    Text("No place matches “\(searchText)” with the filters that are on.")
                } else {
                    Text("No place matches the filters that are on.")
                }
            } actions: {
                Button("Clear filters", action: clearFilters)
            }
        }
    }
}

private struct PlaceListRow: View {
    let item: PlaceListItem

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            PlaceRowLayout(glyph: PlaceGlyph(place: item.place)) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.place.displayName)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.theme(.textPrimary))

                    if item.place.displayName != item.place.name {
                        Text(item.place.name)
                            .font(.caption2)
                            .foregroundStyle(.theme(.textSecondary))
                            .accessibilityLabel(Text("Original name: \(item.place.name)"))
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

            // Under the row and not in its first column: it has the width
            // of the row there, and the glyph and the count stay by the name.
            if let quote = item.quote {
                PlaceNoteQuote(quote: quote)
                    .indentedPastPlaceGlyph()
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

/// The words a search found in a note, under the place they were written at.
private struct PlaceNoteQuote: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let quote: NoteSnippet

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: "text.quote")
                .font(.caption2)
                .foregroundStyle(.theme(.textSecondary))
            Text(styled)
                .font(.caption)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 5 : 2)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("In a note: \(quote.spoken)"))
    }

    private var styled: AttributedString {
        quote.runs.reduce(into: AttributedString()) { styled, run in
            var piece = AttributedString(run.text)
            piece.foregroundColor = Color.theme(run.isFound ? .textPrimary : .textSecondary)
            if run.isFound {
                piece.inlinePresentationIntent = .stronglyEmphasized
            }
            styled.append(piece)
        }
    }
}
