import SwiftUI
import SwiftData
import MapKit

struct DayTrajectoryView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.isOnScreen) private var isOnScreen
    let day: Date

    @State private var rawSamples: [RawLocationSample] = []
    @State private var segments: [TrajectorySegment] = []
    @State private var stats: TrajectoryStats?
    @State private var dayPlaces: [Place] = []
    @State private var selectedPlace: Place?
    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var dayVisits: [Visit] = []
    @State private var selectedVisit: Visit.ID?
    @State private var showAllSamples = false
    @State private var openedPlace: Place?
    @State private var loadedDay: Date?
    @State private var notePlace: Place?

    private var isPathAvailable: Bool { !segments.isEmpty }

    /// What the last load found, less what was deleted since: the screen can
    /// be drawn between a delete made elsewhere and the load that follows it.
    private var liveDayPlaces: [Place] { dayPlaces.filter(\.isLive) }
    private var liveDayVisits: [Visit] { dayVisits.filter { $0.isLive && $0.place?.isLive != false } }

    private var dayRange: (start: Date, end: Date) {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: day)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
        return (start, end)
    }

    var body: some View {
        ZStack {
            Map(position: $cameraPosition, selection: $selectedPlace) {
                TrajectoryPolyline(segments: segments, colorMode: .time)

                if showAllSamples {
                    // Indexed identity — timestamps can collide (CoreLocation
                    // delivers duplicate-timestamp fixes), which would give
                    // ForEach duplicate IDs.
                    ForEach(Array(segments.flatMap(\.points).enumerated()), id: \.offset) { _, point in
                        Annotation(
                            "",
                            coordinate: point.coordinate
                        ) {
                            Circle()
                                .fill(Color.blue.opacity(0.7))
                                .frame(width: 6, height: 6)
                                .overlay(
                                    Circle().stroke(Color.white, lineWidth: 1)
                                )
                        }
                    }
                }

                ForEach(rankings(), id: \.id) { ranking in
                    Annotation(
                        ranking.place.displayName,
                        coordinate: ranking.place.coordinate
                    ) {
                        PlaceAnnotationView(ranking: ranking, pulsesWhenHot: isOnScreen)
                            .mapPinTextSize()
                    }
                    .tag(ranking.place)
                }
            }
            .mapStyle(.standard(showsTraffic: false))
            .mapControls {
                MapCompass()
                MapScaleView()
            }

            VStack {
                TrajectoryHeaderCard(day: day, stats: stats, isPathAvailable: isPathAvailable)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                Spacer()
            }

            MapFoot(
                place: selectedPlace,
                onOpen: { openedPlace = $0 },
                onAddNote: { notePlace = $0 },
                onClose: { selectedPlace = nil }
            ) {
                VStack(spacing: 12) {
                    Button {
                        showAllSamples.toggle()
                    } label: {
                        Image(systemName: showAllSamples ? "circle.grid.3x3.fill" : "circle.grid.3x3")
                            .font(.title3)
                            .foregroundStyle(showAllSamples ? Color.accentColor : Color.theme(.textPrimary))
                            .padding(12)
                            .background(.regularMaterial)
                            .clipShape(Circle())
                            .shadow(radius: 2)
                    }
                    Button {
                        selectedVisit = nil
                        withAnimation {
                            cameraPosition = initialCamera(segments: segments, places: liveDayPlaces)
                        }
                    } label: {
                        Image(systemName: "scope")
                            .font(.title3)
                            .padding(12)
                            .background(.regularMaterial)
                            .clipShape(Circle())
                            .shadow(radius: 2)
                    }
                }
            } rest: {
                // The card takes the strip's place: both at once leave little
                // of the map.
                if !liveDayVisits.isEmpty {
                    TrajectoryTimelineStrip(
                        visits: liveDayVisits,
                        selectedVisitID: selectedVisit,
                        onTapVisit: recenterToVisit
                    )
                }
            }

            if !isPathAvailable && liveDayPlaces.isEmpty {
                emptyOverlay
            }
        }
        .navigationTitle(navTitle)
        .navigationBarTitleDisplayMode(.inline)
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
        // The day's places and stays are held since the last load, and the
        // place's own screen can delete the place or one of its stays.
        .onChange(of: openedPlace == nil) { _, isBack in
            if isBack {
                if selectedPlace?.isLive == false {
                    selectedPlace = nil
                }
                reloadData()
            }
        }
        .task(id: day) {
            // Once a day. This runs again when the place's screen is popped,
            // and the camera stays where the person left it.
            guard loadedDay != day else { return }
            load()
            loadedDay = day
        }
        .onReturnToScreen {
            refreshAfterReturn()
        }
        // Reads the samples again instead of the ones held since the screen
        // opened: the retention sweep may have deleted some since, and a
        // deleted model must not be read.
        .onChange(of: showAllSamples) { _, _ in
            reloadData()
        }
    }

    private var navTitle: String {
        DateText.monthDay(day)
    }

    private var emptyOverlay: some View {
        VStack {
            Spacer()
            Text("No location data recorded for this day")
                .font(.callout)
                .padding(12)
                .background(.regularMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .padding(.bottom, 32)
        }
    }

    /// Build a synthetic ranking-per-place so we can reuse PlaceAnnotationView.
    /// `qualifiedStays` and `totalMinutes` here are scoped to this day only.
    private func rankings() -> [PlaceRanking] {
        let range = dayRange
        return liveDayPlaces.map { place in
            let visitsToday = place.visits.filter {
                $0.arrivalDate >= range.start && $0.arrivalDate < range.end
            }
            let minutesToday = visitsToday.reduce(0) { $0 + $1.durationMinutes }
            return PlaceRanking(
                place: place,
                qualifiedStays: visitsToday.count,
                totalMinutes: minutesToday
            )
        }
    }

    private func load() {
        reloadData()
        selectedVisit = nil
        cameraPosition = initialCamera(segments: segments, places: dayPlaces)
    }

    /// Keeps the camera where the user left it, unless the day had nothing
    /// to frame before.
    private func refreshAfterReturn() {
        let wasEmpty = segments.isEmpty && dayPlaces.isEmpty
        reloadData()
        if wasEmpty {
            cameraPosition = initialCamera(segments: segments, places: dayPlaces)
        }
    }

    private func reloadData() {
        let range = dayRange
        let dayStart = range.start
        let dayEnd = range.end

        let sampleDescriptor = FetchDescriptor<RawLocationSample>(
            predicate: #Predicate {
                $0.timestamp >= dayStart
                && $0.timestamp < dayEnd
                && $0.filterStatus == "accepted"
            },
            sortBy: [SortDescriptor(\.timestamp)]
        )
        let samples = (try? modelContext.fetch(sampleDescriptor)) ?? []

        let placeDescriptor = FetchDescriptor<Place>()
        let allPlaces = (try? modelContext.fetch(placeDescriptor)) ?? []
        let placesToday = allPlaces.filter { place in
            place.visits.contains { $0.arrivalDate >= dayStart && $0.arrivalDate < dayEnd }
        }

        let visitDescriptor = FetchDescriptor<Visit>(
            predicate: #Predicate {
                $0.arrivalDate >= dayStart && $0.arrivalDate < dayEnd
            },
            sortBy: [SortDescriptor(\.arrivalDate)]
        )
        let visitsToday = (try? modelContext.fetch(visitDescriptor)) ?? []

        self.rawSamples = samples
        self.dayPlaces = placesToday
        self.dayVisits = visitsToday
        rebuildTrajectory()
    }

    private func rebuildTrajectory() {
        let epsilon: Double = showAllSamples ? 0 : 5
        let builtSegments = TrajectoryBuilder.build(
            samples: rawSamples,
            day: day,
            epsilonMeters: epsilon
        )
        self.segments = builtSegments
        self.stats = TrajectoryBuilder.computeStats(
            segments: builtSegments,
            rawSampleCount: rawSamples.count,
            placeCount: dayPlaces.count
        )
    }

    private func recenterToVisit(_ visit: Visit) {
        guard let place = visit.place else { return }
        selectedVisit = visit.id
        withAnimation {
            cameraPosition = .region(MKCoordinateRegion(
                center: place.coordinate,
                latitudinalMeters: 200,
                longitudinalMeters: 200
            ))
        }
    }

    private static let minimumSpanMeters = 550.0

    private func initialCamera(
        segments: [TrajectorySegment],
        places: [Place]
    ) -> MapCameraPosition {
        var coords: [CLLocationCoordinate2D] = []
        coords.append(contentsOf: segments.flatMap { $0.points.map(\.coordinate) })
        coords.append(contentsOf: places.map(\.coordinate))

        guard !coords.isEmpty else { return .automatic }
        // The shared region takes the short way round: a day that starts in
        // Tokyo and ends in San Francisco is framed over the Pacific.
        return .region(MapClustering.region(holding: coords, minimumSpanMeters: Self.minimumSpanMeters))
    }
}
