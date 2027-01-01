import MapKit
import Combine

/// A place to eat within walking distance of a stop's charger.
struct StopFood: Identifiable {
    /// How well a place matches what the person likes. Higher is better.
    enum Match: Int, Comparable {
        case preferredType, savedChain, savedPlace

        static func < (lhs: Match, rhs: Match) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    let mapItem: MKMapItem
    let walkingMeters: CLLocationDistance
    let match: Match

    var id: String {
        let coordinate = mapItem.location.coordinate
        return "\(coordinate.latitude):\(coordinate.longitude):\(mapItem.name ?? "")"
    }
    var name: String { mapItem.name ?? "Food option" }
    var walkingMinutes: Int {
        max(1, Int(ceil(walkingMeters / FoodPreferenceKeys.walkingMetersPerMinute)))
    }

    /// Whether two results are the same restaurant: the same Apple Maps place,
    /// or the same name within 50 m when either has no place ID.
    func isSamePlace(as other: StopFood) -> Bool {
        if let id = mapItem.identifier, let otherID = other.mapItem.identifier { return id == otherID }
        return name.localizedCaseInsensitiveCompare(other.name) == .orderedSame
            && mapItem.location.distance(from: other.mapItem.location) <= 50
    }

    /// Best match first, then the shortest walk.
    static func ordered(_ food: [StopFood]) -> [StopFood] {
        food.sorted {
            $0.match != $1.match ? $0.match > $1.match : $0.walkingMeters < $1.walkingMeters
        }
    }

    /// Food within the walking limit of `location` that the person would want,
    /// best first. Excluded and hidden places are left out.
    static func matching(near location: CLLocation, from items: [MKMapItem], taste: FoodTaste) -> [StopFood] {
        var food: [StopFood] = []
        for item in items {
            let meters = location.distance(from: item.location)
            guard meters <= taste.maximumWalkingMeters, let match = taste.match(for: item) else { continue }
            // The same place can come from the food lookup and a liked-restaurant search.
            if let existing = food.firstIndex(where: {
                $0.mapItem.location.distance(from: item.location) <= 20
                    && ($0.name == (item.name ?? "Food option") || item.identifier != nil && $0.mapItem.identifier == item.identifier)
            }) {
                if match > food[existing].match {
                    food[existing] = StopFood(mapItem: food[existing].mapItem, walkingMeters: meters, match: match)
                }
                continue
            }
            food.append(StopFood(mapItem: item, walkingMeters: meters, match: match))
        }
        return ordered(food)
    }
}

struct RouteStop: Identifiable {
    /// Where the stop is: on a drive, or in an area the person searched.
    enum Placement {
        case route(arrivalMinutes: Double, arrivalMiles: Double, detourMinutes: Double)
        case nearby(meters: CLLocationDistance)
    }

    var id: UUID { charger.id }
    let charger: ChargerResult
    let placement: Placement
    /// Places to eat within the walking limit, best match first.
    let food: [StopFood]
    var bestFood: StopFood? { food.first }

    var summary: String {
        switch placement {
        case let .route(arrivalMinutes, arrivalMiles, detourMinutes):
            "\(Int(arrivalMinutes.rounded())) min ahead · \(Int(arrivalMiles.rounded())) mi · +\(Int(detourMinutes.rounded(.up))) min detour"
        case let .nearby(meters):
            "\(Self.milesDescription(meters)) from the search center"
        }
    }

    static func milesDescription(_ meters: CLLocationDistance) -> String {
        let miles = meters / 1_609.344
        return "\(miles.formatted(.number.precision(.fractionLength(miles < 10 ? 1 : 0)))) mi"
    }

    /// What breaks ties between stops with equally good food: detour on a
    /// route, distance from the search center nearby.
    fileprivate var cost: Double {
        switch placement {
        case let .route(_, _, detourMinutes): detourMinutes
        case let .nearby(meters): meters
        }
    }

    /// The same stop with only the food that passes `keep`.
    func keepingFood(where keep: (StopFood) -> Bool) -> RouteStop {
        RouteStop(charger: charger, placement: placement, food: food.filter(keep))
    }

    /// Stops with the best-matching food first. Detour or distance breaks ties.
    static func ranked(_ stops: [RouteStop]) -> [RouteStop] {
        stops.sorted { lhs, rhs in
            let lhsMatch = lhs.bestFood?.match.rawValue ?? -1
            let rhsMatch = rhs.bestFood?.match.rawValue ?? -1
            return lhsMatch != rhsMatch ? lhsMatch > rhsMatch : lhs.cost < rhs.cost
        }
    }
}

/// What the person likes to eat, copied from settings and saved restaurants
/// so a search doesn't depend on SwiftData objects.
struct FoodTaste {
    struct SavedPlace {
        let name: String
        let address: String
        let location: CLLocation
        let identifier: String?

        init(_ saved: SavedRestaurantLocation) {
            name = saved.name
            address = saved.address
            location = CLLocation(latitude: saved.latitude, longitude: saved.longitude)
            identifier = saved.mapItemIdentifier
        }

        func matches(_ item: MKMapItem) -> Bool {
            SavedRestaurantLocation.matches(
                savedIdentifier: identifier,
                savedLocation: location,
                placeIdentifier: item.identifier?.rawValue,
                placeLocation: item.location
            )
        }

        var mapItem: MKMapItem {
            let item = MKMapItem(location: location, address: MKAddress(fullAddress: address, shortAddress: nil))
            item.name = name
            return item
        }
    }

    let maximumWalkingMeters: CLLocationDistance
    let savedChainNames: [String]
    let savedPlaces: [SavedPlace]
    var exclusions: FoodExclusions = .none

    /// How well a place matches, or nil when it should be left out. A saved
    /// place is always kept. A hidden chain is always left out otherwise. A
    /// saved chain is kept even if its food type is turned off.
    func match(for item: MKMapItem) -> StopFood.Match? {
        if HiddenLocations.shared.contains(item) { return nil }
        if savedPlaces.contains(where: { $0.matches(item) }) { return .savedPlace }
        if exclusions.isHidden(item.name) { return nil }
        if savedChainNames.contains(where: { SavedRestaurantChain.matches(chainName: $0, placeName: item.name) }) {
            return .savedChain
        }
        if exclusions.isExcludedByType(item) { return nil }
        return .preferredType
    }

