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
                let longest = estimates.map(\.adjustedTravelMinutes).max() ?? 0

                if estimates.isEmpty, planner.calculating.contains(trip.id) {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Vertrektijden berekenen…").foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 60)
                    .card()
                }

                ForEach(Array(estimates.enumerated()), id: \.element.modeRaw) { index, estimate in
                    Button {
                        choose(estimate.mode)
                    } label: {
                        ComparisonCard(
                            estimate: estimate,
                            isLatest: index == 0 && estimates.count > 1,
                            isChosen: trip.chosenMode == estimate.mode,
                            longestMinutes: longest
                        )
                    }
                    .buttonStyle(PressableCardStyle())
                }

                if !mapData.isReady {
                    MapDataCard()
                }

                ForEach(missing, id: \.mode) { item in
                    HStack(spacing: 14) {
                        ModeIcon(mode: item.mode, size: 44).saturation(0).opacity(0.55)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: item.mode.localizedName).font(.headline)
                            Text(verbatim: item.error.message).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .card(padding: 14)
                }

                if estimates.isEmpty, missing.isEmpty, !planner.calculating.contains(trip.id) {
                    Text("Nog geen vertrektijden. Trek het scherm omlaag om opnieuw te rekenen.")
                        .foregroundStyle(.secondary)
                        .card()
                }

                Label("Vertrektijden zijn schattingen. Verkeer, weer en drukte kunnen anders uitpakken.", systemImage: "info.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 6)
                WeatherAttributionView()
            }
            .padding(.horizontal, Theme.padding)
            .padding(.bottom, 24)
        }
        .screenBackground()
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
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: trip.title)
                .font(.largeTitle.bold())
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            if let arrival {
                HStack(spacing: 8) {
                    Label(String(localized: "Er zijn om \(TimeText.dayAndClock(arrival))"), systemImage: "flag.checkered")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .foregroundStyle(.white)
                        .background(Theme.brandGradient, in: Capsule())
                    Text(verbatim: slackText)
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color(.secondarySystemGroupedBackground), in: Capsule())
                }
            }
            if let destination = trip.destination, !destination.address.isEmpty {
                Label(destination.address, systemImage: "mappin.and.ellipse")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.top, 4)
        .padding(.bottom, 8)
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
    /// De langste reistijd in de lijst; daarmee is de balk van elk vervoermiddel te vergelijken.
    var longestMinutes = 0

    private var share: Double {
        guard longestMinutes > 0 else { return 0 }
        return min(1, max(0.06, Double(estimate.adjustedTravelMinutes) / Double(longestMinutes)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                ModeIcon(mode: estimate.mode, size: 50)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(verbatim: estimate.mode.localizedName).font(.headline)
                        if estimate.mode.isBeta { BetaBadge() }
                    }
                    Text(verbatim: "\(TimeText.minutes(estimate.adjustedTravelMinutes)) · \(TimeText.distance(estimate.distanceMeters))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: -2) {
                    Text("deur uit").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    Text(verbatim: TimeText.clock(estimate.leave))
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                }
            }

            // Balk: hoe lang dit vervoermiddel onderweg is, vergeleken met het langzaamste.
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(.systemFill))
                    Capsule().fill(estimate.mode.color.gradient).frame(width: proxy.size.width * share)
                }
            }
            .frame(height: 6)
            .accessibilityHidden(true)

            HStack(spacing: 8) {
                Label(String(localized: "klaarmaken \(TimeText.clock(estimate.getReady))"), systemImage: "figure.stand")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                if isLatest {
                    Pill(text: "Laatst weg")
                }
                if isChosen {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(Color.accentColor)
                        .accessibilityLabel(Text("Gekozen"))
                }
            }

            WeatherChip(estimate: estimate)
        }
        .card(highlighted: isChosen || (isLatest && !isChosen))
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text("Kies dit vervoermiddel en start het aftellen"))
    }
}
