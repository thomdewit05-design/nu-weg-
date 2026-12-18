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
                VStack(alignment: .leading, spacing: Theme.spacing) {
                    if let first = items.first {
                        NextTripCard(trip: first.trip, arrival: first.arrival, now: timeline.date)
                    } else {
                        emptyState
                    }

                    if items.count > 1 {
                        section("Komende afspraken") {
                            VStack(spacing: 12) {
                                ForEach(Array(items.dropFirst())) { item in
                                    TripRow(trip: item.trip, arrival: item.arrival)
                                }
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
                .padding(.horizontal, Theme.padding)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
        }
        .screenBackground()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                if !trips.isEmpty {
                    newTripButton
                }
                AdBanner()
            }
        }
        .navigationTitle("Nu Weg")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: Screen.settings) {
                    Image(systemName: "gearshape.fill")
                }
                .accessibilityLabel(Text("Instellingen"))
            }
        }
        .refreshable {
            await planner.refreshAll(in: context, isPremium: premium.isPremium, force: true)
        }
        .onChange(of: mapData.isReady) { _, ready in
            if ready { Task { await planner.refreshAll(in: context, isPremium: premium.isPremium, force: true) } }
        }
    }

    private func openNewTrip(destination: UUID? = nil) {
        router.newTripDestinationID = destination
        router.showNewTrip = true
    }

    /// Zwevende knop onderaan: de belangrijkste actie van de app.
    private var newTripButton: some View {
        Button {
            openNewTrip()
        } label: {
            Label("Nieuwe afspraak", systemImage: "plus")
                .font(.headline)
                .padding(.horizontal, 22)
                .frame(height: 52)
                .foregroundStyle(.white)
                .background(Theme.brandGradient, in: Capsule())
                .shadow(color: Color.accentColor.opacity(0.4), radius: 14, x: 0, y: 8)
        }
        .buttonStyle(PressableCardStyle())
        .padding(.bottom, 10)
        .padding(.top, 28)
        .frame(maxWidth: .infinity)
        .background {
            // De lijst vervaagt onder de knop, zodat de knop los van de inhoud staat.
            LinearGradient(
                colors: [Color(.systemGroupedBackground).opacity(0), Color(.systemGroupedBackground)],
                startPoint: .top, endPoint: .center
            )
            .allowsHitTesting(false)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle().fill(Color.white.opacity(0.18)).frame(width: 96, height: 96)
                Image(systemName: "clock.badge.checkmark.fill")
                    .font(.system(size: 42, weight: .semibold))
            }
            .accessibilityHidden(true)
            Text("Waar moet je op tijd zijn?")
                .font(.title2.bold())
                .multilineTextAlignment(.center)
            Text("Kies een bestemming en een aankomsttijd. Je ziet per vervoermiddel hoe laat je de deur uit moet.")
                .font(.subheadline)
                .multilineTextAlignment(.center)
                .opacity(0.9)
            Button {
                openNewTrip()
            } label: {
                Label("Nieuwe afspraak", systemImage: "plus")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .foregroundStyle(Color.accentColor)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(PressableCardStyle())
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .heroCard(Theme.brandGradient, shadow: .accentColor, padding: 24)
    }

    private func section(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title)
            content()
        }
    }

    private var favoritesRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(favorites) { place in
                    Button {
                        openNewTrip(destination: place.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 10) {
                            IconTile(symbol: "star.fill", color: Theme.signal, size: 34)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: place.name)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Text(verbatim: place.address)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .frame(width: 132, alignment: .leading)
                        .card(padding: 14)
                    }
                    .buttonStyle(PressableCardStyle())
                    .contextMenu {
                        Button("Verwijder uit vaste bestemmingen", systemImage: "star.slash", role: .destructive) {
                            place.isFavorite = false
                            try? context.save()
                        }
                    }
                }
                if favorites.isEmpty {
                    HStack(spacing: 12) {
                        IconTile(symbol: "star.fill", color: Theme.signal, size: 34)
                        Text("Zet bij een nieuwe afspraak het sterretje aan om een bestemming te bewaren.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .card(padding: 14)
                    .containerRelativeFrame(.horizontal) { width, _ in width - 2 * Theme.padding }
                }
            }
            .padding(.horizontal, Theme.padding)
            .padding(.vertical, 12)
        }
        .padding(.horizontal, -Theme.padding)
        .padding(.vertical, -12)
    }
}

