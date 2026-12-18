import FerrostarCore
import FerrostarCoreFFI
import FerrostarMapLibreUI
import FerrostarSwiftUI
import MapLibre
import MapLibreSwiftDSL
import MapLibreSwiftUI
import SwiftData
import SwiftUI

/// Het navigatiescherm, bedoeld voor een telefoon in een stuurhouder.
///
/// Handsfree rijmodus: zodra de navigatie loopt werkt alles zonder aanraken. Het scherm toont alleen
/// de kaart, de volgende afslag en één grote stopknop. Geen advertenties, pop-ups of beoordelingsvragen.
struct NavigationScreen: View {
    @Environment(\.modelContext) private var context
    @Environment(\.colorScheme) private var colorScheme

    @State private var engine: NavigationEngine
    @State private var router = AppRouter.shared
    @State private var premium = PremiumStore.shared
    @State private var showTerms = false
    @State private var showHolderTip = false

    init(request: NavigationRequest) {
        _engine = State(initialValue: NavigationEngine(request: request))
    }

    private var request: NavigationRequest { engine.request }

    var body: some View {
        ZStack {
            switch engine.phase {
            case .preparing:
                preparing
            case let .failed(failure):
                NavigationFailureView(failure: failure, request: request, onClose: close)
            case .overview, .navigating:
                map
                if engine.phase == .overview {
                    RouteOverviewPanel(engine: engine, onStart: startTapped, onClose: close)
                } else {
                    DrivingOverlay(engine: engine, onStop: stop)
                }
            case .arrived:
                arrived
            }
        }
        .task { await engine.prepare(isPremium: premium.isPremium) }
        .onChange(of: engine.phase) { _, phase in
            if phase == .arrived { handleArrival() }
        }
        .sheet(isPresented: $showTerms) {
            TermsSheet {
                Preferences.hasAcceptedTerms = true
                showTerms = false
                startTapped()
            }
        }
        .alert("Telefoon in een houder", isPresented: $showHolderTip) {
            Button("Begrepen") {
                Preferences.hasSeenHolderTip = true
                engine.start()
            }
        } message: {
            Text("Zet je telefoon in een houder en houd hem onderweg niet in je hand. De app spreekt de aanwijzingen uit en berekent vanzelf opnieuw; je hoeft het scherm niet aan te raken.")
        }
        .persistentSystemOverlays(.hidden)
        .statusBarHidden(engine.phase == .navigating)
    }

    @ViewBuilder private var map: some View {
        if let styleURL = AppConfig.mapStyleURL(dark: colorScheme == .dark) {
            let line = RouteMapLine(
                points: engine.routePoints,
                segments: engine.surfaces?.segments ?? [],
                travelledMeters: engine.travelledMeters,
                dark: colorScheme == .dark
            )
            NavigationMapView(
                styleURL: styleURL,
                camera: $engine.camera,
                navigationState: engine.navigationState,
                onStyleLoaded: { _ in
                    if engine.phase == .navigating {
                        engine.camera = engine.navigationCamera
                    }
                }
            ) {
                // De route in de kleur van de soort weg, met begin- en eindpunt.
                line.layers
            }
            // De standaard blauwe lijn van de navigatie vervalt; de app tekent de route zelf.
            .navigationMapViewRouteOverlay { _ in RouteMapLine.none }
            // In het overzicht bepaalt de app zelf de vrije ruimte rond de route (zie showWholeRoute);
            // de extra marges van de kaart zouden de route anders veel te klein maken.
            .navigationMapViewContentInset(NavigationMapViewContentInsetBundle(
                showcaseLandscape: { _ in .edgeInset(.zero) },
                showcasePortrait: { _ in .edgeInset(.zero) }
            ))
            .ignoresSafeArea()
        }
    }

