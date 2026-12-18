import AVFoundation
import Combine
import CoreLocation
import FerrostarCore
import FerrostarCoreFFI
import FerrostarMapLibreUI
import Foundation
import MapLibre
import MapLibreSwiftUI
import Network
import Observation
import UIKit

/// Wat er nodig is om een navigatie te starten.
struct NavigationRequest: Identifiable, Equatable {
    let id = UUID()
    var tripID: UUID?
    var mode: TransportMode
    var destination: GeoPoint
    var destinationName: String
    var speedKmh: Double?
    var propulsion: Propulsion?
}

enum NavigationFailure: Equatable {
    case locationDenied
    case locationUnavailable
    case notConfigured
    case creditExhausted
    case dailyLimit(Int)
    case disabledRemotely
    case noRoute
    case offline
    case other
}

/// Eigen navigatie voor fiets, e-bike, speed-pedelec, snorfiets, bromfiets en brommobiel.
/// Begeleiding door Ferrostar, routes van Valhalla via het tussenstation, kaart van MapLibre.
@MainActor
@Observable
final class NavigationEngine {
    enum Phase: Equatable {
        case preparing
        case overview
        case navigating
        case arrived
        case failed(NavigationFailure)
    }

    let request: NavigationRequest
    private(set) var phase: Phase = .preparing
    private(set) var navigationState: NavigationState?
    private(set) var previewRoute: Route?
    private(set) var routeSummary: ValhallaAPI.RouteSummary?
    private(set) var surfaces: RouteSurfaceSummary?
    /// De routelijn voor het overzicht vooraf.
    private(set) var previewPoints: [GeoPoint] = []
    private(set) var isOffline = false
    private(set) var avoidedConfirmation = false
    var camera: MapViewCamera = .default()

    /// Gemeten rijtijd tot de bestemming, voor het lerende tempo.
    private(set) var measuredTravelSeconds: Double?

    @ObservationIgnored private var core: FerrostarCore?
    @ObservationIgnored private var routeProvider: NuWegRouteProvider?
    @ObservationIgnored private var rerouteDelegate: RerouteDelegate?
    @ObservationIgnored private var cancellables = Set<AnyCancellable>()
    @ObservationIgnored private var pathMonitor: NWPathMonitor?
    @ObservationIgnored private var startedAt: Date?
    @ObservationIgnored private var totalRouteMeters: Double = 0
    /// Hoogte van het paneel onderaan het overzicht; de route past in het vrije deel erboven.
    @ObservationIgnored private var overviewPanelHeight: CGFloat = 320

    init(request: NavigationRequest) {
        self.request = request
    }

    var navigationCamera: MapViewCamera {
        switch request.mode {
        case .bicycle, .eBike, .mofa: .bicycleNavigation()
        default: .automotiveNavigation()
        }
    }

    // MARK: Voorbereiden

