import Foundation
import MapKit

/// What each charger's food lookup found, kept on the device for 30 days so
/// later searches can skip dead spots and spend lookups where they matter.
///
/// Apple allows Map Data to be cached only temporarily, so this keeps no
/// names, addresses, or other place details: only Apple Maps place IDs, the
/// food types this app assigned, and walking distances. Full results come
/// from a fresh lookup (or the one-day lookup cache) when they are shown.
@MainActor
final class ChargerFoodIndex {
    static let shared = ChargerFoodIndex()

    static let lifetime: TimeInterval = 30 * 24 * 60 * 60

    struct Place: Codable, Equatable {
        /// `MKMapItem.Identifier`, when Apple Maps provided one.
        let identifier: String?
        let types: [String]
        let walkingMeters: Double

        var foodTypes: [FoodType] { types.compactMap(FoodType.init(rawValue:)) }
    }

    struct Entry: Codable, Equatable {
        let checkedAt: Date
        /// The walking limit the lookup covered.
        let walkingMeters: Double
        let places: [Place]
    }

    /// What the index knows about a charger for the current search.
    enum Outlook: Equatable {
        /// Never checked, checked too long ago, or with a shorter walk than now.
        case unknown
        /// No food at all within the walk.
        case deadSpot
        /// Food within the walk, but none of a type that is on.
        case unwanted
        /// Food of a type that is on, `count` places.
        case promising(count: Int)
    }

    private var entries: [Int: Entry]
    private let fileURL: URL

    init(fileURL: URL = URL.applicationSupportDirectory.appending(path: "ChargerFoodIndex.json")) {
        self.fileURL = fileURL
        let decoded = (try? Data(contentsOf: fileURL)).flatMap { try? JSONDecoder().decode([Int: Entry].self, from: $0) }
        entries = (decoded ?? [:]).filter { Date().timeIntervalSince($0.value.checkedAt) < Self.lifetime }
    }

    func entry(for stationID: Int) -> Entry? { entries[stationID] }

    func outlook(for charger: ChargerResult, walkingMeters: Double, excluding excluded: [FoodType],
                 now: Date = Date()) -> Outlook {
        guard let id = charger.afdcStationID, let entry = entries[id] else { return .unknown }
        return Self.outlook(of: entry, walkingMeters: walkingMeters, excluding: excluded, now: now)
    }

    nonisolated static func outlook(of entry: Entry, walkingMeters: Double, excluding excluded: [FoodType],
                                    now: Date = Date()) -> Outlook {
        // A small tolerance so rounding in the stored walk doesn't make it stale.
        guard now.timeIntervalSince(entry.checkedAt) < lifetime, walkingMeters <= entry.walkingMeters + 1 else {
            return .unknown
        }
        let inWalk = entry.places.filter { $0.walkingMeters <= walkingMeters }
        if inWalk.isEmpty { return .deadSpot }
        let wanted = inWalk.filter { !$0.foodTypes.contains { excluded.contains($0) } }
        return wanted.isEmpty ? .unwanted : .promising(count: wanted.count)
    }

    /// Records every food place within `walkingMeters` of the charger.
    func record(_ items: [MKMapItem], for charger: ChargerResult, walkingMeters: Double) {
        guard let id = charger.afdcStationID else { return }
        let location = charger.mapItem.location
        let places = items.compactMap { item -> Place? in
            let meters = location.distance(from: item.location)
            guard meters <= walkingMeters else { return nil }
            return Place(
                identifier: item.identifier?.rawValue,
                types: FoodType.types(ofName: item.name, category: item.pointOfInterestCategory).map(\.rawValue),
                walkingMeters: meters.rounded()
            )
        }
        entries[id] = Entry(checkedAt: Date(), walkingMeters: walkingMeters, places: places)
        persist()
    }

    private func persist() {
        let now = Date()
        entries = entries.filter { now.timeIntervalSince($0.value.checkedAt) < Self.lifetime }
        guard let data = try? JSONEncoder().encode(entries) else { return }
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
    }
}
