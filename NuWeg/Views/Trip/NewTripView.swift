import SwiftData
import SwiftUI

/// Nieuwe afspraak: bestemming zoeken, aankomsttijd kiezen, optioneel herhalen en speling instellen.
/// Met een vaste bestemming staat een afspraak in drie tikken klaar.
struct NewTripView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<Place> { $0.isFavorite }, sort: \Place.createdAt) private var favorites: [Place]
    @Query private var trips: [Trip]

    @State private var router = AppRouter.shared
    @State private var premium = PremiumStore.shared

    @State private var title = ""
    @State private var pickedPlace: PlaceSearchService.ResolvedPlace?
    @State private var favorite: Place?
    @State private var saveAsFavorite = false
    @State private var arrival = NewTripView.defaultArrival()
    @State private var weekdays: Set<Int> = []
    @State private var slack = 5
    @State private var fromCurrentLocation = false
    @State private var limitMessage: String?

    private var hasDestination: Bool { pickedPlace != nil || favorite != nil }
    private var recurringCount: Int { trips.filter { $0.isRecurring && $0.source == .manual }.count }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    destinationSection
                    if hasDestination {
                        timeSection
                        repeatSection
                        slackSection
                        originSection
                    }
                }
                .padding(Theme.padding)
                .animation(.spring(duration: 0.35), value: hasDestination)
            }
            .screenBackground()
            .navigationTitle("Nieuwe afspraak")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuleer") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if hasDestination {
                    Button {
                        save()
                    } label: {
                        Label("Bewaar en vergelijk", systemImage: "arrow.right")
                            .labelStyle(TrailingIconLabelStyle())
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.horizontal, Theme.padding)
                    .padding(.vertical, 10)
                    .background(.bar)
                }
            }
            .alert(
                "Premium nodig",
                isPresented: Binding(get: { limitMessage != nil }, set: { if !$0 { limitMessage = nil } })
            ) {
                Button("Bekijk premium") {
                    dismiss()
                    router.showPremium = true
                }
                Button("Sluit", role: .cancel) {}
            } message: {
                Text(verbatim: limitMessage ?? "")
            }
        }
        .onAppear {
            if let id = router.newTripDestinationID {
                favorite = favorites.first { $0.id == id }
            }
        }
    }

    // MARK: Onderdelen

    @ViewBuilder private var destinationSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            FieldTitle("Bestemming")
            if let favorite {
                chosen(name: favorite.name, address: favorite.address, isFavorite: true) {
                    self.favorite = nil
                }
            } else if let pickedPlace {
                chosen(name: pickedPlace.name, address: pickedPlace.address, isFavorite: false) {
                    self.pickedPlace = nil
                }
                Toggle(isOn: $saveAsFavorite) {
                    Label("Bewaar als vaste bestemming", systemImage: "star")
                }
                .card(padding: 14)
                .onChange(of: saveAsFavorite) { _, isOn in
                    if isOn, !FreeTier.canAddFavorite(currentCount: favorites.count, isPremium: premium.isPremium) {
                        saveAsFavorite = false
                        limitMessage = String(localized: "Gratis bewaar je 3 vaste bestemmingen. Met premium is dat onbeperkt.")
                    }
                }
            } else {
                PlaceSearchField(prompt: "Zoek een adres of plek", biasPoint: context.homePlace()?.point) { place in
                    pickedPlace = place
                }
                if !favorites.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(favorites) { place in
                                Button {
                                    favorite = place
                                } label: {
                                    Label {
                                        Text(verbatim: place.name)
                                    } icon: {
                                        Image(systemName: "star.fill").foregroundStyle(Theme.signal)
                                    }
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .background(Color(.secondarySystemGroupedBackground), in: Capsule())
                                    .overlay(Capsule().strokeBorder(Color.primary.opacity(0.06)))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
        }
    }

    private func chosen(name: String, address: String, isFavorite: Bool, onClear: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            IconTile(symbol: isFavorite ? "star.fill" : "mappin", color: isFavorite ? Theme.signal : .accentColor, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: name).font(.headline)
                Text(verbatim: address).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            Button("Wijzig", action: onClear)
                .font(.subheadline.weight(.semibold))
        }
        .card(padding: 14)
    }

    private var timeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            FieldTitle("Er zijn om")
            Group {
                if weekdays.isEmpty {
                    DatePicker("Aankomsttijd", selection: $arrival, in: Date()..., displayedComponents: [.date, .hourAndMinute])
                } else {
                    // Bij herhalen telt alleen het tijdstip.
                    DatePicker("Aankomsttijd", selection: $arrival, displayedComponents: [.hourAndMinute])
                }
            }
            .datePickerStyle(.compact)
            .labelsHidden()
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(padding: 14)

            TextField("Naam (optioneel), bijvoorbeeld Werk", text: $title)
                .textInputAutocapitalization(.sentences)
                .card(padding: 16)
        }
    }

    private var repeatSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            FieldTitle("Herhalen")
            HStack(spacing: 6) {
                ForEach(Self.orderedWeekdays, id: \.self) { weekday in
                    let isOn = weekdays.contains(weekday)
                    Button {
                        toggle(weekday)
                    } label: {
                        Text(verbatim: Self.shortName(weekday))
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background {
                                if isOn {
                                    Capsule().fill(Theme.brandGradient)
                                } else {
                                    Capsule().fill(Color(.secondarySystemGroupedBackground))
                                }
                            }
                            .foregroundStyle(isOn ? Color.white : Color.primary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: Calendar.current.weekdaySymbols[weekday - 1]))
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            if weekdays.isEmpty {
                Text("Eenmalig. Tik op dagen om te herhalen.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var slackSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            FieldTitle("Speling")
            Picker("Speling", selection: $slack) {
                Text("Precies op tijd").tag(0)
                Text("5 min te vroeg").tag(5)
                Text("10 min te vroeg").tag(10)
            }
            .pickerStyle(.segmented)
        }
    }

    private var originSection: some View {
        Toggle(isOn: $fromCurrentLocation) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Vertrek vanaf waar ik nu ben")
                Text("Anders rekent de app vanaf je thuisadres.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .card(padding: 14)
    }

    // MARK: Acties

    private func toggle(_ weekday: Int) {
        if weekdays.contains(weekday) {
            weekdays.remove(weekday)
            return
        }
        // Gratis: één herhalende afspraak.
        if weekdays.isEmpty, !FreeTier.canAddRecurringTrip(currentCount: recurringCount, isPremium: premium.isPremium) {
            limitMessage = String(localized: "Gratis maak je 1 herhalende afspraak. Met premium is dat onbeperkt.")
            return
        }
        weekdays.insert(weekday)
    }

    private func save() {
        let destination: Place
        if let favorite {
            destination = favorite
        } else if let pickedPlace {
            destination = Place(
                name: pickedPlace.name,
                address: pickedPlace.address,
                latitude: pickedPlace.point.latitude,
                longitude: pickedPlace.point.longitude,
                isFavorite: saveAsFavorite
            )
            context.insert(destination)
        } else {
            return
        }

        let name = title.trimmingCharacters(in: .whitespaces)
        let trip = Trip(
            title: name.isEmpty ? destination.name : name,
            destination: destination,
            arrival: arrival,
            repeatWeekdays: weekdays,
            slackMinutes: slack
        )
        context.insert(trip)
        try? context.save()

        let isPremium = premium.isPremium
        let useCurrentLocation = fromCurrentLocation
        let tripID = trip.id
        Task {
            if useCurrentLocation, let location = await LocationService.shared.currentLocation() {
                let origin = Place(
                    name: String(localized: "Huidige plek"),
                    address: "",
                    latitude: location.coordinate.latitude,
                    longitude: location.coordinate.longitude
                )
                context.insert(origin)
                trip.origin = origin
            }
            await TripPlanner.shared.recalculate(trip, in: context, isPremium: isPremium, notifyShift: false)
            await TripPlanner.shared.syncOutputs(in: context)
        }

        dismiss()
        router.openComparison(tripID: tripID)
        // Hoogstens één keer per dag een schermvullende advertentie, na het opslaan.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            AdsManager.shared.showInterstitialAfterSavingTrip(isPremium: isPremium)
        }
    }

    // MARK: Hulpjes

    /// Het eerstvolgende hele kwartier over minstens een uur.
    static func defaultArrival() -> Date {
        let calendar = Calendar.current
        let target = Date().addingTimeInterval(3600)
        let minute = calendar.component(.minute, from: target)
        let rounded = calendar.date(byAdding: .minute, value: (15 - minute % 15) % 15, to: target) ?? target
        return calendar.date(bySetting: .second, value: 0, of: rounded) ?? rounded
    }

    /// Maandag eerst.
    static let orderedWeekdays = [2, 3, 4, 5, 6, 7, 1]

    static func shortName(_ weekday: Int) -> String {
        Calendar.current.shortStandaloneWeekdaySymbols[weekday - 1]
    }
}

/// Kopje boven een invoerveld.
struct FieldTitle: View {
    let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
            .kerning(0.5)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Label met het pictogram achter de tekst, voor knoppen als "Verder".
struct TrailingIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.title
            configuration.icon
        }
    }
}
