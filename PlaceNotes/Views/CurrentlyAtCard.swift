import SwiftUI
import SwiftData
import CoreLocation

/// The stay the user is in now, as the logbook's first section. With no such
/// stay it yields no section at all, so the list keeps no gap for it.
///
/// It reads the location on its own: a view that observes `LocationManager`
/// is drawn again on every fix, and the list around it must not be.
struct CurrentStaySection: View {
    @Query(
        filter: #Predicate<Visit> { $0.departureDate == nil },
        sort: \Visit.arrivalDate,
        order: .reverse
    ) private var openVisits: [Visit]

    @EnvironmentObject private var quickCapture: QuickCaptureViewModel
    @EnvironmentObject private var locationManager: LocationManager
    @EnvironmentObject private var capture: CaptureRequester

    let onOpenPlace: (Place) -> Void
    let onAddNote: (Visit) -> Void

    var body: some View {
        if let stay = CurrentlyAtFormatter.currentStay(
            among: openVisits,
            userLocation: locationManager.userLocation,
            now: Date()
        ), let place = stay.place {
            Section {
                CurrentlyAtCard(
                    visit: stay,
                    place: place,
                    isBusy: quickCapture.isWorkingInBackground,
                    onOpenPlace: { onOpenPlace(place) },
                    onAddNote: { onAddNote(stay) },
                    onAddPhoto: {
                        Task {
                            await capture.request(beginning: {
                                quickCapture.beginCaptureForKnownPlace(place, visit: stay)
                            })
                        }
                    }
                )
                .listRowInsets(EdgeInsets())
            }
            .listRowBackground(Color.clear)
        }
    }
}

struct CurrentlyAtCard: View {
    @Environment(\.isOnScreen) private var isOnScreen
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let visit: Visit
    let place: Place
    let isBusy: Bool
    let onOpenPlace: () -> Void
    let onAddNote: () -> Void
    let onAddPhoto: () -> Void

    private var meta: String {
        CurrentlyAtFormatter.meta(
            category: place.category.flatMap { $0.isEmpty ? nil : PlaceCategorizer.localizedLabel(for: $0) },
            arrivalDate: visit.arrivalDate,
            priorVisitCount: place.priorVisitCount
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.small) {
            label
            title
            Text(meta)
                .font(.caption)
                .foregroundStyle(.theme(.textSecondary))
            actions
                .padding(.top, Theme.Spacing.small)
                .disabled(isBusy)
        }
        .padding(Theme.Spacing.cardPadding)
        .themeCard()
    }

    private var label: some View {
        Group {
            // At these sizes the two do not share a line, and a row of two
            // wrapped columns is harder to read than two lines.
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    nowAt
                    elapsed
                }
            } else {
                HStack(alignment: .firstTextBaseline, spacing: Theme.Spacing.small) {
                    nowAt
                    Spacer(minLength: 0)
                    elapsed
                }
            }
        }
    }

    private var nowAt: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(.theme(.accent))
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text("Now at")
                .font(.caption.weight(.semibold))
                .textCase(.uppercase)
                .foregroundStyle(.theme(.accent))
                .lineLimit(1)
        }
    }

    private var elapsed: some View {
        TimelineView(.animation(minimumInterval: 60, paused: !isOnScreen)) { context in
            Text(CurrentlyAtFormatter.elapsed(arrivalDate: visit.arrivalDate, now: context.date))
                .font(.themeNumeral(.title2))
                .foregroundStyle(.theme(.textPrimary))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    private var title: some View {
        Button(action: onOpenPlace) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(place.displayName)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.theme(.textPrimary))
                    .multilineTextAlignment(.leading)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 2)
                DisclosureChevron()
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var actions: some View {
        // By text size and not by fit: a button that fills its share of the
        // row always fits, so `ViewThatFits` kept them side by side and the
        // titles shrank to an ellipsis.
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Theme.Spacing.small))
            : AnyLayout(HStackLayout(spacing: Theme.Spacing.small))
        return layout {
            buttons
        }
    }

    @ViewBuilder
    private var buttons: some View {
        CurrentlyAtAction(title: "Add note", systemImage: "square.and.pencil", action: onAddNote)
        CurrentlyAtAction(title: "Add photo", systemImage: "camera", action: onAddPhoto)
    }
}

private struct CurrentlyAtAction: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let title: LocalizedStringKey
    let systemImage: String
    let action: () -> Void

    var body: some View {
        // A list row hands its taps to every default-styled button in it.
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.subheadline.weight(.medium))
                .multilineTextAlignment(.leading)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                .minimumScaleFactor(0.75)
                .padding(.vertical, 6)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(.theme(.accent))
                .background(.theme(.fill), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

enum CurrentlyAtFormatter {
    /// Maximum distance (meters) the user can be from a place before the
    /// Now-at card is hidden. Slightly larger than `LocationManager`'s
    /// 80m dwell radius to absorb GPS noise without flickering.
    static let presenceThresholdMeters: CLLocationDistance = 150

    /// Whether the user is close enough to the place to still be considered
    /// "at" it. Returns true when the user's location is unknown so the card
    /// still renders before the first fix arrives.
    static func isUserAtPlace(
        userLocation: CLLocationCoordinate2D?,
        placeLatitude: Double,
        placeLongitude: Double,
        thresholdMeters: CLLocationDistance = presenceThresholdMeters
    ) -> Bool {
        guard let userLocation else { return true }
        let user = CLLocation(latitude: userLocation.latitude, longitude: userLocation.longitude)
        let place = CLLocation(latitude: placeLatitude, longitude: placeLongitude)
        return user.distance(from: place) <= thresholdMeters
    }

    static func elapsed(arrivalDate: Date, now: Date) -> String {
        DurationText.short(minutes: Int(now.timeIntervalSince(arrivalDate)) / 60)
    }

    /// An open stay older than this was never closed; it is not where the
    /// user is now.
    static let maximumAgeSeconds: TimeInterval = 48 * 3600

    /// Only the newest open stay can be the current one: an older one that
    /// is still open is a stay the tracker lost, not a second place.
    static func currentStay(
        among openVisits: [Visit],
        userLocation: CLLocationCoordinate2D?,
        now: Date
    ) -> Visit? {
        let cutoff = now.addingTimeInterval(-maximumAgeSeconds)
        guard let newest = openVisits.filter({ $0.arrivalDate > cutoff }).max(by: { $0.arrivalDate < $1.arrivalDate }),
              let place = newest.place,
              isUserAtPlace(userLocation: userLocation, placeLatitude: place.latitude, placeLongitude: place.longitude)
        else { return nil }
        return newest
    }

    static func meta(
        category: String?,
        arrivalDate: Date,
        priorVisitCount: Int,
        locale: Locale = .current,
        timeZone: TimeZone = .current
    ) -> String {
        let time = DateText.time(arrivalDate, locale: locale, timeZone: timeZone)
        let parts = [
            category?.trimmingCharacters(in: .whitespaces) ?? "",
            String(localized: "since \(time)"),
            priorVisits(priorVisitCount),
        ]
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    static func priorVisits(_ count: Int) -> String {
        let clamped = max(0, count)
        if clamped == 0 {
            return String(localized: "First visit here")
        }
        return String(localized: "\(clamped) prior visits")
    }
}
