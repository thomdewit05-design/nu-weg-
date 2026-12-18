import SwiftUI

/// Vaste maten en kleuren van de app, op één plek.
enum Theme {
    static let radius: CGFloat = 24
    static let smallRadius: CGFloat = 16
    static let padding: CGFloat = 20
    static let spacing: CGFloat = 24

    /// Het geel van de stip in het app-icoon; voor accenten op een donkere of blauwe ondergrond.
    static let signal = Color(red: 1.0, green: 0.82, blue: 0.16)
    static let warning = Color(red: 0.95, green: 0.55, blue: 0.10)
    static let success = Color(red: 0.10, green: 0.62, blue: 0.42)

    /// De steunkleur voor knoppen, links en markeringen; licht en donker staan in de kleurenset.
    static let accent = Color("AccentColor")

    /// Het groen van het app-icoon.
    static let brandColors = [Color(red: 0.12, green: 0.76, blue: 0.58), Color(red: 0.03, green: 0.44, blue: 0.50)]

    static var brandGradient: LinearGradient {
        LinearGradient(colors: brandColors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// Waar de gebruiker is in de aanloop naar een afspraak. Bepaalt de kleur van de aftelklok.
enum TripPhase {
    case waiting, getReady, go, enRoute

    init(estimate: Estimate, departedAt: Date?, now: Date) {
        if departedAt != nil {
            self = .enRoute
        } else if now >= estimate.leave {
            self = .go
        } else if now >= estimate.getReady {
            self = .getReady
        } else {
            self = .waiting
        }
    }

    var colors: [Color] {
        switch self {
        case .waiting: Theme.brandColors
        case .getReady: [Color(red: 1.0, green: 0.64, blue: 0.12), Color(red: 0.93, green: 0.40, blue: 0.10)]
        case .go: [Color(red: 1.0, green: 0.37, blue: 0.36), Color(red: 0.80, green: 0.13, blue: 0.24)]
        case .enRoute: [Color(red: 0.24, green: 0.52, blue: 1.0), Color(red: 0.13, green: 0.28, blue: 0.82)]
        }
    }

    var tint: Color { colors[1] }

    var gradient: LinearGradient {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// Hoe ver deze fase gevorderd is, van 0 tot 1. Vult de ring rond de aftelklok.
    func progress(estimate: Estimate, departedAt: Date?, now: Date) -> Double {
        func fraction(from start: Date, to end: Date) -> Double {
            let total = end.timeIntervalSince(start)
            guard total > 0 else { return 1 }
            return min(1, max(0, now.timeIntervalSince(start) / total))
        }
        switch self {
        case .waiting: return fraction(from: estimate.getReady.addingTimeInterval(-3600), to: estimate.getReady)
        case .getReady: return fraction(from: estimate.getReady, to: estimate.leave)
        case .go: return 1
        case .enRoute: return fraction(from: departedAt ?? estimate.leave, to: estimate.arrival)
        }
    }
}

extension View {
    /// De achtergrond van elk scherm: rustig grijs met een zachte groene gloed bovenaan.
    func screenBackground() -> some View {
        background {
            ZStack(alignment: .top) {
                Color(.systemGroupedBackground)
                LinearGradient(
                    colors: [Theme.accent.opacity(0.16), Theme.accent.opacity(0)],
                    startPoint: .top, endPoint: .bottom
                )
                .frame(height: 340)
            }
            .ignoresSafeArea()
        }
    }

    /// Kaart met afgeronde hoeken en een zachte schaduw.
    func card(highlighted: Bool = false, padding: CGFloat = 18) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
                    .shadow(color: .black.opacity(0.06), radius: 14, x: 0, y: 6)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                    .strokeBorder(highlighted ? Theme.accent : Color.primary.opacity(0.05), lineWidth: highlighted ? 2 : 1)
            )
    }

    /// Gekleurde kaart met witte inhoud, zoals de eerstvolgende afspraak op Home.
    func heroCard(_ gradient: LinearGradient, shadow: Color, padding: CGFloat = 20) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(.white)
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: 28, style: .continuous).fill(gradient)
                    // Een zachte lichtvlek rechtsboven geeft de kaart diepte.
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(RadialGradient(
                            colors: [.white.opacity(0.28), .white.opacity(0)],
                            center: .topTrailing, startRadius: 0, endRadius: 260
                        ))
                }
                .shadow(color: shadow.opacity(0.35), radius: 18, x: 0, y: 10)
            }
    }
}

