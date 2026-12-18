import SwiftUI

extension TransportMode {
    var color: Color {
        switch self {
        case .walking: Color(red: 0.16, green: 0.72, blue: 0.45)
        case .bicycle: Color(red: 0.98, green: 0.55, blue: 0.13)
        case .eBike: Color(red: 0.08, green: 0.68, blue: 0.75)
        case .speedPedelec: Color(red: 0.55, green: 0.36, blue: 0.94)
        case .mofa: Color(red: 0.15, green: 0.45, blue: 0.95)
        case .moped: Color(red: 0.93, green: 0.66, blue: 0.05)
        case .microcar: Color(red: 0.92, green: 0.33, blue: 0.55)
        case .car: Color(red: 0.34, green: 0.36, blue: 0.84)
        }
    }
}
