import SwiftUI

/// Toont of de kaartgegevens van Nederland op het toestel staan, en laat ze downloaden.
/// Zonder deze gegevens kan de app geen routes uitrekenen voor fiets, scooter en brommobiel.
struct MapDataCard: View {
    /// In een lijst (Instellingen) zonder eigen kaartrand.
    var plain = false
    @State private var store = MapDataStore.shared
    @State private var confirmDelete = false

    var body: some View {
        Group {
            if plain {
                content
            } else {
                content.card()
            }
        }
        .task { await store.refreshAvailable() }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch store.state {
            case .missing, .failed:
                HStack(spacing: 12) {
                    IconTile(symbol: "map.fill", color: .accentColor, size: plain ? 32 : 40)
                    Text("Kaartgegevens nodig").font(.headline)
                }
                Text("Voor fiets, scooter en brommobiel rekent de app de route uit op je toestel. Download daarvoor één keer de kaartgegevens van Nederland. Daarna werkt het ook zonder internet.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if store.state == .failed {
                    Text("Downloaden is niet gelukt. Controleer je verbinding en probeer het opnieuw.")
                        .font(.subheadline)
                        .foregroundStyle(.red)
                }
                Button {
                    store.startDownload()
                } label: {
                    if let size = store.downloadMegabytes {
                        Text("Download (\(String(size)) MB)")
                    } else {
                        Text("Download")
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                Text("Gebruik bij voorkeur wifi.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

            case let .downloading(progress):
                HStack(spacing: 12) {
                    IconTile(symbol: "arrow.down", color: .accentColor, size: plain ? 32 : 40)
                    Text("Kaartgegevens downloaden…").font(.headline)
                }
                ProgressView(value: progress)
                    .tint(.accentColor)
                HStack {
                    Text(verbatim: "\(Int(progress * 100))%")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Annuleer") { store.cancelDownload() }
                        .font(.subheadline)
                }
                Text("Je kunt de app intussen gewoon gebruiken.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

            case .ready:
                HStack(spacing: 12) {
                    IconTile(symbol: "checkmark", color: TripPhase.enRoute.tint, size: plain ? 32 : 40)
                    Text("Kaartgegevens staan op je toestel").font(plain ? .body : .headline)
                }
                if let version = store.installed?.version {
                    Text("Versie \(version)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if store.updateAvailable {
                    Button("Nieuwe kaartgegevens downloaden") { store.startDownload() }
                }
                if plain {
                    Button("Verwijder kaartgegevens", role: .destructive) { confirmDelete = true }
                }
            }
        }
        .confirmationDialog("Kaartgegevens verwijderen?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Verwijder", role: .destructive) { store.deleteData() }
        } message: {
            Text("Routes voor fiets, scooter en brommobiel werken dan niet meer tot je ze opnieuw downloadt.")
        }
    }
}
