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
                VStack(alignment: .leading, spacing: 20) {
                    VStack(spacing: 10) {
                        Image(systemName: "crown.fill")
                            .font(.system(size: 34, weight: .semibold))
                            .foregroundStyle(Theme.signal)
                            .frame(width: 76, height: 76)
                            .background(Color.white.opacity(0.18), in: Circle())
                            .accessibilityHidden(true)
                        Text("Nu Weg Premium")
                            .font(.largeTitle.bold())
                            .multilineTextAlignment(.center)
                        Text("Elke dag op tijd, zonder erbij na te denken.")
                            .font(.subheadline.weight(.medium))
                            .multilineTextAlignment(.center)
                            .opacity(0.9)
                    }
                    .frame(maxWidth: .infinity)
                    .heroCard(Theme.brandGradient, shadow: .accentColor, padding: 26)

                    VStack(alignment: .leading, spacing: 18) {
                        benefit("calendar.badge.clock", Color(red: 0.92, green: 0.30, blue: 0.32), "Agenda-koppeling", "Afspraken met een adres krijgen vanzelf een vertrektijd.")
                        benefit("star.fill", Theme.signal, "Onbeperkt bewaren", "Zoveel vaste bestemmingen en herhalende afspraken als je wilt.")
                        benefit("speedometer", Color(red: 0.55, green: 0.36, blue: 0.94), "Lerend tempo", "De app leert van je eigen ritten hoe snel jij echt bent.")
                        benefit("location.north.line.fill", Color(red: 0.20, green: 0.47, blue: 1.0), "Onbeperkt navigeren", "Geen daglimiet van 3 genavigeerde ritten.")
                        benefit("nosign", Theme.success, "Geen advertenties", "Een rustig scherm, overal in de app.")
                    }
                    .card()

                    if premium.isPremium {
                        Label("Premium is actief. Bedankt!", systemImage: "checkmark.seal.fill")
                            .font(.headline)
                            .foregroundStyle(Theme.success)
                            .card()
                    } else if premium.products.isEmpty, DemoMode.isActive {
                        VStack(spacing: 12) {
                            PlanCard(title: "Per maand", note: nil, price: "€ 1,99", badge: nil, isSelected: false)
                            PlanCard(title: "Per jaar", note: "Voordeligst per maand", price: "€ 14,99", badge: "Populair", isSelected: true)
                            PlanCard(title: "Eenmalig", note: "Eén keer betalen, altijd premium", price: "€ 29,99", badge: nil, isSelected: false)
                        }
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
                        VStack(spacing: 12) {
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
                .padding(.horizontal, Theme.padding)
                .padding(.bottom, 20)
            }
            .screenBackground()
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
                        .disabled((premium.products.isEmpty && !DemoMode.isActive) || premium.purchaseInProgress)

                        Button("Aankoop herstellen") {
                            Task { await premium.restore() }
                        }
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: 30)
                        .disabled(premium.purchaseInProgress)
                    }
                    .padding(.horizontal, Theme.padding)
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

    private func benefit(_ symbol: String, _ color: Color, _ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 14) {
            IconTile(symbol: symbol, color: color, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func productRow(_ product: Product) -> some View {
        let isSelected = selectedID == product.id
        let note: LocalizedStringKey? = switch product.id {
        case AppConfig.Product.yearly: "Voordeligst per maand"
        case AppConfig.Product.lifetime: "Eén keer betalen, altijd premium"
        default: nil
        }
        return Button {
            selectedID = product.id
        } label: {
            PlanCard(
                title: LocalizedStringKey(periodTitle(product)),
                note: note,
                price: product.displayPrice,
                badge: product.id == AppConfig.Product.yearly ? "Populair" : nil,
                isSelected: isSelected
            )
        }
        .buttonStyle(PressableCardStyle())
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

/// Eén abonnementskeuze met prijs.
struct PlanCard: View {
    let title: LocalizedStringKey
    let note: LocalizedStringKey?
    let price: String
    let badge: LocalizedStringKey?
    let isSelected: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundStyle(isSelected ? Color.accentColor : Color(.tertiaryLabel))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(title).font(.headline).foregroundStyle(.primary)
                    if let badge { Pill(text: badge, filled: true) }
                }
                if let note {
                    Text(note).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 4)
            Text(verbatim: price)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)
        }
        .card(highlighted: isSelected, padding: 16)
    }
}
