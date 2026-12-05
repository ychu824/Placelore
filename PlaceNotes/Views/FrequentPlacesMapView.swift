import SwiftUI
import MapKit
import SwiftData
import UIKit

struct FrequentPlacesMapView: View {
    @Query private var places: [Place]
    @StateObject private var viewModel = PlacesViewModel()
    @EnvironmentObject private var locationManager: LocationManager
    @EnvironmentObject private var trackingViewModel: TrackingViewModel
    @State private var selectedPlace: Place?
    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var hasInitializedCamera = false
    @State private var hasOpenedOnPlaces = false
    @State private var visibleRegion: MKCoordinateRegion?
    @State private var cachedAnnotations: [any MapAnnotationItem] = []
    @State private var showTrackingAlert = false
    @State private var listedCluster: ClusterItem?
    @State private var pendingPlace: Place?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isOnScreen) private var isOnScreen

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if scenePhase != .background {
            Map(position: $cameraPosition, selection: $selectedPlace) {
                UserAnnotation()

                ForEach(cachedAnnotations, id: \.id) { item in
                    if let cluster = item as? ClusterItem {
                        Annotation("", coordinate: cluster.coordinate) {
                            Button {
                                handleClusterTap(cluster)
                            } label: {
                                ClusterAnnotationView(cluster: cluster, pulsesWhenHot: isOnScreen)
                                    .mapPinTextSize()
                            }
                            .buttonStyle(.plain)
                        }
                    } else if let single = item as? SingleItem {
                        Annotation(single.ranking.place.displayName, coordinate: single.coordinate) {
                            PlaceAnnotationView(ranking: single.ranking, pulsesWhenHot: isOnScreen)
                                .mapPinTextSize()
                        }
                        .tag(single.ranking.place)
                    }
                }
            }
            .mapStyle(.standard(showsTraffic: false))
            .mapControls {
                MapCompass()
                MapScaleView()
            }
            .onMapCameraChange(frequency: .onEnd) { context in
                let newRegion = context.region

                // Lock in a concrete region the first time MapKit reports one
                // so `.automatic` stops re-fitting whenever the annotation set
                // changes. Without this, every rebuild shifts the auto-fit,
                // which shifts the cluster radius, which shifts the annotation
                // set — a feedback loop that pegs the main thread on tab entry.
                if !hasInitializedCamera {
                    hasInitializedCamera = true
                    cameraPosition = .region(newRegion)
                }

                if let old = visibleRegion {
                    let spanTolerance = max(old.span.latitudeDelta * 0.02, 0.0001)
                    let latSame = abs(old.span.latitudeDelta - newRegion.span.latitudeDelta) < spanTolerance
                    let lonSame = abs(old.span.longitudeDelta - newRegion.span.longitudeDelta) < spanTolerance
                    let centerLatSame = abs(old.center.latitude - newRegion.center.latitude) < spanTolerance
                    let centerLonSame = abs(old.center.longitude - newRegion.center.longitude) < spanTolerance
                    if latSame && lonSame && centerLatSame && centerLonSame {
                        return
                    }
                }
                visibleRegion = newRegion
                rebuildAnnotations()
            }
            }

            // Current location button
            Button {
                goToCurrentLocation()
            } label: {
                Image(systemName: "location.fill")
                    .font(.title3)
                    .foregroundStyle(.theme(.accent))
                    .padding(12)
                    .background(
                        Circle()
                            .fill(.theme(.surface))
                            .shadow(color: .theme(.cardShadow), radius: 12, x: 0, y: 4)
                    )
                    .overlay(Circle().strokeBorder(.theme(.cardBorder), lineWidth: 1))
            }
            .padding(.trailing, 16)
            .padding(.bottom, 24)
        }
        .hidesTabBarScrim()
        .sheet(item: $selectedPlace) { place in
            PlaceDetailSheet(place: place) {
                selectedPlace = nil
                viewModel.refresh(places: places)
                rebuildAnnotations()
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(item: $listedCluster, onDismiss: {
            selectedPlace = pendingPlace
            pendingPlace = nil
        }) { cluster in
            ClusterPlacesSheet(rankings: cluster.rankings) { place in
                pendingPlace = place
                listedCluster = nil
            }
            .presentationDetents([.medium])
        }
        .task {
            viewModel.refresh(places: places)
            openOnPlaces()
            rebuildAnnotations()
        }
        // The map is taken out of the hierarchy in the background, and a new
        // one starts from this position. A position the person reached by
        // hand carries no region, so it would open on the default again.
        .onChange(of: scenePhase) { _, phase in
            if phase == .background, let visibleRegion {
                cameraPosition = .region(visibleRegion)
            }
        }
        .onReturnToScreen {
            viewModel.refresh(places: places)
            rebuildAnnotations()
        }
        .onChange(of: placesDisplayKey) { _, _ in
            viewModel.refresh(places: places)
            rebuildAnnotations()
        }
        .alert("Tracking Disabled", isPresented: $showTrackingAlert) {
            Button("Enable Tracking") {
                trackingViewModel.enable()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Enable tracking to see your current location on the map.")
        }
    }

    // MARK: - Clustering

    /// Captures display-affecting properties so onChange fires on rename / category
    /// edits — `[Place]` alone compares by reference and stays "equal" after a rename.
    private var placesDisplayKey: [String] {
        places.map { "\($0.id)|\($0.displayName)|\($0.emoji)" }
    }

    /// Builds a combined ranking list: frequent places from the viewModel plus
    /// any recently-visited place that didn't clear the frequency threshold —
    /// short stays below `minStayMinutes` (e.g. the 24-minute "Unknown Place")
    /// and photo quick-captures with a journal entry. These are still real
    /// persisted places shown in the day trajectory, so without this they go
    /// missing from the map and the user can't open their detail sheet.
    private func mapRankings() -> [PlaceRanking] {
        var rankings = Array(viewModel.monthlyPlaces.prefix(50))
        let included = Set(rankings.map { $0.place.id })
        let cutoff = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? .distantPast
        let extras = places
            .filter { place in
                guard !included.contains(place.id) else { return false }
                return !place.journalEntries.isEmpty
                    || place.visits.contains { $0.arrivalDate >= cutoff }
            }
            .map { PlaceRanking(place: $0, qualifiedStays: 0, totalMinutes: 0) }
        rankings.append(contentsOf: extras)
        // Two annotations with one identity are undefined behaviour in the map.
        return MapClustering.unique(rankings) { $0.place.id }
    }

    /// `.automatic` cannot do this: it fits the annotations, and they are
    /// built after the map has reported its first region and been locked
    /// to it.
    private func openOnPlaces() {
        guard !hasOpenedOnPlaces,
              let region = MapClustering.overviewRegion(for: mapRankings().map { $0.place.coordinate }) else { return }
        hasOpenedOnPlaces = true
        hasInitializedCamera = true
        cameraPosition = .region(region)
        visibleRegion = region
    }

    /// Rebuilds annotations only when region or data changes — not on every render.
    private func rebuildAnnotations() {
        let rankings = mapRankings()
        let newAnnotations: [any MapAnnotationItem]
        if let region = visibleRegion {
            let clusterRadius = region.span.latitudeDelta * MapClustering.radiusFactor
            newAnnotations = clusterItems(from: rankings, radius: clusterRadius)
        } else {
            newAnnotations = rankings.map { SingleItem(ranking: $0) }
        }

        // Only update if annotation IDs actually changed — avoids triggering
        // a Map re-layout that would fire onMapCameraChange again.
        let oldIDs = cachedAnnotations.map(\.id)
        let newIDs = newAnnotations.map(\.id)
        if oldIDs != newIDs {
            cachedAnnotations = newAnnotations
        }
    }

    private func clusterItems(from rankings: [PlaceRanking], radius: Double) -> [any MapAnnotationItem] {
        MapClustering.groups(of: rankings, radius: radius) { $0.place.coordinate }.map { group in
            if group.count == 1 {
                return SingleItem(ranking: group[0])
            }
            let averageLatitude = group.reduce(0.0) { $0 + $1.place.latitude } / Double(group.count)
            let averageLongitude = group.reduce(0.0) { $0 + $1.place.longitude } / Double(group.count)
            return ClusterItem(
                coordinate: CLLocationCoordinate2D(latitude: averageLatitude, longitude: averageLongitude),
                rankings: group
            )
        }
    }

    private func handleClusterTap(_ cluster: ClusterItem) {
        let coordinates = cluster.rankings.map { $0.place.coordinate }
        switch MapClustering.tapAction(for: coordinates, visible: visibleRegion) {
        case .zoom(let region):
            withAnimation {
                cameraPosition = .region(region)
            }
        case .list:
            listedCluster = cluster
        }
    }

    private func goToCurrentLocation() {
        guard trackingViewModel.trackingManager.state.status != .disabled else {
            showTrackingAlert = true
            return
        }

        if let coordinate = locationManager.userLocation {
            withAnimation {
                cameraPosition = .region(MKCoordinateRegion(
                    center: coordinate,
                    latitudinalMeters: 500,
                    longitudinalMeters: 500
                ))
            }
        }
    }
}

// MARK: - Annotation Data Models

protocol MapAnnotationItem: Identifiable {
    var id: String { get }
    var coordinate: CLLocationCoordinate2D { get }
}

struct SingleItem: MapAnnotationItem {
    let ranking: PlaceRanking

    /// Includes displayName and emoji so a rename or category change forces
    /// SwiftUI to rebuild the Annotation — its label is captured at body time.
    var id: String { "single-\(ranking.place.id)-\(ranking.place.displayName)-\(ranking.place.emoji)" }
    var coordinate: CLLocationCoordinate2D { ranking.place.coordinate }
}

struct ClusterItem: MapAnnotationItem {
    let coordinate: CLLocationCoordinate2D
    let rankings: [PlaceRanking]

    /// Stable ID derived from sorted member place IDs.
    var id: String {
        let memberIDs = rankings.map { $0.place.id.uuidString }.sorted().joined(separator: "+")
        return "cluster-\(memberIDs)"
    }

    /// What a pill draws. Each figure walks every member's visits, so a
    /// render takes them from here once instead of asking five times.
    struct Summary: Equatable {
        let placeCount: Int
        let totalVisits: Int
        let leadingEmojis: String

        /// Follows the total because that is the number the pill shows. The
        /// total is never below its largest member, so a hot place keeps its
        /// heat when it merges into a cluster (#158).
        var intensity: FlameIntensity {
            FlameIntensity(visitCount: totalVisits)
        }
    }

    var summary: Summary {
        let counted = rankings.map { (emoji: $0.place.emoji, visits: $0.totalVisits) }
        let leading = counted.enumerated()
            .sorted { lhs, rhs in
                lhs.element.visits == rhs.element.visits
                    ? lhs.offset < rhs.offset
                    : lhs.element.visits > rhs.element.visits
            }
            .prefix(2)
        return Summary(
            placeCount: rankings.count,
            totalVisits: counted.reduce(0) { $0 + $1.visits },
            leadingEmojis: leading.map(\.element.emoji).joined()
        )
    }

}

extension Array where Element == PlaceRanking {
    /// Ties keep their current order, so the result does not reshuffle
    /// between rebuilds.
    var mostVisitedFirst: [PlaceRanking] {
        enumerated()
            .sorted { lhs, rhs in
                lhs.element.totalVisits == rhs.element.totalVisits
                    ? lhs.offset < rhs.offset
                    : lhs.element.totalVisits > rhs.element.totalVisits
            }
            .map(\.element)
    }
}

extension PlaceRanking {
    /// Map pills display every recorded visit, so their heat counts the same.
    var mapFlameIntensity: FlameIntensity {
        FlameIntensity(visitCount: totalVisits)
    }
}

// MARK: - Annotation Views

/// Capsule chrome shared by single-place and cluster pills so heat looks the
/// same at every zoom level.
private struct HeatCapsuleStyle: ViewModifier {
    let intensity: FlameIntensity
    let isOnScreen: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    private var pulses: Bool {
        HeatMotion.pulses(intensity, reduceMotion: reduceMotion, isOnScreen: isOnScreen)
    }

    private var glowOpacity: Double {
        switch intensity {
        case .none:    return 0
        case .warm:    return 0.45
        case .hot:     return 0.60
        case .blazing: return 0.65
        }
    }

    private var glowRadius: CGFloat {
        switch intensity {
        case .none:    return 0
        case .warm:    return 8
        case .hot:     return 12
        case .blazing: return 18
        }
    }

    func body(content: Content) -> some View {
        let palette = intensity.palette
        return content
            .background(Capsule().fill(.theme(palette?.fill ?? .surface)))
            .overlay(Capsule().strokeBorder(.theme(palette?.edge ?? .hairline), lineWidth: palette == nil ? 1 : 2))
            .shadow(color: .theme(palette?.edge ?? .cardBorder).opacity(glowOpacity), radius: glowRadius)
            .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
            .scaleEffect(pulse ? 1.04 : 1.0)
            .onAppear { updatePulse() }
            .onChange(of: pulses) { updatePulse() }
    }

    private func updatePulse() {
        if pulses {
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) {
                pulse = true
            }
        } else {
            withAnimation(.default) {
                pulse = false
            }
        }
    }
}

