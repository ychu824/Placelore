import SwiftUI
import SwiftData
import CoreLocation

struct CurrentlyAtCard: View {
    @Query(
        filter: #Predicate<Visit> { $0.departureDate == nil },
        sort: \Visit.arrivalDate,
        order: .reverse
    ) private var openVisits: [Visit]

    @EnvironmentObject private var quickCapture: QuickCaptureViewModel
    @EnvironmentObject private var locationManager: LocationManager
    @State private var showNoteEditor = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let cutoff = context.date.addingTimeInterval(-48 * 3600)
            if let visit = openVisits.first(where: { $0.arrivalDate > cutoff }),
               let place = visit.place,
               CurrentlyAtFormatter.isUserAtPlace(
                   userLocation: locationManager.userLocation,
                   placeLatitude: place.latitude,
                   placeLongitude: place.longitude
               ) {
                cardBody(visit: visit, place: place, now: context.date)
            }
        }
    }

    @ViewBuilder
    private func cardBody(visit: Visit, place: Place, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("📍 You're at")
                .font(.caption)
                .foregroundStyle(.theme(.textSecondary))

            Text(place.displayName)
                .font(.title2.weight(.bold))
                .foregroundStyle(.theme(.textPrimary))
                .lineLimit(2)

            Text(metaLine(visit: visit, place: place, now: now))
                .font(.caption)
                .foregroundStyle(.theme(.textSecondary))
                .padding(.bottom, 12)

            actionRow(visit: visit, place: place)
                .disabled(quickCapture.isWorkingInBackground)
        }
        .padding(18)
        .themeCard()
        .padding(.horizontal)
        .sheet(isPresented: $showNoteEditor) {
            JournalEntryEditorView(place: place, visit: visit)
        }
    }

    @ViewBuilder
    private func actionRow(visit: Visit, place: Place) -> some View {
        HStack(spacing: 8) {
            actionButton(title: "+ Note", accessibilityLabel: "Add note") {
                showNoteEditor = true
            }
            actionButton(title: "+ Photo", accessibilityLabel: "Add photo") {
                quickCapture.beginCaptureForKnownPlace(place, visit: visit)
            }
            NavigationLink {
                PlaceDetailView(place: place)
            } label: {
                actionLabelText("View place")
                    .background(.theme(.fill), in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private func actionButton(title: LocalizedStringKey, accessibilityLabel: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            actionLabelText(title)
                .background(.theme(.fill), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(accessibilityLabel))
    }

    @ViewBuilder
    private func actionLabelText(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.caption.weight(.medium))
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.horizontal, 10)
            .foregroundStyle(.theme(.accent))
    }

    private func metaLine(visit: Visit, place: Place, now: Date) -> String {
        let elapsed = CurrentlyAtFormatter.elapsed(arrivalDate: visit.arrivalDate, now: now)
        let prior = CurrentlyAtFormatter.priorVisits(place.priorVisitCount)
        return "\(elapsed) · \(prior)"
    }
}

enum CurrentlyAtFormatter {
    /// Maximum distance (meters) the user can be from a place before the
    /// "You're at" card is hidden. Slightly larger than `LocationManager`'s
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
