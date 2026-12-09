import Combine
import Contacts
import CoreLocation
import EventKit
import MapKit

/// Places from the person's own phone: contacts with a postal address, and
/// calendar events in the next two weeks whose location is far away.
/// Nothing here is stored; both lists are read again each time place search opens.
@MainActor
final class PersonalPlacesService: ObservableObject {
    /// Events farther than this from the current location count as trips.
    static let upcomingMinimumDistance: CLLocationDistance = 160_934 // 100 miles
    /// A remembered far/near answer is kept until the person has moved this far
    /// from where it was decided. The 100-mile line is rough, so this can be loose.
    nonisolated static let recheckDistance: CLLocationDistance = 80_467 // 50 miles
    static let upcomingWindow: TimeInterval = 14 * 24 * 60 * 60
    /// Location lookups per refresh, to stay well inside Apple Maps limits.
    private static let maximumEventLookups = 10
    private static let maximumContactMatches = 5

    @Published private(set) var upcoming: [LocationSearchSuggestion] = []
    @Published private(set) var contactAddresses: [ContactAddress] = []

    private let contactStore = CNContactStore()
    private let eventStore = EKEventStore()
    private var refreshTask: Task<Void, Never>?

    func refresh(from location: CLLocation?, searchService: MapSearchService) {
        refreshTask?.cancel()
        refreshTask = Task {
            await loadContacts()
            guard !Task.isCancelled else { return }
            await loadUpcoming(from: location, searchService: searchService)
        }
    }

    /// Contacts with an address whose name matches the typed text.
    func contactSuggestions(matching query: String) -> [LocationSearchSuggestion] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return contactAddresses
            .filter { $0.searchNames.contains { $0.localizedStandardContains(trimmed) } }
            .prefix(Self.maximumContactMatches)
            .map(\.suggestion)
    }

    // MARK: Contacts

    private func loadContacts() async {
        let status = CNContactStore.authorizationStatus(for: .contacts)
        if status == .notDetermined {
            _ = try? await contactStore.requestAccess(for: .contacts)
        }
        switch CNContactStore.authorizationStatus(for: .contacts) {
        case .authorized, .limited:
            contactAddresses = await Task.detached(priority: .userInitiated) {
                Self.fetchContactAddresses()
            }.value
        default:
            contactAddresses = []
        }
    }

    private nonisolated static func fetchContactAddresses() -> [ContactAddress] {
        let keys: [CNKeyDescriptor] = [
            CNContactFormatter.descriptorForRequiredKeys(for: .fullName),
            CNContactNicknameKey as CNKeyDescriptor,
            CNContactOrganizationNameKey as CNKeyDescriptor,
            CNContactPostalAddressesKey as CNKeyDescriptor
        ]
        let request = CNContactFetchRequest(keysToFetch: keys)
        request.sortOrder = .userDefault
        let addressFormatter = CNPostalAddressFormatter()
        var results: [ContactAddress] = []
        try? CNContactStore().enumerateContacts(with: request) { contact, _ in
            guard !contact.postalAddresses.isEmpty else { return }
            let fullName = CNContactFormatter.string(from: contact, style: .fullName) ?? ""
            let name = fullName.isEmpty ? contact.organizationName : fullName
            guard !name.isEmpty else { return }
            let searchNames = [fullName, contact.nickname, contact.organizationName].filter { !$0.isEmpty }
            for labeled in contact.postalAddresses {
                let address = addressFormatter.string(from: labeled.value)
                    .split(whereSeparator: \.isNewline)
                    .joined(separator: ", ")
                guard !address.isEmpty else { continue }
                let label = labeled.label.map { CNLabeledValue<CNPostalAddress>.localizedString(forLabel: $0).localizedCapitalized }
                results.append(ContactAddress(
                    id: "\(contact.identifier)|\(labeled.identifier)",
                    name: name,
                    label: label,
                    address: address,
                    searchNames: searchNames
                ))
            }
        }
        return results
    }

    // MARK: Calendar

    private func loadUpcoming(from location: CLLocation?, searchService: MapSearchService) async {
        if EKEventStore.authorizationStatus(for: .event) == .notDetermined {
            _ = try? await eventStore.requestFullAccessToEvents()
        }
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess, let location else {
            upcoming = []
            return
        }

        let now = Date()
        let predicate = eventStore.predicateForEvents(
            withStart: now,
            end: now.addingTimeInterval(Self.upcomingWindow),
            calendars: nil
        )
        let events = eventStore.events(matching: predicate)
            .filter { Self.isPhysicalLocation($0.location) }
            .sorted { $0.startDate < $1.startDate }

        var cache = EventDistanceCache.load().filter { $0.value.eventStart >= now }
        var found: [LocationSearchSuggestion] = []
        var lookups = 0
        for event in events {
            guard !Task.isCancelled else { return }
            guard let address = event.location?.trimmingCharacters(in: .whitespacesAndNewlines) else { continue }
            let key = "\(event.calendarItemIdentifier)|\(event.startDate.timeIntervalSince1970)"

            let isFar: Bool
            if let cached = cache[key], cached.isValid(location: address, modified: event.lastModifiedDate, from: location) {
                isFar = cached.isFar
            } else {
                let eventLocation: CLLocation?
                if let geo = event.structuredLocation?.geoLocation {
                    eventLocation = geo
                } else {
                    guard lookups < Self.maximumEventLookups else { continue }
                    lookups += 1
                    do {
                        eventLocation = try await searchService.resolveDestination(address)?.mapItem.location
                    } catch {
                        // Network or rate-limit trouble: try again next time, don't remember it.
                        continue
                    }
                }
                // An address Apple Maps can't find is remembered as not far, so it isn't looked up again.
                isFar = (eventLocation?.distance(from: location) ?? 0) > Self.upcomingMinimumDistance
                cache[key] = EventDistance(
                    location: address,
                    modified: event.lastModifiedDate,
                    isFar: isFar,
                    originLatitude: location.coordinate.latitude,
                    originLongitude: location.coordinate.longitude,
                    eventStart: event.startDate
                )
            }

            guard isFar else { continue }
            found.append(LocationSearchSuggestion(
                title: event.title ?? address,
                subtitle: "\(event.startDate.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())) · \(address)",
                kind: .event,
                searchQuery: address
            ))
        }
        EventDistanceCache.save(cache)
        guard !Task.isCancelled else { return }
        upcoming = found
    }

    /// Skips online meetings and blank locations.
    private static func isPhysicalLocation(_ location: String?) -> Bool {
        guard let location = location?.trimmingCharacters(in: .whitespacesAndNewlines),
              location.count > 3 else { return false }
        let lowered = location.lowercased()
        let virtualMarkers = ["http://", "https://", "zoom", "meet.google", "teams.microsoft", "webex", "facetime"]
        return !virtualMarkers.contains { lowered.contains($0) }
    }
}

