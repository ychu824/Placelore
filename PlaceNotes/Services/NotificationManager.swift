import Foundation
import UserNotifications
import os

private let logger = Logger(subsystem: "dev.placelore.app", category: "Notifications")

final class NotificationManager {
    static let shared = NotificationManager()

    private init() {}

    func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            if let error {
                logger.error("Notification auth error: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    static func milestoneText(placeName: String, count: Int, bundle: Bundle = .main) -> (title: String, body: String) {
        (
            String(localized: "Milestone Reached!", bundle: bundle),
            String(localized: "You've visited \(placeName) \(count) times.", bundle: bundle)
        )
    }

    /// Checks if this visit triggers a milestone notification.
    /// A milestone fires when the place's qualified-stay count hits one of the configured thresholds.
    func checkMilestone(for place: Place, settings: AppSettings = .shared) {
        let count = place.qualifiedStayCount(minMinutes: settings.minStayMinutes)

        guard settings.milestoneVisitCounts.contains(count) else { return }

        let content = UNMutableNotificationContent()
        let text = Self.milestoneText(placeName: place.name, count: count)
        content.title = text.title
        content.body = text.body
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "milestone-\(place.id)-\(count)",
            content: content,
            trigger: nil // deliver immediately
        )

        UNUserNotificationCenter.current().add(request)
    }
}
