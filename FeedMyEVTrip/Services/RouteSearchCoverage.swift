import Foundation

/// Counts candidate chargers, not restaurant cards. Several chargers may
/// share one restaurant-led result.
struct RouteSearchCoverage {
    var matched = 0
    var foodPending = 0
    var drivingPending = 0
    var noFood = 0
    var outsideWindow = 0
    var overDetour = 0

    var unchecked: Int { foodPending + drivingPending }
    var checked: Int { matched + noFood + outsideWindow + overDetour }
    var total: Int { checked + unchecked }

    func summary(walkingMinutes: Int) -> String {
        var parts = ["\(checked) of \(total) candidate chargers checked; \(matched) qualify."]
        if foodPending > 0 { parts.append("Food still to check: \(foodPending).") }
        if drivingPending > 0 { parts.append("Driving time still to check: \(drivingPending).") }
        if noFood > 0 { parts.append("No matching food within a \(walkingMinutes)-minute walk: \(noFood).") }
        if outsideWindow > 0 { parts.append("Outside your stop window: \(outsideWindow).") }
        if overDetour > 0 { parts.append("Over your driving detour limit: \(overDetour).") }
        if unchecked + noFood + outsideWindow + overDetour > 0 { parts.append("Use Show other chargers to see pending and excluded chargers on the map.") }
        return parts.joined(separator: " ")
    }

    /// Each additional batch allows at most 16 fresh food lookups and ten
    /// driving checks. Never automatically repeat a batch that made no progress.
    func shouldContinue(distinctFoodStops: Int, additionalBatches: Int, paused: Bool,
                        previousUnchecked: Int? = nil, previousFoodPending: Int? = nil) -> Bool {
        distinctFoodStops < 6 && additionalBatches < 2 && unchecked > 0 && !paused
            && ((previousUnchecked.map { unchecked < $0 } ?? true)
                || (previousFoodPending.map { foodPending < $0 } ?? false))
    }
}
