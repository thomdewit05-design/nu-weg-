import Foundation
import UserNotifications

/// Plant en verplaatst de meldingen. Lokale meldingen zijn de ruggengraat: ze worden vooraf
/// ingepland en gaan af, ook als de app dagen dicht is geweest.
@MainActor
final class NotificationScheduler {
    static let shared = NotificationScheduler()

    static let tripCategory = "TRIP"
    static let tripIDKey = "tripID"
    private static let prefix = "trip."

    struct DepartureInfo {
        var departure: PlannedDeparture
        var title: String
        var mode: TransportMode
    }

    private let center = UNUserNotificationCenter.current()

    func requestAuthorization() async -> Bool {
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        return granted
    }

    func isAuthorized() async -> Bool {
        let settings = await center.notificationSettings()
        return settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
    }

    func registerCategories() {
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.tripCategory, actions: [], intentIdentifiers: []),
        ])
    }

    /// Vervangt alle ingeplande vertrekmeldingen door de nieuwe planning (komende 48 uur).
    func sync(_ infos: [DepartureInfo]) async {
        let alerts = NotificationPlanner.plan(departures: infos.map(\.departure), now: Date())
        let wanted = Set(alerts.map(\.identifier))

        let pending = await center.pendingNotificationRequests()
        let stale = pending.map(\.identifier).filter { $0.hasPrefix(Self.prefix) && !wanted.contains($0) }
        center.removePendingNotificationRequests(withIdentifiers: stale)

        // Bestaande meldingen op hetzelfde moment laten staan; de rest opnieuw plannen.
        var existing: [String: Date] = [:]
        for request in pending {
            if let trigger = request.trigger as? UNCalendarNotificationTrigger, let date = trigger.nextTriggerDate() {
                existing[request.identifier] = date
            }
        }

        for alert in alerts {
            if let date = existing[alert.identifier], abs(date.timeIntervalSince(alert.fireDate)) < 30 { continue }
            guard let info = infos.first(where: {
                $0.departure.tripID == alert.tripID && $0.departure.arrival == alert.arrival
            }) else { continue }
            let request = UNNotificationRequest(
                identifier: alert.identifier,
                content: content(for: alert, info: info),
                trigger: UNCalendarNotificationTrigger(
                    dateMatching: Calendar.current.dateComponents(
                        [.year, .month, .day, .hour, .minute, .second], from: alert.fireDate
                    ),
                    repeats: false
                )
            )
            try? await center.add(request)
        }
    }

    private func content(for alert: PlannedAlert, info: DepartureInfo) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        let leave = TimeText.clock(info.departure.leave)
        switch alert.kind {
        case .getReadySoon:
            content.title = String(localized: "Over 10 minuten klaarmaken")
            content.body = String(localized: "\(info.title): deur uit om \(leave) (\(info.mode.localizedName)). Tik om de aftelklok te starten.")
        case .getReady:
            content.title = String(localized: "Klaarmaken")
            content.body = String(localized: "\(info.title): deur uit om \(leave) (\(info.mode.localizedName)).")
        case .leaveNow:
            content.title = String(localized: "Nu weg")
            content.body = String(localized: "\(info.title): vertrek nu om op tijd te zijn (\(info.mode.localizedName)).")
        }
        content.sound = .default
        // Tijdgevoelig: komt door een focusmodus heen als de gebruiker dat toestaat.
        content.interruptionLevel = .timeSensitive
        content.categoryIdentifier = Self.tripCategory
        content.threadIdentifier = alert.tripID.uuidString
        content.userInfo = [Self.tripIDKey: alert.tripID.uuidString]
        return content
    }

    /// "Vandaag 5 minuten eerder weg, wind tegen".
    func notifyShift(tripID: UUID, title: String, minutesEarlier: Int, reason: String?, newLeave: Date) async {
        guard await isAuthorized() else { return }
        let content = UNMutableNotificationContent()
        let amount = String(abs(minutesEarlier))
        var headline = minutesEarlier > 0
            ? String(localized: "Vandaag \(amount) minuten eerder weg")
            : String(localized: "Vandaag \(amount) minuten later weg")
        if let reason { headline += ", " + reason }
        content.title = headline
        content.body = String(localized: "\(title): deur uit om \(TimeText.clock(newLeave)).")
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        content.categoryIdentifier = Self.tripCategory
        content.threadIdentifier = tripID.uuidString
        content.userInfo = [Self.tripIDKey: tripID.uuidString]
        let request = UNNotificationRequest(
            identifier: "shift.\(tripID.uuidString)",
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        )
        try? await center.add(request)
    }

    func removeAll() {
        center.removeAllPendingNotificationRequests()
    }
}
