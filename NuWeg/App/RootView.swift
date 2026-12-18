import SwiftData
import SwiftUI

struct RootView: View {
    @State private var router = AppRouter.shared
    @State private var onboarded = DemoMode.isActive ? !DemoMode.showsWelcome : Preferences.isOnboarded

    var body: some View {
        Group {
            if onboarded {
                NavigationStack(path: $router.path) {
                    HomeView()
                        .navigationDestination(for: Screen.self) { screen in
                            switch screen {
                            case let .comparison(id): TripLoader(tripID: id) { ComparisonView(trip: $0) }
                            case let .countdown(id): TripLoader(tripID: id) { CountdownView(trip: $0) }
                            case .settings: SettingsView()
                            }
                        }
                }
                .sheet(isPresented: $router.showNewTrip) {
                    NewTripView()
                }
                .sheet(isPresented: $router.showPremium) {
                    PremiumView()
                }
                .fullScreenCover(item: $router.navigation) { request in
                    NavigationScreen(request: request)
                }
            } else {
                WelcomeView {
                    Preferences.isOnboarded = true
                    withAnimation { onboarded = true }
                }
            }
        }
        .tint(Theme.accent)
        .fontDesign(.rounded)
    }
}

/// Zoekt de afspraak bij een id; toont niets als hij intussen verwijderd is.
struct TripLoader<Content: View>: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    let tripID: UUID
    @ViewBuilder var content: (Trip) -> Content

    var body: some View {
        if let trip = context.trip(id: tripID) {
            content(trip)
        } else {
            ContentUnavailableView("Afspraak niet gevonden", systemImage: "calendar.badge.exclamationmark")
                .onAppear { dismiss() }
        }
    }
}
