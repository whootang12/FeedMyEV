import Foundation

/// Conservative name evidence for an Apple EV-charger POI near a catalog station.
enum ChargerPlaceMatch {
    static func accepts(name: String, catalogName: String, network: String, distance: Double) -> Bool {
        guard distance.isFinite, distance >= 0, distance <= 100 else { return false }
        let nameWords = words(name)
        guard !nameWords.isEmpty else { return false }
        if nameWords == words(catalogName) { return true }
        let networkWords = words(network).filter { $0 != "network" }
        guard networkWords.joined().count >= 3, networkWords != ["non", "networked"] else { return false }
        // Whole words prevent "Red E" from matching "Red Earth".
        return nameWords.starts(with: networkWords)
    }

    private static func words(_ value: String) -> [String] {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
    }
}
