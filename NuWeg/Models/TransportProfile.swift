import Foundation
import SwiftData

/// Instellingen per vervoermiddel: aan of uit, eigen minuten, snelheid en tempo.
@Model
final class TransportProfile {
    @Attribute(.unique) var modeRaw: String
    var isActive: Bool
    var prepMinutes: Int
    var egressMinutes: Int
    /// Alleen e-bike en scooter.
    var speedKmh: Double?
    /// 1,0 om te beginnen; leert daarna tussen 0,7 en 1,4.
    var paceFactor: Double
    /// Alleen scooters: blauw is snorfiets, geel is bromfiets.
    var plateColorRaw: String?
    /// Alleen snorfiets: elektrisch of benzine.
    var propulsionRaw: String?

    init(mode: TransportMode, isActive: Bool = false) {
        modeRaw = mode.rawValue
        self.isActive = isActive
        prepMinutes = mode.defaultPrepMinutes
        egressMinutes = mode.defaultEgressMinutes
        speedKmh = mode.defaultSpeedKmh
        paceFactor = 1.0
        plateColorRaw = mode == .mofa ? PlateColor.blue.rawValue : (mode == .moped ? PlateColor.yellow.rawValue : nil)
        propulsionRaw = nil
    }

    var mode: TransportMode { TransportMode(rawValue: modeRaw) ?? .walking }

    var propulsion: Propulsion? {
        get { propulsionRaw.flatMap(Propulsion.init(rawValue:)) }
        set { propulsionRaw = newValue?.rawValue }
    }

    func resetToDefaults() {
        prepMinutes = mode.defaultPrepMinutes
        egressMinutes = mode.defaultEgressMinutes
        speedKmh = mode.defaultSpeedKmh
    }
}
