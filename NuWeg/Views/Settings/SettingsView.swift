import SwiftData
import SwiftUI

/// Instellingen: minuten en snelheid per vervoermiddel, garage aan of uit, taal, premium en privacy.
struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @Query private var allProfiles: [TransportProfile]
    @Query(filter: #Predicate<Place> { $0.isHome }) private var homes: [Place]

    @State private var router = AppRouter.shared
    @State private var premium = PremiumStore.shared
    @State private var ads = AdsManager.shared
    @State private var hasGarage = Preferences.hasGarage
    @State private var useGoogleMaps = Preferences.useGoogleMaps
    @State private var calendarSync = Preferences.calendarSyncEnabled
    @State private var avoidedCount = AvoidedPlacesStore.count
    @State private var editingHome = false
    @State private var editingVehicles = false
    @State private var calendarDenied = false

    private var profiles: [TransportProfile] {
        TransportMode.displayOrder.compactMap { mode in allProfiles.first { $0.modeRaw == mode.rawValue } }
    }

    var body: some View {
        Form {
            premiumSection

            Section("Vervoermiddelen") {
                ForEach(profiles.filter(\.isActive)) { profile in
                    NavigationLink {
                        ProfileSettingsView(profile: profile)
                    } label: {
                        HStack(spacing: 12) {
                            ModeIcon(mode: profile.mode, size: 36)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(verbatim: profile.mode.localizedName)
                                    if profile.mode.isBeta { BetaBadge() }
                                }
                                Text("klaarmaken \(TimeText.minutes(profile.prepMinutes)) · stallen \(TimeText.minutes(profile.egressMinutes))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Button {
                    editingVehicles = true
                } label: {
                    SettingsLabel("Vervoermiddelen kiezen", symbol: "plus", color: .accentColor)
                }
            }

            Section {
                MapDataCard(plain: true)
            } header: {
                Text("Kaartgegevens")
            } footer: {
                Text("Kaartgegevens © OpenStreetMap-bijdragers.")
            }

            Section {
                Button {
                    editingHome = true
                } label: {
                    LabeledContent {
                        Text(verbatim: homes.first?.address ?? String(localized: "Niet ingesteld"))
                            .lineLimit(1)
                    } label: {
                        SettingsLabel("Thuisadres", symbol: "house.fill", color: .accentColor)
                    }
                }
                .foregroundStyle(.primary)
                Toggle(isOn: $hasGarage) {
                    SettingsLabel("Ik heb een garage", symbol: "door.garage.closed", color: Color(.systemGray))
                }
                    .onChange(of: hasGarage) { _, value in
                        Preferences.hasGarage = value
                        recalculate()
                    }
            } header: {
                Text("Thuis")
            } footer: {
                Text("Zonder garage telt de app bij vorst 4 minuten bij de auto op om ruiten te krabben.")
            }

            Section {
                Toggle(isOn: $calendarSync) {
                    HStack {
                        SettingsLabel("Agenda-koppeling", symbol: "calendar", color: Color(red: 0.92, green: 0.30, blue: 0.32))
                        if !premium.isPremium { PremiumTag() }
                    }
                }
                .onChange(of: calendarSync) { _, value in
                    calendarSyncChanged(value)
                }
            } header: {
                Text("Agenda")
            } footer: {
                Text("Afspraken met een adres krijgen vanzelf een vertrektijd. De app leest alleen en schrijft niets in je agenda.")
            }

            Section {
                if ExternalMaps.isGoogleMapsInstalled {
                    Picker("Auto en lopen openen in", selection: $useGoogleMaps) {
                        Text("Apple Kaarten").tag(false)
                        Text("Google Maps").tag(true)
                    }
                    .onChange(of: useGoogleMaps) { _, value in
                        Preferences.useGoogleMaps = value
                    }
                }
                LabeledContent {
                    Text(verbatim: String(avoidedCount))
                } label: {
                    SettingsLabel("Gemelde plekken", symbol: "hand.raised.fill", color: Theme.warning)
                }
                if avoidedCount > 0 {
                    Button("Wis gemelde plekken", role: .destructive) {
                        AvoidedPlacesStore.removeAll()
                        avoidedCount = 0
                    }
                }
            } header: {
                Text("Navigatie")
            } footer: {
                Text("Plekken die je meldde met “Hier mag ik niet rijden” worden bij volgende routes vermeden. De borden en regels op straat gaan altijd voor.")
            }

            Section("Taal") {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                } label: {
                    SettingsLabel("Taal wijzigen in iOS-instellingen", symbol: "globe", color: TripPhase.enRoute.tint)
                }
                .foregroundStyle(.primary)
            }

            Section {
                if let url = AppConfig.privacyURL {
                    Link(destination: url) {
                        SettingsLabel("Privacybeleid", symbol: "hand.raised.fill", color: .accentColor)
                    }
                    .foregroundStyle(.primary)
                }
                if let url = AppConfig.termsURL {
                    Link(destination: url) {
                        SettingsLabel("Voorwaarden", symbol: "doc.text.fill", color: Color(.systemGray))
                    }
                    .foregroundStyle(.primary)
                }
                if ads.privacyOptionsAvailable, !premium.isPremium {
                    Button("Advertentievoorkeuren") {
                        Task { await ads.presentPrivacyOptions() }
                    }
                }
                WeatherAttributionView()
            } header: {
                Text("Privacy")
            } footer: {
                Text("Je afspraken en instellingen blijven op je toestel. Alleen het begin- en eindpunt van een route gaan naar de routedienst. Vertrektijden zijn schattingen, geen garantie.")
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Instellingen")
        .sheet(isPresented: $editingHome) {
            HomeAddressSheet()
        }
        .sheet(isPresented: $editingVehicles, onDismiss: recalculate) {
            VehicleSheet()
        }
        .alert("Geen toegang tot je agenda", isPresented: $calendarDenied) {
            Button("Open Instellingen") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            Button("Sluit", role: .cancel) {}
        } message: {
            Text("Geef Nu Weg volledige toegang tot je agenda in de iOS-instellingen om de koppeling te gebruiken.")
        }
    }

    @ViewBuilder private var premiumSection: some View {
        Section {
            if premium.isPremium {
                HStack(spacing: 12) {
                    IconTile(symbol: "crown.fill", color: Theme.signal, size: 36)
                    Text("Premium is actief").font(.headline)
                    Spacer()
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(TripPhase.enRoute.tint)
                }
            } else {
                Button {
                    router.showPremium = true
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "crown.fill")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(Theme.signal)
                            .frame(width: 44, height: 44)
                            .background(Color.white.opacity(0.18), in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Nu Weg Premium").font(.headline)
                            Text("Agenda-koppeling, lerend tempo, geen advertenties")
                                .font(.caption)
                                .opacity(0.9)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.footnote.weight(.bold)).opacity(0.7)
                    }
                    .foregroundStyle(.white)
                    .padding(.vertical, 6)
                }
                .listRowBackground(Theme.brandGradient)
            }
        }
    }

    private func recalculate() {
        Task {
            await TripPlanner.shared.refreshAll(in: context, isPremium: premium.isPremium, force: true)
        }
    }

    private func calendarSyncChanged(_ enabled: Bool) {
        guard enabled != Preferences.calendarSyncEnabled else { return }
        if !enabled {
            Preferences.calendarSyncEnabled = false
            CalendarService.shared.removeAll(in: context)
            Task { await TripPlanner.shared.syncOutputs(in: context) }
            return
        }
        guard premium.isPremium else {
            calendarSync = false
            router.showPremium = true
            return
        }
        Task {
            // Agendatoegang pas vragen op het moment dat de gebruiker de koppeling aanzet.
            guard await CalendarService.shared.requestAccess() else {
                calendarSync = false
                calendarDenied = true
                return
            }
            Preferences.calendarSyncEnabled = true
            await CalendarService.shared.sync(in: context)
            await TripPlanner.shared.refreshAll(in: context, isPremium: true)
        }
    }
}

struct PremiumTag: View {
    var body: some View {
        Label("Premium", systemImage: "crown.fill")
            .font(.caption2.weight(.bold))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Theme.signal.opacity(0.22), in: Capsule())
            .foregroundStyle(Color(red: 0.62, green: 0.42, blue: 0.0))
    }
}

