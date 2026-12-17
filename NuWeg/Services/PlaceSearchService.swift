import Foundation
import MapKit
import Observation

/// Adres zoeken met suggesties tijdens het typen (`MKLocalSearchCompleter`).
@MainActor
@Observable
final class PlaceSearchService: NSObject, MKLocalSearchCompleterDelegate {
    struct Suggestion: Identifiable, Hashable {
        let id = UUID()
        var title: String
        var subtitle: String
        fileprivate var completion: MKLocalSearchCompletion

        static func == (lhs: Suggestion, rhs: Suggestion) -> Bool { lhs.id == rhs.id }
        func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    struct ResolvedPlace {
        var name: String
        var address: String
        var point: GeoPoint
    }

    var query: String = "" {
        didSet { updateQuery() }
    }

    private(set) var suggestions: [Suggestion] = []
    private(set) var isSearching = false

    @ObservationIgnored private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
        // Nederland als zoekgebied; resultaten daarbuiten blijven mogelijk.
        completer.region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 52.15, longitude: 5.39),
            span: MKCoordinateSpan(latitudeDelta: 4.0, longitudeDelta: 5.0)
        )
    }

    /// Zoek rond een bekende plek (thuis), voor betere suggesties.
    func bias(around point: GeoPoint) {
        completer.region = MKCoordinateRegion(
            center: point.coordinate, span: MKCoordinateSpan(latitudeDelta: 0.6, longitudeDelta: 0.6)
        )
    }

    private func updateQuery() {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        if trimmed.count < 2 {
            suggestions = []
            isSearching = false
            completer.cancel()
        } else {
            isSearching = true
            completer.queryFragment = trimmed
        }
    }

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        let results = completer.results
        Task { @MainActor in
            self.suggestions = results.prefix(8).map {
                Suggestion(title: $0.title, subtitle: $0.subtitle, completion: $0)
            }
            self.isSearching = false
        }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        Task { @MainActor in
            self.suggestions = []
            self.isSearching = false
        }
    }

    /// Zoekt de coördinaten bij een gekozen suggestie.
    func resolve(_ suggestion: Suggestion) async -> ResolvedPlace? {
        let request = MKLocalSearch.Request(completion: suggestion.completion)
        guard let response = try? await MKLocalSearch(request: request).start(),
              let item = response.mapItems.first
        else { return nil }
        return Self.resolved(item, fallbackName: suggestion.title)
    }

    /// Zoekt een vrije tekst op, zoals de locatie van een agenda-afspraak.
    static func geocode(_ text: String) async -> ResolvedPlace? {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        request.resultTypes = [.address, .pointOfInterest]
        guard let response = try? await MKLocalSearch(request: request).start(),
              let item = response.mapItems.first
        else { return nil }
        return resolved(item, fallbackName: text)
    }

    private static func resolved(_ item: MKMapItem, fallbackName: String) -> ResolvedPlace {
        let placemark = item.placemark
        let street = [placemark.thoroughfare, placemark.subThoroughfare].compactMap { $0 }.joined(separator: " ")
        let address = [street, placemark.locality].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
        return ResolvedPlace(
            name: item.name ?? fallbackName,
            address: address.isEmpty ? (placemark.title ?? fallbackName) : address,
            point: GeoPoint(placemark.coordinate)
        )
    }
}
