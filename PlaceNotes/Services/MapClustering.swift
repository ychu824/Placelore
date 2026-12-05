import MapKit
import SwiftUI

enum ClusterTapAction {
    case zoom(MKCoordinateRegion)
    case list
}

struct ClusterCell: Equatable {
    let latitude: Double
    let longitude: Double
}

/// The map and a pill, in points. A cluster's cell is a pill's size on the
/// screen, so that pills side by side do not cover each other.
struct ClusterGrid: Equatable {
    /// Until the map is measured.
    static let phoneSize = CGSize(width: 393, height: 852)
    /// Two places and a number of four figures, pulsing, with room below
    /// for a place's name.
    static let defaultPillSize = CGSize(width: 128, height: 56)
    /// The padding, the gaps and the dot, which keep their size whatever
    /// the text's.
    static let fixedPillSize = CGSize(width: 40, height: 16)
    /// Where the pins' text stops growing.
    static let largestTextSize = DynamicTypeSize.accessibility1

    var mapSize: CGSize
    var pillSize: CGSize

    static func pillSize(for textSize: DynamicTypeSize) -> CGSize {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(min(textSize, largestTextSize)))
        // Asked of a large value: the answer is rounded to the screen's pixels.
        let scale = UIFontMetrics(forTextStyle: .subheadline).scaledValue(for: 1_000, compatibleWith: traits) / 1_000
        return CGSize(
            width: fixedPillSize.width + (defaultPillSize.width - fixedPillSize.width) * scale,
            height: fixedPillSize.height + (defaultPillSize.height - fixedPillSize.height) * scale
        )
    }

    /// As the map draws the region, the box around the view: on a turned map
    /// its corners are out of sight. Of its two sides, the one that fills the
    /// view sets the scale. The pills stay upright, so a cell holds a pill
    /// turned the other way. A tilted map is not allowed for: its far side
    /// holds more of the world than its near side.
    func cell(for region: MKCoordinateRegion, heading: CLLocationDirection = 0) -> ClusterCell {
        let map = mapSize.width > 0 && mapSize.height > 0 ? mapSize : Self.phoneSize
        let turn = heading * .pi / 180
        let across = abs(cos(turn))
        let aslant = abs(sin(turn))
        let south = max(region.center.latitude - region.span.latitudeDelta / 2, -Self.mercatorLimit)
        let north = min(region.center.latitude + region.span.latitudeDelta / 2, Self.mercatorLimit)
        let pointsPerRadian = min(
            (map.width * across + map.height * aslant) / (region.span.longitudeDelta * .pi / 180),
            (map.width * aslant + map.height * across) / (Self.mercator(north) - Self.mercator(south))
        )
        let pillEast = pillSize.width * across + pillSize.height * aslant
        let pillNorth = pillSize.width * aslant + pillSize.height * across
        // A degree of latitude is drawn shortest where the view comes
        // nearest the equator. MapKit gives the middle of the view as a
        // region's center, and the regions built here have the middle of
        // their latitudes: each figure takes the reading that makes the cell
        // larger, the height above and this edge here.
        let edges = Self.edgesAroundTheMiddleOfTheView(region)
        let nearestEquator = edges.south > 0 ? edges.south : (edges.north < 0 ? edges.north : 0)
        return ClusterCell(
            latitude: pillNorth / pointsPerRadian * cos(nearestEquator * .pi / 180) * 180 / .pi,
            longitude: pillEast / pointsPerRadian * 180 / .pi
        )
    }

    private static let mercatorLimit = 85.051_128_78

    private static func mercator(_ latitude: Double) -> Double {
        log(tan(.pi / 4 + latitude * .pi / 360))
    }

    /// Where the edges lie when the center is the middle of the view: at
    /// equal Mercator distances from it, which in tangents of the half
    /// angles is a product equal to the middle's squared.
    private static func edgesAroundTheMiddleOfTheView(_ region: MKCoordinateRegion) -> (south: Double, north: Double) {
        // Past half the globe the edges would come out swapped.
        guard region.span.latitudeDelta < 180 else { return (-90, 90) }
        let middle = tan(.pi / 4 + region.center.latitude * .pi / 360)
        let apart = tan(region.span.latitudeDelta * .pi / 360) * (1 + middle * middle)
        let south = (sqrt(apart * apart + 4 * middle * middle) - apart) / 2
        let latitude = { (tangent: Double) in (2 * atan(tangent) - .pi / 2) * 180 / .pi }
        return (latitude(south), latitude(south + apart))
    }
}

enum MapClustering {
    static let zoomPadding = 1.4
    static let minimumSpanMeters = 300.0
    /// One place opens on its neighbourhood, not on its doorstep.
    static let overviewMinimumSpanMeters = 2_000.0
    /// About a metropolitan area either way.
    static let overviewRadiusDegrees = 1.0
    static let reachedTolerance = 1.15

    private static let metersPerDegree = 111_320.0

    static func groups<Element>(
        of elements: [Element],
        radius: Double,
        coordinate: (Element) -> CLLocationCoordinate2D
    ) -> [[Element]] {
        groups(of: elements, cell: ClusterCell(latitude: radius, longitude: radius), coordinate: coordinate)
    }

    /// Greedy and anchor-based: each unused element absorbs the later ones
    /// within the cell around itself. Members are never compared with each
    /// other, so a chain of near neighbours does not merge into one group.
    static func groups<Element>(
        of elements: [Element],
        cell: ClusterCell,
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
                guard latitudeGap < cell.latitude else { continue }
                let longitudeGap = abs(wrapped(coordinates[anchor].longitude - coordinates[other].longitude))
                if longitudeGap < cell.longitude {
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

    static func canSeparate(_ coordinates: [CLLocationCoordinate2D], in region: MKCoordinateRegion, grid: ClusterGrid) -> Bool {
        groups(of: coordinates, cell: grid.cell(for: region)) { $0 }.count > 1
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
        visible: MKCoordinateRegion?,
        grid: ClusterGrid
    ) -> ClusterTapAction {
        let target = zoomRegion(for: coordinates)
        guard canSeparate(coordinates, in: target, grid: grid) else { return .list }
        if let visible, hasReached(target, visible: visible) { return .list }
        return .zoom(target)
    }
}
