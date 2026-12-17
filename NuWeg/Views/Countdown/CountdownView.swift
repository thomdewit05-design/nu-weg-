import SwiftData
import SwiftUI

/// Aftellen: klok naar "klaarmaken" en "deur uit", met "Ik ben weg", "Aangekomen" en "Start navigatie".
/// Hier staan nooit advertenties: de gebruiker heeft haast.
struct CountdownView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Bindable var trip: Trip

    @State private var router = AppRouter.shared
    @State private var premium = PremiumStore.shared
    @State private var planner = TripPlanner.shared

    private var estimate: Estimate? { trip.leadingEstimate }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { timeline in
            ScrollView {
                VStack(spacing: 20) {
                    if let estimate {
                        clock(estimate, now: timeline.date)
                        timesCard(estimate)
                        actions(estimate, now: timeline.date)
                    } else {
                        ContentUnavailableView(
                            "Nog geen vertrektijd",
                            systemImage: "clock.badge.questionmark",
                            description: Text("Kies eerst een vervoermiddel in de vergelijking.")
                        )
                    }
                }
                .padding(20)
            }
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(trip.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Vergelijk") {
                    if router.path.last == .countdown(trip.id), router.path.dropLast().last == .comparison(trip.id) {
                        dismiss()
                    } else {
                        router.path = [.comparison(trip.id)]
                    }
                }
            }
        }
        .task {
            // De app is open: nu kan de aftelklok op het vergrendelscherm starten.
            await planner.recalculate(trip, in: context, isPremium: premium.isPremium, notifyShift: false)
            await planner.syncOutputs(in: context)
        }
    }

    private func clock(_ estimate: Estimate, now: Date) -> some View {
        VStack(spacing: 8) {
            ModeIcon(mode: estimate.mode, size: 56)
            Text(phaseTitle(estimate, now: now))
                .font(.title3.weight(.semibold))
                .foregroundStyle(.secondary)
            CountdownLabel(estimate: estimate, departedAt: trip.departedAt, now: now)
                .font(.system(size: 76, weight: .bold, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.4)
                .lineLimit(1)
                .foregroundStyle(trip.departedAt == nil && now >= estimate.leave ? Color.red : Color.primary)
                .contentTransition(.numericText())
            if trip.departedAt == nil, now < estimate.getReady {
                Text("daarna \(TimeText.minutes(max(0, Int(estimate.leave.timeIntervalSince(estimate.getReady) / 60)))) om klaar te maken")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }

    private func phaseTitle(_ estimate: Estimate, now: Date) -> String {
        if trip.departedAt != nil { return String(localized: "Onderweg, aankomst over") }
        if now >= estimate.leave { return String(localized: "Tijd om te gaan") }
        if now >= estimate.getReady { return String(localized: "Deur uit over") }
        return String(localized: "Klaarmaken over")
    }

    private func timesCard(_ estimate: Estimate) -> some View {
        VStack(spacing: 12) {
            timeRow("Klaarmaken", symbol: "figure.stand", date: estimate.getReady)
            Divider()
            timeRow("Deur uit", symbol: "door.left.hand.open", date: estimate.leave)
            Divider()
            timeRow("Er zijn", symbol: "flag.checkered", date: estimate.arrival)
            if let rule = estimate.weatherRule {
                Divider()
                Label(rule, systemImage: estimate.weatherSymbol)
                    .font(.subheadline)
                    .foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .card()
    }

    private func timeRow(_ title: LocalizedStringKey, symbol: String, date: Date) -> some View {
        HStack {
            Label(title, systemImage: symbol)
            Spacer()
            Text(verbatim: TimeText.clock(date))
                .font(.title3.weight(.semibold))
                .monospacedDigit()
        }
    }

    @ViewBuilder private func actions(_ estimate: Estimate, now: Date) -> some View {
        VStack(spacing: 12) {
            if trip.departedAt == nil {
                Button {
                    Task { await PaceLearner.markDeparted(trip, in: context) }
                } label: {
                    Label("Ik ben weg", systemImage: "figure.walk.departure")
                }
                .buttonStyle(PrimaryButtonStyle())
            } else {
                Button {
                    Task {
                        await PaceLearner.markArrived(trip, in: context)
                        router.path = []
                    }
                } label: {
                    Label("Aangekomen", systemImage: "flag.checkered")
                }
                .buttonStyle(PrimaryButtonStyle(color: .green))
            }

            Button {
                startNavigation(estimate)
            } label: {
                Label("Start navigatie", systemImage: "location.north.line.fill")
            }
            .buttonStyle(SecondaryButtonStyle())

            if !estimate.mode.hasOwnNavigation {
                Text("Voor auto en lopen opent de app Apple Kaarten of Google Maps.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else if estimate.mode.isBeta {
                Label {
                    Text("Snorfietsnavigatie is bèta. Let altijd op de borden.")
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
                .font(.footnote)
            }
        }
    }

    private func startNavigation(_ estimate: Estimate) {
        guard let destination = trip.destination else { return }
        let mode = estimate.mode
        if trip.departedAt == nil {
            Task { await PaceLearner.markDeparted(trip, in: context) }
        }
        guard mode.hasOwnNavigation else {
            ExternalMaps.open(destination: destination.point, name: destination.name, mode: mode)
            return
        }
        let profile = context.profile(for: mode)
        router.navigation = NavigationRequest(
            tripID: trip.id,
            mode: mode,
            destination: destination.point,
            destinationName: destination.name,
            speedKmh: mode.hasAdjustableSpeed ? profile?.speedKmh : nil,
            propulsion: profile?.propulsion
        )
    }
}
