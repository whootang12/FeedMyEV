import Foundation

enum FoodPreferenceKeys {
    static let maximumWalkingMinutes = "food.maximumWalkingMinutes"
    static let defaultWalkingMinutes = 5
    static let walkingMinuteChoices = [5, 10, 15]

    /// A stored walk that is no longer a choice, such as the former 20 minutes,
    /// becomes the longest choice.
    static func migrateWalkingMinutes(defaults: UserDefaults = .standard) {
        guard let stored = defaults.object(forKey: maximumWalkingMinutes) as? Int,
              !walkingMinuteChoices.contains(stored) else { return }
        defaults.set(walkingMinuteChoices.last!, forKey: maximumWalkingMinutes)
    }

    /// Straight-line walking pace used for walking limits and estimates.
    static let walkingMetersPerMinute: Double = 80
}
