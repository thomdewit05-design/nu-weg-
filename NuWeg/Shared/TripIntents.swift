import AppIntents
import Foundation

/// Geeft een tik op "Ik ben weg" of "Aangekomen" (Live Activity) door aan de app.
/// Een `LiveActivityIntent` draait in het proces van de app, niet in de widget.
enum TripActionRelay {
    enum Action: String {
        case departed
        case arrived
    }

    static let notification = Notification.Name("NuWegTripAction")
    private static let pendingKey = "trip.pendingAction"

    static func send(_ action: Action, tripID: String) {
        // Bewaren voor het geval de app nog aan het opstarten is.
        AppGroup.defaults.set("\(action.rawValue)|\(tripID)", forKey: pendingKey)
        NotificationCenter.default.post(
            name: notification, object: nil, userInfo: ["action": action.rawValue, "tripID": tripID]
        )
    }

    static func takePending() -> (Action, UUID)? {
        guard let raw = AppGroup.defaults.string(forKey: pendingKey) else { return nil }
        AppGroup.defaults.removeObject(forKey: pendingKey)
        let parts = raw.split(separator: "|")
        guard parts.count == 2, let action = Action(rawValue: String(parts[0])), let id = UUID(uuidString: String(parts[1]))
        else { return nil }
        return (action, id)
    }
}

struct DepartedIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Ik ben weg"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Afspraak")
    var tripID: String

    init() {}

    init(tripID: UUID) {
        self.tripID = tripID.uuidString
    }

    func perform() async throws -> some IntentResult {
        TripActionRelay.send(.departed, tripID: tripID)
        return .result()
    }
}

struct ArrivedIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Aangekomen"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Afspraak")
    var tripID: String

    init() {}

    init(tripID: UUID) {
        self.tripID = tripID.uuidString
    }

    func perform() async throws -> some IntentResult {
        TripActionRelay.send(.arrived, tripID: tripID)
        return .result()
    }
}
