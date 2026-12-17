import SwiftUI

extension TransportMode {
    var color: Color {
        switch self {
        case .walking: .green
        case .bicycle: .orange
        case .eBike: .teal
        case .speedPedelec: .purple
        case .mofa: .blue
        case .moped: Color(red: 0.93, green: 0.64, blue: 0.0)
        case .microcar: .pink
        case .car: .indigo
        }
    }
}