    private var preparing: some View {
        VStack(spacing: 18) {
            ModeIcon(mode: request.mode, size: 84)
                .shadow(color: request.mode.color.opacity(0.4), radius: 18, x: 0, y: 10)
            ProgressView().controlSize(.large).padding(.top, 8)
            Text("Route berekenen…").font(.title3.weight(.semibold))
            Text(verbatim: request.destinationName).foregroundStyle(.secondary)
            Button("Annuleer", action: close)
                .font(.headline)
                .padding(.top, 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .screenBackground()
    }

    private var arrived: some View {
        VStack(spacing: 16) {
            Image(systemName: "flag.checkered")
                .font(.system(size: 52, weight: .bold))
                .frame(width: 130, height: 130)
                .background(Color.white.opacity(0.2), in: Circle())
                .accessibilityHidden(true)
            Text("Je bent er").font(.system(size: 40, weight: .heavy, design: .rounded))
            Text(verbatim: request.destinationName).font(.title3.weight(.medium)).opacity(0.9)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.brandGradient.ignoresSafeArea())
    }

    // MARK: Acties

    private func startTapped() {
        // De gebruiker accepteert de voorwaarden voor de eerste navigatie.
        guard Preferences.hasAcceptedTerms else {
            showTerms = true
            return
        }
        // Bij de eerste rit een eenmalige uitleg: telefoon in een houder, niet in de hand.
        guard Preferences.hasSeenHolderTip else {
            showHolderTip = true
            return
        }
        engine.start()
    }

    private func stop() {
        engine.stop()
        close()
    }

    private func close() {
        if engine.phase == .navigating || engine.phase == .overview {
            engine.stop()
        }
        router.navigation = nil
    }

    /// Automatisch afsluiten bij aankomst: de rit wordt gelogd en het scherm sluit vanzelf.
    private func handleArrival() {
        let measured = engine.measuredTravelSeconds
        Task {
            if let tripID = request.tripID, let trip = context.trip(id: tripID) {
                await PaceLearner.markArrived(trip, in: context, measuredTravelSeconds: measured)
            }
            try? await Task.sleep(for: .seconds(5))
            router.navigation = nil
            router.path = []
        }
    }
}

/// Het gekozen voertuig staat altijd zichtbaar op het navigatiescherm.
struct VehicleChip: View {
    let mode: TransportMode

    var body: some View {
        HStack(spacing: 8) {
            ModeIcon(mode: mode, size: 30)
            Text(verbatim: mode.localizedName).font(.headline)
            if mode.isBeta { BetaBadge() }
        }
        .padding(.leading, 6)
        .padding(.trailing, 12)
        .padding(.vertical, 6)
        .background(.thickMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("Voertuig: \(mode.localizedName)"))
    }
}

// MARK: Overzicht vooraf

/// Overzicht vooraf: afstand, tijd en welk deel over fietspad, fiets/bromfietspad en rijbaan loopt.
struct RouteOverviewPanel: View {
    let engine: NavigationEngine
    let onStart: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VehicleChip(mode: engine.request.mode)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .frame(width: 44, height: 44)
                        .background(.thickMaterial, in: Circle())
                        .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
                }
                .accessibilityLabel(Text("Sluit"))
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)

            Spacer()

            // Brengt de hele route terug in beeld nadat je de kaart verschoven hebt.
            Button {
                engine.showWholeRoute()
            } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .frame(width: 44, height: 44)
                    .background(.thickMaterial, in: Circle())
                    .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
            }
            .accessibilityLabel(Text("Toon de hele route"))
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.horizontal, 16)

            VStack(alignment: .leading, spacing: 14) {
                Text(verbatim: engine.request.destinationName)
                    .font(.title2.bold())
                    .lineLimit(2)

                if let summary = engine.routeSummary {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(verbatim: TimeText.minutes(Int((summary.durationSeconds / 60).rounded(.up))))
                            .font(.system(size: 34, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                        Text(verbatim: TimeText.distance(summary.distanceMeters))
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }

                if let surfaces = engine.surfaces {
                    SurfaceBar(summary: surfaces)
                }

                if engine.request.mode.isBeta {
                    Label {
                        Text(engine.request.propulsion == .petrol
                            ? LocalizedStringKey("Bèta: de route kan over een pad lopen waar je snorfiets niet mag komen, zoals een onverplicht fietspad of een fietspad met rijbaanplicht. Let op de borden.")
                            : LocalizedStringKey("Bèta: de route kan over een fietspad lopen waar snorfietsen naar de rijbaan moeten, zoals in Amsterdam en Utrecht. Let op de borden."))
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Theme.warning)
                    }
                    .font(.footnote)
                }

                Text("De borden en regels op straat gaan altijd voor. Je blijft zelf verantwoordelijk.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Button(action: onStart) {
                    Label("Start", systemImage: "location.north.line.fill")
                }
                .buttonStyle(PrimaryButtonStyle())
            }
            .padding(20)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .shadow(color: .black.opacity(0.18), radius: 18, y: 6)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { engine.overviewPanelResized(to: $0) }
            .padding(12)
        }
    }
}

