import AppTrackingTransparency
import Foundation
import GoogleMobileAds
import Observation
import SwiftUI
import UIKit
import UserMessagingPlatform

/// Advertenties (Google AdMob) met het UMP-toestemmingsscherm voor de AVG en daarna de trackingvraag van Apple.
/// Zonder toestemming toont Google niet-gepersonaliseerde advertenties.
///
/// Nooit advertenties op het aftelscherm, tijdens het navigeren, in meldingen of in de Live Activity.
@MainActor
@Observable
final class AdsManager: NSObject, FullScreenContentDelegate {
    static let shared = AdsManager()

    /// Advertenties mogen geladen worden (toestemmingsronde afgerond en SDK gestart).
    private(set) var isReady = false
    /// Er is een privacyformulier dat de gebruiker later opnieuw kan openen (Instellingen).
    private(set) var privacyOptionsAvailable = false

    @ObservationIgnored private var interstitial: InterstitialAd?
    @ObservationIgnored private var started = false

    /// Start de toestemmingsronde en daarna de advertentie-SDK. Doet niets voor premium-gebruikers.
    func startIfNeeded(isPremium: Bool) async {
        guard !isPremium, !started, AppConfig.bannerAdUnitID != nil else { return }
        started = true

        // 1. Toestemming volgens de AVG (Google UMP).
        let parameters = RequestParameters()
        do {
            try await ConsentInformation.shared.requestConsentInfoUpdate(with: parameters)
            if let root = Self.rootViewController {
                try await ConsentForm.loadAndPresentIfRequired(from: root)
            }
        } catch {
            // Zonder antwoord gaat het verder met wat eerder is vastgelegd.
        }
        privacyOptionsAvailable = ConsentInformation.shared.privacyOptionsRequirementStatus == .required
        guard ConsentInformation.shared.canRequestAds else {
            started = false
            return
        }

        // 2. De trackingvraag van Apple.
        if ATTrackingManager.trackingAuthorizationStatus == .notDetermined {
            _ = await ATTrackingManager.requestTrackingAuthorization()
        }

        // 3. Pas daarna de SDK starten.
        _ = await MobileAds.shared.start()
        isReady = true
        await loadInterstitial()
    }

    func presentPrivacyOptions() async {
        guard let root = Self.rootViewController else { return }
        try? await ConsentForm.presentPrivacyOptionsForm(from: root)
    }

    // MARK: Schermvullende advertentie

    private func loadInterstitial() async {
        guard isReady, interstitial == nil, let unitID = AppConfig.interstitialAdUnitID else { return }
        interstitial = try? await InterstitialAd.load(with: unitID, request: Request())
        interstitial?.fullScreenContentDelegate = self
    }

    /// Hoogstens één keer per dag, na het opslaan van een afspraak.
    func showInterstitialAfterSavingTrip(isPremium: Bool) {
        guard !isPremium, isReady else { return }
        let today = DailyNavigationCounter.dayKey(for: Date())
        guard Preferences.lastInterstitialDay != today, let interstitial, let root = Self.rootViewController else {
            Task { await loadInterstitial() }
            return
        }
        Preferences.lastInterstitialDay = today
        interstitial.present(from: root)
    }

    nonisolated func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        Task { @MainActor in
            self.interstitial = nil
        }
    }

    nonisolated func ad(_ ad: FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: Error) {
        Task { @MainActor in
            self.interstitial = nil
        }
    }

    static var rootViewController: UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        var controller = scene?.keyWindow?.rootViewController
        while let presented = controller?.presentedViewController {
            controller = presented
        }
        return controller
    }
}

/// Banner onderaan Home en het vergelijkingsscherm. Neemt geen ruimte in voor premium-gebruikers.
struct AdBanner: View {
    @State private var ads = AdsManager.shared
    @State private var premium = PremiumStore.shared

    var body: some View {
        if !premium.isPremium, ads.isReady, let unitID = AppConfig.bannerAdUnitID {
            BannerContainer(unitID: unitID)
                .frame(height: 50)
                .frame(maxWidth: .infinity)
                .background(.bar)
                .accessibilityLabel(Text("Advertentie"))
        }
    }
}

private struct BannerContainer: UIViewRepresentable {
    let unitID: String

    func makeUIView(context: Context) -> BannerView {
        let banner = BannerView(adSize: AdSizeBanner)
        banner.adUnitID = unitID
        banner.rootViewController = AdsManager.rootViewController
        banner.load(Request())
        return banner
    }

    func updateUIView(_ banner: BannerView, context: Context) {
        if banner.rootViewController == nil {
            banner.rootViewController = AdsManager.rootViewController
        }
    }
}
