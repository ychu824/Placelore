import SwiftUI
import MapKit

struct TripDetailView: View {
    let trip: Trip

    @State private var selectedPlace: Place?
    @State private var visitForAlternatives: Visit?
    @State private var trajectoryDay: Date?
    @State private var refreshID = UUID()

    private var uniquePlaces: [Place] {
        var seen = Set<UUID>()
        var places: [Place] = []
        for v in trip.liveVisits {
            if let p = v.place, !seen.contains(p.id) {
                seen.insert(p.id)
                places.append(p)
            }
        }
        return places
    }

    private var visitsByDay: [(date: Date, visits: [Visit])] {
        let cal = Calendar.current
        let grouped = Dictionary(grouping: trip.liveVisits) { cal.startOfDay(for: $0.arrivalDate) }
        return grouped
            .sorted { $0.key < $1.key }
            .map { (date: $0.key, visits: $0.value.sorted { $0.arrivalDate < $1.arrivalDate }) }
    }

    private var initialCameraPosition: MapCameraPosition {
        let span = MKCoordinateSpan(latitudeDelta: 0.5, longitudeDelta: 0.5)
        return .region(MKCoordinateRegion(center: trip.centroid, span: span))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Map(initialPosition: initialCameraPosition) {
                    ForEach(uniquePlaces) { place in
                        Marker(place.displayName, coordinate: place.coordinate)
                    }
                }
                .frame(height: 240)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                HStack(spacing: 16) {
                    Label("\(trip.dayCount) days", systemImage: "calendar")
                    Label("\(uniquePlaces.count) places", systemImage: "mappin")
                    Label("\(trip.photoCount) photos", systemImage: "photo")
                }
                .font(.footnote)
                .foregroundStyle(.theme(.textSecondary))

                ForEach(visitsByDay, id: \.date) { day in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(DateText.weekdayAndDay(day.date))
                                .font(.headline)
                            Spacer()
                            Button {
                                trajectoryDay = day.date
                            } label: {
                                Label("Map", systemImage: "map")
                                    .font(.subheadline)
                                    .labelStyle(.iconOnly)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(Color.accentColor)
                        }
                        .padding(.top, 8)

                        ForEach(Array(day.visits.enumerated()), id: \.element.id) { idx, visit in
                            if let place = visit.place {
                                let nextSameDay: Date? = {
                                    let nextIdx = idx + 1
                                    guard nextIdx < day.visits.count else { return nil }
                                    return day.visits[nextIdx].arrivalDate
                                }()
                                Button {
                                    selectedPlace = place
                                } label: {
                                    LogbookVisitRow(visit: visit, place: place, nextSameDayArrival: nextSameDay) {
                                        visitForAlternatives = visit
                                    }
                                }
                                .buttonStyle(.plain)
                                Divider()
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(.theme(.background))
        .id(refreshID)
        .navigationTitle(trip.title)
        .navigationBarTitleDisplayMode(.large)
        .navigationDestination(item: $selectedPlace) { place in
            PlaceDetailView(place: place)
        }
        .navigationDestination(item: $trajectoryDay) { day in
            DayTrajectoryView(day: day)
        }
        .sheet(item: $visitForAlternatives) { visit in
            AlternativePlacePicker(visit: visit) {
                refreshID = UUID()
            }
        }
    }
}