extension PathSurface {
    var localizedName: String {
        switch self {
        case .cyclePath: String(localized: "Fietspad")
        case .sharedMopedPath: String(localized: "Fiets/bromfietspad")
        case .carriageway: String(localized: "Rijbaan")
        case .other: String(localized: "Voetpad of pad")
        }
    }

    /// Eén kleur per soort weg, gelijk op de kaart, in de balk en in de legenda.
    var uiColor: UIColor {
        switch self {
        case .cyclePath: UIColor(red: 0.90, green: 0.22, blue: 0.21, alpha: 1)
        case .sharedMopedPath: UIColor(red: 0.13, green: 0.47, blue: 0.95, alpha: 1)
        // Op de donkere kaart een lichtere tint, anders valt de rijbaan weg.
        case .carriageway: UIColor { traits in
                traits.userInterfaceStyle == .dark
                    ? UIColor(red: 0.66, green: 0.71, blue: 0.86, alpha: 1)
                    : UIColor(red: 0.36, green: 0.40, blue: 0.52, alpha: 1)
            }
        case .other: UIColor(red: 0.85, green: 0.55, blue: 0.13, alpha: 1)
        }
    }

    var color: Color { Color(uiColor: uiColor) }
}

// MARK: Route op de kaart

/// De routelijn op de kaart: per soort weg een eigen kleur, een rand eromheen zodat hij op elke
/// ondergrond opvalt, het gereden deel grijs, en een duidelijk begin- en eindpunt.
struct RouteMapLine {
    let points: [GeoPoint]
    let segments: [RouteSegment]
    let travelledMeters: Double
    let dark: Bool

    /// Lege laag, om de standaardlijn van de navigatie uit te zetten.
    struct Empty: StyleLayerCollection {
        var layers: [StyleLayerDefinition] { [] }
    }

    static let none = Empty()

    private static let brand = UIColor(red: 0.03, green: 0.50, blue: 0.50, alpha: 1)
    private static let lineStops: [Double: Double] = [8: 4, 12: 5.5, 15: 8, 18: 18]
    private static let casingStops: [Double: Double] = [8: 7, 12: 9, 15: 12.5, 18: 25]

    @MapViewContentBuilder var layers: [StyleLayerDefinition] {
        let coordinates = points.map(Self.coordinate)
        if coordinates.count >= 2 {
            let slices = RouteLineSlicer.slices(points: points, segments: segments, fromMeters: travelledMeters)
            let whole = ShapeSource(identifier: "nw-route-source") {
                MLNPolylineFeature(coordinates: coordinates)
            }

            // Rand om de hele route, ook om het gereden deel.
            line("nw-route-casing", source: whole, color: dark ? UIColor(white: 0.08, alpha: 1) : .white, stops: Self.casingStops)
            if slices.isEmpty {
                // Nog geen padsoorten bekend: de route in de huiskleur.
                line("nw-route-plain", source: whole, color: Self.brand, stops: Self.lineStops)
            } else {
                // Het gereden deel blijft grijs zichtbaar onder de gekleurde rest.
                line("nw-route-travelled", source: whole, color: dark ? UIColor(white: 0.45, alpha: 1) : UIColor(white: 0.66, alpha: 1), stops: Self.lineStops)
                for surface in PathSurface.allCases {
                    let parts = slices.filter { $0.surface == surface }
                    if !parts.isEmpty {
                        line(
                            "nw-route-\(surface.rawValue)",
                            source: ShapeSource(identifier: "nw-route-\(surface.rawValue)-source") {
                                parts.map { MLNPolylineFeature(coordinates: $0.points.map(Self.coordinate)) }
                            },
                            color: surface.uiColor.resolvedColor(
                                with: UITraitCollection(userInterfaceStyle: dark ? .dark : .light)
                            ),
                            stops: Self.lineStops
                        )
                    }
                }
            }

            // Beginpunt: witte stip met groene rand. Eindpunt: grote groene stip met witte kern.
            let start = ShapeSource(identifier: "nw-route-start-source") {
                MLNPointFeature(coordinate: coordinates[0])
            }
            let end = ShapeSource(identifier: "nw-route-end-source") {
                MLNPointFeature(coordinate: coordinates[coordinates.count - 1])
            }
            if travelledMeters <= 0 {
                CircleStyleLayer(identifier: "nw-route-start", source: start)
                    .radius(6)
                    .color(.white)
                    .strokeWidth(4)
                    .strokeColor(Self.brand)
            }
            CircleStyleLayer(identifier: "nw-route-end-halo", source: end)
                .radius(13)
                .color(Self.brand)
                .strokeWidth(3)
                .strokeColor(.white)
            CircleStyleLayer(identifier: "nw-route-end", source: end)
                .radius(4.5)
                .color(.white)
        }
    }

