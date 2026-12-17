import Foundation
import Observation

enum Screen: Hashable {
    case comparison(UUID)
    case countdown(UUID)
    case settings
}

/// Waar de gebruiker is in de app, en wat er als blad of schermvullend open staat.
@MainActor
@Observable
final class AppRouter {
    static let shared = AppRouter()

    var path: [Screen] = []
    var navigation: NavigationRequest?
    var showPremium = false
    var showNewTrip = false
    /// Vooraf gekozen bestemming voor het scherm Nieuwe afspraak (tik op een vaste bestemming).
    var newTripDestinationID: UUID?

    /// Een melding of de widget opent het aftelscherm van die afspraak.
    func openCountdown(tripID: UUID) {
        showNewTrip = false
        showPremium = false
        path = [.countdown(tripID)]
    }

    func openComparison(tripID: UUID) {
        path = [.comparison(tripID)]
    }
}
