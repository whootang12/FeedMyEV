import Foundation

@main
struct ChargerPlaceMatchChecks {
    static func main() {
        func matches(_ name: String, _ catalog: String = "Mick Morgans Restaurant", _ network: String = "RED_E", _ distance: Double = 10) -> Bool {
            ChargerPlaceMatch.accepts(name: name, catalogName: catalog, network: network, distance: distance)
        }
        precondition(matches("Red E"))
        precondition(matches("Red E Charging Station"))
        precondition(!matches("Red Earth"))
        precondition(!matches("Tesla Supercharger"))
        precondition(!matches("Mick Morgan’s Restaurant", "Mick Morgans Restaurant", "", 10))
        precondition(matches("Mick Morgans Restaurant", "MICK MORGANS RESTAURANT", ""))
        precondition(matches("ChargePoint", "Town Hall", "ChargePoint Network"))
        precondition(!matches("Red E", "", "RED_E", 101))
        precondition(!matches("Red E", "", "RED_E", .nan))
        precondition(!matches("", "", ""))
        precondition(!matches("Non Networked Charger", "Unknown", "Non-Networked"))
        let ambiguous = ["Red E", "Red E Charging Station"].filter { matches($0) }
        precondition(ambiguous.count != 1)
        print("Charger place matching checks passed")
    }
}
