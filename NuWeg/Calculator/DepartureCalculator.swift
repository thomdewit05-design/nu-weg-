import Foundation

/// Invoer voor één vervoermiddel. Alles is al opgehaald; hier zit geen netwerk.
public struct DepartureInput: Equatable, Sendable {
    public var arrival: Date
    /// Speling: hoeveel minuten te vroeg je wilt zijn (0, 5 of 10).
    public var slackMinutes: Int
    /// Natransport: stallen of parkeren plus lopen naar de ingang.
    public var egressMinutes: Int
    /// Klaarmaaktijd: jas, schoenen, fiets uit de schuur.
    public var prepMinutes: Int
    /// Reistijd volgens MapKit of de routedienst.
    public var travelSeconds: Double
    public var weatherFactor: Double
    public var paceFactor: Double
    /// Extra klaarmaaktijd, bijvoorbeeld ruiten krabben bij vorst.
    public var extraPrepMinutes: Int
    /// Verkeersmarge voor de auto als de schatting oud is (1,10 bij ouder dan 2 uur).
    public var trafficMargin: Double

    public init(
        arrival: Date,
        slackMinutes: Int,
        egressMinutes: Int,
        prepMinutes: Int,
        travelSeconds: Double,
        weatherFactor: Double = 1,
        paceFactor: Double = 1,
        extraPrepMinutes: Int = 0,
        trafficMargin: Double = 1
    ) {
        self.arrival = arrival
        self.slackMinutes = slackMinutes
        self.egressMinutes = egressMinutes
        self.prepMinutes = prepMinutes
        self.travelSeconds = travelSeconds
        self.weatherFactor = weatherFactor
        self.paceFactor = paceFactor
        self.extraPrepMinutes = extraPrepMinutes
        self.trafficMargin = trafficMargin
    }
}

public struct DepartureResult: Equatable, Sendable {
    /// Moment waarop je begint met klaarmaken.
    public var getReady: Date
    /// Moment waarop je de deur uit gaat.
    public var leave: Date
    /// Reistijd na weer, tempo en marge, naar boven afgerond op hele minuten.
    public var adjustedTravelMinutes: Int
    /// Minuten die het weer aan de reistijd toevoegt (afgerond).
    public var weatherDelayMinutes: Int
}

/// Pure rekenlogica uit het hoofdstuk Rekenmodel.
///
///     Deur uit   = aankomsttijd − speling − natransport − (reistijd × weerfactor × tempofactor)
///     Klaarmaken = deur uit − klaarmaaktijd
public enum DepartureCalculator {
    public static let paceRange: ClosedRange<Double> = 0.7...1.4
    public static let staleEstimateAge: TimeInterval = 2 * 3600
    public static let staleTrafficMargin = 1.10

    public static func calculate(_ input: DepartureInput) -> DepartureResult {
        let base = max(0, input.travelSeconds)
        let pace = min(max(input.paceFactor, paceRange.lowerBound), paceRange.upperBound)
        let weather = max(1, input.weatherFactor)
        let margin = max(1, input.trafficMargin)

        let adjustedMinutes = wholeMinutesRoundedUp(base * weather * pace * margin)
        let withoutWeatherMinutes = wholeMinutesRoundedUp(base * pace * margin)

        let leave = input.arrival.addingTimeInterval(
            -Double(max(0, input.slackMinutes) + max(0, input.egressMinutes) + adjustedMinutes) * 60
        )
        let getReady = leave.addingTimeInterval(
            -Double(max(0, input.prepMinutes) + max(0, input.extraPrepMinutes)) * 60
        )
        return DepartureResult(
            getReady: getReady,
            leave: leave,
            adjustedTravelMinutes: adjustedMinutes,
            weatherDelayMinutes: max(0, adjustedMinutes - withoutWeatherMinutes)
        )
    }

    /// 10% verkeersmarge voor de auto als de schatting ouder is dan 2 uur.
    public static func trafficMargin(mode: TransportMode, estimateAge: TimeInterval) -> Double {
        mode == .car && estimateAge > staleEstimateAge ? staleTrafficMargin : 1
    }

    /// Rondt eerst af op hele seconden (tegen 1188,0000001) en dan naar boven op minuten:
    /// liever een minuut te vroeg dan te laat.
    static func wholeMinutesRoundedUp(_ seconds: Double) -> Int {
        let wholeSeconds = (seconds * 1000).rounded() / 1000
        return Int((wholeSeconds / 60).rounded(.up))
    }
}