struct UpcomingTrip: Identifiable {
    let trip: Trip
    let arrival: Date

    var id: UUID { trip.id }
    var sortDate: Date { trip.leadingEstimate?.leave ?? arrival }
}

/// De eerstvolgende afspraak met de grote aftelklok. De kleur volgt de fase: blauw is wachten,
/// oranje is klaarmaken, rood is nu weg en groen is onderweg.
struct NextTripCard: View {
    let trip: Trip
    let arrival: Date
    let now: Date

    @State private var planner = TripPlanner.shared

    var body: some View {
        let estimate = trip.leadingEstimate.flatMap { $0.arrival == arrival ? $0 : nil }
        let phase = estimate.map { TripPhase(estimate: $0, departedAt: trip.departedAt, now: now) } ?? .waiting
        NavigationLink(value: trip.chosenMode == nil ? Screen.comparison(trip.id) : Screen.countdown(trip.id)) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 12) {
                    if let estimate {
                        ModeIcon(mode: estimate.mode, size: 46, onDark: true)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: trip.title)
                            .font(.title3.weight(.bold))
                            .lineLimit(1)
                        Text("er zijn om \(TimeText.dayAndClock(arrival))")
                            .font(.subheadline.weight(.medium))
                            .opacity(0.85)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.bold))
                        .opacity(0.7)
                        .accessibilityHidden(true)
                }

                if let estimate {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(phaseLabel(estimate))
                            .font(.subheadline.weight(.semibold))
                            .opacity(0.9)
                        CountdownLabel(estimate: estimate, departedAt: trip.departedAt, now: now)
                            .font(.system(size: 60, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                            .minimumScaleFactor(0.5)
                            .lineLimit(1)
                    }
                    JourneyTimeline(estimate: estimate, now: now, departedAt: trip.departedAt, onDark: true)
                    WeatherChip(estimate: estimate, onDark: true)
                } else if planner.calculating.contains(trip.id) {
                    HStack(spacing: 10) {
                        ProgressView().tint(.white)
                        Text("Vertrektijd berekenen…")
                    }
                } else {
                    Text("Tik om de vertrektijden te bekijken")
                        .opacity(0.9)
                }
            }
            .heroCard(phase.gradient, shadow: phase.tint)
            .animation(.easeInOut(duration: 0.5), value: phase)
        }
        .buttonStyle(PressableCardStyle())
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
            HStack(spacing: 14) {
                if let estimate {
                    ModeIcon(mode: estimate.mode, size: 44)
                } else {
                    IconTile(symbol: "calendar", color: Color(.systemGray3), size: 44)
                }
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(verbatim: trip.title).font(.headline).foregroundStyle(.primary).lineLimit(1)
                        if trip.isRecurring {
                            Image(systemName: "repeat").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                .accessibilityLabel(Text("Herhaalt"))
                        }
                        if trip.source == .calendar {
                            Image(systemName: "calendar").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                .accessibilityLabel(Text("Uit je agenda"))
                        }
                    }
                    Text("er zijn om \(TimeText.dayAndClock(arrival))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if let estimate {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("deur uit").font(.caption).foregroundStyle(.secondary)
                        Text(verbatim: TimeText.clock(estimate.leave))
                            .font(.system(size: 24, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.primary)
                    }
                }
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .card(padding: 14)
        }
        .buttonStyle(PressableCardStyle())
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
