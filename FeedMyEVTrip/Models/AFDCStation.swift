import Foundation

struct AFDCStation: Codable, Identifiable {
    let id: Int
    let stationName: String
    let streetAddress: String?
    let city: String?
    let state: String?
    let zip: String?
    let country: String?
    let latitude: Double?
    let longitude: Double?
    let fuelTypeCode: String?
    let accessCode: String?
    var facilityType: String? = nil
    let statusCode: String?
    let evDcFastNum: Int?
    let evConnectorTypes: [String]?
    let evNetwork: String?
    var accessDaysTime: String? = nil
    var evNetworkIds: AFDCNetworkIDs? = nil

    var teslaAccess: TeslaAccess {
        TeslaAccess.classify(network: evNetwork, notes: accessDaysTime)
    }

    var isEligible: Bool {
        guard let latitude, let longitude, latitude.isFinite, longitude.isFinite,
              (-90...90).contains(latitude), (-180...180).contains(longitude) else { return false }
        return country == "US" && fuelTypeCode == "ELEC" && accessCode == "public"
            && statusCode == "E" && (evDcFastNum ?? 0) > 0
    }

    var address: String {
        [streetAddress, city, state, zip].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }

    var connectorNames: [String] {
        (evConnectorTypes ?? []).map {
            switch $0 {
            case "J1772COMBO": return "CCS"
            case "TESLA": return "NACS"
            case "CHADEMO": return "CHAdeMO"
            case "J1772": return "J1772 AC"
            default: return $0
            }
        }
    }

    var summary: String {
        [evNetwork, "\(evDcFastNum ?? 0) DC-fast ports", connectorNames.joined(separator: ", ")]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

struct AFDCPayload: Decodable {
    let totalResults: Int
    let fuelStations: [AFDCStation]

    static func decodeComplete(_ data: Data) throws -> [AFDCStation] {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let payload = try decoder.decode(Self.self, from: data)
        guard payload.totalResults > 0, payload.totalResults == payload.fuelStations.count else {
            throw AFDCCatalogError.incomplete
        }
        var ids = Set<Int>()
        let stations = payload.fuelStations.filter { $0.isEligible && ids.insert($0.id).inserted }
        guard !stations.isEmpty else { throw AFDCCatalogError.incomplete }
        return stations
    }
}

enum AFDCCatalogError: LocalizedError {
    case missingKey, unauthorized, rateLimited, unavailable, incomplete, keyStorage
    var errorDescription: String? {
        switch self {
        case .missingKey: return "Set up your AFDC API key in Preferences → Charger Data before searching."
        case .unauthorized: return "AFDC rejected the API key. Update it in Preferences → Charger Data."
        case .rateLimited: return "AFDC is limiting downloads. Try again later."
        case .unavailable: return "The AFDC catalog couldn’t be downloaded. Check your connection and try again."
        case .incomplete: return "AFDC returned an incomplete catalog. Your previous download was kept."
        case .keyStorage: return "The API key couldn’t be saved securely. Please try again."
        }
    }
}

/// Derived dealership classification supplements, but never overwrites, AFDC metadata.
enum DealershipFilter {
    static let storageKey = "charger.excludeDealerships"
    static let defaultValue = true

    // Tesla and Rivian operate standalone charging networks, so their names alone
    // are not dealership evidence. An explicit CAR_DEALER tag still applies.
    private static let manufacturerNames = [
        "acura", "alfa romeo", "aston martin", "audi", "bentley", "bmw",
        "buick", "cadillac", "chevrolet", "chevy", "chrysler", "dodge",
        "ferrari", "fiat", "fisker", "ford", "genesis", "gmc", "honda",
        "hyundai", "infiniti", "jaguar", "jeep", "kia", "lamborghini",
        "land rover", "range rover", "lexus", "lincoln", "lotus", "lucid",
        "maserati", "mazda", "mclaren", "mercedes", "mini", "mitsubishi",
        "nissan", "polestar", "pontiac", "porsche", "ram", "rolls royce",
        "saab", "saturn", "scion", "smart", "subaru", "suzuki", "toyota",
        "vinfast", "volkswagen", "volvo", "vw"
    ]

    static func isDealership(facilityType: String?, stationName: String) -> Bool {
        if facilityType == "CAR_DEALER" { return true }
        let name = " " + normalized(stationName) + " "
        return manufacturerNames.contains { name.contains(" " + $0 + " ") }
    }

    private static func normalized(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .joined(separator: " ")
    }

    static func allows(_ facilityType: String?, stationName: String = "", defaults: UserDefaults = .standard) -> Bool {
        let excludes = defaults.object(forKey: storageKey) as? Bool ?? defaultValue
        return !excludes || !isDealership(facilityType: facilityType, stationName: stationName)
    }
}

/// The live AFDC feed uses arrays for station IDs, although its documentation
/// also describes a single string. Accept both without losing an entire catalog.
struct AFDCNetworkIDs: Codable {
    let station: [String]?
    let posts: [String]?
    let ports: [String]?

    enum CodingKeys: String, CodingKey { case station, posts, ports }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func ids(_ key: CodingKeys) -> [String]? {
            if let array = try? values.decode([String].self, forKey: key) { return array }
            if let string = try? values.decode(String.self, forKey: key) { return [string] }
            return nil
        }
        station = ids(.station)
        posts = ids(.posts)
        ports = ids(.ports)
    }
}

enum TeslaAccess: String {
    case teslaOnly, nacsPartner, allVehicles, unknown

    static let storageKey = "charger.hideTeslaOnly"
    static let defaultValue = true

    static func classify(network: String?, notes: String?) -> Self {
        guard network?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "tesla",
              let notes else { return .unknown }
        // Match complete AFDC sentences, never infer eligibility from a connector
        // or a partial phrase such as "not open to Teslas only".
        let statements = notes.lowercased().split(separator: ".")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let only = statements.contains("open to teslas only")
        let partner = statements.contains("nacs partner enabled")
        let all = statements.contains("open to all vehicles")
        guard [only, partner, all].filter({ $0 }).count == 1 else { return .unknown }
        if only { return .teslaOnly }
        return partner ? .nacsPartner : .allVehicles
    }

    var label: String {
        switch self {
        case .teslaOnly: return "Tesla vehicles only"
        case .nacsPartner: return "NACS partner access — check your vehicle in Tesla"
        case .allVehicles: return "Open to other EVs — check connector compatibility"
        case .unknown: return "Vehicle access unconfirmed — check with the network"
        }
    }

    func allows(defaults: UserDefaults = .standard) -> Bool {
        let hides = defaults.object(forKey: Self.storageKey) as? Bool ?? Self.defaultValue
        return !hides || self != .teslaOnly
    }
}
