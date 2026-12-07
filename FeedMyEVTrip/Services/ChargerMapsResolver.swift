import MapKit
import Observation

/// Keeps place identities, but only temporarily retains Apple's display information.
@MainActor
@Observable
final class ChargerMapsResolver {
    static let shared = ChargerMapsResolver()
    private struct CachedMatch {
        let item: MKMapItem
        let expires: Date
    }
    private var matches: [String: CachedMatch] = [:]
    private var attempted: [String: Date] = [:]
    private var identifiers: [String: String]
    private let defaultsKey = "chargerApplePlaceIDs"

    private init() {
        identifiers = UserDefaults.standard.dictionary(forKey: defaultsKey) as? [String: String] ?? [:]
        // User-verified Apple Maps listing at 973 Providence Hwy, Sharon, MA.
        identifiers["afdc:422960"] = "IFA41AE26F2AD73EF"
    }

    private func key(_ charger: ChargerResult) -> String {
        if let id = charger.afdcStationID { return "afdc:\(id)" }
        return "coordinate:\(charger.coordinate.latitude),\(charger.coordinate.longitude)"
    }

    func identifier(for charger: ChargerResult) -> String? {
        identifiers[key(charger)] ?? charger.placeIdentifier
    }

    func name(for charger: ChargerResult) -> String? {
        guard let match = matches[key(charger)], match.expires > Date() else { return nil }
        return match.item.name
    }

    func url(for charger: ChargerResult) -> URL {
        var components = URLComponents(string: "https://maps.apple.com")!
        if let identifier = identifier(for: charger) {
            components.path = "/place"
            components.queryItems = [URLQueryItem(name: "place-id", value: identifier)]
        } else {
            components.path = "/search"
            components.queryItems = [
                URLQueryItem(name: "query", value: "EV chargers near \(charger.address)"),
                URLQueryItem(name: "center", value: "\(charger.coordinate.latitude),\(charger.coordinate.longitude)")
            ]
        }
        return components.url!
    }

    func resolve(_ charger: ChargerResult) async {
        let key = key(charger)
        matches = matches.filter { $0.value.expires > Date() }
        guard matches[key] == nil else { return }
        // Avoid repeated lookups after errors or ambiguous results.
        if let last = attempted[key], Date().timeIntervalSince(last) < 300 { return }
        attempted[key] = Date()
        do {
            let item: MKMapItem
            if let rawID = identifier(for: charger), let id = MKMapItem.Identifier(rawValue: rawID) {
                item = try await MKMapItemRequest(mapItemIdentifier: id).mapItem
            } else {
                let request = MKLocalSearch.Request()
                request.naturalLanguageQuery = "EV charging"
                request.resultTypes = .pointOfInterest
                request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.evCharger])
                request.region = MKCoordinateRegion(center: charger.coordinate, latitudinalMeters: 500, longitudinalMeters: 500)
                let response = try await MKLocalSearch(request: request).start()
                let candidates = response.mapItems.filter { candidate in
                    guard candidate.pointOfInterestCategory == .evCharger,
                          candidate.identifier != nil,
                          candidate.location.distance(from: charger.mapItem.location) <= 100 else { return false }
                    return ChargerPlaceMatch.accepts(
                        name: candidate.name ?? "",
                        catalogName: charger.mapItem.name ?? "",
                        network: charger.metadataSummary?.components(separatedBy: " · ").first ?? "",
                        distance: candidate.location.distance(from: charger.mapItem.location)
                    )
                }
                guard candidates.count == 1, let candidate = candidates.first else { return }
                item = candidate
            }
            try Task.checkCancellation()
            // Reject moved or incorrectly associated listings.
            guard item.pointOfInterestCategory == .evCharger,
                  item.location.distance(from: charger.mapItem.location) <= 100,
                  let id = item.identifier?.rawValue else { return }
            identifiers[key] = id
            UserDefaults.standard.set(identifiers, forKey: defaultsKey)
            matches[key] = CachedMatch(item: item, expires: Date().addingTimeInterval(86_400))
        } catch is CancellationError {
            attempted[key] = nil
        } catch {
            // Catalog details and a Maps link remain usable offline or when throttled.
        }
    }

}