    /// Controleert de limieten, bepaalt de huidige plek en haalt de route op.
    func prepare(isPremium: Bool) async {
        phase = .preparing
        #if DEBUG
        if DemoMode.isActive {
            loadDemoRoute()
            return
        }
        #endif
        guard MapDataFiles.isInstalled else {
            phase = .failed(.notConfigured)
            return
        }
        await RemoteConfigService.shared.refreshIfNeeded()
        switch RemoteConfigService.shared.allowance(isPremium: isPremium) {
        case .disabledRemotely:
            phase = .failed(.disabledRemotely)
            return
        case let .dailyLimitReached(limit):
            phase = .failed(.dailyLimit(limit))
            return
        case .allowed:
            break
        }

        guard let location = await LocationService.shared.currentLocation() else {
            phase = .failed(LocationService.shared.isDenied ? .locationDenied : .locationUnavailable)
            return
        }

        let config = RemoteConfigService.shared.config
        guard let profile = VehicleRules.routingProfile(
            for: request.mode, speedKmh: request.speedKmh, microcarOverride: config.microcarProfile
        ) else {
            phase = .failed(.other)
            return
        }

        let provider = NuWegRouteProvider(
            mode: request.mode,
            profile: profile,
            speedKmh: request.speedKmh,
            destination: request.destination
        ) { [weak self] summary in
            Task { @MainActor in
                self?.routeLoaded(summary, costing: profile.costing)
            }
        }
        routeProvider = provider

        let delegate = RerouteDelegate(maxReroutes: config.maxReroutesPerTrip)
        rerouteDelegate = delegate

        // Locatie loopt door met het scherm uit, maar alleen tijdens een actieve navigatie.
        let locationProvider = CoreLocationProvider(
            activityType: request.mode == .microcar ? .automotiveNavigation : .otherNavigation,
            allowBackgroundLocationUpdates: true
        )
        let core = FerrostarCore(
            customRouteProvider: provider,
            locationProvider: locationProvider,
            navigationControllerConfig: Self.controllerConfig,
            spokenInstructionObserver: SpokenInstructionObserver(
                synthesizer: LocalizedSpeechSynthesizer(language: AppConfig.routingLanguage),
                isMuted: false
            )
        )
        core.delegate = delegate
        self.core = core

        core.$state.receive(on: DispatchQueue.main).sink { [weak self] state in
            self?.stateChanged(state)
        }.store(in: &cancellables)

        do {
            let routes = try await core.getRoutes(
                initialLocation: UserLocation(clLocation: location),
                waypoints: [Waypoint(coordinate: GeographicCoordinate(cl: request.destination.coordinate), kind: .break)]
            )
            guard let route = routes.first else {
                phase = .failed(.noRoute)
                return
            }
            previewRoute = route
            previewPoints = route.geometry.map { GeoPoint(latitude: $0.lat, longitude: $0.lng) }
            totalRouteMeters = route.distance
            showWholeRoute()
            phase = .overview
        } catch let error as RouteServiceError {
            switch error {
            case .notConfigured: phase = .failed(.notConfigured)
            case .creditExhausted: phase = .failed(.creditExhausted)
            case .noRoute: phase = .failed(.noRoute)
            case .offline: phase = .failed(.offline)
            case .server: phase = .failed(.other)
            }
        } catch {
            phase = .failed(.other)
        }
    }

    private static var controllerConfig: SwiftNavigationControllerConfig {
        SwiftNavigationControllerConfig(
            waypointAdvance: .waypointWithinRange(100.0),
            stepAdvanceCondition: stepAdvanceDistanceEntryAndExit(
                distanceToEndOfStep: 30,
                distanceAfterEndOfStep: 5,
                minimumHorizontalAccuracy: 32
            ),
            arrivalStepAdvanceCondition: stepAdvanceDistanceToEndOfStep(
                distance: 20,
                minimumHorizontalAccuracy: 32
            ),
            // Herberekenen zodra je 40 meter naast de route zit.
            routeDeviationTracking: .staticThreshold(minimumHorizontalAccuracy: 25, maxAcceptableDeviation: 40),
            snappedLocationCourseFiltering: .snapToRoute
        )
    }

    // MARK: Kaartbeeld

    /// De routelijn die nu geldt: tijdens het rijden die van de navigatie (ook na herberekenen).
    var routePoints: [GeoPoint] {
        if phase == .navigating, let geometry = navigationState?.routeGeometry, !geometry.isEmpty {
            return geometry.map { GeoPoint(latitude: $0.lat, longitude: $0.lng) }
        }
        return previewPoints
    }

    /// Hoeveel meter van de route er al op zit.
    var travelledMeters: Double {
        guard phase == .navigating, let progress else { return 0 }
        return max(0, totalRouteMeters - progress.distanceRemaining)
    }

    /// Volgt de kaart je positie? Na zelf schuiven niet meer.
    var isFollowing: Bool {
        switch camera.state {
        case .trackingUserLocation, .trackingUserLocationWithHeading, .trackingUserLocationWithCourse: true
        default: false
        }
    }

    /// Terug naar meerijden met je positie.
    func recenter() {
        guard phase == .navigating else { return }
        camera = navigationCamera
    }

