import SwiftUI
import WidgetKit

struct DepartureEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

/// Leest de laatst berekende vertrektijden die de app in de gedeelde opslag zet.
struct DepartureProvider: TimelineProvider {
    func placeholder(in context: Context) -> DepartureEntry {
        DepartureEntry(date: .now, snapshot: .preview)
    }

    func getSnapshot(in context: Context, completion: @escaping (DepartureEntry) -> Void) {
        let snapshot = context.isPreview ? WidgetSnapshot.preview : Self.current(at: .now)
        completion(DepartureEntry(date: .now, snapshot: snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DepartureEntry>) -> Void) {
        let now = Date()
        let snapshots = WidgetSnapshot.load().filter { $0.arrival > now }.sorted { $0.arrival < $1.arrival }
        // Na elke aankomsttijd schuift de widget door naar de volgende afspraak.
        var entries = [DepartureEntry(date: now, snapshot: Self.current(at: now))]
        for snapshot in snapshots {
            let moment = snapshot.arrival.addingTimeInterval(1)
            entries.append(DepartureEntry(date: moment, snapshot: Self.current(at: moment)))
        }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(3 * 3600))))
    }

    /// De afspraak met de vroegste vertrektijd die nog niet voorbij is.
    static func current(at date: Date) -> WidgetSnapshot? {
        WidgetSnapshot.load()
            .filter { $0.arrival > date && !$0.entries.isEmpty }
            .min { ($0.leading?.leave ?? $0.arrival) < ($1.leading?.leave ?? $1.arrival) }
    }
}

struct NextDepartureWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.nextDeparture, provider: DepartureProvider()) { entry in
            NextDepartureView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Eerstvolgende vertrek")
        .description("Hoe laat je de deur uit moet voor je volgende afspraak.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct NextDepartureView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DepartureEntry

    var body: some View {
        if let snapshot = entry.snapshot, let leading = snapshot.leading {
            Group {
                if family == .systemMedium {
                    medium(snapshot)
                } else {
                    small(snapshot, leading: leading)
                }
            }
            .widgetURL(URL(string: "nuweg://trip/\(snapshot.tripID.uuidString)"))
        } else {
            VStack(spacing: 6) {
                Image(systemName: "clock.badge.checkmark").font(.title2).foregroundStyle(.secondary)
                Text("Geen afspraak gepland")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Klein: eerstvolgende vertrektijd met vervoermiddel en een lopende aftelling.
    private func small(_ snapshot: WidgetSnapshot, leading: WidgetSnapshot.Entry) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: leading.mode.symbolName)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(leading.mode.color.gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                Text(verbatim: snapshot.title)
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Text("deur uit")
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(verbatim: TimeText.clock(leading.leave))
                .font(.system(size: 34, weight: .bold, design: .rounded))
                .monospacedDigit()
                .minimumScaleFactor(0.6)
            if leading.leave > entry.date {
                Text(leading.leave, style: .timer)
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(leading.mode.color)
            } else {
                Text("Nu weg")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.red)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Middel: de drie snelste vervoermiddelen naast elkaar.
    private func medium(_ snapshot: WidgetSnapshot) -> some View {
        let fastest = snapshot.entries.sorted { $0.travelMinutes < $1.travelMinutes }.prefix(3)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(verbatim: snapshot.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                Spacer()
                Text("er zijn om \(TimeText.clock(snapshot.arrival))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                ForEach(Array(fastest)) { item in
                    VStack(spacing: 3) {
                        Image(systemName: item.mode.symbolName)
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 28, height: 28)
                            .background(item.mode.color.gradient, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        Text(verbatim: TimeText.clock(item.leave))
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .minimumScaleFactor(0.6)
                            .lineLimit(1)
                        Text(verbatim: item.mode.localizedName)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(
                        item.modeRaw == snapshot.leading?.modeRaw ? item.mode.color.opacity(0.16) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

extension WidgetSnapshot {
    static var preview: WidgetSnapshot {
        let arrival = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: .now) ?? .now
        func entry(_ mode: TransportMode, minutes: Int) -> Entry {
            let leave = arrival.addingTimeInterval(-Double(minutes + 7) * 60)
            return Entry(modeRaw: mode.rawValue, leave: leave, getReady: leave.addingTimeInterval(-240), travelMinutes: minutes)
        }
        return WidgetSnapshot(
            tripID: UUID(),
            title: "Werk",
            destinationName: "Werk",
            arrival: arrival,
            chosenModeRaw: TransportMode.bicycle.rawValue,
            entries: [entry(.car, minutes: 12), entry(.eBike, minutes: 16), entry(.bicycle, minutes: 20)],
            updatedAt: .now
        )
    }
}
