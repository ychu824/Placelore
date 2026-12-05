import MapKit

enum ClusterTapAction {
    case zoom(MKCoordinateRegion)
    case list
}

enum MapClustering {
    static let radiusFactor = 0.08
    static let zoomPadding = 1.4
    static let minimumSpanMeters = 300.0
    static let overviewMinimumSpanMeters = 2_000.0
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
        region(holding: coordinates, minimumSpanMeters: minimumSpanMeters)
    }

    /// Where the map opens. Nil without places: the map's own default is
    /// then as good as any.
    static func overviewRegion(for coordinates: [CLLocationCoordinate2D]) -> MKCoordinateRegion? {
        coordinates.isEmpty ? nil : region(holding: coordinates, minimumSpanMeters: overviewMinimumSpanMeters)
    }

    private static func region(
        holding coordinates: [CLLocationCoordinate2D],
        minimumSpanMeters: Double
    ) -> MKCoordinateRegion {
        let latitudes = coordinates.map(\.latitude)
        let minLatitude = latitudes.min() ?? 0
        let maxLatitude = latitudes.max() ?? 0
        let longitudes = longitudeArc(holding: coordinates.map(\.longitude))

        let center = CLLocationCoordinate2D(
            latitude: (minLatitude + maxLatitude) / 2,
            longitude: longitudes.center
        )
        let minimumLatitudeDelta = minimumSpanMeters / metersPerDegree
        let minimumLongitudeDelta = minimumSpanMeters / (metersPerDegree * cos(center.latitude * .pi / 180))

        return MKCoordinateRegion(
            center: center,
            span: MKCoordinateSpan(
                latitudeDelta: min(180, max((maxLatitude - minLatitude) * zoomPadding, minimumLatitudeDelta)),
                longitudeDelta: min(360, max(longitudes.span * zoomPadding, minimumLongitudeDelta))
            )
        )
    }

    /// The shortest arc that holds every longitude: places either side of
    /// the antimeridian are a few degrees apart, not most of the globe.
    private static func longitudeArc(holding longitudes: [Double]) -> (center: Double, span: Double) {
        let sorted = longitudes
            .map { ($0.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) }
            .sorted()
        guard let first = sorted.first, let last = sorted.last else { return (0, 0) }

        var start = first
        var widestGap = first + 360 - last
        for (previous, next) in zip(sorted, sorted.dropFirst()) where next - previous > widestGap {
            widestGap = next - previous
            start = next
        }

        let span = 360 - widestGap
        let center = (start + span / 2).truncatingRemainder(dividingBy: 360)
        return (center > 180 ? center - 360 : center, span)
    }

    /// The first element with each key stays, in its place.
    static func unique<Element, Key: Hashable>(_ elements: [Element], by key: (Element) -> Key) -> [Element] {
        var seen = Set<Key>()
        return elements.filter { seen.insert(key($0)).inserted }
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
