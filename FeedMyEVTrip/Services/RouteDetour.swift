import Foundation

/// Distances are in meters along the selected polyline. Nearby stops share
/// endpoints so a batch can reuse the same uninterrupted driving estimate.
struct RouteDetour: Hashable {
    let start: Double
    let end: Double

    init(along: Double, length: Double) {
        let spacing = 8_000.0
        let center = (along / spacing).rounded() * spacing
        start = max(0, center - 12_000)
        end = min(length, center + 12_000)
    }

    func arrival(length: Double, routeSeconds: Double, routeMeters: Double,
                 approachSeconds: Double, approachMeters: Double) -> (minutes: Double, miles: Double) {
        // MapKit gives a total ETA but no per-step times. Estimate only the
        // prefix before the approach, using the same scale as the orange line.
        let fraction = start / length
        return ((fraction * routeSeconds + approachSeconds) / 60,
                (fraction * routeMeters + approachMeters) / 1609.344)
    }

    static func minutes(approach: Double, departure: Double, uninterrupted: Double) -> Double {
        max(0, (approach + departure - uninterrupted) / 60)
    }
}