extension View {
    /// Pins cover their neighbours long before the largest text sizes.
    func mapPinTextSize() -> some View {
        dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

struct PlaceAnnotationView: View {
    let ranking: PlaceRanking
    let pulsesWhenHot: Bool

    @ScaledMetric(relativeTo: .subheadline) private var emojiSize: CGFloat = 18

    var body: some View {
        HStack(spacing: 6) {
            Text(ranking.place.emoji)
                .font(.system(size: emojiSize))

            if ranking.totalVisits > 0 {
                Circle()
                    .fill(Color.theme(.textSecondary).opacity(0.5))
                    .frame(width: 4, height: 4)

                Text("\(ranking.totalVisits)")
                    .font(.themeNumeral(.subheadline))
                    .foregroundStyle(.theme(ranking.mapFlameIntensity.palette?.text ?? .textPrimary))
            }
        }
        .padding(.vertical, 8)
        .padding(.leading, 10)
        .padding(.trailing, ranking.totalVisits > 0 ? 14 : 10)
        .modifier(HeatCapsuleStyle(intensity: ranking.mapFlameIntensity, isOnScreen: pulsesWhenHot))
    }
}

struct ClusterAnnotationView: View {
    let cluster: ClusterItem
    let pulsesWhenHot: Bool

    @ScaledMetric(relativeTo: .subheadline) private var emojiSize: CGFloat = 18

    static func accessibilityText(for summary: ClusterItem.Summary) -> String {
        let places = String(localized: "\(summary.placeCount) places")
        let visits = String(localized: "\(summary.totalVisits) visits")
        return "\(places), \(visits)"
    }

    var body: some View {
        let summary = cluster.summary
        HStack(spacing: 6) {
            Text(summary.leadingEmojis)
                .font(.system(size: emojiSize))
                .tracking(-2)

            if summary.totalVisits > 0 {
                Circle()
                    .fill(Color.theme(.textSecondary).opacity(0.5))
                    .frame(width: 4, height: 4)

                Text("\(summary.totalVisits)")
                    .font(.themeNumeral(.subheadline))
                    .foregroundStyle(.theme(summary.intensity.palette?.text ?? .textPrimary))
            }
        }
        .padding(.vertical, 8)
        .padding(.leading, 10)
        .padding(.trailing, summary.totalVisits > 0 ? 14 : 10)
        .modifier(HeatCapsuleStyle(intensity: summary.intensity, isOnScreen: pulsesWhenHot))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.accessibilityText(for: summary))
    }
}

// MARK: - Place Detail Sheet

struct PlaceDetailSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    let place: Place
    var onDelete: (() -> Void)?

