import MapKit

enum ClusterTapAction {
    case zoom(MKCoordinateRegion)
    case list
}

enum MapClustering {
    static let radiusFactor = 0.08
    static let zoomPadding = 1.4
    static let minimumSpanMeters = 300.0
    /// One place opens on its neighbourhood, not on its doorstep.
    static let overviewMinimumSpanMeters = 2_000.0
    /// About a metropolitan area either way.
    static let overviewRadiusDegrees = 1.0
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
        var isUsed = [Bool](repeating: false, count: elements.count)
        var result: [[Element]] = []

        for anchor in elements.indices where !isUsed[anchor] {
            isUsed[anchor] = true
            var group = [elements[anchor]]

            for other in elements.indices.dropFirst(anchor + 1) where !isUsed[other] {
                let latitudeGap = abs(coordinates[anchor].latitude - coordinates[other].latitude)
                // The cheap test first: with every place in view, this
                // runs for each pair of them.
                guard latitudeGap < radius else { continue }
                let longitudeGap = abs(wrapped(coordinates[anchor].longitude - coordinates[other].longitude))
                if longitudeGap < radius {
                    group.append(elements[other])
                    isUsed[other] = true
                }
            }

            result.append(group)
        }

        return result
    }

    static func zoomRegion(for coordinates: [CLLocationCoordinate2D]) -> MKCoordinateRegion {
        region(holding: coordinates, minimumSpanMeters: minimumSpanMeters)
    }

    /// Where the map opens: on the places around the first one, which the
    /// caller ranks first. Holding every place would open on a view of the
    /// globe for anyone with one trip abroad, every pin a cluster. Nil
    /// without places: the map's own default is then as good as any.
    static func overviewRegion(for coordinates: [CLLocationCoordinate2D]) -> MKCoordinateRegion? {
        guard let aroundTheFirst = groups(of: coordinates, radius: overviewRadiusDegrees, coordinate: { $0 }).first else {
            return nil
        }
        return region(holding: aroundTheFirst, minimumSpanMeters: overviewMinimumSpanMeters)
    }

    /// The mean position. Longitudes are measured from the first one, so
    /// places either side of the antimeridian average to a point between
    /// them and not to one on the far side of the globe.
    static func centroid(of coordinates: [CLLocationCoordinate2D]) -> CLLocationCoordinate2D? {
        guard let first = coordinates.first else { return nil }
        let count = Double(coordinates.count)
        let offset = coordinates.reduce(0) { $0 + wrapped($1.longitude - first.longitude) } / count
        return CLLocationCoordinate2D(
            latitude: coordinates.reduce(0) { $0 + $1.latitude } / count,
            longitude: wrapped(first.longitude + offset)
        )
    }

    /// A difference or sum of longitudes, brought back into -180...180.
    private static func wrapped(_ degrees: Double) -> Double {
        let remainder = degrees.truncatingRemainder(dividingBy: 360)
        if remainder > 180 { return remainder - 360 }
        if remainder < -180 { return remainder + 360 }
        return remainder
    }

    static func region(
        holding coordinates: [CLLocationCoordinate2D],
        minimumSpanMeters: Double
    ) -> MKCoordinateRegion {
        let latitudes = coordinates.map(\.latitude)
        let minLatitude = latitudes.min() ?? 0
        let maxLatitude = latitudes.max() ?? 0
        let longitudes = longitudeArc(holding: coordinates.map(\.longitude))

        let latitudeDelta = min(180, max((maxLatitude - minLatitude) * zoomPadding, minimumSpanMeters / metersPerDegree))
        // The padding must not carry an edge past a pole: the map refuses
        // such a region. Moved back inside, it still holds every place.
        let centerLatitude = min(
            max((minLatitude + maxLatitude) / 2, -90 + latitudeDelta / 2),
            90 - latitudeDelta / 2
        )
        let minimumLongitudeDelta = minimumSpanMeters / (metersPerDegree * cos(centerLatitude * .pi / 180))

        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: centerLatitude, longitude: longitudes.center),
            span: MKCoordinateSpan(
                latitudeDelta: latitudeDelta,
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

    /// How many annotations the map is handed at once. Each one costs it
    /// time whenever any of them changes: with eight hundred, about half a
    /// second at the end of every zoom.
    static let drawnLimit = 100

    /// What to hand the map: everything while that is little, and past
    /// `drawnLimit` the nearest to the middle of the view. Near is counted
    /// in views, so a tall screen reaches as far up as it does across. A
    /// pan that goes past them finds its pins when it ends.
    static func drawn<Element>(
        _ elements: [Element],
        around region: MKCoordinateRegion,
        coordinate: (Element) -> CLLocationCoordinate2D
    ) -> [Element] {
        guard elements.count > drawnLimit else { return elements }
        let latitudeSpan = max(region.span.latitudeDelta, .leastNonzeroMagnitude)
        let longitudeSpan = max(region.span.longitudeDelta, .leastNonzeroMagnitude)
        let distances = elements.map { element in
            let place = coordinate(element)
            return max(
                abs(place.latitude - region.center.latitude) / latitudeSpan,
                abs(wrapped(place.longitude - region.center.longitude)) / longitudeSpan
            )
        }
        let nearest = elements.indices
            .sorted { distances[$0] != distances[$1] ? distances[$0] < distances[$1] : $0 < $1 }
            .prefix(drawnLimit)
        return nearest.sorted().map { elements[$0] }
    }

    /// Where the camera goes when none of these places is in view: around
    /// the one nearest to it, so that what lies just outside comes in and
    /// not the far side of the list.
    static func regionBringingIntoSight(_ coordinates: [CLLocationCoordinate2D], from view: MKCoordinateRegion) -> MKCoordinateRegion? {
        guard !isAnyVisible(coordinates, in: view) else { return nil }
        let center = view.center
        let eastScale = cos(center.latitude * .pi / 180)
        func squaredDistance(_ place: CLLocationCoordinate2D) -> Double {
            let north = place.latitude - center.latitude
            let east = wrapped(place.longitude - center.longitude) * eastScale
            return north * north + east * east
        }
        return overviewRegion(for: coordinates.sorted { squaredDistance($0) < squaredDistance($1) })
    }

    static func isAnyVisible(_ coordinates: [CLLocationCoordinate2D], in region: MKCoordinateRegion) -> Bool {
        coordinates.contains { place in
            abs(place.latitude - region.center.latitude) <= region.span.latitudeDelta / 2
                && abs(wrapped(place.longitude - region.center.longitude)) <= region.span.longitudeDelta / 2
        }
    }

    /// Two elements with one key must not both become annotations; the first
    /// stays, in its place.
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
