import Foundation

@main
struct AFDCCatalogChecks {
    static func main() throws {
let sample = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
do {
    _ = try AFDCPayload.decodeComplete(sample)
    fatalError("Truncated catalog should be rejected")
} catch AFDCCatalogError.incomplete { }
var payload = try JSONSerialization.jsonObject(with: sample) as! [String: Any]
var records = payload["fuel_stations"] as! [[String: Any]]
payload["total_results"] = records.count
let valid = try AFDCPayload.decodeComplete(JSONSerialization.data(withJSONObject: payload))
precondition(valid.count == 2)
precondition(valid[0].connectorNames.contains("CCS"))
precondition(valid[0].connectorNames.contains("J1772 AC"))
var invalid = records[0]
invalid["status_code"] = "P"
records.append(invalid)
invalid["status_code"] = "E"
invalid["latitude"] = 999
records.append(invalid)
records.append(records[0])
payload["fuel_stations"] = records
payload["total_results"] = records.count
let filtered = try AFDCPayload.decodeComplete(JSONSerialization.data(withJSONObject: payload))
precondition(filtered.count == 2, "Planned, invalid coordinates and duplicate IDs must be excluded")

let prefs = UserDefaults(suiteName: "ChargerConnectorChecks")!
for connector in ChargerConnector.allCases {
    prefs.removeObject(forKey: connector.storageKey)
}
precondition(ChargerConnector.allows(["J1772COMBO"], defaults: prefs))
prefs.set(false, forKey: ChargerConnector.ccs.storageKey)
prefs.set(false, forKey: ChargerConnector.chademo.storageKey)
precondition(ChargerConnector.allows(["TESLA"], defaults: prefs))
precondition(ChargerConnector.allows(["J1772COMBO", "TESLA"], defaults: prefs))
precondition(!ChargerConnector.allows(["J1772COMBO"], defaults: prefs))
precondition(ChargerConnector.allows(["J1772"], defaults: prefs))

prefs.removeObject(forKey: DealershipFilter.storageKey)
precondition(!DealershipFilter.allows("CAR_DEALER", defaults: prefs), "Dealership exclusion defaults on")
precondition(DealershipFilter.allows(nil, defaults: prefs))
precondition(DealershipFilter.allows("SHOPPING_CENTER", defaults: prefs))
prefs.set(false, forKey: DealershipFilter.storageKey)
precondition(DealershipFilter.allows("CAR_DEALER", defaults: prefs), "Turning exclusion off restores dealerships")
prefs.set(true, forKey: DealershipFilter.storageKey)
precondition(!DealershipFilter.allows("CAR_DEALER", defaults: prefs))
for name in ["Herb Chambers Ford", "CHEVY DC FAST", "Audi—Sharon", "BMW_Station_1", "Mercedes-Benz", "Land Rover", "Alfa-Romeo", "VW Charging", "Toyota / Tesla Supercharger"] {
    precondition(DealershipFilter.isDealership(facilityType: nil, stationName: name), "Recognize manufacturer: \(name)")
    precondition(!DealershipFilter.allows("PUBLIC", stationName: name, defaults: prefs))
}
for name in ["Tesla Supercharger", "Rivian Adventure Network", "Oxford Plaza", "Rockford Parking", "Auditorium", "Kiawah Island", "RAMADA", "", "Community Charging"] {
    precondition(!DealershipFilter.isDealership(facilityType: nil, stationName: name), "Avoid false substring match: \(name)")
}
precondition(DealershipFilter.isDealership(facilityType: "CAR_DEALER", stationName: "Tesla"))
prefs.set(false, forKey: DealershipFilter.storageKey)
precondition(DealershipFilter.allows(nil, stationName: "Ford", defaults: prefs), "Toggle restores inferred dealerships")
prefs.removePersistentDomain(forName: "ChargerConnectorChecks")

var dealer = records[0]
dealer["facility_type"] = "CAR_DEALER"
payload["fuel_stations"] = [dealer]
payload["total_results"] = 1
let dealership = try AFDCPayload.decodeComplete(JSONSerialization.data(withJSONObject: payload))[0]
precondition(dealership.facilityType == "CAR_DEALER")
precondition(dealership.isEligible, "Keep dealerships in the catalog so the setting is reversible")
let roundTrip = try JSONDecoder().decode(AFDCStation.self, from: JSONEncoder().encode(dealership))
precondition(roundTrip.facilityType == "CAR_DEALER", "Persist facility metadata in downloaded snapshots")
var legacy = try JSONSerialization.jsonObject(with: JSONEncoder().encode(dealership)) as! [String: Any]
legacy.removeValue(forKey: "facilityType")
let oldStation = try JSONDecoder().decode(AFDCStation.self, from: JSONSerialization.data(withJSONObject: legacy))
precondition(oldStation.facilityType == nil, "Older snapshots must still decode")

print("AFDC catalog checks passed")
    }
}