    /// Zet de hele route in beeld, in het vrije deel tussen de knoppen boven en het paneel onder.
    func showWholeRoute() {
        let points = routePoints
        let latitudes = points.map(\.latitude)
        let longitudes = points.map(\.longitude)
        guard let south = latitudes.min(), let north = latitudes.max(),
              let west = longitudes.min(), let east = longitudes.max()
        else { return }
        camera = .boundingBox(
            MLNCoordinateBounds(
                sw: CLLocationCoordinate2D(latitude: south, longitude: west),
                ne: CLLocationCoordinate2D(latitude: north, longitude: east)
            ),
            edgePadding: UIEdgeInsets(top: 150, left: 56, bottom: overviewPanelHeight + 90, right: 56)
        )
    }

    /// Het paneel onderaan is van hoogte veranderd (bijvoorbeeld omdat de padsoorten binnen zijn).
    func overviewPanelResized(to height: CGFloat) {
        guard abs(height - overviewPanelHeight) > 4 else { return }
        overviewPanelHeight = height
        if phase == .overview { showWholeRoute() }
    }

    #if DEBUG
    /// Voorbeeldroute voor schermafbeeldingen; rekent niets uit en start geen navigatie.
    private func loadDemoRoute() {
        let points = [
            (52.0907, 5.1214), (52.0928, 5.1262), (52.0946, 5.1330), (52.0972, 5.1412), (52.0996, 5.1482),
            (52.1042, 5.1640), (52.1090, 5.1782), (52.1118, 5.2100), (52.1150, 5.2480), (52.1190, 5.2850),
            (52.1262, 5.3160), (52.1345, 5.3450), (52.1420, 5.3662), (52.1475, 5.3725), (52.1538, 5.3731),
        ].map { GeoPoint(latitude: $0.0, longitude: $0.1) }
        previewPoints = points
        let total = zip(points, points.dropFirst()).reduce(0) { $0 + Geo.distanceMeters(from: $1.0, to: $1.1) }
        totalRouteMeters = total
        routeSummary = ValhallaAPI.RouteSummary(durationSeconds: total / 1000 / 38 * 3600, distanceMeters: total, geometry: "")
        let parts: [(Double, PathSurface, Int?)] = [
            (0.08, .carriageway, 30), (0.22, .sharedMopedPath, 40), (0.14, .carriageway, 45),
            (0.34, .sharedMopedPath, 40), (0.07, .cyclePath, 30), (0.15, .carriageway, 30),
        ]
        var start = 0.0
        surfaces = RouteSurfaceSummary(segments: parts.map { part in
            defer { start += part.0 * total }
            return RouteSegment(startMeters: start, endMeters: start + part.0 * total, surface: part.1, speedLimitKmh: part.2)
        })
        showWholeRoute()
        phase = .overview
    }
    #endif

    /// Een route (eerste of herberekend) is binnen: overzicht van de padsoorten ophalen.
    private func routeLoaded(_ summary: ValhallaAPI.RouteSummary, costing: String) {
        routeSummary = summary
        surfaces = nil
        totalRouteMeters = summary.distanceMeters
        let mode = request.mode
        Task {
            // Lukt dit niet, dan rijdt de navigatie gewoon door zonder overzicht en limiet.
            let result = try? await RouteService.shared.surfaceSummary(
                mode: mode, geometry: summary.geometry, costing: costing
            )
            if self.routeSummary == summary {
                self.surfaces = result
            }
        }
    }

    // MARK: Rijden

    func start() {
        guard let core, let route = previewRoute, phase == .overview else { return }
        do {
            try core.startNavigation(route: route)
        } catch {
            phase = .failed(.other)
            return
        }
        RemoteConfigService.shared.registerNavigation()
        startedAt = Date()
        camera = navigationCamera
        phase = .navigating
        // Het scherm blijft aan.
        UIApplication.shared.isIdleTimerDisabled = true
        startMonitoringNetwork()
        prefetchTilesIfAllowed(for: route)
    }

    func stop() {
        core?.stopNavigation()
        cleanUp()
    }

