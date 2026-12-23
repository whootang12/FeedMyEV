import Foundation

@main
struct RouteDetourChecks {
    static func main() {
        let section = RouteDetour(along: 81_000, length: 200_000)
        precondition(section.start == 68_000 && section.end == 92_000)
        precondition(section == RouteDetour(along: 82_000, length: 200_000))
        precondition(RouteDetour(along: 500, length: 200_000).start == 0)
        precondition(RouteDetour(along: 199_000, length: 200_000).end == 200_000)
        let short = RouteDetour(along: 3_000, length: 7_000)
        precondition(short.start == 0 && short.end == 7_000)
        let arrival = section.arrival(length: 200_000, routeSeconds: 12_000, routeMeters: 200_000,
                                      approachSeconds: 900, approachMeters: 14_000)
        precondition(arrival.minutes == 83)
        precondition(abs(arrival.miles * 1609.344 - 82_000) < 0.001)
        // Traffic or a different road elsewhere on the trip cannot add to this stop.
        precondition(RouteDetour.minutes(approach: 600, departure: 660, uninterrupted: 1020) == 4)
        precondition(RouteDetour.minutes(approach: 600, departure: 660, uninterrupted: 960) == 5)
        precondition(RouteDetour.minutes(approach: 600, departure: 661, uninterrupted: 960) > 5)
        precondition(RouteDetour.minutes(approach: 600, departure: 660, uninterrupted: 1300) == 0)
        print("Route detour checks passed")
    }
}