/// Regel in Instellingen met een gekleurd pictogram ervoor.
struct SettingsLabel: View {
    let title: LocalizedStringKey
    let symbol: String
    let color: Color

    init(_ title: LocalizedStringKey, symbol: String, color: Color) {
        self.title = title
        self.symbol = symbol
        self.color = color
    }

    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: symbol, color: color, size: 30)
            Text(title).foregroundStyle(.primary)
        }
    }
}

/// Minuten en snelheid van één vervoermiddel.
struct ProfileSettingsView: View {
    @Environment(\.modelContext) private var context
    @Bindable var profile: TransportProfile
    @State private var premium = PremiumStore.shared
    @State private var router = AppRouter.shared

    private var egressTitle: LocalizedStringKey {
        profile.mode == .car || profile.mode == .microcar ? "Parkeren en lopen" : "Stallen en lopen"
    }

    var body: some View {
        Form {
            Section {
                Stepper(value: $profile.prepMinutes, in: 0...30) {
                    LabeledContent("Klaarmaken") { Text(verbatim: TimeText.minutes(profile.prepMinutes)) }
                }
                Stepper(value: $profile.egressMinutes, in: 0...30) {
                    LabeledContent(egressTitle) {
                        Text(verbatim: TimeText.minutes(profile.egressMinutes))
                    }
                }
            } header: {
                Text("Eigen minuten")
            } footer: {
                Text("Klaarmaken: jas, schoenen, voertuig pakken. Daarna: stallen of parkeren en het laatste stuk lopen. Routeplanners slaan deze minuten over.")
            }

            if profile.mode.hasAdjustableSpeed, let range = profile.mode.speedRangeKmh {
                Section {
                    let speed = Binding(
                        get: { profile.speedKmh ?? profile.mode.defaultSpeedKmh ?? range.upperBound },
                        set: { profile.speedKmh = $0 }
                    )
                    VStack(alignment: .leading) {
                        LabeledContent("Snelheid") {
                            Text("\(String(Int(speed.wrappedValue))) km/u")
                        }
                        Slider(value: speed, in: range, step: 1)
                    }
                } footer: {
                    Text("De snelheid die je op een vrij stuk rijdt. De routedienst rekent hiermee.")
                }
            }

            if profile.mode == .mofa {
                Section {
                    Picker("Aandrijving", selection: $profile.propulsionRaw) {
                        Text("Elektrisch").tag(String?.some(Propulsion.electric.rawValue))
                        Text("Benzine").tag(String?.some(Propulsion.petrol.rawValue))
                    }
                } footer: {
                    Text("Navigatie voor de snorfiets is bèta: de kaart kent niet alle snorfietsverboden. Met een benzinemotor mag je niet op het onverplichte fietspad. Let altijd op de borden.")
                }
            }

            Section {
                LabeledContent("Tempofactor") {
                    Text(verbatim: profile.paceFactor.formatted(.number.precision(.fractionLength(2))))
                }
                LabeledContent("Gelogde ritten") {
                    Text(verbatim: String(PaceLearner.logCount(for: profile.mode, in: context)))
                }
                if !premium.isPremium {
                    Button("Lerend tempo gebruiken met premium") { router.showPremium = true }
                } else if profile.paceFactor != 1 {
                    Button("Zet tempo terug op 1,00", role: .destructive) { profile.paceFactor = 1 }
                }
            } header: {
                Text("Lerend tempo")
            } footer: {
                Text("Na elke rit met “Ik ben weg” en “Aangekomen” vergelijkt de app je echte reistijd met de schatting. Boven 1 ben je langzamer dan de schatting, onder 1 sneller.")
            }

            Section {
                Button("Standaardwaarden herstellen") { profile.resetToDefaults() }
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle(profile.mode.localizedName)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            try? context.save()
            Task {
                await TripPlanner.shared.refreshAll(in: context, isPremium: premium.isPremium, force: true)
            }
        }
    }
}

struct HomeAddressSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var premium = PremiumStore.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                PlaceSearchField(prompt: "Zoek je thuisadres") { place in
                    if let home = context.homePlace() {
                        home.address = place.address
                        home.latitude = place.point.latitude
                        home.longitude = place.point.longitude
                    } else {
                        context.insert(Place(
                            name: String(localized: "Thuis"),
                            address: place.address,
                            latitude: place.point.latitude,
                            longitude: place.point.longitude,
                            isHome: true
                        ))
                    }
                    try? context.save()
                    Task {
                        await TripPlanner.shared.refreshAll(in: context, isPremium: premium.isPremium, force: true)
                    }
                    dismiss()
                }
                .padding(Theme.padding)
            }
            .screenBackground()
            .navigationTitle("Thuisadres")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuleer") { dismiss() }
                }
            }
        }
    }
}

struct VehicleSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var selection = VehicleSelection()
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VehiclePicker(selection: $selection)
                    if selection.hasScooter {
                        ScooterDetailPicker(selection: $selection)
                    }
                }
                .padding(Theme.padding)
            }
            .screenBackground()
            .navigationTitle("Vervoermiddelen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuleer") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Bewaar") {
                        selection.apply(to: context)
                        try? context.save()
                        dismiss()
                    }
                    .disabled(selection.isEmpty || !selection.scooterComplete)
                }
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            selection = VehicleSelection(profiles: context.profiles())
        }
    }
}