    private func line(_ identifier: String, source: ShapeSource, color: UIColor, stops: [Double: Double]) -> LineStyleLayer {
        LineStyleLayer(identifier: identifier, source: source)
            .lineCap(.round)
            .lineJoin(.round)
            .lineColor(color)
            .lineWidth(
                interpolatedBy: .zoomLevel,
                curveType: .exponential,
                parameters: NSExpression(forConstantValue: 1.5),
                stops: NSExpression(forConstantValue: stops)
            )
            .renderBelow(.symbols)
    }

    private static func coordinate(_ point: GeoPoint) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: point.latitude, longitude: point.longitude)
    }
}

struct SurfaceBar: View {
    let summary: RouteSurfaceSummary

    var body: some View {
        let shares = summary.shares
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geometry in
                HStack(spacing: 2) {
                    ForEach(shares, id: \.surface) { item in
                        item.surface.color
                            .frame(width: max(4, (geometry.size.width - CGFloat(shares.count - 1) * 2) * item.share))
                    }
                }
                .clipShape(Capsule())
            }
            .frame(height: 10)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                ForEach(shares, id: \.surface) { item in
                    HStack(spacing: 8) {
                        Circle().fill(item.surface.color).frame(width: 10, height: 10)
                        Text(verbatim: item.surface.localizedName)
                        Spacer()
                        Text(verbatim: item.share.formatted(.percent.precision(.fractionLength(0))))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .font(.subheadline)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

// MARK: Tijdens het rijden

/// Wat er tijdens het rijden over de kaart ligt: volgende afslag, resterende tijd, aankomsttijd en stoppen.
struct DrivingOverlay: View {
    let engine: NavigationEngine
    let onStop: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            instructionBanner

            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 8) {
                    VehicleChip(mode: engine.request.mode)
                    if let segment = engine.currentSegment {
                        // Dezelfde kleur als dit stuk van de routelijn.
                        HStack(spacing: 8) {
                            Circle().fill(segment.surface.color).frame(width: 12, height: 12)
                            Text(verbatim: segment.surface.localizedName)
                        }
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.thickMaterial, in: Capsule())
                        .accessibilityElement(children: .combine)
                    }
                }
                Spacer()
                if let limit = engine.speedLimitKmh {
                    SpeedLimitSign(kmh: limit)
                }
            }

            statusBanners

            Spacer()

