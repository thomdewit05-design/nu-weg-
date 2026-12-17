import ActivityKit
import Foundation

/// De aftelklok op het vergrendelscherm en in de Dynamic Island.
struct DepartureActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var getReady: Date
        var leave: Date
        var arrival: Date
        /// Gezet zodra de gebruiker "Ik ben weg" tikt.
        var departedAt: Date?
    }

    var tripID: UUID
    var title: String
    var destinationName: String
    var modeRaw: String

    var mode: TransportMode { TransportMode(rawValue: modeRaw) ?? .walking }
}

extension DepartureActivityAttributes.ContentState {
    enum Phase {
        case beforeGetReady
        case gettingReady
        case leaveNow
        case travelling
    }

    func phase(at date: Date = .now) -> Phase {
        if departedAt != nil { return .travelling }
        if date >= leave { return .leaveNow }
        if date >= getReady { return .gettingReady }
        return .beforeGetReady
    }
}
