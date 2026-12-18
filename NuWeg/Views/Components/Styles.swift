import SwiftUI

extension View {
    /// Kaart met afgeronde hoeken, zoals op Home en het vergelijkingsscherm.
    func card(highlighted: Bool = false) -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(highlighted ? Color.accentColor : .clear, lineWidth: 2)
            )
    }
}

/// Grote knop met volle breedte.
struct PrimaryButtonStyle: ButtonStyle {
    var color: Color = .accentColor

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 54)
            .foregroundStyle(.white)
            .background(color.opacity(configuration.isPressed ? 0.75 : 1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 54)
            .foregroundStyle(Color.accentColor)
            .background(
                Color.accentColor.opacity(configuration.isPressed ? 0.25 : 0.14),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
    }
}

/// Het pictogram van een vervoermiddel in een gekleurd rondje.
struct ModeIcon: View {
    let mode: TransportMode
    var size: CGFloat = 40

    var body: some View {
        Image(systemName: mode.symbolName)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(mode.color, in: Circle())
            .accessibilityHidden(true)
    }
}

/// Een kentekenplaatje in de gekozen kleur, zodat de keuze snorfiets of bromfiets niet mis kan gaan.
struct PlateBadge: View {
    let color: PlateColor
    var width: CGFloat = 64

    var body: some View {
        RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(color == .blue ? Color(red: 0.05, green: 0.25, blue: 0.75) : Color(red: 1.0, green: 0.8, blue: 0.0))
            .frame(width: width, height: width * 0.62)
            .overlay(
                Text(verbatim: color == .blue ? "S12·AB" : "B34·CD")
                    .font(.system(size: width * 0.2, weight: .bold, design: .monospaced))
                    .foregroundStyle(color == .blue ? .white : .black)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(.black.opacity(0.35), lineWidth: 1)
            )
            .accessibilityLabel(color == .blue ? Text("Blauw kenteken") : Text("Geel kenteken"))
    }
}

/// Label "bèta" bij de snorfiets.
struct BetaBadge: View {
    var body: some View {
        Text("bèta")
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Color.orange.opacity(0.2), in: Capsule())
            .foregroundStyle(.orange)
    }
}

/// Verplichte bronvermelding van WeatherKit: het Apple Weather-logo met een link naar de juridische pagina.
struct WeatherAttributionView: View {
    @Environment(\.colorScheme) private var colorScheme
    @State private var attribution: WeatherService.Attribution?

    var body: some View {
        Group {
            if let attribution {
                Link(destination: attribution.legalURL) {
                    HStack(spacing: 6) {
                        AsyncImage(url: colorScheme == .dark ? attribution.markDarkURL : attribution.markLightURL) { image in
                            image.resizable().scaledToFit()
                        } placeholder: {
                            Text(verbatim: " Weather")
                        }
                        .frame(height: 12)
                        Text("Weerbronnen")
                            .underline()
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
                .accessibilityLabel(Text("Weergegevens van Apple Weather. Bekijk de bronnen."))
            }
        }
        .task {
            attribution = await WeatherService.shared.attribution()
        }
    }
}

extension Estimate {
    /// De weerregel op de kaart, zoals "wind tegen, +2 min".
    var weatherRule: String? {
        var parts: [String] = []
        if hasHeadwind { parts.append(String(localized: "wind tegen")) }
        if hasRain { parts.append(String(localized: "regen")) }
        var text = parts.joined(separator: String(localized: " en "))
        if !text.isEmpty, weatherDelayMinutes > 0 {
            text += ", +" + TimeText.minutes(weatherDelayMinutes)
        }
        if hasFrost {
            let frost = String(localized: "vorst, +\(TimeText.minutes(extraPrepMinutes)) klaarmaken")
            text = text.isEmpty ? frost : text + " · " + frost
        }
        return text.isEmpty ? nil : text
    }

    var weatherSymbol: String {
        if hasFrost { return "snowflake" }
        if hasRain { return "cloud.rain" }
        return "wind"
    }
}

extension TravelTimeError {
    var message: String {
        switch self {
        case .noRoute: String(localized: "Geen route voor dit voertuig")
        case .notConfigured: String(localized: "Kaartgegevens nog niet gedownload")
        case .creditExhausted: String(localized: "Routedienst tijdelijk niet beschikbaar")
        case .offline: String(localized: "Geen verbinding")
        case .other: String(localized: "Reistijd niet beschikbaar")
        }
    }
}
