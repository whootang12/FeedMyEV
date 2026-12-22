import Foundation

@main
struct RouteSearchCoverageChecks {
    static func main() {
        let counts = RouteSearchCoverage(matched: 3, foodPending: 20, drivingPending: 4,
                                         noFood: 8, outsideWindow: 2, overDetour: 5)
        precondition(counts.total == 42 && counts.checked == 18 && counts.unchecked == 24)
        precondition(counts.shouldContinue(distinctFoodStops: 2, additionalBatches: 0, paused: false))
        precondition(counts.shouldContinue(distinctFoodStops: 5, additionalBatches: 1, paused: false,
                                          previousUnchecked: 30))
        precondition(!counts.shouldContinue(distinctFoodStops: 6, additionalBatches: 0, paused: false))
        precondition(!counts.shouldContinue(distinctFoodStops: 2, additionalBatches: 2, paused: false))
        precondition(!counts.shouldContinue(distinctFoodStops: 2, additionalBatches: 0, paused: true))
        precondition(!counts.shouldContinue(distinctFoodStops: 2, additionalBatches: 1, paused: false,
                                           previousUnchecked: 24))
        precondition(!RouteSearchCoverage(matched: 2).shouldContinue(
            distinctFoodStops: 2, additionalBatches: 0, paused: false))
        // Learning food results is progress even if driving remains pending.
        precondition(RouteSearchCoverage(foodPending: 4, drivingPending: 20).shouldContinue(
            distinctFoodStops: 2, additionalBatches: 1, paused: false,
            previousUnchecked: 24, previousFoodPending: 20))
        precondition(!RouteSearchCoverage(foodPending: 4, drivingPending: 20).shouldContinue(
            distinctFoodStops: 2, additionalBatches: 1, paused: false,
            previousUnchecked: 24, previousFoodPending: 4))
        precondition(RouteSearchCoverage(noFood: 3).summary(walkingMinutes: 5).contains("Show other chargers"))
        // Many chargers sharing just two lead restaurants must not stop continuation.
        precondition(RouteSearchCoverage(matched: 10, drivingPending: 5).shouldContinue(
            distinctFoodStops: 2, additionalBatches: 0, paused: false))
        let summary = counts.summary(walkingMinutes: 5)
        for text in ["18 of 42", "3 qualify", "Food still to check: 20", "Driving time still to check: 4",
                     "5-minute walk: 8", "stop window: 2", "detour limit: 5", "Show other chargers"] {
            precondition(summary.contains(text), "Missing summary: \(text)")
        }
        precondition(!RouteSearchCoverage().summary(walkingMinutes: 5).contains("still to check"))
        print("Route search coverage checks passed")
    }
}
