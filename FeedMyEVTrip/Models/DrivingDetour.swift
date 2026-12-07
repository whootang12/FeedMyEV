import Foundation

/// How many extra driving minutes a route stop may add, compared with driving
/// straight to the destination.
enum DrivingDetour {
    /// Kept from the earlier "Maximum added detour" setting so a choice carries over.
    static let storageKey = "route.maximumDetour"
    static let defaultMinutes = 5.0
    static let choices: [Double] = [3, 5, 10, 15]

    /// A stored detour that is no longer a choice, such as the former 20, 30,
    /// or 45 minutes, becomes the longest choice it doesn't exceed.
    static func migrate(defaults: UserDefaults = .standard) {
        guard let stored = defaults.object(forKey: storageKey) as? Double, !choices.contains(stored) else { return }
        defaults.set(choices.last { $0 <= stored } ?? choices[0], forKey: storageKey)
    }

    static func title(_ minutes: Double) -> String { "\(Int(minutes)) minutes" }
}
