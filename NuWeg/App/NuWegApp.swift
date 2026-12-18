import SwiftData
import SwiftUI
import UserNotifications

@main
struct NuWegApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase

    private let container = ModelStore.makeContainer(inMemory: DemoMode.isActive)

    init() {
        #if DEBUG
        DemoMode.prepare(container)
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .modelContainer(container)
                .task { await AppLifecycle.becameActive(container: container) }
                .onOpenURL { url in
                    // nuweg://trip/<id> vanuit de widget of de Live Activity.
                    guard url.scheme == "nuweg", url.host == "trip",
                          let id = UUID(uuidString: url.lastPathComponent)
                    else { return }
                    AppRouter.shared.openCountdown(tripID: id)
                }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await AppLifecycle.becameActive(container: container) }
            }
        }
        // Reistijd en weer verversen op de achtergrond.
        .backgroundTask(.appRefresh(AppConfig.refreshTaskID)) {
            await AppLifecycle.backgroundRefresh(container: container)
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        Self.styleNavigationBars()
        return true
    }

    /// Titels in de navigatiebalk in hetzelfde ronde lettertype als de rest van de app.
    private static func styleNavigationBars() {
        func rounded(_ style: UIFont.TextStyle, weight: UIFont.Weight) -> UIFont {
            let base = UIFont.preferredFont(forTextStyle: style)
            let bold = UIFont.systemFont(ofSize: base.pointSize, weight: weight)
            guard let descriptor = bold.fontDescriptor.withDesign(.rounded) else { return bold }
            return UIFont(descriptor: descriptor, size: base.pointSize)
        }
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: rounded(.largeTitle, weight: .heavy)]
        bar.titleTextAttributes = [.font: rounded(.headline, weight: .bold)]
    }

    /// Tik op een melding: open het aftelscherm; de app start daar de aftelklok.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let raw = response.notification.request.content.userInfo[NotificationScheduler.tripIDKey] as? String
        guard let raw, let id = UUID(uuidString: raw) else { return }
        await MainActor.run {
            AppRouter.shared.openCountdown(tripID: id)
        }
    }

    /// Meldingen ook tonen als de app open is, behalve tijdens het navigeren (geen pop-ups onder het rijden).
    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        let navigating = await MainActor.run { AppRouter.shared.navigation != nil }
        return navigating ? [] : [.banner, .sound, .list]
    }
}

/// Wat er gebeurt bij openen en op de achtergrond.
@MainActor
enum AppLifecycle {
    private static var didStart = false
    private static var isRunning = false

    static func becameActive(container: ModelContainer) async {
        guard !isRunning, !DemoMode.isActive else { return }
        isRunning = true
        defer { isRunning = false }
        let context = container.mainContext
        if !didStart {
            didStart = true
            ModelStore.ensureProfiles(in: context)
            NotificationScheduler.shared.registerCategories()
            PremiumStore.shared.start()
            observeTripActions(container: container)
        }
        guard Preferences.isOnboarded else { return }
        await handlePendingTripAction(in: context)
        await RemoteConfigService.shared.refreshIfNeeded()
        await PremiumStore.shared.refreshEntitlements()
        let isPremium = PremiumStore.shared.isPremium

        // Agenda-koppeling is premium; zonder premium verdwijnen de agenda-afspraken weer.
        if Preferences.calendarSyncEnabled {
            if isPremium {
                await CalendarService.shared.sync(in: context)
            } else {
                Preferences.calendarSyncEnabled = false
                CalendarService.shared.removeAll(in: context)
            }
        }
        await TripPlanner.shared.refreshAll(in: context, isPremium: isPremium)
        await AdsManager.shared.startIfNeeded(isPremium: isPremium)
    }

    static func backgroundRefresh(container: ModelContainer) async {
        let context = container.mainContext
        guard Preferences.isOnboarded, !DemoMode.isActive else { return }
        let isPremium = PremiumStore.shared.isPremium
        if Preferences.calendarSyncEnabled, isPremium {
            await CalendarService.shared.sync(in: context)
        }
        await TripPlanner.shared.refreshAll(in: context, isPremium: isPremium, force: true)
    }

    /// "Ik ben weg" en "Aangekomen" vanaf het vergrendelscherm.
    private static func observeTripActions(container: ModelContainer) {
        NotificationCenter.default.addObserver(
            forName: TripActionRelay.notification, object: nil, queue: .main
        ) { _ in
            Task { @MainActor in
                await handlePendingTripAction(in: container.mainContext)
            }
        }
    }

    private static func handlePendingTripAction(in context: ModelContext) async {
        guard let (action, id) = TripActionRelay.takePending(), let trip = context.trip(id: id) else { return }
        switch action {
        case .departed: await PaceLearner.markDeparted(trip, in: context)
        case .arrived: await PaceLearner.markArrived(trip, in: context)
        }
    }
}
