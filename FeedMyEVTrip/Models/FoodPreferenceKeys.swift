import MapKit

enum FoodPreferenceKeys {
    static let maximumWalkingMinutes = "food.maximumWalkingMinutes"
    static let includesRestaurants = "food.includesRestaurants"
    static let includesCafes = "food.includesCafes"
    static let includesBakeries = "food.includesBakeries"

    /// Straight-line walking pace used for walking limits and estimates.
    static let walkingMetersPerMinute: Double = 80

    static func categories(restaurants: Bool, cafes: Bool, bakeries: Bool) -> [MKPointOfInterestCategory] {
        var categories: [MKPointOfInterestCategory] = []
        if restaurants { categories.append(.restaurant) }
        if cafes { categories.append(.cafe) }
        if bakeries { categories.append(.bakery) }
        return categories.isEmpty ? [.restaurant] : categories
    }
}
