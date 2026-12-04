import MapKit

enum ClusterTapAction {
    case zoom(MKCoordinateRegion)
    case list
}

enum MapClustering {
    static let radiusFactor = 0.08
    static let zoomPadding = 1.4
    static let minimumSpanMeters = 300.0
    static let reachedTolerance = 1.15

    private static let metersPerDegree = 111_320.0

    /// Greedy and anchor-based: each unused element absorbs the later ones
    /// within `radius` of itself on both axes. Members are never compared with
    /// each other, so a chain of near neighbours does not merge into one group.
    static func groups<Element>(
        of elements: [Element],
        radius: Double,
        coordinate: (Element) -> CLLocationCoordinate2D
    ) -> [[Element]] {
        let coordinates = elements.map(coordinate)
        var used = Set<Int>()
        var result: [[Element]] = []

        for anchor in elements.indices where !used.contains(anchor) {
            used.insert(anchor)
            var group = [elements[anchor]]

            for other in elements.indices where other > anchor && !used.contains(other) {
                let latitudeGap = abs(coordinates[anchor].latitude - coordinates[other].latitude)
                let longitudeGap = abs(coordinates[anchor].longitude - coordinates[other].longitude)
                if latitudeGap < radius && longitudeGap < radius {
                    group.append(elements[other])
                    used.insert(other)
                }
            }

            result.append(group)
        }

        return result
    }

    static func zoomRegion(for coordinates: [CLLocationCoordinate2D]) -> MKCoordinateRegion {
        let latitudes = coordinates.map(\.latitude)
        let longitudes = coordinates.map(\.longitude)
        let minLatitude = latitudes.min() ?? 0
        let maxLatitude = latitudes.max() ?? 0
        let minLongitude = longitudes.min() ?? 0
        let maxLongitude = longitudes.max() ?? 0

        let center = CLLocationCoordinate2D(
            latitude: (minLatitude + maxLatitude) / 2,
            longitude: (minLongitude + maxLongitude) / 2
        )
        let minimumLatitudeDelta = minimumSpanMeters / metersPerDegree
        let minimumLongitudeDelta = minimumSpanMeters / (metersPerDegree * cos(center.latitude * .pi / 180))

        return MKCoordinateRegion(
            center: center,
            span: MKCoordinateSpan(
                latitudeDelta: min(180, max((maxLatitude - minLatitude) * zoomPadding, minimumLatitudeDelta)),
                longitudeDelta: min(360, max((maxLongitude - minLongitude) * zoomPadding, minimumLongitudeDelta))
            )
        )
    }

    static func canSeparate(_ coordinates: [CLLocationCoordinate2D], in region: MKCoordinateRegion) -> Bool {
        groups(of: coordinates, radius: region.span.latitudeDelta * radiusFactor) { $0 }.count > 1
    }

    /// The map widens whichever axis its own aspect ratio needs, so the camera
    /// has arrived once either axis is down to the target.
    static func hasReached(_ target: MKCoordinateRegion, visible: MKCoordinateRegion) -> Bool {
        let latitudeRatio = visible.span.latitudeDelta / target.span.latitudeDelta
        let longitudeRatio = visible.span.longitudeDelta / target.span.longitudeDelta
        return min(latitudeRatio, longitudeRatio) <= reachedTolerance
    }

    static func tapAction(
        for coordinates: [CLLocationCoordinate2D],
        visible: MKCoordinateRegion?
    ) -> ClusterTapAction {
        let target = zoomRegion(for: coordinates)
        guard canSeparate(coordinates, in: target) else { return .list }
        if let visible, hasReached(target, visible: visible) { return .list }
        return .zoom(target)
    }
}