            // Alleen zichtbaar als je de kaart zelf verschoven hebt. Aanraken hoeft niet:
            // na een paar seconden rijdt de kaart vanzelf weer mee.
            if !engine.isFollowing {
                Button {
                    engine.recenter()
                } label: {
                    Label("Volg mij weer", systemImage: "location.fill")
                        .font(.headline)
                        .padding(.horizontal, 18)
                        .frame(minHeight: 48)
                        .foregroundStyle(.white)
                        .background(Theme.brandGradient, in: Capsule())
                        .shadow(color: .black.opacity(0.22), radius: 10, y: 3)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
                .transition(.opacity)
            }

            bottomPanel
        }
        .animation(.easeInOut(duration: 0.2), value: engine.isFollowing)
        .task(id: engine.isFollowing) {
            guard !engine.isFollowing else { return }
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { engine.recenter() }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 8)
    }

    private var instructionBanner: some View {
        HStack(spacing: 16) {
            if let content = engine.instruction?.primaryContent, let type = content.maneuverType {
                ManeuverImage(maneuverType: type, maneuverModifier: content.maneuverModifier)
                    .frame(width: 64, height: 64)
                    .accessibilityHidden(true)
            } else {
                Image(systemName: "arrow.up")
                    .font(.system(size: 44, weight: .bold))
                    .frame(width: 64, height: 64)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                if let progress = engine.progress {
                    Text(verbatim: NavigationText.distance(progress.distanceToNextManeuver))
                        .font(.system(size: 40, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                }
                Text(verbatim: engine.instruction?.primaryContent.text ?? String(localized: "Volg de route"))
                    .font(.title3.weight(.semibold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .foregroundStyle(.white)
        .background(Theme.brandGradient, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var statusBanners: some View {
        if engine.isOffline {
            StatusBanner(
                symbol: "wifi.slash", color: .orange,
                text: "Geen verbinding. De route loopt door; herberekenen wacht tot er weer bereik is."
            )
        } else if engine.isRecalculating {
            StatusBanner(symbol: "arrow.triangle.2.circlepath", color: .blue, text: "Nieuwe route berekenen…")
        }
        if engine.avoidedConfirmation {
            StatusBanner(symbol: "checkmark.circle.fill", color: .green, text: "Gemeld. Volgende routes vermijden deze plek.")
        }
    }

    private var bottomPanel: some View {
        VStack(spacing: 12) {
            if let progress = engine.progress {
                HStack {
                    metric(TimeText.minutes(Int((progress.durationRemaining / 60).rounded(.up))), label: "resterend")
                    Spacer()
                    metric(TimeText.clock(Date().addingTimeInterval(progress.durationRemaining)), label: "aankomst")
                    Spacer()
                    metric(NavigationText.distance(progress.distanceRemaining), label: "afstand")
                }
            }

            HStack(spacing: 10) {
                Button {
                    engine.reportNotAllowedHere()
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "hand.raised.fill").font(.title3)
                        Text("Hier mag ik niet rijden")
                            .font(.caption.weight(.semibold))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, minHeight: 72)
                    .foregroundStyle(.primary)
                    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
                .frame(maxWidth: 130)

                // Eén grote stopknop.
                Button(action: onStop) {
                    Label("Stop", systemImage: "xmark.octagon.fill")
                        .font(.title2.bold())
                        .frame(maxWidth: .infinity, minHeight: 72)
                        .foregroundStyle(.white)
                        .background(TripPhase.go.gradient, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
                .accessibilityLabel(Text("Stop navigatie"))
            }
        }
        .padding(16)
        .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: .black.opacity(0.22), radius: 14, y: -2)
    }

    private func metric(_ value: String, label: LocalizedStringKey) -> some View {
        VStack(spacing: 0) {
            Text(verbatim: value)
                .font(.system(size: 26, weight: .bold, design: .rounded))
                .monospacedDigit()
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

struct StatusBanner: View {
    let symbol: String
    let color: Color
    let text: LocalizedStringKey

    var body: some View {
        Label {
            Text(text).font(.subheadline.weight(.semibold))
        } icon: {
            Image(systemName: symbol).foregroundStyle(color)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.thickMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// Rond bord met de maximumsnelheid voor het gekozen voertuig op dit stuk.
struct SpeedLimitSign: View {
    let kmh: Int

    var body: some View {
        Text(verbatim: String(kmh))
            .font(.system(size: 30, weight: .heavy, design: .rounded))
            .foregroundStyle(.black)
            .frame(width: 68, height: 68)
            .background(Color.white, in: Circle())
            .overlay(Circle().strokeBorder(Color.red, lineWidth: 7))
            .shadow(color: .black.opacity(0.2), radius: 4, y: 1)
            .accessibilityLabel(Text("Maximumsnelheid \(String(kmh)) kilometer per uur"))
    }
}

enum NavigationText {
    /// Afstand voor onderweg: onder een kilometer afgerond op 10 meter.
    static func distance(_ meters: Double) -> String {
        if meters >= 1000 {
            let km = meters / 1000
            return Measurement(value: km, unit: UnitLength.kilometers)
                .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(km >= 10 ? 0 : 1))))
        }
        let rounded = meters < 30 ? (meters / 5).rounded() * 5 : (meters / 10).rounded() * 10
        return Measurement(value: max(0, rounded), unit: UnitLength.meters)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0))))
    }
}

// MARK: Voorwaarden en fouten

/// De voorwaarden met de kernregel; de gebruiker accepteert ze voor de eerste navigatie.
struct TermsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onAccept: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Voor je gaat rijden").font(.largeTitle.bold())
                    rule("signpostone.fill", "De borden en regels op straat gaan altijd voor. De kaart kan afwijken van wat er op straat staat.")
                    rule("person.fill.checkmark", "Je blijft zelf verantwoordelijk voor hoe en waar je rijdt.")
                    rule("iphone.gen3", "Zet je telefoon in een houder en bedien de app niet tijdens het rijden.")
                    rule("clock", "Vertrektijden en routes zijn schattingen, geen garantie.")
                    if let url = AppConfig.termsURL {
                        Link("Lees de volledige voorwaarden", destination: url)
                    }
                }
                .padding(20)
            }
            .safeAreaInset(edge: .bottom) {
                Button("Akkoord en verder", action: onAccept)
                    .buttonStyle(PrimaryButtonStyle())
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .background(.bar)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuleer") { dismiss() }
                }
            }
        }
    }

    private func rule(_ symbol: String, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 14) {
            IconTile(symbol: symbol, color: Theme.accent, size: 38)
            Text(text).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Nette melding als navigeren niet kan, met Apple Kaarten als noodoplossing.
struct NavigationFailureView: View {
    let failure: NavigationFailure
    let request: NavigationRequest
    let onClose: () -> Void

    @State private var router = AppRouter.shared

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: symbol)
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(Theme.warning)
                .frame(width: 110, height: 110)
                .background(Theme.warning.opacity(0.14), in: Circle())
                .accessibilityHidden(true)
            Text(title).font(.title2.bold()).multilineTextAlignment(.center)
            Text(verbatim: message)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            VStack(spacing: 10) {
                if offersMaps {
                    Button {
                        ExternalMaps.open(
                            destination: request.destination, name: request.destinationName, mode: request.mode, preferGoogle: false
                        )
                        onClose()
                    } label: {
                        Label("Open in Apple Kaarten", systemImage: "map")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
                if failure == .notConfigured {
                    MapDataCard()
                }
                if case .dailyLimit = failure {
                    Button("Bekijk premium") {
                        onClose()
                        router.showPremium = true
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
                if failure == .locationDenied {
                    Button("Open Instellingen") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }
                Button("Sluit", action: onClose)
                    .padding(.top, 6)
            }
            .padding(.top, 8)

            if offersMaps {
                Text("Apple Kaarten kent de regels voor jouw voertuig niet. Let extra op de borden.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .screenBackground()
    }

    private var offersMaps: Bool {
        switch failure {
        case .creditExhausted, .dailyLimit, .disabledRemotely, .notConfigured, .other: true
        case .locationDenied, .locationUnavailable, .noRoute, .offline: false
        }
    }

    private var symbol: String {
        switch failure {
        case .locationDenied, .locationUnavailable: "location.slash"
        case .offline: "wifi.slash"
        case .dailyLimit: "gauge.with.dots.needle.67percent"
        default: "exclamationmark.triangle"
        }
    }

    private var title: LocalizedStringKey {
        switch failure {
        case .locationDenied: "Locatie staat uit"
        case .locationUnavailable: "Je plek is niet te bepalen"
        case .notConfigured: "Kaartgegevens nodig"
        case .creditExhausted, .disabledRemotely: "Navigatie is even niet beschikbaar"
        case .dailyLimit: "Daglimiet bereikt"
        case .noRoute: "Geen route gevonden"
        case .offline: "Geen verbinding"
        case .other: "Er ging iets mis"
        }
    }

    private var message: String {
        switch failure {
        case .locationDenied:
            String(localized: "Nu Weg heeft je locatie nodig om te navigeren. Zet locatie aan bij “Bij gebruik van de app”.")
        case .locationUnavailable:
            String(localized: "Ga even naar buiten of wacht tot je telefoon je plek gevonden heeft, en probeer het opnieuw.")
        case .notConfigured:
            String(localized: "Download eerst de kaartgegevens van Nederland. Daarna rekent de app de route uit op je toestel.")
        case .creditExhausted:
            String(localized: "De routedienst is op dit moment niet bereikbaar. Je kunt de route openen in Apple Kaarten.")
        case .disabledRemotely:
            RemoteConfigService.shared.remoteMessage
                ?? String(localized: "Navigatie staat tijdelijk uit. Je kunt de route openen in Apple Kaarten.")
        case let .dailyLimit(limit):
            String(localized: "Gratis navigeer je \(String(limit)) ritten per dag. Morgen kan het weer, of navigeer onbeperkt met premium.")
        case .noRoute:
            String(localized: "Er is geen route voor dit voertuig naar deze bestemming.")
        case .offline:
            String(localized: "Er is geen verbinding. Probeer het opnieuw als je weer bereik hebt.")
        case .other:
            String(localized: "De route kon niet worden berekend. Probeer het opnieuw.")
        }
    }
}