    /// The person's current food preferences, with saved chains newest first.
    static func current(
        savedChains: [SavedRestaurantChain],
        savedPlaces: [SavedRestaurantLocation],
        defaults: UserDefaults = .standard
    ) -> FoodTaste {
        let minutes = defaults.object(forKey: FoodPreferenceKeys.maximumWalkingMinutes) as? Int ?? FoodPreferenceKeys.defaultWalkingMinutes
        return FoodTaste(
            maximumWalkingMeters: Double(minutes) * FoodPreferenceKeys.walkingMetersPerMinute,
            savedChainNames: savedChains.sorted { $0.savedAt > $1.savedAt }.map(\.name),
            savedPlaces: savedPlaces.map { SavedPlace($0) },
            exclusions: .current(defaults: defaults)
        )
    }
}

struct RouteEndpoint {
    var query: String
    var place: SearchPlace?
    var subtitle: String?
    var isCurrent = false

    static let current = RouteEndpoint(query: "", isCurrent: true)
    var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// What a route search needs to keep going after its first results, or to
/// search the same drive again with a different window.
struct RouteSearchContext {
    let origin: MKMapItem
    let destination: MKMapItem
    let destinationName: String
    let route: MKRoute
    let window: StopWindow
    let maximumDetour: Double
    let taste: FoodTaste

    var windowTotal: Double {
        window.unit == .minutes ? route.expectedTravelTime / 60 : route.distance / 1609.344
    }

    /// The same drive with a different window, detour, or food taste.
    func with(window: StopWindow, maximumDetour: Double, taste: FoodTaste) -> RouteSearchContext {
        RouteSearchContext(origin: origin, destination: destination, destinationName: destinationName,
                           route: route, window: window, maximumDetour: maximumDetour, taste: taste)
    }
}

/// A charger in the stop window that isn't a result yet, and why.
struct RouteCharger: Identifiable {
    enum Status {
        /// Food near it hasn't been looked up.
        case foodNotChecked
        /// It has food, but its driving time hasn't been checked.
        case drivingNotChecked
        /// Nothing the person would want is within a walk.
        case noFood
        /// Driving there arrives before or after the stop window.
        case outsideWindow(arrivalMinutes: Double, arrivalMiles: Double)
        /// It fits the window, but adds more driving than the detour limit.
        case overDetour(detourMinutes: Double)
    }

    var id: UUID { charger.id }
    let charger: ChargerResult
    /// Distance from the route or nearby search center.
    let offset: CLLocationDistance
    var status: Status
    var food: [StopFood] = []
    /// Liked restaurants found before the food lookup.
    var anchorFood: [MKMapItem] = []

    var needsCheck: Bool {
        switch status {
        case .foodNotChecked, .drivingNotChecked: true
        default: false
        }
    }
}

struct RouteStopResults {
    let context: RouteSearchContext
    let stopSegment: MKPolyline
    var stops: [RouteStop]
    /// Every other charger in the stop window, so all of them can be shown
    /// and the unchecked ones checked later.
    var otherChargers: [RouteCharger]
    /// Notes that don't change as more chargers are checked.
    var notes: [String]
    /// Avoid automatic retries after incomplete or throttled requests.
    var automaticChecksPaused = false

    var route: MKRoute { context.route }
    var destinationName: String { context.destinationName }
    var startCoordinate: CLLocationCoordinate2D { context.origin.location.coordinate }
    var destinationCoordinate: CLLocationCoordinate2D { context.destination.location.coordinate }

    var windowDescription: String {
        let window = context.window
        let range = window.unit == .minutes
            ? "\(Int(window.lower))–\(Int(window.upper)) minutes"
            : "\(Int(window.lower))–\(Int(window.upper)) miles"
        return "\(range) ahead · Max detour \(Int(context.maximumDetour)) min"
    }

    var coverage: RouteSearchCoverage {
        var counts = RouteSearchCoverage(matched: stops.count)
        for charger in otherChargers {
            switch charger.status {
            case .foodNotChecked: counts.foodPending += 1
            case .drivingNotChecked: counts.drivingPending += 1
            case .noFood: counts.noFood += 1
            case .outsideWindow: counts.outsideWindow += 1
            case .overDetour: counts.overDetour += 1
            }
        }
        return counts
    }

    var uncheckedCount: Int { coverage.unchecked }

    var distinctFoodStopCount: Int {
        var leads: [StopFood] = []
        for food in stops.compactMap(\.bestFood) where !leads.contains(where: { $0.isSamePlace(as: food) }) {
            leads.append(food)
        }
        return leads.count
    }

    var notice: String {
        let walkMinutes = Int((context.taste.maximumWalkingMeters / FoodPreferenceKeys.walkingMetersPerMinute).rounded())
        return ([coverage.summary(walkingMinutes: walkMinutes),
                 "Driving estimates can change. Detours exclude charging and meal time."] + notes)
            .joined(separator: " ")
    }

    /// The same results with only the food that passes `keep`. A stop left
    /// with no food is dropped unless `keepsStop` says otherwise.
    func keepingFood(where keep: (StopFood) -> Bool, keepsStop: (RouteStop) -> Bool) -> RouteStopResults {
        var copy = self
        let kept = stops.map { $0.keepingFood(where: keep) }
        copy.stops = kept.filter { !$0.food.isEmpty || keepsStop($0) }
        // A stop left without food stays on the map as a charger without food.
        let dropped = kept.filter { $0.food.isEmpty && !keepsStop($0) }
            .map { RouteCharger(charger: $0.charger, offset: 0, status: .noFood) }
        copy.otherChargers = otherChargers.map { other in
            var other = other
            other.food = other.food.filter(keep)
            return other
        } + dropped
        return copy
    }
}

enum StopWindowUnit: String, CaseIterable, Identifiable {
    case minutes = "Minutes", miles = "Miles"
    var id: String { rawValue }
}

struct StopWindow {
    let unit: StopWindowUnit
    let lower: Double
    let upper: Double

    func contains(minutes: Double, miles: Double) -> Bool {
        (lower...upper).contains(unit == .minutes ? minutes : miles)
    }
}

/// Distances along the road geometry, rather than distance from the route's origin.
struct RouteGeometry {
    let points: [MKMapPoint]
    let distances: [Double]
    var length: Double { distances.last ?? 0 }

