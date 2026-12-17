import StoreKit
import SwiftUI

/// Premium: uitleg van de voordelen, prijzen en aankoop herstellen.
struct PremiumView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var premium = PremiumStore.shared
    @State private var selectedID: String = AppConfig.Product.yearly

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 8) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 36, weight: .semibold))
                            .foregroundStyle(Color.accentColor)
                            .accessibilityHidden(true)
                        Text("Nu Weg Premium").font(.largeTitle.bold())
                        Text("Elke dag op tijd, zonder erbij na te denken.")
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        benefit("calendar.badge.clock", "Agenda-koppeling", "Afspraken met een adres krijgen vanzelf een vertrektijd.")
                        benefit("star.fill", "Onbeperkt bewaren", "Zoveel vaste bestemmingen en herhalende afspraken als je wilt.")
                        benefit("speedometer", "Lerend tempo", "De app leert van je eigen ritten hoe snel jij echt bent.")
                        benefit("location.north.line.fill", "Onbeperkt navigeren", "Geen daglimiet van 3 genavigeerde ritten.")
                        benefit("nosign", "Geen advertenties", "Een rustig scherm, overal in de app.")
                    }
                    .card()

                    if premium.isPremium {
                        Label("Premium is actief. Bedankt!", systemImage: "checkmark.seal.fill")
                            .font(.headline)
                            .foregroundStyle(.green)
                            .card()
                    } else if premium.products.isEmpty {
                        HStack(spacing: 10) {
                            if premium.isLoading {
                                ProgressView()
                                Text("Prijzen laden…").foregroundStyle(.secondary)
                            } else {
                                Text("Prijzen zijn nu niet beschikbaar. Probeer het later opnieuw.")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .card()
                    } else {
                        VStack(spacing: 10) {
                            ForEach(premium.products, id: \.id) { product in
                                productRow(product)
                            }
                        }
                    }

                    if let error = premium.lastError {
                        Text(verbatim: error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }

                    Text("Abonnementen verlengen automatisch tot je opzegt, minstens 24 uur voor het einde van de periode. Opzeggen kan in je App Store-instellingen.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    HStack(spacing: 16) {
                        if let url = AppConfig.termsURL { Link("Voorwaarden", destination: url) }
                        if let url = AppConfig.privacyURL { Link("Privacybeleid", destination: url) }
                    }
                    .font(.footnote)
                }
                .padding(20)
            }
            .background(Color(.systemGroupedBackground))
            .safeAreaInset(edge: .bottom) {
                if !premium.isPremium {
                    VStack(spacing: 8) {
                        Button {
                            guard let product = premium.products.first(where: { $0.id == selectedID }) ?? premium.products.first
                            else { return }
                            Task { await premium.purchase(product) }
                        } label: {
                            if premium.purchaseInProgress {
                                ProgressView().tint(.white)
                            } else {
                                Text("Ga verder")
                            }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(premium.products.isEmpty || premium.purchaseInProgress)

                        Button("Aankoop herstellen") {
                            Task { await premium.restore() }
                        }
                        .font(.subheadline)
                        .disabled(premium.purchaseInProgress)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(.bar)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Sluit") { dismiss() }
                }
            }
        }
        .task {
            premium.lastError = nil
            await premium.loadProducts()
        }
    }

    private func benefit(_ symbol: String, _ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(Color.accentColor)
                .frame(width: 30)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }

    private func productRow(_ product: Product) -> some View {
        let isSelected = selectedID == product.id
        return Button {
            selectedID = product.id
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(periodTitle(product)).font(.headline).foregroundStyle(.primary)
                    if product.id == AppConfig.Product.yearly {
                        Text("Voordeligst per maand").font(.caption).foregroundStyle(Color.accentColor)
                    } else if product.id == AppConfig.Product.lifetime {
                        Text("Eén keer betalen, altijd premium").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Text(verbatim: product.displayPrice)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)
                Image(systemName: isSelected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                    .accessibilityHidden(true)
            }
            .card(highlighted: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func periodTitle(_ product: Product) -> String {
        switch product.id {
        case AppConfig.Product.monthly: String(localized: "Per maand")
        case AppConfig.Product.yearly: String(localized: "Per jaar")
        default: String(localized: "Eenmalig")
        }
    }
}
