import SwiftUI

/// Grote knop met volle breedte. Zonder eigen kleur krijgt hij het blauw van de huisstijl.
struct PrimaryButtonStyle: ButtonStyle {
    var color: Color?

    func makeBody(configuration: Configuration) -> some View {
        PrimaryButtonBody(configuration: configuration, color: color)
    }

    private struct PrimaryButtonBody: View {
        @Environment(\.isEnabled) private var isEnabled
        let configuration: ButtonStyleConfiguration
        let color: Color?

        private var fill: AnyShapeStyle {
            guard isEnabled else { return AnyShapeStyle(Color(.systemGray3)) }
            if let color { return AnyShapeStyle(color.gradient) }
            return AnyShapeStyle(Theme.brandGradient)
        }

        var body: some View {
            configuration.label
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 56)
                .foregroundStyle(.white)
                .background(fill, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .shadow(color: (color ?? Theme.brandColors[1]).opacity(isEnabled ? 0.32 : 0), radius: 12, x: 0, y: 6)
                .scaleEffect(configuration.isPressed ? 0.97 : 1)
                .animation(.spring(duration: 0.25), value: configuration.isPressed)
        }
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 56)
            .foregroundStyle(Color.accentColor)
            .background(
                Color.accentColor.opacity(configuration.isPressed ? 0.24 : 0.13),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
    }
}

/// Kaart die licht indrukt als je erop tikt.
struct PressableCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
    }
}

/// Het pictogram van een vervoermiddel in een gekleurd vlak met ronde hoeken.
struct ModeIcon: View {
    let mode: TransportMode
    var size: CGFloat = 44
    /// Op een gekleurde ondergrond: wit, doorschijnend vlak in plaats van de eigen kleur.
    var onDark = false

    private var isElectricBike: Bool { mode == .eBike || mode == .speedPedelec }

    var body: some View {
        Image(systemName: isElectricBike ? "bicycle" : mode.symbolName)
            .font(.system(size: size * 0.44, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background {
                let shape = RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                if onDark {
                    shape.fill(Color.white.opacity(0.22))
                } else {
                    shape.fill(mode.color.gradient)
                }
            }
            .overlay(alignment: .topTrailing) {
                if isElectricBike {
                    Image(systemName: mode == .speedPedelec ? "bolt.horizontal.fill" : "bolt.fill")
                        .font(.system(size: size * 0.2, weight: .black))
                        .foregroundStyle(Theme.signal)
                        .padding(size * 0.1)
                }
            }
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
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Theme.warning.opacity(0.16), in: Capsule())
            .foregroundStyle(Theme.warning)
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