    init(polyline: MKPolyline) {
        points = Array(UnsafeBufferPointer(start: polyline.points(), count: polyline.pointCount))
        var accumulated = [0.0]
        for index in 1..<max(1, points.count) {
            accumulated.append(accumulated.last! + points[index - 1].distance(to: points[index]))
        }
        distances = accumulated
    }

    func coordinate(at distance: Double) -> CLLocationCoordinate2D {
        guard let first = points.first else { return CLLocationCoordinate2D() }
        guard points.count > 1 else { return first.coordinate }
        let target = min(max(distance, 0), length)
        for index in 1..<points.count where distances[index] >= target {
            let span = distances[index] - distances[index - 1]
            let fraction = span > 0 ? (target - distances[index - 1]) / span : 0
            return MKMapPoint(
                x: points[index - 1].x + (points[index].x - points[index - 1].x) * fraction,
                y: points[index - 1].y + (points[index].y - points[index - 1].y) * fraction
            ).coordinate
        }
        return points.last!.coordinate
    }

    func stopSegment(_ window: StopWindow, total: Double) -> MKPolyline {
        let start = length * max(0, window.lower / total)
        let end = length * min(1, window.upper / total)
        var coordinates = [coordinate(at: start)]
        for index in points.indices where distances[index] > start && distances[index] < end {
            coordinates.append(points[index].coordinate)
        }
        coordinates.append(coordinate(at: end))
        return MKPolyline(coordinates: coordinates, count: coordinates.count)
    }

    /// Compare evenly spaced points in travel order, so a reverse-direction
    /// route or a shortcut cannot win just by touching the same endpoints.
    func matchingRoute(in routes: [MKRoute], section: RouteDetour) -> MKRoute? {
        let span = section.end - section.start
        let samples = (0...24).map { MKMapPoint(coordinate(at: section.start + span * Double($0) / 24)) }
        var best: (route: MKRoute, error: Double)?
        for route in routes {
            let candidate = RouteGeometry(polyline: route.polyline)
            guard candidate.length > 0 else { continue }
            var error = 0.0
            for (index, point) in samples.enumerated() {
                let other = candidate.coordinate(at: candidate.length * Double(index) / 24)
                error = max(error, point.distance(to: MKMapPoint(other)))
            }
            if error <= 250 && error < (best?.error ?? .infinity) {
                best = (route, error)
            }
        }
        return best?.route
    }

    func projection(of coordinate: CLLocationCoordinate2D) -> (along: Double, offset: Double) {
        let point = MKMapPoint(coordinate)
        var best = (along: 0.0, offset: Double.infinity)
        guard points.count > 1 else { return best }
        for index in 1..<points.count {
            let a = points[index - 1], b = points[index]
            let dx = b.x - a.x, dy = b.y - a.y
            let squared = dx * dx + dy * dy
            let fraction = squared > 0 ? min(1, max(0, ((point.x - a.x) * dx + (point.y - a.y) * dy) / squared)) : 0
            let projected = MKMapPoint(x: a.x + dx * fraction, y: a.y + dy * fraction)
            let offset = point.distance(to: projected)
            if offset < best.offset {
                best = (distances[index - 1] + fraction * (distances[index] - distances[index - 1]), offset)
            }
        }
        return best
    }
}

/// Feed identity belongs to the restaurant. A saved charger without food
/// still gets its own row. Keep earlier rows and their charger when adding a batch.
struct RestaurantResult: Identifiable {
    let stop: RouteStop
    let food: StopFood?
    var additionalChargers = 0

    var id: String {
        guard let food else { return "charger:" + stop.id.uuidString }
        return "food:" + (food.mapItem.identifier?.rawValue ?? food.id)
    }

    static func feed(_ stops: [RouteStop], keeping previous: [Self] = []) -> [Self] {
        let byID = Dictionary(uniqueKeysWithValues: stops.map { ($0.id, $0) })
        var rows: [Self] = []
        var byName: [String: [Int]] = [:]
        var byPlace: [String: Int] = [:]
        var saved = Set<UUID>()
        func add(_ stop: RouteStop, _ food: StopFood?) {
            guard let food else {
                if saved.insert(stop.id).inserted { rows.append(Self(stop: stop, food: nil)) }
                return
            }
            let name = food.name.lowercased()
            let placeID = food.mapItem.identifier?.rawValue
            if let index = placeID.flatMap({ byPlace[$0] }) ?? byName[name]?.first(where: {
                rows[$0].food?.isSamePlace(as: food) == true
            }) {
                if rows[index].stop.id != stop.id { rows[index].additionalChargers += 1 }
                return
            }
            if let placeID { byPlace[placeID] = rows.count }
            byName[name, default: []].append(rows.count)
            rows.append(Self(stop: stop, food: food))
        }
        for row in previous {
            guard let stop = byID[row.stop.id] else { continue }
            if let food = row.food {
                if let current = stop.food.first(where: { $0.isSamePlace(as: food) }) { add(stop, current) }
            } else if stop.food.isEmpty { add(stop, nil) }
        }
        let byCost = stops.sorted { $0.cost < $1.cost }
        for match in [StopFood.Match.savedPlace, .savedChain, .preferredType] {
            for stop in byCost {
                for food in stop.food where food.match == match { add(stop, food) }
            }
        }
        for stop in stops where stop.food.isEmpty { add(stop, nil) }
        return rows
    }
}

/// Food-first results for an area the person searched, rather than a drive.
struct NearbyStopResults {
    var stops: [RouteStop]
    var otherChargers: [RouteCharger]
    let taste: FoodTaste
    var pending: [RouteCharger]
    let notes: [String]
    var notice: String {
        let excluded = otherChargers.filter { !$0.needsCheck }.count
        let counts = "\(pending.count) \(pending.count == 1 ? "charger" : "chargers") left to check · \(excluded) without matching food."
        return ([counts] + notes).joined(separator: " ")
    }

    mutating func applyFood(_ food: [StopFood], to id: UUID) {
        pending.removeAll { $0.id == id }
        if let index = stops.firstIndex(where: { $0.id == id }) {
            let stop = stops[index]
            stops[index] = RouteStop(charger: stop.charger, placement: stop.placement, food: food)
            return
        }
        guard let index = otherChargers.firstIndex(where: { $0.id == id }) else { return }
        if food.isEmpty {
            otherChargers[index].status = .noFood
        } else {
            let other = otherChargers.remove(at: index)
            let stop = RouteStop(charger: other.charger, placement: .nearby(meters: other.offset), food: food)
            stops = RouteStop.ranked(stops + [stop])
        }
    }

