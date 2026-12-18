import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

/// De aftelklok op het vergrendelscherm en in de Dynamic Island, met "Ik ben weg" en "Aangekomen".
/// Hier staan nooit advertenties.
struct DepartureLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DepartureActivityAttributes.self) { context in
            LockScreenView(attributes: context.attributes, state: context.state)
                .padding(16)
                .activityBackgroundTint(Color(.systemBackground).opacity(0.85))
                .activitySystemActionForegroundColor(.primary)
                .widgetURL(URL(string: "nuweg://trip/\(context.attributes.tripID.uuidString)"))
        } dynamicIsland: { context in
            let target = ActivityTarget(state: context.state)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: context.attributes.mode.symbolName)
                        .font(.title2)
                        .foregroundStyle(context.attributes.mode.color)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    CountdownText(target: target)
                        .font(.title2.weight(.bold))
                        .monospacedDigit()
                        .frame(maxWidth: 90, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(spacing: 0) {
                        Text(verbatim: context.attributes.title).font(.headline).lineLimit(1)
                        Text(target.label).font(.caption).foregroundStyle(.secondary)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    ActionButton(tripID: context.attributes.tripID, state: context.state)
                }
            } compactLeading: {
                Image(systemName: context.attributes.mode.symbolName)
                    .foregroundStyle(context.attributes.mode.color)
            } compactTrailing: {
                CountdownText(target: target)
                    .monospacedDigit()
                    .frame(maxWidth: 52)
            } minimal: {
                Image(systemName: context.attributes.mode.symbolName)
                    .foregroundStyle(context.attributes.mode.color)
            }
            .widgetURL(URL(string: "nuweg://trip/\(context.attributes.tripID.uuidString)"))
        }
    }
}

/// Het moment waar de klok naartoe telt: de deur uit, of na vertrek de aankomst.
///
/// Een Live Activity tekent alleen opnieuw als de app hem bijwerkt. Daarom telt de klok tot aan
/// vertrek steeds naar "deur uit" en staat "klaarmaken" er als vast tijdstip bij.
private struct ActivityTarget {
    let date: Date
    let label: LocalizedStringKey
    let isOverdue: Bool

    init(state: DepartureActivityAttributes.ContentState, now: Date = .now) {
        switch state.phase(at: now) {
        case .beforeGetReady, .gettingReady:
            date = state.leave
            label = "deur uit over"
            isOverdue = false
        case .leaveNow:
            date = state.leave
            label = "tijd om te gaan"
            isOverdue = true
        case .travelling:
            date = state.arrival
            label = "aankomst over"
            isOverdue = false
        }
    }
}

private struct CountdownText: View {
    let target: ActivityTarget

    var body: some View {
        if target.isOverdue {
            Text("Nu weg").foregroundStyle(.red)
        } else if target.date <= .now {
            Text(verbatim: "0:00")
        } else {
            Text(timerInterval: Date.now...target.date, countsDown: true)
                .multilineTextAlignment(.trailing)
        }
    }
}

private struct ActionButton: View {
    let tripID: UUID
    let state: DepartureActivityAttributes.ContentState

    var body: some View {
        if state.departedAt == nil {
            Button(intent: DepartedIntent(tripID: tripID)) {
                Label("Ik ben weg", systemImage: "figure.walk.departure")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
        } else {
            Button(intent: ArrivedIntent(tripID: tripID)) {
                Label("Aangekomen", systemImage: "flag.checkered")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.green)
        }
    }
}

private struct LockScreenView: View {
    let attributes: DepartureActivityAttributes
    let state: DepartureActivityAttributes.ContentState

    var body: some View {
        let target = ActivityTarget(state: state)
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: attributes.mode.symbolName)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(attributes.mode.color.gradient, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: attributes.title).font(.headline).lineLimit(1)
                    Text("klaarmaken \(TimeText.clock(state.getReady)) · deur uit \(TimeText.clock(state.leave))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 0) {
                    Text(target.label).font(.caption2).foregroundStyle(.secondary)
                    CountdownText(target: target)
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .frame(maxWidth: 120, alignment: .trailing)
                }
            }
            ActionButton(tripID: attributes.tripID, state: state)
        }
    }
}
