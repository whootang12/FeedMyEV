import Foundation

enum ChargingNetwork: String, CaseIterable {
    case tesla = "Tesla"
    case chargePoint = "ChargePoint"
    case electrifyAmerica = "Electrify America"
    case evgo = "EVgo"
    case rivian = "Rivian"
    case flo = "FLO"
    case swtch = "SWTCH"

    init?(catalogName: String?) {
        switch catalogName?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "tesla", "tesla destination": self = .tesla
        case "chargepoint network", "chargepoint": self = .chargePoint
        case "electrify america": self = .electrifyAmerica
        case "evgo", "evgo network", "evgo network inc.": self = .evgo
        case "rivian", "rivian_adventure", "rivian_waypoints", "rivian adventure network", "rivian waypoints": self = .rivian
        case "flo": self = .flo
        case "swtch": self = .swtch
        default: return nil
        }
    }

    /// Only routes with evidence of app handling belong here. A registered
    /// domain alone does not establish a station-specific route or ID format.
    var appURL: URL? {
        switch self {
        case .tesla: return URL(string: "tesla://")
        case .chargePoint: return URL(string: "https://na.chargepoint.com/charge_point")
        case .swtch: return URL(string: "https://charge.swtchenergy.com")
        default: return nil
        }
    }

    var websiteURL: URL {
        let value: String
        switch self {
        case .tesla: value = "https://www.tesla.com/findus"
        case .chargePoint: value = "https://na.chargepoint.com/charge_point"
        case .electrifyAmerica: value = "https://www.electrifyamerica.com/mobile-app/"
        case .evgo: value = "https://www.evgo.com/download-app/"
        case .rivian: value = "https://rivian.com/experience/charging"
        case .flo: value = "https://www.flo.com/products/software/flo-mobile-app/"
        case .swtch: value = "https://charge.swtchenergy.com"
        }
        return URL(string: value)!
    }
}
