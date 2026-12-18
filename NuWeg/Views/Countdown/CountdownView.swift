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
                .padding(.horizontal, Theme.padding)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
        }
        .screenBackground()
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
        let phase = TripPhase(estimate: estimate, departedAt: trip.departedAt, now: now)
        return VStack(spacing: 18) {
            ZStack {
                ProgressRing(progress: phase.progress(estimate: estimate, departedAt: trip.departedAt, now: now))
                VStack(spacing: 4) {
                    ModeIcon(mode: estimate.mode, size: 40, onDark: true)
                    Text(phaseTitle(estimate, now: now))
                        .font(.subheadline.weight(.semibold))
                        .opacity(0.9)
                    CountdownLabel(estimate: estimate, departedAt: trip.departedAt, now: now)
                        .font(.system(size: 58, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .minimumScaleFactor(0.4)
                        .lineLimit(1)
                        .contentTransition(.numericText())
                }
                .padding(.horizontal, 30)
            }
            .frame(width: 250, height: 250)
            .padding(.top, 6)

            if trip.departedAt == nil, now < estimate.getReady {
                Text("daarna \(TimeText.minutes(max(0, Int(estimate.leave.timeIntervalSince(estimate.getReady) / 60)))) om klaar te maken")
                    .font(.subheadline.weight(.medium))
                    .opacity(0.9)
            }
            WeatherChip(estimate: estimate, onDark: true)
        }
        .frame(maxWidth: .infinity)
        .heroCard(phase.gradient, shadow: phase.tint, padding: 22)
        .animation(.easeInOut(duration: 0.5), value: phase)
        .accessibilityElement(children: .combine)
    }

    private func phaseTitle(_ estimate: Estimate, now: Date) -> String {
        if trip.departedAt != nil { return String(localized: "Onderweg, aankomst over") }
        if now >= estimate.leave { return String(localized: "Tijd om te gaan") }
        if now >= estimate.getReady { return String(localized: "Deur uit over") }
        return String(localized: "Klaarmaken over")
    }

    private func timesCard(_ estimate: Estimate) -> some View {
        VStack(spacing: 0) {
            timeRow("Klaarmaken", symbol: "figure.stand", color: TripPhase.getReady.tint, date: estimate.getReady)
            Divider().padding(.leading, 50)
            timeRow("Deur uit", symbol: "door.left.hand.open", color: TripPhase.go.tint, date: estimate.leave)
            Divider().padding(.leading, 50)
            timeRow("Er zijn", symbol: "flag.checkered", color: TripPhase.enRoute.tint, date: estimate.arrival)
        }
        .card(padding: 6)
    }

    private func timeRow(_ title: LocalizedStringKey, symbol: String, color: Color, date: Date) -> some View {
        HStack(spacing: 12) {
            IconTile(symbol: symbol, color: color, size: 34)
            Text(title).font(.body.weight(.medium))
            Spacer()
            Text(verbatim: TimeText.clock(date))
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .monospacedDigit()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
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
                .buttonStyle(PrimaryButtonStyle(color: TripPhase.enRoute.tint))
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
                    .multilineTextAlignment(.center)
            } else if estimate.mode.isBeta {
                Label {
                    Text("Snorfietsnavigatie is bèta. Let altijd op de borden.")
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning)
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
