import Combine
import MapKit

struct SearchPlace {
    let mapItem: MKMapItem
    let identifier: String?
}

enum MapSearchFailure: Error {
    case throttled
    case networkUnavailable
    case serviceUnavailable
}

@MainActor
final class MapSearchService: ObservableObject {
    private struct CachedPlace: Codable {
        let name: String?
        let address: String?
        let latitude: Double
        let longitude: Double
        let phoneNumber: String?
        let website: String?
        let timeZoneIdentifier: String?
        let category: String?
        let identifier: String?

        init(_ mapItem: MKMapItem) {
            name = mapItem.name
            address = mapItem.addressRepresentations?.fullAddress(
                includingRegion: true,
                singleLine: true
            ) ?? mapItem.address?.fullAddress
            latitude = mapItem.location.coordinate.latitude
            longitude = mapItem.location.coordinate.longitude
            phoneNumber = mapItem.phoneNumber
            website = mapItem.url?.absoluteString
            timeZoneIdentifier = mapItem.timeZone?.identifier
            category = mapItem.pointOfInterestCategory?.rawValue
            identifier = mapItem.identifier?.rawValue
        }

        var searchPlace: SearchPlace {
            let location = CLLocation(latitude: latitude, longitude: longitude)
            let mapItem = MKMapItem(
                location: location,
                address: address.flatMap { MKAddress(fullAddress: $0, shortAddress: nil) }
            )
            mapItem.name = name
            mapItem.phoneNumber = phoneNumber
            mapItem.url = website.flatMap(URL.init(string:))
            mapItem.timeZone = timeZoneIdentifier.flatMap(TimeZone.init(identifier:))
            mapItem.pointOfInterestCategory = category.map(MKPointOfInterestCategory.init(rawValue:))
            return SearchPlace(mapItem: mapItem, identifier: identifier)
        }
    }

    private struct CachedRegion: Codable {
        let centerLatitude: Double
        let centerLongitude: Double
        let latitudeDelta: Double
        let longitudeDelta: Double

        init(_ region: MKCoordinateRegion) {
            centerLatitude = region.center.latitude
            centerLongitude = region.center.longitude
            latitudeDelta = region.span.latitudeDelta
            longitudeDelta = region.span.longitudeDelta
        }

        var region: MKCoordinateRegion {
            MKCoordinateRegion(
                center: CLLocationCoordinate2D(
                    latitude: centerLatitude,
                    longitude: centerLongitude
                ),
                span: MKCoordinateSpan(
                    latitudeDelta: latitudeDelta,
                    longitudeDelta: longitudeDelta
                )
            )
        }
    }

    private struct CacheEntry: Codable {
        let key: String
        let kind: String
        let createdAt: Date
        let region: CachedRegion?
        let places: [CachedPlace]
    }

    private struct CacheEnvelope: Codable {
        var entries: [CacheEntry]
    }

    /// Apple allows Map Data to be cached only temporarily, to improve
    /// performance, so full lookups are kept for a day in the Caches folder,
    /// which the system may also clear.
    static let cacheLifetime: TimeInterval = 24 * 60 * 60
    private static let maximumCacheEntries = 150
    /// Shared by every instance so one service's writes don't overwrite another's.
    private static var cacheEntries: [CacheEntry] = loadCache()
    private var activeSearch: MKLocalSearch?

    private var cacheEntries: [CacheEntry] {
        get { Self.cacheEntries }
        set { Self.cacheEntries = newValue }
    }

    private static var cacheFileURL: URL {
        URL.cachesDirectory.appending(path: "MapSearchCache.json")
    }

    private static func loadCache() -> [CacheEntry] {
        // The earlier seven-day cache lived in UserDefaults; remove it.
        UserDefaults.standard.removeObject(forKey: "MapSearchService.cache.v1")
        guard let data = try? Data(contentsOf: cacheFileURL),
              let envelope = try? JSONDecoder().decode(CacheEnvelope.self, from: data) else { return [] }
        return envelope.entries.filter { Date().timeIntervalSince($0.createdAt) < cacheLifetime }
    }