    @State private var showDeleteConfirmation = false
    @State private var showRenameDialog = false
    @State private var renameText = ""
    @State private var showCategoryPicker = false
    @State private var showPlaceDetail = false

    @ViewBuilder
    private var renameAndCategory: some View {
        Button {
            renameText = place.displayName
            showRenameDialog = true
        } label: {
            Label("Rename", systemImage: "pencil")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)

        Button {
            showCategoryPicker = true
        } label: {
            Label("Category", systemImage: "tag")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Text(place.emoji)
                    .font(.largeTitle)

                VStack(alignment: .leading, spacing: 4) {
                    Text(place.displayName)
                        .font(.title2.bold())

                    if place.nickname != nil {
                        Text(place.name)
                            .font(.caption)
                            .foregroundStyle(.theme(.textSecondary))
                    }

                    if let category = place.category {
                        Text(PlaceCategorizer.localizedLabel(for: category))
                            .font(.subheadline)
                            .foregroundStyle(.theme(.textSecondary))
                    }
                }
            }

            Divider()

            LabeledContent("Total Visits", value: "\(place.visits.count)")
            LabeledContent("Total Time", value: DurationText.short(minutes: place.totalTrackedMinutes))

            if let lastVisit = place.visits.sorted(by: { $0.arrivalDate > $1.arrivalDate }).first {
                LabeledContent("Last Visit", value: lastVisit.arrivalDate.formatted(date: .abbreviated, time: .shortened))
            }

            Spacer()

            Button {
                showPlaceDetail = true
            } label: {
                Label("Journal & Photos", systemImage: "book.pages")
                    .frame(maxWidth: .infinity)
                    .themeProminentLabel()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            // Side by side, large text breaks the two labels inside words.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    renameAndCategory
                }
                VStack(spacing: 12) {
                    renameAndCategory
                }
            }

