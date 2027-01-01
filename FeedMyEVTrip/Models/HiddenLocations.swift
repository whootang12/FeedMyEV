import Combine
import MapKit

/// Explicit exclusions are independent of favorites and chain preferences.
final class HiddenLocations: ObservableObject {
    static let shared = HiddenLocations()
    struct Entry: Codable, Identifiable {
        var id = UUID()
        let isCharger: Bool
        let name: String
        let address: String
        let latitude: Double
        let longitude: Double
        let stationID: Int?
        let placeID: String?

        var location: CLLocation { CLLocation(latitude: latitude, longitude: longitude) }
    }

    private let key = "search.hiddenLocations"
    @Published private(set) var entries: [Entry] = [] {
        didSet {
            if let data = try? JSONEncoder().encode(entries) { UserDefaults.standard.set(data, forKey: key) }
        }
    }

    private init() {
        if let data = UserDefaults.standard.data(forKey: key) {
            entries = (try? JSONDecoder().decode([Entry].self, from: data)) ?? []
        }
    }

    func contains(_ charger: ChargerResult) -> Bool {
        entries.contains { entry in
            guard entry.isCharger else { return false }
            if let id = entry.stationID, let other = charger.afdcStationID { return id == other }
            return entry.location.distance(from: charger.mapItem.location) <= 20
        }
    }

    func contains(_ item: MKMapItem) -> Bool {
        entries.contains { entry in
            guard !entry.isCharger else { return false }
            if let id = entry.placeID, let other = item.identifier { return id == other.rawValue }
            return entry.name.localizedCaseInsensitiveCompare(item.name ?? "Food option") == .orderedSame
                && entry.location.distance(from: item.location) <= 50
        }
    }

    func hide(_ charger: ChargerResult) {
        guard !contains(charger) else { return }
        entries.append(Entry(isCharger: true, name: charger.name, address: charger.address,
                             latitude: charger.coordinate.latitude, longitude: charger.coordinate.longitude,
                             stationID: charger.afdcStationID, placeID: nil))
    }

    func hide(_ food: StopFood) {
        let item = food.mapItem
        guard !contains(item) else { return }
        entries.append(Entry(isCharger: false, name: food.name, address: item.address?.fullAddress ?? "",
                             latitude: item.location.coordinate.latitude, longitude: item.location.coordinate.longitude,
                             stationID: nil, placeID: item.identifier?.rawValue))
    }

    func restore(_ entry: Entry) {
        entries.removeAll { $0.id == entry.id }
    }
}