    func keepingFood(where keep: (StopFood) -> Bool, keepsStop: (RouteStop) -> Bool) -> NearbyStopResults {
        var copy = self
        copy.stops = stops.compactMap { stop in
            let updated = stop.keepingFood(where: keep)
            if !updated.food.isEmpty || keepsStop(updated) { return updated }
            copy.otherChargers.append(RouteCharger(charger: stop.charger, offset: stop.cost, status: .noFood))
            return nil
        }
        return copy
    }
}

@MainActor
final class RouteStopService: ObservableObject {
    @Published var progress = "Calculating route…"
    private let places = MapSearchService()
    private let foodIndex = ChargerFoodIndex.shared
    private var activeDirections: MKDirections?

    func cancel() {
        places.cancelActiveSearch()
        activeDirections?.cancel()
        activeDirections = nil
    }

    /// Chargers farther than this from the route aren't considered.
    private let corridorWidth: CLLocationDistance = 8_000
    /// Most food lookups per search, to stay inside Apple Maps request limits.
    private let foodLookupLimit = 16
    /// Most stops that get driving-time checks, not counting saved chargers.
    private let drivingCheckLimit = 10
    /// Saved chains searched by name along the route, and route pieces per chain.
    private let chainSearchLimit = 4
    private let chainRegionLimit = 3

    private struct Candidate {
        let charger: ChargerResult
        /// Distance from the route, or from the center of a nearby search.
        let offset: CLLocationDistance
        var isSaved = false
        /// Liked food found before the food lookup: saved places and chain matches.
        var anchorFood: [MKMapItem] = []
        var food: [StopFood] = []
        var foodChecked = false
        /// Why a driving check turned it down.
        var drive: RouteCharger.Status?

        init(charger: ChargerResult, offset: CLLocationDistance, isSaved: Bool = false) {
            self.charger = charger
            self.offset = offset
            self.isSaved = isSaved
        }

        init(_ other: RouteCharger) {
            charger = other.charger
            offset = other.offset
            anchorFood = other.anchorFood
            food = other.food
            switch other.status {
            case .foodNotChecked:
                foodChecked = false
            case .drivingNotChecked, .noFood:
                foodChecked = true
            case .outsideWindow, .overDetour:
                foodChecked = true
                drive = other.status
            }
        }

        /// How it stands for a route that didn't make it a result.
        var routeCharger: RouteCharger {
            let status: RouteCharger.Status
            if let drive {
                status = drive
            } else if !food.isEmpty {
                status = .drivingNotChecked
            } else if foodChecked {
                status = .noFood
            } else {
                status = .foodNotChecked
            }
            return RouteCharger(charger: charger, offset: offset, status: status, food: food, anchorFood: anchorFood)
        }
    }

    private struct FoodCheck {
        var incomplete = false
        var throttled = false
        var checkedSpots = 0
        var totalSpots = 0
        /// Spots skipped because the food index knows they have no food.
        var knownDeadSpots = 0
    }

    private func resolve(_ endpoint: RouteEndpoint, location: CLLocation?, role: String) async throws -> MKMapItem {
        if endpoint.isCurrent {
            guard let location else { throw RouteFailure.message("Enter a \(role) or enable location access.") }
            return MKMapItem(location: location, address: nil)
        }
        if let place = endpoint.place { return place.mapItem }
        guard let found = try await places.resolveDestination(endpoint.trimmedQuery) else {
            throw RouteFailure.message("Couldn’t find your \(role).")
        }
        return found.mapItem
    }

    func routeOptions(origin: RouteEndpoint, location: CLLocation?, destination: RouteEndpoint,
                      window: StopWindow, maximumDetour: Double,
                      taste: FoodTaste) async throws -> [RouteSearchContext] {
        progress = "Finding your route…"
        let start = try await resolve(origin, location: location, role: "starting place")
        let end = try await resolve(destination, location: location, role: "destination")
        let routes = try await drivingRoutes(from: start, to: end, alternatives: true)
        return routes.map { route in
            RouteSearchContext(origin: start, destination: end,
                               destinationName: destination.isCurrent ? "My location" : (end.name ?? destination.trimmedQuery),
                               route: route, window: window, maximumDetour: maximumDetour, taste: taste)
        }
    }