            Button(role: .destructive) {
                showDeleteConfirmation = true
            } label: {
                Label("Delete Place", systemImage: "trash")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    var body: some View {
        // Large text makes the card taller than the sheet, and its last
        // buttons could not be reached without a scroll view.
        ViewThatFits(in: .vertical) {
            content
            ScrollView {
                content
            }
        }
        .presentationBackground(Color.theme(.background))
        .sheet(isPresented: $showCategoryPicker) {
            CategoryPickerSheet(place: place)
                .presentationDetents([.medium, .large])
        }
        .fullScreenCover(isPresented: $showPlaceDetail) {
            NavigationStack {
                PlaceDetailView(place: place)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { showPlaceDetail = false }
                        }
                    }
            }
        }
        .alert("Rename Place", isPresented: $showRenameDialog) {
            TextField("Name", text: $renameText)
            Button("Save") {
                let trimmed = renameText.trimmingCharacters(in: .whitespaces)
                if !trimmed.isEmpty {
                    place.nickname = trimmed
                    try? modelContext.save()
                }
            }
            Button("Reset to Original", role: .destructive) {
                place.nickname = nil
                try? modelContext.save()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Original name: \(place.name)")
        }
        .alert("Delete Place?", isPresented: $showDeleteConfirmation) {
            Button("Delete", role: .destructive) {
                JournalEntryDeletion.cleanupPhotos(for: place)
                for visit in place.visits {
                    modelContext.delete(visit)
                }
                modelContext.delete(place)
                try? modelContext.save()
                onDelete?()
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Delete \"\(place.displayName)\" and all \(place.visits.count) recorded visits? This cannot be undone.")
        }
    }
}

