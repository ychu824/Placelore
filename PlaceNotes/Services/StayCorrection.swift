import Foundation
import CoreLocation
import SwiftData
import os

/// Moving a stay to the place it was really at, with all that belongs to it.
enum StayCorrection {
    private static let logger = Logger(subsystem: "dev.placelore.app", category: "StayCorrection")

    /// Two places of one name this close together are one place.
    private static let samePlaceDegrees = 0.0001

    /// Returns the place the stay is at afterwards.
    @MainActor
    @discardableResult
    static func move(_ visit: Visit, to candidate: PlaceCandidate, in context: ModelContext) -> Place {
        let previous = visit.place
        // A note written from the old place's own page while the stay lasted
        // is shown under the stay. Read before the stay leaves the place:
        // afterwards nothing says the note was its.
        let writtenDuring = StayEntries.belonging(to: visit).filter { $0.visit == nil }

        let newPlace = storedPlace(for: candidate, in: context) ?? makePlace(for: candidate, in: context)

        if let previous, previous !== newPlace,
           let index = previous.visits.firstIndex(where: { $0 === visit }) {
            previous.visits.remove(at: index)
        }
        visit.movePlace(to: newPlace)
        for entry in writtenDuring {
            entry.place = newPlace
        }
        visit.placeConfirmed = true
        visit.alternativePlaces = alternatives(of: visit, without: candidate, leaving: previous, for: newPlace)

        do {
            try context.save()
        } catch {
            logger.error("Saving a corrected stay failed: \(error.localizedDescription, privacy: .public)")
        }
        return newPlace
    }

    @MainActor
    private static func storedPlace(for candidate: PlaceCandidate, in context: ModelContext) -> Place? {
        let name = candidate.name
        let minLatitude = candidate.latitude - samePlaceDegrees
        let maxLatitude = candidate.latitude + samePlaceDegrees
        let minLongitude = candidate.longitude - samePlaceDegrees
        let maxLongitude = candidate.longitude + samePlaceDegrees
        let descriptor = FetchDescriptor<Place>(
            predicate: #Predicate<Place> {
                $0.name == name &&
                $0.latitude >= minLatitude && $0.latitude <= maxLatitude &&
                $0.longitude >= minLongitude && $0.longitude <= maxLongitude
            }
        )
        do {
            return try context.fetch(descriptor).first
        } catch {
            logger.error("Looking up the corrected place failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    @MainActor
    private static func makePlace(for candidate: PlaceCandidate, in context: ModelContext) -> Place {
        let place = Place(
            name: candidate.name,
            latitude: candidate.latitude,
            longitude: candidate.longitude,
            category: candidate.category,
            city: candidate.city,
            state: candidate.state
        )
        context.insert(place)
        return place
    }

    /// The place the stay was moved from is offered next time, in case the
    /// correction was the mistake.
    private static func alternatives(
        of visit: Visit,
        without picked: PlaceCandidate,
        leaving previous: Place?,
        for newPlace: Place
    ) -> [PlaceCandidate] {
        var remaining = visit.alternativePlaces.filter { $0.id != picked.id }
        guard let previous, previous !== newPlace else { return remaining }
        let isListed = remaining.contains { other in
            other.name == previous.name &&
            abs(other.latitude - previous.latitude) < samePlaceDegrees &&
            abs(other.longitude - previous.longitude) < samePlaceDegrees
        }
        if !isListed {
            let newCenter = CLLocation(latitude: newPlace.latitude, longitude: newPlace.longitude)
            let previousCenter = CLLocation(latitude: previous.latitude, longitude: previous.longitude)
            remaining.append(PlaceCandidate(
                name: previous.name,
                latitude: previous.latitude,
                longitude: previous.longitude,
                category: previous.category,
                city: previous.city,
                state: previous.state,
                distanceMeters: previousCenter.distance(from: newCenter)
            ))
        }
        return remaining
    }
}
