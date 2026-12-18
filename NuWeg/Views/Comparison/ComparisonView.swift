import SwiftData
import SwiftUI

/// Vergelijking: één kaart per vervoermiddel met vertrektijd, reistijd en een weerregel.
/// Het vervoermiddel waarmee je het laatst weg kunt is gemarkeerd. Tikken kiest en start het aftellen.
struct ComparisonView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Bindable var trip: Trip

    @State private var router = AppRouter.shared
    @State private var premium = PremiumStore.shared
    @State private var planner = TripPlanner.shared
    @State private var confirmDelete = false

    private var arrival: Date? { trip.nextArrival() }

    /// Bruikbare schattingen: de laatste vertrektijd eerst.
    private var estimates: [Estimate] {
        trip.estimates
            .filter { !$0.failed && $0.arrival == arrival }
            .sorted { $0.leave > $1.leave }
    }

    private var missing: [(mode: TransportMode, error: TravelTimeError)] {
        let problems = planner.problems[trip.id] ?? [:]
        let shown = Set(estimates.map(\.mode))
        return TransportMode.displayOrder.compactMap { mode in
            guard !shown.contains(mode), let error = problems[mode] else { return nil }
            return (mode, error)
        }
    }

    @State private var mapData = MapDataStore.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header

                if estimates.isEmpty, planner.calculating.contains(trip.id) {
                    HStack(spacing: 10) {
                        ProgressView()
                        Text("Vertrektijden berekenen…").foregroundStyle(.secondary)
                    }
                    .card()
                }

                ForEach(Array(estimates.enumerated()), id: \.element.modeRaw) { index, estimate in
                    Button {
                        choose(estimate.mode)
                    } label: {
                        ComparisonCard(
                            estimate: estimate,
                            isLatest: index == 0 && estimates.count > 1,
                            isChosen: trip.chosenMode == estimate.mode
                        )
                    }
                    .buttonStyle(.plain)
                }

                if !mapData.isReady {
                    MapDataCard()
                }

                ForEach(missing, id: \.mode) { item in
                    HStack(spacing: 14) {
                        ModeIcon(mode: item.mode, size: 36).opacity(0.5)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: item.mode.localizedName).font(.headline)
                            Text(verbatim: item.error.message).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .card()
                }

                if estimates.isEmpty, missing.isEmpty, !planner.calculating.contains(trip.id) {
                    Text("Nog geen vertrektijden. Trek het scherm omlaag om opnieuw te rekenen.")
                        .foregroundStyle(.secondary)
                        .card()
                }

                Text("Vertrektijden zijn schattingen. Verkeer, weer en drukte kunnen anders uitpakken.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                WeatherAttributionView()
            }
            .padding(20)
        }
        .background(Color(.systemGroupedBackground))
        .safeAreaInset(edge: .bottom, spacing: 0) {
            AdBanner()
        }
        .navigationTitle("Vergelijking")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Opnieuw berekenen", systemImage: "arrow.clockwise") {
                        Task { await recalculate(force: true) }
                    }
                    Button("Verwijder afspraak", systemImage: "trash", role: .destructive) {
                        confirmDelete = true
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel(Text("Meer"))
            }
        }
        .confirmationDialog("Afspraak verwijderen?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Verwijder", role: .destructive) { delete() }
        }
        .refreshable { await recalculate(force: true) }
        .onChange(of: mapData.isReady) { _, ready in
            if ready { Task { await recalculate(force: true) } }
        }
        .task { await recalculate(force: false) }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: trip.title).font(.title2.bold())
            if let arrival {
                Text("Er zijn om \(TimeText.dayAndClock(arrival)) · \(slackText)")
                    .foregroundStyle(.secondary)
            }
            if let destination = trip.destination, !destination.address.isEmpty {
                Label(destination.address, systemImage: "mappin.and.ellipse")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.bottom, 4)
    }

    private var slackText: String {
        trip.slackMinutes == 0
            ? String(localized: "precies op tijd")
            : String(localized: "\(String(trip.slackMinutes)) min te vroeg")
    }

    private func recalculate(force: Bool) async {
        // Bij openen alleen rekenen als de schattingen ontbreken of ouder zijn dan 10 minuten.
        let newest = estimates.map(\.calculatedAt).max() ?? .distantPast
        guard force || Date().timeIntervalSince(newest) > EstimateCacheKey.lifetime else { return }
        await planner.recalculate(trip, in: context, isPremium: premium.isPremium, notifyShift: false)
        await planner.syncOutputs(in: context)
    }

    private func choose(_ mode: TransportMode) {
        trip.chosenMode = mode
        try? context.save()
        Task { await planner.syncOutputs(in: context) }
        router.path.append(.countdown(trip.id))
    }

    private func delete() {
        LiveActivityManager.shared.end(tripID: trip.id)
        planner.clearProblems(for: trip.id)
        context.delete(trip)
        try? context.save()
        Task { await planner.syncOutputs(in: context) }
        dismiss()
    }
}

struct ComparisonCard: View {
    let estimate: Estimate
    let isLatest: Bool
    let isChosen: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                ModeIcon(mode: estimate.mode)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(verbatim: estimate.mode.localizedName).font(.headline)
                        if estimate.mode.isBeta { BetaBadge() }
                    }
                    Text(verbatim: "\(TimeText.minutes(estimate.adjustedTravelMinutes)) · \(TimeText.distance(estimate.distanceMeters))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text("deur uit").font(.caption).foregroundStyle(.secondary)
                    Text(verbatim: TimeText.clock(estimate.leave))
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .monospacedDigit()
                }
            }

            HStack(spacing: 12) {
                Label(String(localized: "klaarmaken \(TimeText.clock(estimate.getReady))"), systemImage: "figure.stand")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                if isLatest {
                    Text("Laatst weg")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.accentColor.opacity(0.16), in: Capsule())
                        .foregroundStyle(Color.accentColor)
                }
                if isChosen {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.accentColor)
                        .accessibilityLabel(Text("Gekozen"))
                }
            }

            if let rule = estimate.weatherRule {
                Label(rule, systemImage: estimate.weatherSymbol)
                    .font(.subheadline)
                    .foregroundStyle(.orange)
            }
        }
        .card(highlighted: isLatest || isChosen)
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("Kies dit vervoermiddel en start het aftellen"))
    }
}