    func cancelActiveSearch() {
        activeSearch?.cancel()
        activeSearch = nil
    }

    func resolveDestination(_ query: String) async throws -> SearchPlace? {
        let key = "destination:\(query.lowercased())"
        if let cached = cachedPlaces(for: key)?.first {
            return cached
        }

        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        let response = try await execute(request: request)
        let places = response.mapItems.map(CachedPlace.init)
        if !places.isEmpty {
            store(key: key, kind: "destination", region: nil, places: places)
        }
        return places.first?.searchPlace
    }

    /// Resolves the place behind a chosen suggestion. Falls back to a text
    /// search only for suggestions that have no MapKit completion.
    func resolve(_ suggestion: LocationSearchSuggestion) async throws -> SearchPlace? {
        if let mapItem = suggestion.mapItem {
            return SearchPlace(mapItem: mapItem, identifier: mapItem.identifier?.rawValue)
        }
        if suggestion.kind == .contact {
            guard let request = MKGeocodingRequest(addressString: suggestion.query) else { return nil }
            return try await request.mapItems.first.map {
                SearchPlace(mapItem: $0, identifier: $0.identifier?.rawValue)
            }
        }
        guard let completion = suggestion.completion else {
            return try await resolveDestination(suggestion.query)
        }
        let response = try await execute(request: MKLocalSearch.Request(completion: completion))
        return response.mapItems.first.map { SearchPlace(mapItem: $0, identifier: $0.identifier?.rawValue) }
    }

    /// Every food category Apple Maps has. All are searched in one request,
    /// and food types the person turned off are filtered afterward, so
    /// changing food types never needs a new lookup.
    static let foodCategories: [MKPointOfInterestCategory] = [.restaurant, .cafe, .bakery]

    static func foodCacheKey(around coordinate: CLLocationCoordinate2D, radius: CLLocationDistance) -> String {
        String(format: "food:%.4f:%.4f:%.0f", coordinate.latitude, coordinate.longitude, radius)
    }

    /// Food from a fresh cached lookup, without a network request.
    func cachedFood(around coordinate: CLLocationCoordinate2D, radius: CLLocationDistance) -> [SearchPlace]? {
        guard let cached = cachedPlaces(for: Self.foodCacheKey(around: coordinate, radius: radius)),
              !cached.isEmpty else { return nil }
        return cached
    }

    func searchFood(
        around coordinate: CLLocationCoordinate2D,
        radius: CLLocationDistance
    ) async throws -> [SearchPlace] {
        let key = Self.foodCacheKey(around: coordinate, radius: radius)
        if let cached = cachedFood(around: coordinate, radius: radius) {
            return cached
        }

        let request = MKLocalPointsOfInterestRequest(center: coordinate, radius: radius)
        request.pointOfInterestFilter = MKPointOfInterestFilter(including: Self.foodCategories)
        let response: MKLocalSearch.Response
        do {
            response = try await executeSearch(preserveEmptyResult: true) { MKLocalSearch(request: request) }
        } catch let error as MKError where error.code == .placemarkNotFound {
            // An empty POI search completes the batch. Network failures remain retryable.
            return []
        }
        let places = response.mapItems.map(CachedPlace.init)
        if !places.isEmpty {
            store(key: key, kind: "food", region: nil, places: places)
        }
        return places.map(\.searchPlace)
    }

    /// Points of interest matching a name, such as a restaurant chain, in a region.
    func searchPlaces(named name: String, in region: MKCoordinateRegion) async throws -> [SearchPlace] {
        let key = regionCacheKey(prefix: "named:\(name.lowercased())", region: region)
        if let cached = cachedPlaces(for: key) {
            return cached
        }

        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = name
        request.resultTypes = .pointOfInterest
        request.region = region
        let response = try await execute(request: request)
        let places = response.mapItems.map(CachedPlace.init)
        store(key: key, kind: "named", region: region, places: places)
        return places.map(\.searchPlace)
    }