// MARK: - Category Picker Sheet

struct CategoryPickerSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \CustomCategory.name) private var customCategories: [CustomCategory]
    let place: Place

    @State private var showCustomCategory = false
    @State private var customName = ""
    @State private var customEmoji = ""

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    // The cells widen with the text, so a larger size shows fewer columns
    // instead of cutting every label short.
    @ScaledMetric(relativeTo: .caption2) private var cellWidth: CGFloat = 72

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: cellWidth))]
    }

    private var currentName: some View {
        Text(PlaceCategorizer.localizedLabel(for: place.category))
            .font(.headline)
    }

    private var currentTag: some View {
        Text("Current")
            .font(.caption)
            .foregroundStyle(.theme(.textSecondary))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Current category
                    HStack(spacing: 8) {
                        Text(place.emoji)
                            .font(.title)
                        if dynamicTypeSize.isAccessibilitySize {
                            VStack(alignment: .leading, spacing: 2) {
                                currentName
                                currentTag
                            }
                            Spacer(minLength: 0)
                        } else {
                            currentName
                            Spacer()
                            currentTag
                        }
                    }
                    .padding()
                    .themeCard(radius: Theme.Radius.tile)

                    // Built-in categories
                    Text("Built-in Categories")
                        .font(.subheadline.bold())
                        .foregroundStyle(.theme(.textSecondary))

                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(PlaceCategorizer.categoryMap, id: \.label) { entry in
                            let isSelected = place.category == entry.label && place.customEmoji == nil
                            Button {
                                place.category = entry.label
                                place.customEmoji = nil
                                try? modelContext.save()
                                dismiss()
                            } label: {
                                VStack(spacing: 4) {
                                    Text(PlaceCategorizer.emoji(for: entry.label))
                                        .font(.title2)
                                    Text(PlaceCategorizer.localizedLabel(for: entry.label))
                                        .font(.caption2)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(isSelected ? Color.theme(.accent).opacity(0.15) : Color.clear)
                                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                                        .strokeBorder(isSelected ? Color.theme(.accent) : Color.clear, lineWidth: 2)
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }
                    }

                    // User-created categories (if any exist)
                    if !customCategories.isEmpty {
                        Text("Your Categories")
                            .font(.subheadline.bold())
                            .foregroundStyle(.theme(.textSecondary))

                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(customCategories) { entry in
                                let isSelected = place.category == entry.name && place.customEmoji == entry.emoji
                                Button {
                                    place.category = entry.name
                                    place.customEmoji = entry.emoji
                                    try? modelContext.save()
                                    dismiss()
                                } label: {
                                    VStack(spacing: 4) {
                                        Text(entry.emoji)
                                            .font(.title2)
                                        Text(entry.name)
                                            .font(.caption2)
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(isSelected ? Color.theme(.accent).opacity(0.15) : Color.clear)
                                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                                            .strokeBorder(isSelected ? Color.theme(.accent) : Color.clear, lineWidth: 2)
                                    )
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(isSelected ? .isSelected : [])
                            }
                        }
                    }

                    // Create new custom category
                    Text("New Custom Category")
                        .font(.subheadline.bold())
                        .foregroundStyle(.theme(.textSecondary))

                    if showCustomCategory {
                        VStack(spacing: 12) {
                            HStack(spacing: 12) {
                                EmojiTextField(text: $customEmoji, placeholder: String(localized: "Tap"))
                                    .frame(width: 56, height: 44)
                                    .background(.theme(.fill))
                                    .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))

                                TextField("Category name", text: $customName)
                                    .textFieldStyle(.roundedBorder)
                            }

                            Button {
                                let trimmedName = customName.trimmingCharacters(in: .whitespaces)
                                let trimmedEmoji = customEmoji.trimmingCharacters(in: .whitespaces)
                                guard !trimmedName.isEmpty, !trimmedEmoji.isEmpty else { return }
                                // Save as a persistent custom category if it doesn't already exist
                                let alreadyExists = customCategories.contains {
                                    $0.name == trimmedName && $0.emoji == trimmedEmoji
                                }
                                if !alreadyExists {
                                    modelContext.insert(CustomCategory(name: trimmedName, emoji: trimmedEmoji))
                                }
                                place.category = trimmedName
                                place.customEmoji = trimmedEmoji
                                try? modelContext.save()
                                dismiss()
                            } label: {
                                Text("Save Custom Category")
                                    .frame(maxWidth: .infinity)
                                    .themeProminentLabel()
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(customName.trimmingCharacters(in: .whitespaces).isEmpty ||
                                      customEmoji.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    } else {
                        Button {
                            customName = place.category ?? ""
                            customEmoji = place.customEmoji ?? ""
                            showCustomCategory = true
                        } label: {
                            Label("Create New Category", systemImage: "plus.circle")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding()
            }
            .background(.theme(.background))
            .navigationTitle("Change Category")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Emoji Keyboard Text Field

/// A UITextField wrapper that opens the emoji keyboard directly.
struct EmojiTextField: UIViewRepresentable {
    @Binding var text: String
    var placeholder: String

    func makeUIView(context: Context) -> UIEmojiTextField {
        let field = UIEmojiTextField()
        field.placeholder = placeholder
        field.font = .systemFont(ofSize: 32)
        field.textAlignment = .center
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.textChanged(_:)), for: .editingChanged)
        return field
    }

    func updateUIView(_ uiView: UIEmojiTextField, context: Context) {
        if uiView.text != text { uiView.text = text }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    class Coordinator: NSObject, UITextFieldDelegate {
        @Binding var text: String

        init(text: Binding<String>) {
            _text = text
        }

        func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
            if string.isEmpty { return true }
            return string.allSatisfy { $0.isEmoji }
        }

        @objc func textChanged(_ sender: UITextField) {
            // Keep only the last emoji (handles multi-scalar emoji like flags/families)
            guard let value = sender.text, !value.isEmpty else {
                text = ""
                return
            }
            let lastEmoji = String(value[value.index(before: value.endIndex)...])
            text = lastEmoji
            sender.text = lastEmoji
        }

        func textFieldDidBeginEditing(_ textField: UITextField) {
            textField.text = text
        }
    }
}

private extension Character {
    var isEmoji: Bool {
        unicodeScalars.contains { scalar in
            scalar.properties.isEmojiPresentation ||
            (scalar.properties.isEmoji && scalar.value > 0x238C)
        }
    }
}

/// UITextField subclass that forces the emoji keyboard.
class UIEmojiTextField: UITextField {
    override var textInputMode: UITextInputMode? {
        for mode in UITextInputMode.activeInputModes {
            if mode.primaryLanguage == "emoji" {
                return mode
            }
        }
        return super.textInputMode
    }
}
