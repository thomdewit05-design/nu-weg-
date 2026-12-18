import SwiftData
import SwiftUI

/// Home: de eerstvolgende afspraak bovenaan met een grote aftelklok, daaronder de komende
/// afspraken en de vaste bestemmingen.
struct HomeView: View {
    @Environment(\.modelContext) private var context
    @Query private var trips: [Trip]
    @Query(filter: #Predicate<Place> { $0.isFavorite }, sort: \Place.createdAt) private var favorites: [Place]

    @State private var router = AppRouter.shared
    @State private var premium = PremiumStore.shared
    @State private var planner = TripPlanner.shared

    /// Afspraken met een aankomstmoment in de toekomst, de vroegste eerst.
    private func upcoming(at now: Date) -> [UpcomingTrip] {
        trips
            .compactMap { trip in trip.nextArrival(after: now).map { UpcomingTrip(trip: trip, arrival: $0) } }
            .sorted { $0.sortDate < $1.sortDate }
    }

    @State private var mapData = MapDataStore.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { timeline in
            let items = upcoming(at: timeline.date)
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if let first = items.first {
                        NextTripCard(trip: first.trip, arrival: first.arrival, now: timeline.date)
                    } else {
                        emptyState
                    }

                    if items.count > 1 {
                        section("Komende afspraken") {
                            ForEach(Array(items.dropFirst())) { item in
                                TripRow(trip: item.trip, arrival: item.arrival)
                            }
                        }
                    }

                    if !mapData.isReady {
                        MapDataCard()
                    }

                    section("Vaste bestemmingen") {
                        favoritesRow
                    }

                    WeatherAttributionView()
                        .frame(maxWidth: .infinity)
                }
                .padding(20)
            }
        }
        .background(Color(.systemGroupedBackground))
        .safeAreaInset(edge: .bottom, spacing: 0) {
            AdBanner()
        }
        .navigationTitle("Nu Weg")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                NavigationLink(value: Screen.settings) {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel(Text("Instellingen"))
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    router.newTripDestinationID = nil
                    router.showNewTrip = true
                } label: {
                    Image(systemName: "plus.circle.fill").font(.title3)
                }
                .accessibilityLabel(Text("Nieuwe afspraak"))
            }
        }
        .refreshable {
            await planner.refreshAll(in: context, isPremium: premium.isPremium, force: true)
        }
        .onChange(of: mapData.isReady) { _, ready in
            if ready { Task { await planner.refreshAll(in: context, isPremium: premium.isPremium, force: true) } }
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "clock.badge.checkmark")
                .font(.system(size: 36, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            Text("Waar moet je op tijd zijn?")
                .font(.title2.bold())
            Text("Kies een bestemming en een aankomsttijd. Je ziet per vervoermiddel hoe laat je de deur uit moet.")
                .foregroundStyle(.secondary)
            Button("Nieuwe afspraak") {
                router.newTripDestinationID = nil
                router.showNewTrip = true
            }
            .buttonStyle(PrimaryButtonStyle())
        }
        .card()
    }

    private func section(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.title3.bold())
            content()
        }
    }

    private var favoritesRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(favorites) { place in
                    Button {
                        router.newTripDestinationID = place.id
                        router.showNewTrip = true
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Image(systemName: "star.fill").foregroundStyle(.yellow)
                            Text(verbatim: place.name)
                                .font(.headline)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text(verbatim: place.address)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .frame(width: 150, alignment: .leading)
                        .card()
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Verwijder uit vaste bestemmingen", systemImage: "star.slash", role: .destructive) {
                            place.isFavorite = false
                            try? context.save()
                        }
                    }
                }
                if favorites.isEmpty {
                    Text("Zet bij een nieuwe afspraak het sterretje aan om een bestemming te bewaren.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .card()
                }
            }
        }
    }
}

struct UpcomingTrip: Identifiable {
    let trip: Trip
    let arrival: Date

    var id: UUID { trip.id }
    var sortDate: Date { trip.leadingEstimate?.leave ?? arrival }
}

/// De eerstvolgende afspraak met de grote aftelklok.
struct NextTripCard: View {
    let trip: Trip
    let arrival: Date
    let now: Date

    @State private var planner = TripPlanner.shared