    /// Searches a drive whose route is already known, such as the same drive
    /// again with a different stop window.
    func search(_ context: RouteSearchContext, savedChargers: [ChargerResult]) async throws -> RouteStopResults {
        progress = "Loading charger catalog…"
        let catalog = try await AFDCChargerProvider.shared.loadChargers()
        try Task.checkCancellation()
        let route = context.route
        let window = context.window
        let taste = context.taste
        let geometry = RouteGeometry(polyline: route.polyline)
        let total = context.windowTotal
        guard total > window.lower, geometry.length > 0 else {
            throw RouteFailure.message("Your destination is before this stop window. Choose an earlier window.")
        }
        // Broad time-window sampling is approximate. Actual driving routes validate each result below.
        let lowerFraction = max(0, window.lower / total - (window.unit == .minutes ? 0.12 : 0.02))
        let upperFraction = min(1, window.upper / total + (window.unit == .minutes ? 0.12 : 0.02))
        let start = geometry.length * lowerFraction
        let end = geometry.length * upperFraction
        let walk = taste.maximumWalkingMeters
        var notes: [String] = []

        // 1. Chargers in the stop window. The edge is one walk wider than the
        // corridor, so a charger beside a liked restaurant at the edge counts.
        progress = "Finding chargers along your route…"
        let padding = (corridorWidth + walk) * MKMapPointsPerMeterAtLatitude(route.polyline.coordinate.latitude)
        let bounds = route.polyline.boundingMapRect.insetBy(dx: -padding, dy: -padding)
        var savedCandidates: [ChargerResult] = []
        for saved in savedChargers {
            // Use the catalog's stable ID and current metadata for matching favorites.
            let charger = catalog.first(where: { $0.matches(saved) }) ?? saved
            if !savedCandidates.contains(where: { $0.matches(charger) }) { savedCandidates.append(charger) }
        }
        let compatibleSaved = savedCandidates.filter { $0.matchesChargerPreferences }
        var candidates: [Candidate] = catalog
            .filter { bounds.contains(MKMapPoint($0.coordinate)) && $0.matchesChargerPreferences }
            .filter { charger in !compatibleSaved.contains { $0.matches(charger) } }
            .compactMap { charger in
                let projection = geometry.projection(of: charger.coordinate)
                guard projection.along >= start, projection.along <= end,
                      projection.offset <= corridorWidth + walk else { return nil }
                return Candidate(charger: charger, offset: projection.offset)
            }

        // 2. Restaurants the person likes, found before looking at chargers.
        func inCorridor(_ item: MKMapItem) -> Bool {
            let projection = geometry.projection(of: item.location.coordinate)
            return projection.along >= start && projection.along <= end && projection.offset <= corridorWidth
        }
        for place in taste.savedPlaces where inCorridor(place.mapItem) {
            anchor(place.mapItem, in: &candidates, walk: walk)
        }
        let chains = Array(taste.savedChainNames.prefix(chainSearchLimit))
        if taste.savedChainNames.count > chains.count {
            notes.append("Searched along the route for \(chains.count) of your \(taste.savedChainNames.count) saved chains.")
        }
        let chainCheck = try await searchChains(
            chains,
            in: chains.isEmpty ? [] : regions(along: geometry, from: start, to: end),
            where: inCorridor,
            anchoringIn: &candidates,
            walk: walk,
            progressSuffix: "along your route"
        )

        // Without a liked restaurant, a charger must be inside the corridor.
        candidates.removeAll { $0.offset > corridorWidth && $0.anchorFood.isEmpty }

        // 3. Food near the chargers.
        let check = try await checkFood(for: &candidates, taste: taste, requestsPaused: chainCheck.throttled)
        let foodIncomplete = chainCheck.incomplete || check.incomplete

        // 4. Driving checks for the best food stops and every saved charger.
        var saved = compatibleSaved.map { Candidate(charger: $0, offset: 0, isSaved: true) }
        let checked = check.throttled
            ? (stops: [RouteStop](), failures: 0, throttled: true)
            : try await checkDriving(&candidates, saved: &saved, context: context)
        if foodIncomplete { notes.append("Some food checks didn’t finish, so results may be incomplete.") }
        if checked.throttled { notes.append("Apple Maps is limiting requests. Try More results later.") }
        if checked.failures > 0 { notes.append("Some driving estimates were unavailable; results may be incomplete.") }
        notes.append("Charger data: AFDC. U.S. public DC-fast stations; not live availability.")
        if let warning = AFDCChargerProvider.shared.warning { notes.append(warning) }
        return RouteStopResults(
            context: context,
            stopSegment: geometry.stopSegment(window, total: total),
            stops: RouteStop.ranked(checked.stops),
            otherChargers: candidates.map(\.routeCharger) + saved.map(\.routeCharger),
            notes: notes,
            automaticChecksPaused: foodIncomplete || checked.failures > 0 || checked.throttled
        )
    }

    /// Checks the next chargers the first search skipped: food near the
    /// closest unchecked ones, then driving time for the best food found.
    func checkMore(_ results: RouteStopResults) async throws -> RouteStopResults {
        var candidates = results.otherChargers.map(Candidate.init)
        let pending = candidates.indices.filter { !candidates[$0].foodChecked }
        var unchecked = pending.map { candidates[$0] }
        let check = try await checkFood(for: &unchecked, taste: results.context.taste)
        for (slot, index) in pending.enumerated() { candidates[index] = unchecked[slot] }
        var none: [Candidate] = []
        let checked = check.throttled
            ? (stops: [RouteStop](), failures: 0, throttled: true)
            : try await checkDriving(&candidates, saved: &none, context: results.context)
        var updated = results
        updated.stops = RouteStop.ranked(results.stops + checked.stops)
        updated.otherChargers = candidates.map(\.routeCharger)
        updated.automaticChecksPaused = check.incomplete || checked.failures > 0 || checked.throttled
        if checked.throttled {
            let note = "Apple Maps is limiting requests. Try More results later."
            if !updated.notes.contains(note) { updated.notes.append(note) }
        }
        if check.incomplete || checked.failures > 0,
           !updated.notes.contains(where: { $0.hasPrefix("Some") && $0.contains("didn’t finish") }) {
            updated.notes.insert("Some checks didn’t finish; try again to check the rest.", at: 0)
        }
        return updated
    }

    /// Publishes completed batches without holding back the first results.
    func continueSparseSearch(
        _ initial: RouteStopResults,
        onUpdate: (RouteStopResults) -> Void
    ) async throws {
        var results = initial
        var batches = 0
        var previousUnchecked: Int?
        var previousFoodPending: Int?
        while results.coverage.shouldContinue(
            distinctFoodStops: results.distinctFoodStopCount,
            additionalBatches: batches,
            paused: results.automaticChecksPaused,
            previousUnchecked: previousUnchecked,
            previousFoodPending: previousFoodPending
        ) {
            try Task.checkCancellation()
            previousUnchecked = results.uncheckedCount
            previousFoodPending = results.coverage.foodPending
            results = try await checkMore(results)
            try Task.checkCancellation()
            batches += 1
            onUpdate(results)
        }
    }

    /// Checks one charger the person opened: its food, from `food` when it
    /// was just looked up, then its driving time. It becomes a result when it
    /// has food and fits the window and detour limit.
    func check(_ chargerID: UUID, food: [MKMapItem]?, in results: RouteStopResults) async throws -> RouteStopResults {
        guard let index = results.otherChargers.firstIndex(where: { $0.id == chargerID }) else { return results }
        var candidate = Candidate(results.otherChargers[index])
        let taste = results.context.taste
        if !candidate.foodChecked {
            let items: [MKMapItem]
            if let food {
                items = food
            } else {
                progress = "Checking food near this charger…"
                let found = try await places.searchFood(around: candidate.charger.coordinate, radius: taste.maximumWalkingMeters)
                foodIndex.record(found.map(\.mapItem), for: candidate.charger, walkingMeters: taste.maximumWalkingMeters)
                items = found.map(\.mapItem)
            }
            candidate.food = StopFood.matching(
                near: candidate.charger.mapItem.location,
                from: items + candidate.anchorFood,
                taste: taste
            )
            candidate.foodChecked = true
        }
        var candidates = [candidate]
        var none: [Candidate] = []
        let checked = try await checkDriving(&candidates, saved: &none, context: results.context, limit: 1)
        if checked.throttled { throw MapSearchFailure.throttled }
        var updated = results
        updated.otherChargers.remove(at: index)
        if let stop = checked.stops.first {
            updated.stops = RouteStop.ranked(results.stops + [stop])
        } else {
            updated.otherChargers.insert(candidates[0].routeCharger, at: index)
        }
        return updated
    }