/// Kopje boven een groep kaarten.
struct SectionTitle: View {
    let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
        Text(title)
            .font(.title3.weight(.bold))
            .accessibilityAddTraits(.isHeader)
    }
}

/// Klein gekleurd label, zoals "Laatst weg" of "Premium".
struct Pill: View {
    let text: LocalizedStringKey
    var color: Color = Theme.accent
    var filled = false

    var body: some View {
        Text(text)
            .font(.caption.weight(.bold))
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .foregroundStyle(filled ? Color.white : color)
            .background(filled ? color : color.opacity(0.15), in: Capsule())
    }
}

/// Pictogram in een gekleurd vierkantje met ronde hoeken, zoals in iOS-instellingen.
struct IconTile: View {
    let symbol: String
    var color: Color = Theme.accent
    var size: CGFloat = 32

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.48, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color.gradient, in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Weer-regel als label, zoals "wind tegen, +2 min".
struct WeatherChip: View {
    let estimate: Estimate
    var onDark = false

    var body: some View {
        if let rule = estimate.weatherRule {
            Label(rule, systemImage: estimate.weatherSymbol)
                .font(.footnote.weight(.semibold))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .foregroundStyle(onDark ? Color.white : Theme.warning)
                .background(onDark ? Color.white.opacity(0.2) : Theme.warning.opacity(0.14), in: Capsule())
        }
    }
}

/// De drie momenten van een afspraak op een rij: klaarmaken, deur uit, er zijn.
struct JourneyTimeline: View {
    let estimate: Estimate
    let now: Date
    var departedAt: Date?
    var onDark = false

    private var active: Color { onDark ? .white : Theme.accent }
    private var inactive: Color { onDark ? .white.opacity(0.3) : Color(.systemFill) }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            node("Klaarmaken", symbol: "figure.stand", date: estimate.getReady, reached: now >= estimate.getReady || departedAt != nil)
            connector(fraction(from: estimate.getReady, to: estimate.leave, done: departedAt != nil))
            node("Deur uit", symbol: "door.left.hand.open", date: estimate.leave, reached: now >= estimate.leave || departedAt != nil)
            connector(departedAt.map { start in fraction(from: start, to: estimate.arrival, done: false) } ?? 0)
            node("Er zijn", symbol: "flag.checkered", date: estimate.arrival, reached: now >= estimate.arrival)
        }
    }

    private func fraction(from start: Date, to end: Date, done: Bool) -> Double {
        if done { return 1 }
        let total = end.timeIntervalSince(start)
        guard total > 0 else { return now >= end ? 1 : 0 }
        return min(1, max(0, now.timeIntervalSince(start) / total))
    }

    private func node(_ title: LocalizedStringKey, symbol: String, date: Date, reached: Bool) -> some View {
        VStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(reached ? (onDark ? Color.black.opacity(0.75) : Color.white) : (onDark ? Color.white : Color.secondary))
                .frame(width: 30, height: 30)
                .background(reached ? active : inactive, in: Circle())
            Text(verbatim: TimeText.clock(date))
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
            Text(title)
                .font(.caption2.weight(.medium))
                .opacity(onDark ? 0.85 : 0.6)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(width: 74)
        .accessibilityElement(children: .combine)
    }

    private func connector(_ fraction: Double) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(inactive)
                Capsule().fill(active).frame(width: proxy.size.width * fraction)
            }
        }
        .frame(height: 4)
        .frame(maxWidth: .infinity)
        .padding(.top, 13)
        .padding(.horizontal, -14)
        .accessibilityHidden(true)
    }
}

/// Ring die volloopt naarmate het moment dichterbij komt.
struct ProgressRing: View {
    let progress: Double
    var lineWidth: CGFloat = 12

    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.22), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, progress))
                .stroke(Color.white, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeInOut(duration: 0.6), value: progress)
        }
        .accessibilityHidden(true)
    }
}