/// Whether an event was far away, decided from a given origin. Keeps only the
/// event's own location text and the person's location, never Apple Maps results.
nonisolated struct EventDistance: Codable, Sendable {
    let location: String
    let modified: Date?
    let isFar: Bool
    let originLatitude: Double
    let originLongitude: Double
    let eventStart: Date

    func isValid(location: String, modified: Date?, from current: CLLocation) -> Bool {
        guard location == self.location, modified == self.modified else { return false }
        let origin = CLLocation(latitude: originLatitude, longitude: originLongitude)
        return origin.distance(from: current) < PersonalPlacesService.recheckDistance
    }
}

/// Far/near answers for upcoming events, keyed by event occurrence.
enum EventDistanceCache {
    private static var url: URL { URL.cachesDirectory.appending(path: "UpcomingEventDistances.json") }

    static func load() -> [String: EventDistance] {
        guard let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: EventDistance].self, from: data)) ?? [:]
    }

    static func save(_ cache: [String: EventDistance]) {
        guard let data = try? JSONEncoder().encode(cache) else { return }
        try? data.write(to: url, options: .atomic)
    }
}

nonisolated struct ContactAddress: Identifiable, Sendable {
    let id: String
    let name: String
    let label: String?
    let address: String
    let searchNames: [String]

    @MainActor
    var suggestion: LocationSearchSuggestion {
        LocationSearchSuggestion(
            title: name,
            subtitle: [label, address].compactMap { $0 }.joined(separator: " · "),
            kind: .contact,
            searchQuery: address
        )
    }
}