    private func cleanUp() {
        UIApplication.shared.isIdleTimerDisabled = false
        pathMonitor?.cancel()
        pathMonitor = nil
        cancellables.removeAll()
    }

    private func stateChanged(_ state: NavigationState?) {
        navigationState = state
        guard phase == .navigating, let state else { return }
        if case .complete = state.tripState {
            // Automatisch afsluiten bij aankomst.
            if let startedAt {
                measuredTravelSeconds = Date().timeIntervalSince(startedAt)
            }
            phase = .arrived
            core?.stopNavigation()
            cleanUp()
        }
    }

    private func startMonitoringNetwork() {
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let offline = path.status != .satisfied
            Task { @MainActor in
                self?.isOffline = offline
                // Zonder verbinding wacht herberekenen tot er weer bereik is.
                self?.rerouteDelegate?.setOffline(offline)
            }
        }
        monitor.start(queue: DispatchQueue(label: "nuweg.network"))
        pathMonitor = monitor
    }

    // MARK: Wat het scherm toont

    var isRecalculating: Bool { navigationState?.isCalculatingNewRoute ?? false }

    var progress: TripProgress? { navigationState?.currentProgress }

    var instruction: VisualInstruction? { navigationState?.currentVisualInstruction }

    var isOffRoute: Bool {
        if case .some(.deviation) = navigationState?.currentDeviation { return true }
        return false
    }

    /// Het stuk route waar je nu rijdt, voor de padsoort en de maximumsnelheid.
    var currentSegment: RouteSegment? {
        guard let surfaces, let progress, !isOffRoute else { return nil }
        return surfaces.segment(atMeters: max(0, totalRouteMeters - progress.distanceRemaining))
    }

    /// Maximumsnelheid voor dit voertuig op dit stuk. Zonder kaartgegevens: de vaste limiet van het voertuig.
    var speedLimitKmh: Int? {
        if let limit = currentSegment?.speedLimitKmh { return limit }
        switch request.mode {
        case .moped, .speedPedelec: return VehicleRules.mopedCarriagewayKmh
        case .mofa: return VehicleRules.mofaKmh
        case .microcar: return VehicleRules.microcarKmh
        default: return nil
        }
    }

    /// "Hier mag ik niet rijden": bewaart de plek; volgende routes vermijden hem.
    func reportNotAllowedHere() {
        guard let location = navigationState?.preferredUserLocation else { return }
        AvoidedPlacesStore.add(
            GeoPoint(latitude: location.coordinates.lat, longitude: location.coordinates.lng), mode: request.mode
        )
        avoidedConfirmation = true
        Task {
            try? await Task.sleep(for: .seconds(4))
            self.avoidedConfirmation = false
        }
    }

    // MARK: Kaarttegels vooraf laden

    private static let offlinePackTag = Data("nuweg.route".utf8)

    /// Laadt de kaart langs de route vooraf, alleen als het instellingenbestand dat toestaat
    /// (de voorwaarden van de kaartdienst moeten het toelaten).
    private func prefetchTilesIfAllowed(for route: Route) {
        guard RemoteConfigService.shared.config.prefetchTiles,
              let styleURL = AppConfig.mapStyleURL(dark: false)
        else { return }
        let latitudes = route.geometry.map(\.lat)
        let longitudes = route.geometry.map(\.lng)
        guard let south = latitudes.min(), let north = latitudes.max(),
              let west = longitudes.min(), let east = longitudes.max(),
              // Lange ritten niet: dat worden te veel tegels.
              route.distance < 40_000
        else { return }
        let storage = MLNOfflineStorage.shared
        for pack in storage.packs ?? [] where pack.context == Self.offlinePackTag {
            storage.removePack(pack, withCompletionHandler: nil)
        }
        let region = MLNTilePyramidOfflineRegion(
            styleURL: styleURL,
            bounds: MLNCoordinateBounds(
                sw: CLLocationCoordinate2D(latitude: south - 0.003, longitude: west - 0.005),
                ne: CLLocationCoordinate2D(latitude: north + 0.003, longitude: east + 0.005)
            ),
            fromZoomLevel: 11,
            toZoomLevel: 15
        )
        storage.addPack(for: region, withContext: Self.offlinePackTag) { pack, _ in
            pack?.resume()
        }
    }
}