    /// Driving checks for every saved charger and the `limit` best food stops
    /// in `candidates`. Checked candidates that fit become stops; the others
    /// are marked with why they don't. Candidates that are results are
    /// removed from `candidates` and `saved`.
    private func checkDriving(
        _ candidates: inout [Candidate],
        saved: inout [Candidate],
        context: RouteSearchContext,
        limit: Int? = nil
    ) async throws -> (stops: [RouteStop], failures: Int, throttled: Bool) {
        let foodStops = candidates.indices.filter { !candidates[$0].food.isEmpty && candidates[$0].drive == nil }
            .sorted { lhsIndex, rhsIndex in
                let lhs = candidates[lhsIndex], rhs = candidates[rhsIndex]
                let lhsBest = lhs.food[0].match, rhsBest = rhs.food[0].match
                if lhsBest != rhsBest { return lhsBest > rhsBest }
                let lhsLiked = lhs.food.filter { $0.match != .preferredType }.count
                let rhsLiked = rhs.food.filter { $0.match != .preferredType }.count
                if lhsLiked != rhsLiked { return lhsLiked > rhsLiked }
                return lhs.offset < rhs.offset
            }
            .prefix(limit ?? drivingCheckLimit)
        let walk = context.taste.maximumWalkingMeters
        let total = saved.count + foodStops.count
        var stops: [RouteStop] = []
        var failures = 0
        var throttled = false
        var resultIDs: Set<UUID> = []

        let route = context.route
        let geometry = RouteGeometry(polyline: route.polyline)
        var baselines: [RouteDetour: TimeInterval] = [:]

        func waypoint(_ distance: Double) -> MKMapItem {
            if distance == 0 { return context.origin }
            if distance == geometry.length { return context.destination }
            let coordinate = geometry.coordinate(at: distance)
            return MKMapItem(location: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude),
                             address: nil)
        }

        func drive(_ candidate: inout Candidate, number: Int) async throws {
            try Task.checkCancellation()
            progress = "Checking driving time \(number) of \(total)…"
            let charger = candidate.charger
            do {
                let along = geometry.projection(of: charger.coordinate).along
                let section = RouteDetour(along: along, length: geometry.length)
                let before = waypoint(section.start)
                let after = waypoint(section.end)
                let first = try await drivingRoute(from: before, to: charger.mapItem)
                let (minutes, miles) = section.arrival(
                    length: geometry.length, routeSeconds: route.expectedTravelTime, routeMeters: route.distance,
                    approachSeconds: first.expectedTravelTime, approachMeters: first.distance
                )
                guard context.window.contains(minutes: minutes, miles: miles) else {
                    candidate.drive = .outsideWindow(arrivalMinutes: minutes, arrivalMiles: miles)
                    return
                }
                let uninterrupted: TimeInterval
                if section.start == 0 && section.end == geometry.length {
                    uninterrupted = route.expectedTravelTime
                } else if let cached = baselines[section] {
                    uninterrupted = cached
                } else {
                    let alternatives = try await drivingRoutes(from: before, to: after, alternatives: true)
                    // A faster parallel road is not the baseline for this stop.
                    guard let baseline = geometry.matchingRoute(in: alternatives, section: section) else {
                        failures += 1
                        return
                    }
                    uninterrupted = baseline.expectedTravelTime
                    baselines[section] = uninterrupted
                }
                let second = try await drivingRoute(from: charger.mapItem, to: after)
                let detour = RouteDetour.minutes(approach: first.expectedTravelTime,
                                                 departure: second.expectedTravelTime,
                                                 uninterrupted: uninterrupted)
                guard detour <= context.maximumDetour else {
                    candidate.drive = .overDetour(detourMinutes: detour)
                    return
                }
                if candidate.food.isEmpty && !candidate.foodChecked {
                    // Saved chargers are kept even without food; look it up now that they qualify.
                    do {
                        let found = try await places.searchFood(around: charger.coordinate, radius: walk)
                        foodIndex.record(found.map(\.mapItem), for: charger, walkingMeters: walk)
                        candidate.food = StopFood.matching(near: charger.mapItem.location, from: found.map(\.mapItem), taste: context.taste)
                        candidate.foodChecked = true
                    } catch MapSearchFailure.throttled {
                        throttled = true
                    } catch {
                        try Task.checkCancellation()
                        failures += 1
                    }
                }
                stops.append(RouteStop(
                    charger: charger,
                    placement: .route(arrivalMinutes: minutes, arrivalMiles: miles, detourMinutes: detour),
                    food: candidate.food
                ))
                resultIDs.insert(charger.id)
            } catch {
                try Task.checkCancellation()
                let ns = error as NSError
                if ns.domain == MKError.errorDomain && ns.code == MKError.Code.loadingThrottled.rawValue { throw MapSearchFailure.throttled }
                failures += 1
            }
        }

        var number = 0
        for index in saved.indices where !throttled {
            number += 1
            do { try await drive(&saved[index], number: number) }
            catch MapSearchFailure.throttled { throttled = true; break }
        }
        for index in foodStops where !throttled {
            number += 1
            do { try await drive(&candidates[index], number: number) }
            catch MapSearchFailure.throttled { throttled = true; break }
        }
        candidates.removeAll { resultIDs.contains($0.charger.id) }
        saved.removeAll { resultIDs.contains($0.charger.id) }
        return (stops, failures, throttled)
    }

