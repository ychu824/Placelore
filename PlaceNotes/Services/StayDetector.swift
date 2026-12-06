import Foundation
import CoreLocation

/// Pure-function helpers for stay detection: clustering, weighted centers, and confidence scoring.
/// Extracted from LocationManager so they can be unit-tested without CLLocationManager.
enum StayDetector {

    /// Maximum accuracy (meters) to attempt venue labeling. Beyond this, fall back to address.
    static let maxAccuracyForVenueLabel: CLLocationAccuracy = 50

    /// Maximum horizontal accuracy (meters) to accept a dwell sample.
    /// Samples noisier than this are dropped.
    static let maxSampleAccuracy: CLLocationAccuracy = 65

    // MARK: - Weighted Center

    /// Compute a weighted center from samples, giving more weight to more accurate ones.
    /// Weight = 1 / horizontalAccuracy (clamped to min 1.0).
    static func weightedCenter(of samples: [LocationSample]) -> CLLocationCoordinate2D {
        guard !samples.isEmpty else {
            return CLLocationCoordinate2D(latitude: 0, longitude: 0)
        }

        var totalWeight: Double = 0
        var weightedLat: Double = 0
        var weightedLon: Double = 0

        for s in samples {
            let weight = 1.0 / max(s.horizontalAccuracy, 1.0)
            weightedLat += s.coordinate.latitude * weight
            weightedLon += s.coordinate.longitude * weight
            totalWeight += weight
        }

        return CLLocationCoordinate2D(
            latitude: weightedLat / totalWeight,
            longitude: weightedLon / totalWeight
        )
    }

    // MARK: - Cluster Building

    /// Build a StayCluster from collected samples.
    static func buildCluster(from samples: [LocationSample], startDate: Date) -> StayCluster {
        let center = weightedCenter(of: samples)
        let centerLoc = CLLocation(latitude: center.latitude, longitude: center.longitude)

        let spread = samples.map { s in
            CLLocation(latitude: s.coordinate.latitude, longitude: s.coordinate.longitude)
                .distance(from: centerLoc)
        }.max() ?? 0

        let sortedAccuracies = samples.map(\.horizontalAccuracy).sorted()
        let medianAccuracy: Double
        if sortedAccuracies.isEmpty {
            medianAccuracy = 100
        } else if sortedAccuracies.count % 2 == 0 {
            medianAccuracy = (sortedAccuracies[sortedAccuracies.count / 2 - 1] + sortedAccuracies[sortedAccuracies.count / 2]) / 2
        } else {
            medianAccuracy = sortedAccuracies[sortedAccuracies.count / 2]
        }

        return StayCluster(
            samples: samples,
            center: center,
            startDate: startDate,
            medianAccuracy: medianAccuracy,
            spreadMeters: spread
        )
    }

    // MARK: - Confidence

    /// Determine confidence based on accuracy, dwell time, and cluster spread.
    static func computeConfidence(accuracy: Double, dwellSeconds: TimeInterval?, clusterSpread: Double?) -> PlaceConfidence {
        var score = 0

        // Accuracy scoring
        if accuracy <= 15 { score += 3 }
        else if accuracy <= 30 { score += 2 }
        else if accuracy <= maxAccuracyForVenueLabel { score += 1 }

        // Dwell time scoring
        if let dwell = dwellSeconds {
            if dwell >= 1800 { score += 3 }       // 30+ min
            else if dwell >= 600 { score += 2 }    // 10+ min
            else if dwell >= 300 { score += 1 }    // 5+ min
        }

        // Cluster spread scoring (lower is better)
        if let spread = clusterSpread {
            if spread <= 30 { score += 2 }
            else if spread <= 60 { score += 1 }
        }

        if score >= 6 { return .high }
        if score >= 3 { return .medium }
        return .low
    }

    // MARK: - Sample Filtering

    /// Whether a location sample should be accepted based on accuracy, speed, and freshness.
    static func shouldAcceptSample(
        horizontalAccuracy: CLLocationAccuracy,
        speed: CLLocationSpeed,
        timestamp: Date,
        maxAccuracy: CLLocationAccuracy = maxSampleAccuracy,
        maxSpeed: CLLocationSpeed = 2.0,
        maxAge: TimeInterval = 30
    ) -> Bool {
        let isAccurate = horizontalAccuracy >= 0 && horizontalAccuracy <= maxAccuracy
        let isStationary = speed < 0 || speed <= maxSpeed
        let isRecent = abs(timestamp.timeIntervalSinceNow) < maxAge
        return isAccurate && isStationary && isRecent
    }

    // MARK: - Leaving the Dwell

