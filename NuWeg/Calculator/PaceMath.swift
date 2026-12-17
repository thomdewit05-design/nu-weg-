import Foundation

/// Lerend tempo: na elke gelogde rit is de nieuwe factor 80% van de oude plus 20% van de
/// gemeten verhouding, apart per vervoermiddel, begrensd tussen 0,7 en 1,4.
public enum PaceMath {
    public static let oldWeight = 0.8
    public static let newWeight = 0.2
    /// Ritten korter dan dit zeggen te weinig (per ongeluk getikt).
    public static let minimumTripSeconds = 120.0
    /// Een rit die meer dan 3× zo lang duurde was geen rechtstreekse rit (tussenstop).
    public static let maximumRatio = 3.0

    /// - Parameters:
    ///   - predictedSeconds: reistijd × weerfactor, dus zonder de tempofactor zelf.
    ///   - actualSeconds: gemeten tijd tussen "Ik ben weg" en "Aangekomen", zonder natransport.
    /// - Returns: de nieuwe factor, of de oude als de meting onbruikbaar is.
    public static func updatedFactor(current: Double, predictedSeconds: Double, actualSeconds: Double) -> Double {
        guard predictedSeconds > 0, actualSeconds >= minimumTripSeconds else { return current }
        let ratio = actualSeconds / predictedSeconds
        guard ratio > 0, ratio <= maximumRatio else { return current }
        let blended = oldWeight * current + newWeight * ratio
        return min(max(blended, DepartureCalculator.paceRange.lowerBound), DepartureCalculator.paceRange.upperBound)
    }
}