    var body: some View {
        let estimate = trip.leadingEstimate.flatMap { $0.arrival == arrival ? $0 : nil }
        NavigationLink(value: trip.chosenMode == nil ? Screen.comparison(trip.id) : Screen.countdown(trip.id)) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(verbatim: trip.title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer()
                    Text("er zijn om \(TimeText.dayAndClock(arrival))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                if let estimate {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        ModeIcon(mode: estimate.mode, size: 44)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(phaseLabel(estimate))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.secondary)
                            CountdownLabel(estimate: estimate, departedAt: trip.departedAt, now: now)
                                .font(.system(size: 52, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .minimumScaleFactor(0.5)
                                .lineLimit(1)
                                .foregroundStyle(.primary)
                        }
                    }
                    HStack(spacing: 16) {
                        Label(String(localized: "klaarmaken \(TimeText.clock(estimate.getReady))"), systemImage: "figure.stand")
                        Label(String(localized: "deur uit \(TimeText.clock(estimate.leave))"), systemImage: "door.left.hand.open")
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    if let rule = estimate.weatherRule {
                        Label(rule, systemImage: estimate.weatherSymbol)
                            .font(.subheadline)
                            .foregroundStyle(.orange)
                    }
                } else if planner.calculating.contains(trip.id) {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Vertrektijd berekenen…").foregroundStyle(.secondary)
                    }
                } else {
                    Text("Tik om de vertrektijden te bekijken")
                        .foregroundStyle(.secondary)
                }
            }
            .card(highlighted: true)
        }
        .buttonStyle(.plain)
    }

    private func phaseLabel(_ estimate: Estimate) -> String {
        if trip.departedAt != nil { return String(localized: "Onderweg, aankomst over") }
        if now >= estimate.leave { return String(localized: "Deur uit") }
        if now >= estimate.getReady { return String(localized: "Klaarmaken, deur uit over") }
        return String(localized: "Klaarmaken over")
    }
}

/// Lopende aftelling naar het eerstvolgende moment: klaarmaken, deur uit of aankomst.
struct CountdownLabel: View {
    let estimate: Estimate
    let departedAt: Date?
    let now: Date

    var body: some View {
        if departedAt != nil {
            timer(to: estimate.arrival)
        } else if now >= estimate.leave {
            Text("Nu weg")
        } else if now >= estimate.getReady {
            timer(to: estimate.leave)
        } else {
            timer(to: estimate.getReady)
        }
    }

    @ViewBuilder private func timer(to date: Date) -> some View {
        if date > now {
            Text(timerInterval: now...date, countsDown: true)
        } else {
            Text(verbatim: "0:00")
        }
    }
}

struct TripRow: View {
    @Environment(\.modelContext) private var context
    let trip: Trip
    let arrival: Date

    var body: some View {
        let estimate = trip.leadingEstimate.flatMap { $0.arrival == arrival ? $0 : nil }
        NavigationLink(value: Screen.comparison(trip.id)) {
            HStack(spacing: 12) {
                if let estimate {
                    ModeIcon(mode: estimate.mode, size: 36)
                } else {
                    Image(systemName: "calendar")
                        .frame(width: 36, height: 36)
                        .foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(verbatim: trip.title).font(.headline).foregroundStyle(.primary).lineLimit(1)
                        if trip.isRecurring {
                            Image(systemName: "repeat").font(.caption).foregroundStyle(.secondary)
                                .accessibilityLabel(Text("Herhaalt"))
                        }
                        if trip.source == .calendar {
                            Image(systemName: "calendar").font(.caption).foregroundStyle(.secondary)
                                .accessibilityLabel(Text("Uit je agenda"))
                        }
                    }
                    Text("er zijn om \(TimeText.dayAndClock(arrival))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if let estimate {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("deur uit").font(.caption).foregroundStyle(.secondary)
                        Text(verbatim: TimeText.clock(estimate.leave))
                            .font(.title3.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                    }
                }
            }
            .card()
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Verwijder afspraak", systemImage: "trash", role: .destructive) {
                delete()
            }
        }
    }

    private func delete() {
        LiveActivityManager.shared.end(tripID: trip.id)
        context.delete(trip)
        try? context.save()
        Task { await TripPlanner.shared.syncOutputs(in: context) }
    }
}