    func place(named name: String, near coordinate: CLLocationCoordinate2D) async throws -> MKMapItem? {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = name
        request.resultTypes = .pointOfInterest
        request.region = MKCoordinateRegion(
            center: coordinate,
            latitudinalMeters: 2_000,
            longitudinalMeters: 2_000
        )
        let response = try await execute(request: request)
        let origin = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let nearby = response.mapItems.filter { origin.distance(from: $0.location) <= 2_000 }
        if let match = nearby.first(where: { item in
            item.name?.trimmingCharacters(in: .whitespacesAndNewlines)
                .localizedCaseInsensitiveCompare(name) == .orderedSame
        }) {
            return match
        }
        return nearby.first
    }

    private func execute(request: MKLocalSearch.Request) async throws -> MKLocalSearch.Response {
        try await executeSearch { MKLocalSearch(request: request) }
    }

    private func executeSearch(
        preserveEmptyResult: Bool = false,
        makeSearch: () -> MKLocalSearch
    ) async throws -> MKLocalSearch.Response {
        for attempt in 0...2 {
            try Task.checkCancellation()
            activeSearch?.cancel()
            let search = makeSearch()
            activeSearch = search

            do {
                let response = try await search.start()
                if activeSearch === search { activeSearch = nil }
                return response
            } catch {
                if activeSearch === search { activeSearch = nil }
                if error is CancellationError { throw error }

                if preserveEmptyResult, (error as? MKError)?.code == .placemarkNotFound { throw error }
                let mappedError = mapError(error)
                guard mappedError == .throttled, attempt < 2 else {
                    throw mappedError
                }

                let baseDelay = 0.75 * pow(2, Double(attempt))
                let delay = baseDelay + Double.random(in: 0.1...0.35)
                try await Task.sleep(for: .seconds(delay))
            }
        }

        throw MapSearchFailure.serviceUnavailable
    }

    private func mapError(_ error: Error) -> MapSearchFailure {
        let nsError = error as NSError
        if nsError.domain == MKError.errorDomain,
           nsError.code == Int(MKError.Code.loadingThrottled.rawValue) {
            return .throttled
        }
        if nsError.domain == NSURLErrorDomain {
            return .networkUnavailable
        }
        return .serviceUnavailable
    }

    private func cachedPlaces(for key: String) -> [SearchPlace]? {
        cacheEntries.first(where: {
            $0.key == key && Date().timeIntervalSince($0.createdAt) < Self.cacheLifetime
        })?.places.map(\.searchPlace)
    }

    private func store(
        key: String,
        kind: String,
        region: MKCoordinateRegion?,
        places: [CachedPlace]
    ) {
        cacheEntries.removeAll { $0.key == key }
        cacheEntries.append(
            CacheEntry(
                key: key,
                kind: kind,
                createdAt: Date(),
                region: region.map(CachedRegion.init),
                places: places
            )
        )
        cacheEntries = cacheEntries
            .filter { Date().timeIntervalSince($0.createdAt) < Self.cacheLifetime }
            .sorted { $0.createdAt > $1.createdAt }
        if cacheEntries.count > Self.maximumCacheEntries {
            cacheEntries.removeLast(cacheEntries.count - Self.maximumCacheEntries)
        }
        persistCache()
    }

    private func persistCache() {
        guard let data = try? JSONEncoder().encode(CacheEnvelope(entries: cacheEntries)) else {
            return
        }
        try? data.write(to: Self.cacheFileURL, options: .atomic)
    }

    private func regionCacheKey(prefix: String, region: MKCoordinateRegion) -> String {
        String(
            format: "%@:%.2f:%.2f:%.2f:%.2f",
            prefix,
            region.center.latitude,
            region.center.longitude,
            region.span.latitudeDelta,
            region.span.longitudeDelta
        )
    }
}
