import SwiftData
import SwiftUI

/// Welkom in vier stappen: thuisadres, vervoermiddelen, scooter (kentekenkleur en aandrijving), meldingen.
struct WelcomeView: View {
    @Environment(\.modelContext) private var context
    let onFinish: () -> Void

    private enum Step: Int, CaseIterable {
        case home, modes, scooter, notifications
    }

    @State private var step: Step = Step(rawValue: DemoMode.welcomeStep) ?? .home
    @State private var home: PlaceSearchService.ResolvedPlace?
    @State private var selection = VehicleSelection()

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Button {
                        goBack()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.headline)
                            .frame(width: 40, height: 40)
                            .background(Color(.secondarySystemGroupedBackground), in: Circle())
                    }
                    .accessibilityLabel(Text("Terug"))
                    .opacity(step == .home ? 0 : 1)
                    .disabled(step == .home)

                    HStack(spacing: 6) {
                        ForEach(Step.allCases, id: \.rawValue) { item in
                            Capsule()
                                .fill(item.rawValue <= step.rawValue ? Color.accentColor : Color(.systemFill))
                                .frame(height: 5)
                        }
                    }
                    .accessibilityElement()
                    .accessibilityLabel(Text("Stap \(String(step.rawValue + 1)) van \(String(Step.allCases.count))"))

                    Color.clear.frame(width: 40, height: 40)
                }
                .padding(.horizontal, Theme.padding)
                .padding(.top, 8)
                .animation(.easeInOut(duration: 0.3), value: step)

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        switch step {
                        case .home: homeStep
                        case .modes: modesStep
                        case .scooter: scooterStep
                        case .notifications: notificationsStep
                        }
                    }
                    .padding(Theme.padding)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .id(step)
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
                }

                footer
                    .padding(.horizontal, Theme.padding)
                    .padding(.vertical, 12)
            }
            .animation(.spring(duration: 0.4), value: step)
            .screenBackground()
            .toolbar(.hidden, for: .navigationBar)
        }
        .onAppear { ModelStore.ensureProfiles(in: context) }
    }

    // MARK: Stappen

    private var homeStep: some View {
        Group {
            header(
                symbol: "house.fill",
                title: "Waar vertrek je meestal?",
                text: "Nu Weg rekent uit hoe laat je de deur uit moet. Je thuisadres blijft op je toestel."
            )
            if let home {
                HStack(spacing: 12) {
                    IconTile(symbol: "checkmark", color: TripPhase.enRoute.tint, size: 40)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: home.name).font(.headline)
                        Text(verbatim: home.address).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Wijzig") { self.home = nil }
                        .font(.subheadline.weight(.semibold))
                }
                .card(padding: 14)
            } else {
                PlaceSearchField(prompt: "Zoek je thuisadres") { home = $0 }
            }
        }
    }

    private var modesStep: some View {
        Group {
            header(
                symbol: "arrow.triangle.branch",
                title: "Waarmee ga je op pad?",
                text: "Vink aan wat je gebruikt. Je ziet straks alle vertrektijden naast elkaar."
            )
            VehiclePicker(selection: $selection)
        }
    }

    private var scooterStep: some View {
        Group {
            header(
                symbol: "scooter",
                title: "Welke scooter heb je?",
                text: "De kleur van je kenteken bepaalt waar je mag rijden."
            )
            ScooterDetailPicker(selection: $selection)
        }
    }

    private var notificationsStep: some View {
        Group {
            header(
                symbol: "bell.badge.fill",
                title: "Op tijd een seintje",
                text: "Je krijgt drie meldingen per afspraak: over 10 minuten klaarmaken, klaarmaken en nu weg."
            )
            VStack(alignment: .leading, spacing: 16) {
                point("Meldingen gaan af, ook als de app dicht is", symbol: "bell.fill", color: TripPhase.go.tint)
                point("Een aftelklok op je vergrendelscherm", symbol: "timer", color: .accentColor)
                point("Vertrektijden zijn schattingen; verkeer en weer kunnen anders uitpakken", symbol: "info", color: Color(.systemGray))
            }
            .card()
        }
    }

    private func point(_ text: LocalizedStringKey, symbol: String, color: Color) -> some View {
        HStack(spacing: 14) {
            IconTile(symbol: symbol, color: color, size: 36)
            Text(text).font(.subheadline.weight(.medium))
        }
    }

    private func header(symbol: String, title: LocalizedStringKey, text: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 32, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 72, height: 72)
                .background(Theme.brandGradient, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .shadow(color: Color.accentColor.opacity(0.35), radius: 14, x: 0, y: 8)
                .padding(.bottom, 6)
                .accessibilityHidden(true)
            Text(title).font(.largeTitle.bold())
            Text(text).font(.body).foregroundStyle(.secondary)
        }
        .padding(.top, 16)
    }

    // MARK: Verder en terug

    @ViewBuilder private var footer: some View {
        switch step {
        case .home:
            Button("Verder") { step = .modes }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(home == nil)
        case .modes:
            Button("Verder") { step = selection.hasScooter ? .scooter : .notifications }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(selection.isEmpty)
        case .scooter:
            Button("Verder") { step = .notifications }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!selection.scooterComplete)
        case .notifications:
            VStack(spacing: 10) {
                Button("Meldingen toestaan") {
                    Task {
                        _ = await NotificationScheduler.shared.requestAuthorization()
                        finish()
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                Button("Nu niet") { finish() }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 36)
            }
        }
    }

    private func goBack() {
        switch step {
        case .home: break
        case .modes: step = .home
        case .scooter: step = .modes
        case .notifications: step = selection.hasScooter ? .scooter : .modes
        }
    }

    private func finish() {
        if let home {
            if let existing = context.homePlace() {
                existing.name = home.name
                existing.address = home.address
                existing.latitude = home.point.latitude
                existing.longitude = home.point.longitude
            } else {
                context.insert(Place(
                    name: String(localized: "Thuis"),
                    address: home.address,
                    latitude: home.point.latitude,
                    longitude: home.point.longitude,
                    isHome: true
                ))
            }
        }
        selection.apply(to: context)
        try? context.save()
        onFinish()
    }
}

