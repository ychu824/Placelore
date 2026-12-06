import SwiftUI
import MapKit
import SwiftData
import UIKit

struct FrequentPlacesMapView: View {
    @Query private var places: [Place]
    @Environment(\.modelContext) private var modelContext
    @StateObject private var viewModel = PlacesViewModel()
    @EnvironmentObject private var locationManager: LocationManager
    @EnvironmentObject private var trackingViewModel: TrackingViewModel
    @State private var selectedPlace: Place?
    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var hasInitializedCamera = false
    @State private var hasOpened = false
    @State private var lastCamera: MapCamera?
    @State private var visibleRegion: MKCoordinateRegion?
    @State private var visibleHeading: CLLocationDirection = 0
    @State private var cachedAnnotations: [any MapAnnotationItem] = []
    @State private var showTrackingAlert = false
    @State private var listedCluster: ClusterItem?
    @State private var pendingPlace: Place?
    @State private var openedPlace: Place?
    @State private var notePlace: Place?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.isOnScreen) private var isOnScreen
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var mapSize: CGSize = .zero

    var filters = PlaceFilters()
    var range = MapTimeRange.month

    var body: some View {
        ZStack {
            // A map that keeps laying out in the background blocks the main
            // thread until the watchdog ends the app (#37), so it is taken
            // out while the scene is there.
            if scenePhase != .background {
            // Not tilted: its far side would hold more of the world than its
            // near side, and the pills there would cover each other.
            Map(position: $cameraPosition, interactionModes: [.pan, .zoom, .rotate], selection: $selectedPlace) {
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
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
                mapSize = size
            }
            .mapControls {
                MapCompass()
                MapScaleView()
            }
            .onMapCameraChange(frequency: .onEnd) { context in
                let newRegion = context.region
                lastCamera = context.camera
                visibleHeading = context.camera.heading

                // Only reached while there were no places to open on, so the
                // camera is still `.automatic`. Lock in the first region
                // MapKit reports: otherwise every rebuild shifts the auto-fit,
                // which shifts the cluster cells, which shifts the annotation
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
                // The places are not read again for a move of the camera,
                // unless the store shows that the last read missed something.
                // Behind the list the return reads them, and sees the
                // filters changed meanwhile.
                if isOnScreen, viewModel.isBehind(modelContext) {
                    readPlaces()
                }
                rebuildAnnotations()
            }
            }

            MapFoot(
                place: selectedPlace,
                onOpen: { openedPlace = $0 },
                onAddNote: { notePlace = $0 },
                onClose: { selectedPlace = nil }
            ) {
                MapRoundButton(systemImage: "location.fill", label: "My location") {
                    goToCurrentLocation()
                }
            } rest: {
                if let emptiness = viewModel.emptiness {
                    MapEmptyCard(emptiness: emptiness)
                }
            }
            .animation(.snappy(duration: 0.25), value: viewModel.emptiness)
        }
        .hidesTabBarScrim()
        .navigationDestination(item: $openedPlace) { place in
            PlaceDetailView(place: place)
        }
        .sheet(item: $notePlace) { place in
            if place.isLive {
                JournalEntryEditorView(place: place)
            } else {
                ContentUnavailableView("Place unavailable", systemImage: "mappin.slash")
            }
        }
        .sheet(item: $listedCluster, onDismiss: {
            // Closed without a pick, the card that was up stays up.
            if let pendingPlace {
                selectedPlace = pendingPlace
            }
            pendingPlace = nil
        }) { cluster in
            ClusterPlacesSheet(rankings: cluster.rankings) { place in
                pendingPlace = place
                listedCluster = nil
            }
            .presentationDetents([.medium])
        }
        // The cells follow the map's size and the text's. A hidden map is
        // rebuilt on its return.
        .onChange(of: clusterGrid) {
            if isOnScreen {
                rebuildAnnotations()
            }
        }
        .task {
            // This runs again when a place's screen is popped: from the
            // list too, with the map behind it, and with nothing changed.
            // There the return does all of it: opened from places not read,
            // the camera could leave the filtered ones out of view.
            guard isOnScreen else { return }
            if viewModel.isBehind(modelContext) {
                readPlaces()
            }
            openIfNeeded()
            rebuildAnnotations()
        }
        // The new map that replaces the one removed in the background starts
        // from this position. One the person reached by hand carries no
        // camera of its own, so it would open on the default again.
        .onChange(of: scenePhase) { _, phase in
            if phase == .background, let lastCamera {
                cameraPosition = .camera(lastCamera)
            }
            // What was recorded while the app was away, and after a night
            // the last 30 days are other days. Not every time: a look at
            // Control Center ends here too.
            if phase == .active {
                readPlacesIfBehind()
            }
        }
        .onReturnToScreen {
            let filtersChanged = viewModel.readFilters != filters
            // Whatever the store's counts say: a stay moved to another place
            // in the Journal leaves them as they were, and on iOS 17 tells
            // neither place (seen on 17.2).
            readPlaces()
            if !hasOpened {
                openIfNeeded()
            } else if filtersChanged {
                bringPlacesIntoSight()
            }
            rebuildAnnotations()
        }
        // A range of the last days or the last year starts a day later.
        // Away, the app's return reads it.
        .onReceive(DayChanges.publisher) { _ in
            if openedPlace == nil, scenePhase == .active {
                readPlacesIfBehind()
            }
        }
        // iOS 17 does not tell a place of a stay or an entry given to it
        // from the other side, which is how a capture at a known place
        // gives them (seen on 17.2). A save has the store's counts asked.
        .onReceive(StoreSaves.publisher) { _ in
            if openedPlace == nil, scenePhase == .active {
                readPlacesIfBehind()
            }
        }
        .onChange(of: viewModel.isOutOfDate) { _, isOutOfDate in
            // Under a place's own screen the map waits for the way back:
            // every edit made there would have all the places read again.
            // In the background it waits for the app to come back.
            if isOutOfDate, openedPlace == nil, scenePhase == .active {
                readPlacesIfBehind()
            }
        }
        .onChange(of: openedPlace) { _, place in
            if place == nil {
                readPlacesIfBehind()
            }
        }
        .onChange(of: placesDisplayKey) { _, _ in
            // A place deleted from its own screen leaves no pin to deselect.
            if selectedPlace?.isLive == false {
                selectedPlace = nil
            }
            // Behind the list the return reads them. A read there would
            // also leave the return blind to filters changed meanwhile.
            guard isOnScreen else { return }
            readPlaces()
            // The first places came after the map did.
            openIfNeeded()
            rebuildAnnotations()
        }
        // The camera stays where it is: a filter says which pins, not where
        // to look, and so does the time range. Unless it leaves no pin in
        // view.
        .onChange(of: filters) { _, _ in
            // Behind the list, the return to the screen reads them.
            if isOnScreen {
                readPlaces()
                bringPlacesIntoSight()
                rebuildAnnotations()
            }
        }
        .onChange(of: range) { _, _ in
            if isOnScreen {
                readPlaces()
                if hasOpened {
                    bringPlacesIntoSight()
                } else {
                    // A map that had no place to open on may have one now.
                    openIfNeeded()
                }
                rebuildAnnotations()
            }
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
        places.map { "\($0.id)|\($0.displayName)|\($0.emoji)|\($0.category ?? "")" }
    }

    private func readPlaces() {
        viewModel.refresh(places: places, filters: filters, range: range, in: modelContext)
    }

    /// For a map that is being looked at: behind the list or another tab,
    /// the return to the screen reads them.
    private func readPlacesIfBehind() {
        guard isOnScreen, viewModel.isBehind(modelContext) else { return }
        readPlaces()
        // The first place of a map that had none, whatever brought it.
        openIfNeeded()
        rebuildAnnotations()
    }

    /// Once: after that the camera stays where the person left it.
    private func openIfNeeded() {
        // Not `hasInitializedCamera`: the map can report its first region
        // before the first read.
        guard !hasOpened else { return }
        hasOpened = openOnPlaces()
        // It is chosen from every place, whatever the filters, and they may
        // leave none of their own in view.
        bringPlacesIntoSight()
    }

    /// `.automatic` cannot do this: it fits the annotations, and they are
    /// built after the map has reported its first region and been locked
    /// to it.
    @discardableResult
    private func openOnPlaces() -> Bool {
        // Every place the map can show, whatever the filters: the camera is
        // set once, and a filter turned off later must not reveal pins that
        // are out of view.
        let everyPlace = filters.isActive
            ? MapPlaces.rankings(
                places: places,
                monthly: viewModel.monthlyPlaces,
                range: range,
                minStayMinutes: viewModel.minStayMinutes
            )
            : viewModel.mapRankings
        let coordinates = MapPlaces.openingOrder(everyPlace).map { $0.place.coordinate }
        guard let region = MapClustering.overviewRegion(for: coordinates) else { return false }
        hasInitializedCamera = true
        cameraPosition = .region(region)
        visibleRegion = region
        visibleHeading = 0
        return true
    }

    /// Places on the map and none in view would leave it with no pin and,
    /// since it is not empty, no word.
    private func bringPlacesIntoSight() {
        guard hasOpened, let visibleRegion,
              let region = MapClustering.regionBringingIntoSight(
                viewModel.mapRankings.map { $0.place.coordinate },
                from: visibleRegion
              ) else { return }
        cameraPosition = .region(region)
        self.visibleRegion = region
        visibleHeading = 0
    }

    private var clusterGrid: ClusterGrid {
        ClusterGrid(mapSize: mapSize, pillSize: ClusterGrid.pillSize(for: dynamicTypeSize))
    }

    /// Rebuilds annotations when the view, the places or the grid change —
    /// not on every render.
    private func rebuildAnnotations() {
        let rankings = viewModel.mapRankings
        // A card for a place whose pin a filter took away would point at
        // nothing.
        if let selected = selectedPlace, !rankings.contains(where: { $0.place.id == selected.id }) {
            selectedPlace = nil
        }
        let newAnnotations: [any MapAnnotationItem]
        if let region = visibleRegion {
            // Clustered whole and then cut down to those near the view: a
            // cluster is the same places wherever the camera is.
            newAnnotations = MapClustering.drawn(
                ClusterItem.annotations(
                    for: viewModel.mapClusterOrder,
                    cell: clusterGrid.cell(for: region, heading: visibleHeading)
                ),
                around: region
            ) { $0.coordinate }
        } else {
            newAnnotations = rankings.map { SingleItem(ranking: $0) }
        }

        // Only when the pins changed: each new set costs the map a layout.
        if !ClusterItem.drawsTheSame(cachedAnnotations, newAnnotations) {
            cachedAnnotations = newAnnotations
        }
    }

    private func handleClusterTap(_ cluster: ClusterItem) {
        let coordinates = cluster.rankings.map { $0.place.coordinate }
        switch MapClustering.tapAction(for: coordinates, visible: visibleRegion, grid: clusterGrid) {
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

    /// Given most visited first, each group is gathered around its first
    /// place, the one its pill leads with, and drawn on it. Of two groups the
    /// later lies outside the cell of the earlier, so pills no larger than a
    /// cell never cover each other; drawn in the middle of their places, two
    /// could.
    static func annotations(for rankings: [PlaceRanking], cell: ClusterCell) -> [any MapAnnotationItem] {
        MapClustering.groups(of: rankings, cell: cell) { $0.place.coordinate }.map { group in
            if group.count == 1 {
                return SingleItem(ranking: group[0])
            }
            return ClusterItem(coordinate: group[0].place.coordinate, rankings: group)
        }
    }

    /// A cluster keeps its identity when it moves to another of its places.
    static func drawsTheSame(_ old: [any MapAnnotationItem], _ new: [any MapAnnotationItem]) -> Bool {
        old.count == new.count && zip(old, new).allSatisfy { old, new in
            old.id == new.id
                && old.coordinate.latitude == new.coordinate.latitude
                && old.coordinate.longitude == new.coordinate.longitude
        }
    }

    /// What a pill draws. Each figure walks every member's visits, so a
    /// render reads them once, here.
    struct Summary {
        let placeCount: Int
        let totalVisits: Int
        let leadingEmojis: String
        /// What the pulse follows. Hundreds of places of a few visits each
        /// make every total blazing, and every pill pulsed.
        let hottestPlaceIntensity: FlameIntensity

        /// Follows the total because that is the number the pill shows. The
        /// total is never below its largest member, so a hot place keeps its
        /// heat when it merges into a cluster (#158).
        var intensity: FlameIntensity {
            FlameIntensity(visitCount: totalVisits)
        }
    }

    var summary: Summary {
        let counted = rankings.countedMostVisitedFirst
        return Summary(
            placeCount: rankings.count,
            totalVisits: counted.reduce(0) { $0 + $1.visits },
            leadingEmojis: counted.prefix(2).map(\.ranking.place.emoji).joined(),
            hottestPlaceIntensity: FlameIntensity(visitCount: counted.first?.visits ?? 0)
        )
    }
}

extension Array where Element == PlaceRanking {
    /// Ties keep their current order, so the result does not reshuffle
    /// between rebuilds. Each count is read once: it walks the place's visits.
    var countedMostVisitedFirst: [(ranking: PlaceRanking, visits: Int)] {
        map { (ranking: $0, visits: $0.totalVisits) }
            .enumerated()
            .sorted { lhs, rhs in
                lhs.element.visits == rhs.element.visits
                    ? lhs.offset < rhs.offset
                    : lhs.element.visits > rhs.element.visits
            }
            .map(\.element)
    }

    var mostVisitedFirst: [PlaceRanking] {
        countedMostVisitedFirst.map(\.ranking)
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
    var pulseIntensity: FlameIntensity?
    let isOnScreen: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    private var pulses: Bool {
        HeatMotion.pulses(pulseIntensity ?? intensity, reduceMotion: reduceMotion, isOnScreen: isOnScreen)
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
        dynamicTypeSize(...ClusterGrid.largestTextSize)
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
        .fixedSize()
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
        // iOS 17 offers an annotation less than its width and cut the
        // places and the number down to "…".
        .fixedSize()
        .modifier(HeatCapsuleStyle(
            intensity: summary.intensity,
            pulseIntensity: summary.hottestPlaceIntensity,
            isOnScreen: pulsesWhenHot
        ))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.accessibilityText(for: summary))
        .accessibilityHint("Shows these places")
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
