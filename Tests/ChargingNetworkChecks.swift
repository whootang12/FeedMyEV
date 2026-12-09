import Foundation

@main
struct ChargingNetworkChecks {
    static func main() throws {
        let prefs = UserDefaults(suiteName: "ChargingNetworkChecks")!
        defer { prefs.removePersistentDomain(forName: "ChargingNetworkChecks") }
        prefs.removePersistentDomain(forName: "ChargingNetworkChecks")
        let only = TeslaAccess.classify(network: "Tesla", notes: "24 hours daily. Open to Teslas only.")
        precondition(only == .teslaOnly && !only.allows(defaults: prefs))
        precondition(TeslaAccess.classify(network: "Tesla", notes: "24 hours daily. NACS partner enabled.") == .nacsPartner)
        precondition(TeslaAccess.classify(network: "Tesla", notes: "Open to all vehicles.") == .allVehicles)
        for notes in [nil, "", "NACS", "Not open to Teslas only.", "Open to Teslas only. Open to all vehicles."] {
            let access = TeslaAccess.classify(network: "Tesla", notes: notes)
            precondition(access == .unknown && access.allows(defaults: prefs))
        }
        precondition(TeslaAccess.classify(network: "FLO", notes: "Open to Teslas only.") == .unknown)
        prefs.set(false, forKey: TeslaAccess.storageKey)
        precondition(only.allows(defaults: prefs))
        for (name, expected) in [("Tesla", ChargingNetwork.tesla), ("ChargePoint Network", .chargePoint),
                                 ("Electrify America", .electrifyAmerica), ("eVgo Network", .evgo),
                                 ("RIVIAN_ADVENTURE", .rivian), ("FLO", .flo), ("SWTCH", .swtch)] {
            precondition(ChargingNetwork(catalogName: name) == expected)
        }
        precondition(ChargingNetwork(catalogName: "Non-Networked") == nil)
        precondition(ChargingNetwork(catalogName: "Tesla dealership parking") == nil)
        for raw in [#"{"station":"123","posts":["a"]}"#, #"{"station":["123"],"posts":["a"]}"#] {
            let ids = try JSONDecoder().decode(AFDCNetworkIDs.self, from: Data(raw.utf8))
            precondition(ids.station == ["123"] && ids.posts == ["a"])
            let persisted = try JSONDecoder().decode(AFDCNetworkIDs.self, from: JSONEncoder().encode(ids))
            precondition(persisted.station == ["123"])
        }
        struct Snapshot: Decodable { let stations: [AFDCStation] }
        let data = try Data(contentsOf: URL(fileURLWithPath: "FeedMyEVTrip/Resources/afdc-public-dc-fast-v1.json"))
        let stations = try JSONDecoder().decode(Snapshot.self, from: data).stations
        precondition(!stations.isEmpty && stations.allSatisfy(\.isEligible))
        precondition(Set(stations.map(\.id)).count == stations.count)
        precondition(stations.contains { $0.teslaAccess == .teslaOnly })
        precondition(stations.contains { $0.teslaAccess == .nacsPartner })
        precondition(stations.contains { $0.teslaAccess == .allVehicles })
        let station = stations.first { $0.teslaAccess == .teslaOnly }!
        let persisted = try JSONDecoder().decode(AFDCStation.self, from: JSONEncoder().encode(station))
        precondition(persisted.teslaAccess == .teslaOnly)
        // Future downloads must retain the same fields as bundled snapshots.
        let api = Data(#"{"total_results":1,"fuel_stations":[{"id":1,"station_name":"Test","country":"US","fuel_type_code":"ELEC","access_code":"public","status_code":"E","ev_dc_fast_num":1,"latitude":42,"longitude":-71,"ev_network":"Tesla","access_days_time":"Open to Teslas only.","ev_network_ids":{"station":["123"]}}]}"#.utf8)
        let decoded = try AFDCPayload.decodeComplete(api)[0]
        precondition(decoded.teslaAccess == .teslaOnly && decoded.evNetworkIds?.station == ["123"])
        print("Charging network checks passed (\(stations.count) bundled stations)")
    }
}