/// De keuze van vervoermiddelen. Een scooter is óf snorfiets (blauw) óf bromfiets (geel).
struct VehicleSelection: Equatable {
    var modes: Set<TransportMode> = [.walking, .bicycle]
    var hasScooter = false
    var plate: PlateColor?
    var propulsion: Propulsion?

    var isEmpty: Bool { modes.isEmpty && !hasScooter }

    var scooterComplete: Bool {
        guard hasScooter else { return true }
        guard let plate else { return false }
        return plate == .yellow || propulsion != nil
    }

    /// De vervoermiddelen die aan staan, inclusief de scooter volgens de kentekenkleur.
    var activeModes: Set<TransportMode> {
        var result = modes.subtracting([.mofa, .moped])
        if hasScooter, let plate { result.insert(plate.mode) }
        return result
    }

    init() {}

    @MainActor
    init(profiles: [TransportProfile]) {
        modes = Set(profiles.filter(\.isActive).map(\.mode))
        if modes.contains(.mofa) {
            hasScooter = true
            plate = .blue
            propulsion = profiles.first { $0.mode == .mofa }?.propulsion
        } else if modes.contains(.moped) {
            hasScooter = true
            plate = .yellow
        }
        modes.subtract([.mofa, .moped])
    }

    @MainActor
    func apply(to context: ModelContext) {
        let active = activeModes
        for profile in context.profiles() {
            profile.isActive = active.contains(profile.mode)
            if profile.mode == .mofa {
                profile.plateColorRaw = PlateColor.blue.rawValue
                profile.propulsion = active.contains(.mofa) ? propulsion : profile.propulsion
            }
        }
    }
}

/// Lijst om vervoermiddelen aan te vinken, met een plaatje erbij.
struct VehiclePicker: View {
    @Binding var selection: VehicleSelection

    private static let plainModes: [TransportMode] = [.walking, .bicycle, .eBike, .speedPedelec]
    private static let motorModes: [TransportMode] = [.microcar, .car]

    var body: some View {
        VStack(spacing: 12) {
            ForEach(Self.plainModes) { mode in
                row(mode: mode)
            }
            Button {
                selection.hasScooter.toggle()
            } label: {
                HStack(spacing: 14) {
                    ModeIcon(mode: .mofa)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Scooter").font(.headline).foregroundStyle(.primary)
                        Text("Snorfiets of bromfiets; je kiest zo de kentekenkleur")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer()
                    checkmark(selection.hasScooter)
                }
                .card(highlighted: selection.hasScooter, padding: 14)
            }
            .buttonStyle(PressableCardStyle())
            .accessibilityAddTraits(selection.hasScooter ? .isSelected : [])
            ForEach(Self.motorModes) { mode in
                row(mode: mode)
            }
        }
    }

    private func row(mode: TransportMode) -> some View {
        let isOn = selection.modes.contains(mode)
        return Button {
            if isOn { selection.modes.remove(mode) } else { selection.modes.insert(mode) }
        } label: {
            HStack(spacing: 14) {
                ModeIcon(mode: mode)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: mode.localizedName).font(.headline).foregroundStyle(.primary)
                    Text(verbatim: mode.localizedHint)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                checkmark(isOn)
            }
            .card(highlighted: isOn, padding: 14)
        }
        .buttonStyle(PressableCardStyle())
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func checkmark(_ isOn: Bool) -> some View {
        Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
            .font(.title2)
            .foregroundStyle(isOn ? Color.accentColor : Color(.tertiaryLabel))
            .contentTransition(.symbolEffect(.replace))
            .accessibilityHidden(true)
    }
}

/// Kentekenkleur en, bij een snorfiets, de aandrijving.
struct ScooterDetailPicker: View {
    @Binding var selection: VehicleSelection

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            FieldTitle("Kleur van het kenteken")
            HStack(spacing: 12) {
                plateOption(.blue, title: "Blauw", subtitle: "Snorfiets, 25 km/u")
                plateOption(.yellow, title: "Geel", subtitle: "Bromfiets, 45 km/u")
            }

            if selection.plate == .blue {
                FieldTitle("Aandrijving").padding(.top, 6)
                Picker("Aandrijving", selection: $selection.propulsion) {
                    Text("Elektrisch").tag(Propulsion?.some(.electric))
                    Text("Benzine").tag(Propulsion?.some(.petrol))
                }
                .pickerStyle(.segmented)
                Text("Met een benzinemotor mag je niet op het onverplichte fietspad (rechthoekig bord “fietspad”).")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Label {
                    Text("Navigatie voor de snorfiets is bèta: de kaart kent niet alle snorfietsverboden, zoals in Amsterdam en Utrecht. Let altijd op de borden.")
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning)
                }
                .font(.footnote)
                .card()
            }
        }
    }

    private func plateOption(_ color: PlateColor, title: LocalizedStringKey, subtitle: LocalizedStringKey) -> some View {
        let isOn = selection.plate == color
        return Button {
            selection.plate = color
            if color == .yellow { selection.propulsion = nil }
        } label: {
            VStack(spacing: 8) {
                PlateBadge(color: color, width: 84)
                Text(title).font(.headline).foregroundStyle(.primary)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .card(highlighted: isOn)
        }
        .buttonStyle(PressableCardStyle())
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