/// Haalt routes op via `RouteService`, in het formaat dat Ferrostar begrijpt.
/// De eerste route mag uit de 10-minutencache van het vergelijkingsscherm komen.
final class NuWegRouteProvider: CustomRouteProvider {
    private let mode: TransportMode
    private let profile: RoutingProfile
    private let speedKmh: Double?
    private let destination: GeoPoint
    private let onRoute: (ValhallaAPI.RouteSummary) -> Void

    init(
        mode: TransportMode,
        profile: RoutingProfile,
        speedKmh: Double?,
        destination: GeoPoint,
        onRoute: @escaping (ValhallaAPI.RouteSummary) -> Void
    ) {
        self.mode = mode
        self.profile = profile
        self.speedKmh = speedKmh
        self.destination = destination
        self.onRoute = onRoute
    }

    func getRoutes(userLocation: UserLocation, waypoints: [Waypoint]) async throws -> [Route] {
        let origin = GeoPoint(latitude: userLocation.coordinates.lat, longitude: userLocation.coordinates.lng)
        let target = waypoints.last.map { GeoPoint(latitude: $0.coordinate.lat, longitude: $0.coordinate.lng) } ?? destination
        let cached = try await RouteService.shared.route(
            mode: mode,
            from: origin,
            to: target,
            profile: profile,
            speedKmh: speedKmh,
            avoid: AvoidedPlacesStore.points(for: mode, near: origin, and: target),
            // Onderweg de rijrichting meegeven, zodat de nieuwe route niet begint met omkeren.
            headingDegrees: userLocation.courseOverGround.map { Int($0.degrees) }
        )
        let routes = try createOsrmResponseParser(polylinePrecision: 6).parseResponse(response: cached.data)
        guard !routes.isEmpty else { throw RouteServiceError.noRoute }
        onRoute(cached.summary)
        return routes
    }
}

/// Beslist over herberekenen bij afwijken: automatisch, maar begrensd per rit (kosten) en niet zonder verbinding.
final class RerouteDelegate: FerrostarCoreDelegate {
    private let lock = NSLock()
    private let maxReroutes: Int
    private var rerouteCount = 0
    private var offline = false

    init(maxReroutes: Int) {
        self.maxReroutes = maxReroutes
    }

    func setOffline(_ value: Bool) {
        lock.lock()
        offline = value
        lock.unlock()
    }

    func core(_: FerrostarCore, didStartWith _: Route) {}

    func core(
        _: FerrostarCore,
        correctiveActionForDeviation _: DeviationKind,
        remainingWaypoints waypoints: [Waypoint]
    ) -> CorrectiveAction {
        lock.lock()
        defer { lock.unlock() }
        guard !offline, rerouteCount < maxReroutes else { return .doNothing }
        rerouteCount += 1
        return .getNewRoutes(waypoints: waypoints)
    }

    func core(_ core: FerrostarCore, loadedAlternateRoutes routes: [Route]) {
        guard core.state?.isCalculatingNewRoute ?? false, let route = routes.first else { return }
        try? core.startNavigation(route: route)
    }
}

/// Spreekt aanwijzingen uit in de taal van de app, ook via oortjes en met het scherm uit.
final class LocalizedSpeechSynthesizer: SpeechSynthesizer {
    private let synthesizer = AVSpeechSynthesizer()
    private let voice: AVSpeechSynthesisVoice?

    init(language: String) {
        voice = AVSpeechSynthesisVoice(language: language)
    }

    var isSpeaking: Bool { synthesizer.isSpeaking }

    func speak(_ utterance: AVSpeechUtterance) {
        if let voice { utterance.voice = voice }
        synthesizer.speak(utterance)
    }

    @discardableResult
    func stopSpeaking(at boundary: AVSpeechBoundary) -> Bool {
        synthesizer.stopSpeaking(at: boundary)
    }
}