    /// Chargers in `region` that have food the person would want within a
    /// walk, best food first. Saved chargers in the region are kept even
    /// without food.
    func findNearby(in region: MKCoordinateRegion, areaName: String,
                    savedChargers: [ChargerResult], taste: FoodTaste) async throws -> NearbyStopResults {
        progress = "Finding chargers near \(areaName)…"
        let found = try await AFDCChargerProvider.shared.chargers(in: region)
        try Task.checkCancellation()
        let compatible = found.filter { $0.matchesChargerPreferences }
        if found.isEmpty {
            throw RouteFailure.message("No chargers found near \(areaName).")
        }
        if compatible.isEmpty {
            throw RouteFailure.message("No chargers near \(areaName) match your charger preferences.")
        }

        let walk = taste.maximumWalkingMeters
        let center = CLLocation(latitude: region.center.latitude, longitude: region.center.longitude)
        var candidates = compatible.map { charger in
            Candidate(
                charger: charger,
                offset: center.distance(from: charger.mapItem.location),
                isSaved: savedChargers.contains { $0.matches(charger) }
            )
        }
        var notices: [String] = []

        // Restaurants the person likes in this area go first.
        let searchRegion = MKCoordinateRegion(
            center: region.center,
            span: MKCoordinateSpan(
                latitudeDelta: region.span.latitudeDelta + 2 * walk / 111_000,
                longitudeDelta: region.span.longitudeDelta
                    + 2 * walk / (111_000 * max(0.1, cos(region.center.latitude * .pi / 180)))
            )
        )
        for place in taste.savedPlaces where Self.region(searchRegion, contains: place.location.coordinate) {
            anchor(place.mapItem, in: &candidates, walk: walk)
        }
        let chains = Array(taste.savedChainNames.prefix(chainSearchLimit))
        if taste.savedChainNames.count > chains.count {
            notices.append("Searched this area for \(chains.count) of your \(taste.savedChainNames.count) saved chains.")
        }
        let chainCheck = try await searchChains(
            chains,
            in: chains.isEmpty ? [] : [searchRegion],
            where: { _ in true },
            anchoringIn: &candidates,
            walk: walk,
            progressSuffix: "near \(areaName)"
        )

        _ = try await checkFood(for: &candidates, taste: taste, requestsPaused: chainCheck.throttled)
        if chainCheck.incomplete { notices.append("Some saved chain searches didn’t finish.") }
        notices.append("Charger data: AFDC. U.S. public DC-fast stations; not live availability.")
        if let warning = AFDCChargerProvider.shared.warning { notices.append(warning) }

        let stops = candidates
            .filter { !$0.food.isEmpty || $0.isSaved }
            .map { RouteStop(charger: $0.charger, placement: .nearby(meters: $0.offset), food: $0.food) }
        let others = candidates.filter { $0.food.isEmpty && !$0.isSaved }.map(\.routeCharger)
        let pending = candidates.filter { !$0.foodChecked }.map { candidate in
            RouteCharger(charger: candidate.charger, offset: candidate.offset, status: .foodNotChecked,
                         anchorFood: candidate.anchorFood)
        }
        return NearbyStopResults(stops: RouteStop.ranked(stops), otherChargers: others,
                                 taste: taste, pending: pending, notes: notices)
    }

    /// Return only completed checks so a concurrent map selection is never overwritten.
    func checkMore(_ results: NearbyStopResults) async throws -> [UUID: [StopFood]] {
        var candidates = results.pending.map(Candidate.init)
        let check = try await checkFood(for: &candidates, taste: results.taste)
        try Task.checkCancellation()
        let completed = candidates.filter(\.foodChecked)
        if completed.isEmpty && check.throttled { throw MapSearchFailure.throttled }
        return Dictionary(uniqueKeysWithValues: completed.map { ($0.charger.id, $0.food) })
    }

    // MARK: - Food checks shared by route and nearby searches

    /// Records a liked restaurant on every candidate charger within a walk of it.
    private func anchor(_ item: MKMapItem, in candidates: inout [Candidate], walk: CLLocationDistance) {
        for index in candidates.indices
        where candidates[index].charger.mapItem.location.distance(from: item.location) <= walk
            && !candidates[index].anchorFood.contains(where: { $0.location.distance(from: item.location) <= 20 }) {
            candidates[index].anchorFood.append(item)
        }
    }

    /// Searches each region for each saved chain by name and anchors matches
    /// that pass `accept`. Returns true when a search didn't finish.
    private func searchChains(
        _ chains: [String],
        in regions: [MKCoordinateRegion],
        where accept: (MKMapItem) -> Bool,
        anchoringIn candidates: inout [Candidate],
        walk: CLLocationDistance,
        progressSuffix: String
    ) async throws -> (incomplete: Bool, throttled: Bool) {
        var incomplete = false
        for chain in chains {
            progress = "Looking for \(chain) \(progressSuffix)…"
            for region in regions {
                try Task.checkCancellation()
                do {
                    let found = try await places.searchPlaces(named: chain, in: region)
                    for place in found
                    where SavedRestaurantChain.matches(chainName: chain, placeName: place.mapItem.name)
                        && accept(place.mapItem) {
                        anchor(place.mapItem, in: &candidates, walk: walk)
                    }
                } catch MapSearchFailure.throttled {
                    return (true, true)
                } catch {
                    try Task.checkCancellation()
                    incomplete = true
                }
            }
        }
        return (incomplete, false)
    }

