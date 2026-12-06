import CoreLocation
import Foundation
import SwiftData

@Model
final class SavedRestaurantLocation {
    var id: UUID
    var name: String
    var address: String
    var latitude: Double
    var longitude: Double
    var mapItemIdentifier: String?
    var note: String
    var savedAt: Date

    init(
        name: String,
        address: String,
        latitude: Double,
        longitude: Double,
        mapItemIdentifier: String? = nil,
        note: String = ""
    ) {
        id = UUID()
        self.name = name
        self.address = address
        self.latitude = latitude
        self.longitude = longitude
        self.mapItemIdentifier = mapItemIdentifier
        self.note = note
        savedAt = Date()
    }

    func matches(placeIdentifier: String?, latitude: Double, longitude: Double) -> Bool {
        Self.matches(
            savedIdentifier: mapItemIdentifier,
            savedLocation: CLLocation(latitude: self.latitude, longitude: self.longitude),
            placeIdentifier: placeIdentifier,
            placeLocation: CLLocation(latitude: latitude, longitude: longitude)
        )
    }

    static func matches(
        savedIdentifier: String?,
        savedLocation: CLLocation,
        placeIdentifier: String?,
        placeLocation: CLLocation
    ) -> Bool {
        if let savedIdentifier, let placeIdentifier, savedIdentifier == placeIdentifier {
            return true
        }
        return savedLocation.distance(from: placeLocation) <= 20
    }
}