    struct DwellReading: Equatable {
        let hasLeft: Bool
        /// Noisy fixes outside the dwell since the last good fix inside it.
        let noisyFixesOutside: Int
    }

    static let noisyFixesToLeave = 3

    /// What a fix says about the dwell the user is in. A fix accurate
    /// enough to be a dwell sample is taken at its word. A noisier one
    /// leaves at once only when, wrong by all its accuracy, it would still
    /// be outside; otherwise it takes `noisyFixesToLeave` of them outside
    /// with no good fix inside between. One noisy fix ended the stay the
    /// user was in; ignoring them all kept a stay at the door of a building
    /// no good fix reaches. Noisy fixes inside neither count nor clear the
    /// count: they scatter around the place the user is in. A fix with no
    /// accuracy says nothing.
    static func readDwell(
        distanceFromCenter: CLLocationDistance,
        horizontalAccuracy: CLLocationAccuracy,
        dwellRadiusMeters: Double,
        noisyFixesOutside: Int,
        trustedAccuracy: CLLocationAccuracy = maxSampleAccuracy
    ) -> DwellReading {
        guard horizontalAccuracy >= 0 else {
            return DwellReading(hasLeft: false, noisyFixesOutside: noisyFixesOutside)
        }
        if horizontalAccuracy <= trustedAccuracy {
            return DwellReading(hasLeft: distanceFromCenter >= dwellRadiusMeters, noisyFixesOutside: 0)
        }
        if distanceFromCenter - horizontalAccuracy >= dwellRadiusMeters {
            return DwellReading(hasLeft: true, noisyFixesOutside: 0)
        }
        guard distanceFromCenter >= dwellRadiusMeters else {
            return DwellReading(hasLeft: false, noisyFixesOutside: noisyFixesOutside)
        }
        let count = noisyFixesOutside + 1
        return count >= noisyFixesToLeave
            ? DwellReading(hasLeft: true, noisyFixesOutside: 0)
            : DwellReading(hasLeft: false, noisyFixesOutside: count)
    }

    /// Whether the dwell is due to be recorded. Not while noisy fixes land
    /// outside it: the user may be in the building next door.
    static func isDwellReadyToRecord(elapsed: TimeInterval, threshold: TimeInterval, isRecorded: Bool, noisyFixesOutside: Int) -> Bool {
        elapsed >= threshold && !isRecorded && noisyFixesOutside == 0
    }

    // MARK: - Dwell Gap Cross-Check

    /// A CLVisit event observed during a tracking session.
    struct VisitEvent {
        let timestamp: Date
        let coordinate: CLLocationCoordinate2D
    }

    /// Decide whether the user provably left the dwell area during a gap in
    /// `didUpdateLocations` callbacks. Used to distinguish "iOS auto-paused
    /// while user stayed" from "user genuinely left and returned to the same
    /// area." Returns true only when at least one CLVisit event landed inside
    /// `(from, to)` at a coordinate farther than `dwellRadiusMeters` from
    /// `dwellCenter` — strong evidence the user was elsewhere during the gap.
    static func didUserLeaveDuringGap(
        visitEvents: [VisitEvent],
        from: Date,
        to: Date,
        dwellCenter: CLLocationCoordinate2D,
        dwellRadiusMeters: Double
    ) -> Bool {
        guard from < to else { return false }
        let centerLoc = CLLocation(latitude: dwellCenter.latitude, longitude: dwellCenter.longitude)
        return visitEvents.contains { event in
            guard event.timestamp > from, event.timestamp < to else { return false }
            let eventLoc = CLLocation(latitude: event.coordinate.latitude, longitude: event.coordinate.longitude)
            return eventLoc.distance(from: centerLoc) > dwellRadiusMeters
        }
    }

    // MARK: - Orphan Visit Detection

    /// Whether the user has clearly moved away from a place far enough that an
    /// open visit there should be closed even if the dwell-finalize path missed
    /// it. Requires a trustworthy fix (accuracy in `(0, maxAcceptableAccuracy]`)
    /// so noisy GPS jumps don't prematurely end a stay.
    static func hasUserLeftPlace(
        placeLatitude: Double,
        placeLongitude: Double,
        currentLatitude: Double,
        currentLongitude: Double,
        currentAccuracy: CLLocationAccuracy,
        maxAcceptableAccuracy: CLLocationAccuracy,
        thresholdMeters: Double
    ) -> Bool {
        guard currentAccuracy >= 0, currentAccuracy <= maxAcceptableAccuracy else { return false }
        let placeLoc = CLLocation(latitude: placeLatitude, longitude: placeLongitude)
        let currentLoc = CLLocation(latitude: currentLatitude, longitude: currentLongitude)
        return currentLoc.distance(from: placeLoc) > thresholdMeters
    }
}