    /// Looks up food near the candidates. Chargers that share a spot share one
    /// lookup, and at most `foodLookupLimit` lookups go to Apple Maps; spots
    /// already in the one-day lookup cache don't count. Spots with liked
    /// restaurants or saved chargers go first. The food index then decides the
    /// rest: spots known to have no food are skipped, spots known to have only
    /// food types that are off go last, and the others go by offset.
    private func checkFood(for candidates: inout [Candidate], taste: FoodTaste, requestsPaused: Bool = false) async throws -> FoodCheck {
        let walk = taste.maximumWalkingMeters
        let excluded = taste.exclusions.excludedTypes
        let snapshot = candidates
        func isPriority(_ cluster: [Int]) -> Bool {
            cluster.contains { !snapshot[$0].anchorFood.isEmpty || snapshot[$0].isSaved }
        }
        func outlooks(_ cluster: [Int]) -> [ChargerFoodIndex.Outlook] {
            cluster.map { foodIndex.outlook(for: snapshot[$0].charger, walkingMeters: walk, excluding: excluded) }
        }
        /// 0 is worth a lookup, 1 has only unwanted food, 2 has no food at all.
        func rank(_ cluster: [Int]) -> Int {
            if isPriority(cluster) { return 0 }
            let known = outlooks(cluster)
            if known.allSatisfy({ $0 == .deadSpot }) { return 2 }
            if known.allSatisfy({ $0 == .deadSpot || $0 == .unwanted }) { return 1 }
            return 0
        }
        let clusters = Self.clusters(of: candidates.map(\.charger.coordinate), within: 150)
            .map { (members: $0, rank: rank($0), priority: isPriority($0)) }
            .sorted { lhs, rhs in
                if lhs.priority != rhs.priority { return lhs.priority }
                if lhs.rank != rhs.rank { return lhs.rank < rhs.rank }
                return lhs.members.map { snapshot[$0].offset }.min()! < rhs.members.map { snapshot[$0].offset }.min()!
            }

        var check = FoodCheck(incomplete: requestsPaused, throttled: requestsPaused, totalSpots: clusters.count)
        var lookups = 0
        var throttled = requestsPaused
        for cluster in clusters {
            try Task.checkCancellation()
            let members = cluster.members
            if cluster.rank == 2 {
                // Known to have no food within the walk: no lookup needed.
                for member in members { candidates[member].foodChecked = true }
                check.knownDeadSpots += 1
                continue
            }
            // Every member is within 150 m of the first, so this radius covers each one's walk.
            let center = candidates[members[0]].charger.coordinate
            let radius = walk + 150
            var found = places.cachedFood(around: center, radius: radius)
            if found == nil {
                guard lookups < foodLookupLimit, !throttled else { continue }
                lookups += 1
                progress = "Checking food near stops \(lookups) of \(min(foodLookupLimit, clusters.count))…"
                do {
                    let results = try await places.searchFood(around: center, radius: radius)
                    found = results
                    for member in members {
                        foodIndex.record(results.map(\.mapItem), for: candidates[member].charger, walkingMeters: walk)
                    }
                } catch MapSearchFailure.throttled {
                    check.incomplete = true
                    throttled = true
                    check.throttled = true
                    continue
                } catch {
                    try Task.checkCancellation()
                    check.incomplete = true
                    continue
                }
            }
            guard let found else { continue }
            check.checkedSpots += 1
            for member in members {
                candidates[member].food = StopFood.matching(
                    near: candidates[member].charger.mapItem.location,
                    from: found.map(\.mapItem) + candidates[member].anchorFood,
                    taste: taste
                )
                candidates[member].foodChecked = true
            }
        }
        check.checkedSpots += check.knownDeadSpots
        // Liked restaurants are known even where the full lookup didn't run.
        for index in candidates.indices where candidates[index].food.isEmpty && !candidates[index].anchorFood.isEmpty {
            candidates[index].food = StopFood.matching(
                near: candidates[index].charger.mapItem.location,
                from: candidates[index].anchorFood,
                taste: taste
            )
        }
        return check
    }

    private static func region(_ region: MKCoordinateRegion, contains coordinate: CLLocationCoordinate2D) -> Bool {
        var longitudeDifference = abs(coordinate.longitude - region.center.longitude)
        if longitudeDifference > 180 { longitudeDifference = 360 - longitudeDifference }
        return abs(coordinate.latitude - region.center.latitude) <= region.span.latitudeDelta / 2
            && longitudeDifference <= region.span.longitudeDelta / 2
    }

    // MARK: - Geometry and routing

    /// Search regions covering the stop-window part of the route, padded to the corridor.
    private func regions(along geometry: RouteGeometry, from start: Double, to end: Double) -> [MKCoordinateRegion] {
        let pieceCount = min(chainRegionLimit, max(1, Int(ceil((end - start) / 50_000))))
        let pieceLength = (end - start) / Double(pieceCount)
        return (0..<pieceCount).map { piece in
            let coordinates = (0...20).map {
                geometry.coordinate(at: start + pieceLength * (Double(piece) + Double($0) / 20))
            }
            let latitudes = coordinates.map(\.latitude), longitudes = coordinates.map(\.longitude)
            let center = CLLocationCoordinate2D(latitude: (latitudes.min()! + latitudes.max()!) / 2,
                                                longitude: (longitudes.min()! + longitudes.max()!) / 2)
            let latitudePadding = corridorWidth / 111_000
            let longitudePadding = corridorWidth / (111_000 * max(0.1, cos(center.latitude * .pi / 180)))
            return MKCoordinateRegion(
                center: center,
                span: MKCoordinateSpan(latitudeDelta: latitudes.max()! - latitudes.min()! + 2 * latitudePadding,
                                       longitudeDelta: longitudes.max()! - longitudes.min()! + 2 * longitudePadding)
            )
        }
    }

    /// Groups of indexes whose coordinates are within `distance` of the group's first member.
    static func clusters(of coordinates: [CLLocationCoordinate2D], within distance: CLLocationDistance) -> [[Int]] {
        var clusters: [(center: CLLocation, members: [Int])] = []
        for (index, coordinate) in coordinates.enumerated() {
            let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
            if let match = clusters.firstIndex(where: { $0.center.distance(from: location) <= distance }) {
                clusters[match].members.append(index)
            } else {
                clusters.append((location, [index]))
            }
        }
        return clusters.map(\.members)
    }

    private func drivingRoute(from: MKMapItem, to: MKMapItem) async throws -> MKRoute {
        try await drivingRoutes(from: from, to: to, alternatives: false)[0]
    }

    private func drivingRoutes(from: MKMapItem, to: MKMapItem, alternatives: Bool) async throws -> [MKRoute] {
        try Task.checkCancellation()
        let request = MKDirections.Request()
        request.source = from
        request.destination = to
        request.transportType = .automobile
        request.requestsAlternateRoutes = alternatives
        let directions = MKDirections(request: request)
        activeDirections = directions
        defer { if activeDirections === directions { activeDirections = nil } }
        let response = try await directions.calculate()
        try Task.checkCancellation()
        guard !response.routes.isEmpty else { throw RouteFailure.message("No driving route was found.") }
        return response.routes
    }
}

enum RouteFailure: LocalizedError {
    case message(String)
    var errorDescription: String? { if case .message(let text) = self { return text }; return nil }
}
