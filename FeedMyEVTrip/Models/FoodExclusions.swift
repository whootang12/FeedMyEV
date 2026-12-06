import Foundation
import SwiftUI

/// Kinds of chain food a person can leave out of results. Apple Maps only
/// labels places as restaurants, cafés, or bakeries, so these are recognized
/// by business name.
enum FoodChainGroup: String, CaseIterable, Identifiable {
    case fastCasual, fastFood, coffee, donutsAndSnacks, gasStation

    var id: Self { self }

    var title: String {
        switch self {
        case .fastCasual: "Fast casual"
        case .fastFood: "Fast food"
        case .coffee: "Coffee chains"
        case .donutsAndSnacks: "Donuts, sweets & snacks"
        case .gasStation: "Gas-station food"
        }
    }

    var examples: String {
        switch self {
        case .fastCasual: "Chipotle, Sweetgreen, Panera"
        case .fastFood: "McDonald’s, Taco Bell, KFC"
        case .coffee: "Starbucks, Dunkin’, Peet’s"
        case .donutsAndSnacks: "Donut shops, ice cream, pretzels"
        case .gasStation: "Wawa, Sheetz, Buc-ee’s"
        }
    }

    var storageKey: String { "food.includes.\(rawValue)" }

    var includedByDefault: Bool { self == .fastCasual }

    /// Chain names, written in normalized form (see `FoodExclusions.normalized`).
    /// A place matches when its name is the chain name or starts with it. A
    /// name marked with "=" must match exactly, for short names that begin
    /// unrelated businesses, such as "Subway Diner".
    var chainNames: [String] {
        switch self {
        case .fastCasual:
            ["chipotle", "sweetgreen", "panera", "=cava", "qdoba", "moes southwest grill",
             "noodles and company", "potbelly", "jersey mikes", "jimmy johns", "firehouse subs",
             "=subway", "shake shack", "five guys", "=cosi", "chopt", "honeygrow", "just salad",
             "=dig", "dig inn", "mod pizza", "blaze pizza", "pieology", "and pizza", "zoes kitchen",
             "garbanzo", "pei wei", "cafe rio", "costa vida", "=salata", "first watch"]
        case .fastFood:
            ["mcdonalds", "burger king", "wendys", "taco bell", "kfc", "kentucky fried chicken",
             "popeyes", "arbys", "=sonic", "sonic drive in", "jack in the box", "carls jr", "hardees", "white castle",
             "checkers", "rallys", "del taco", "chick fil a", "bojangles", "churchs",
             "raising canes", "zaxbys", "culvers", "whataburger", "in n out", "long john silvers",
             "captain ds", "little caesars", "dominos", "pizza hut", "papa johns", "panda express",
             "wingstop", "krystal", "steak n shake", "freddys", "el pollo loco", "jollibee",
             "a and w", "dairy queen"]
        case .coffee:
            ["starbucks", "dunkin", "peets", "tim hortons", "caribou coffee", "dutch bros",
             "biggby", "costa coffee", "the coffee bean", "scooters coffee", "black rifle coffee",
             "philz coffee", "blue bottle"]
        case .donutsAndSnacks:
            ["dunkin", "krispy kreme", "tim hortons", "cinnabon", "auntie annes", "wetzels",
             "dairy queen", "baskin robbins", "cold stone", "carvel", "ben and jerrys", "ritas",
             "jamba", "smoothie king", "tropical smoothie", "insomnia cookies", "crumbl",
             "nothing bundt", "duck donuts", "shipley", "winchells", "yogurtland", "menchies",
             "pinkberry", "sweetfrog", "16 handles", "dippin dots", "great american cookies",
             "mrs fields", "pretzelmaker", "kung fu tea", "gong cha"]
        case .gasStation:
            ["wawa", "sheetz", "7 eleven", "circle k", "quiktrip", "racetrac", "kwik trip",
             "kum and go", "caseys", "speedway", "maverik", "buc ees", "loves travel stop",
             "pilot travel center", "flying j", "ta travel center", "petro stopping center",
             "royal farms", "cumberland farms", "stewarts shops", "getgo", "thorntons",
             "murphy usa", "holiday stationstores", "quickchek", "turkey hill minit market"]
        }
    }

    /// Words that mark a place as part of this group even when it isn't a chain,
    /// such as a local donut shop.
    var keywords: [String] {
        switch self {
        case .donutsAndSnacks:
            ["donut", "donuts", "doughnut", "doughnuts", "do nuts", "ice cream", "frozen yogurt",
             "froyo", "creamery", "custard", "smoothie", "smoothies", "bubble tea", "boba"]
        case .gasStation:
            ["gas station", "travel center", "travel plaza", "truck stop", "food mart"]
        default:
            []
        }
    }

    func matches(normalizedName name: String) -> Bool {
        let padded = " \(name) "
        return chainNames.contains { chain in
            chain.hasPrefix("=") ? name == chain.dropFirst() : padded.hasPrefix(" \(chain) ")
        } || keywords.contains { padded.contains(" \($0) ") }
    }
}

/// Places a person doesn't want in food results: whole groups of chains they
/// turned off, and individual chains they hid.
struct FoodExclusions {
    var excludedGroups: [FoodChainGroup] = []
    var hiddenChainNames: [String] = []

    static let none = FoodExclusions()

    func isHidden(_ placeName: String?) -> Bool {
        guard let placeName else { return false }
        let name = Self.normalized(placeName)
        return !name.isEmpty && hiddenChainNames.contains { Self.normalized($0) == name }
    }

    func isExcludedByGroup(_ placeName: String?) -> Bool {
        guard let placeName else { return false }
        let name = Self.normalized(placeName)
        return !name.isEmpty && excludedGroups.contains { $0.matches(normalizedName: name) }
    }

    /// Lowercased, without accents or punctuation, with "&" as "and", so
    /// "McDonald’s", "Chick-fil-A", and "&pizza" compare as "mcdonalds",
    /// "chick fil a", and "and pizza".
    static func normalized(_ name: String) -> String {
        let folded = name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .replacingOccurrences(of: "&", with: " and ")
        var result = ""
        for character in folded {
            if character.isLetter || character.isNumber {
                result.append(character)
            } else if character == "'" || character == "’" || character == "." {
                continue
            } else {
                result.append(" ")
            }
        }
        return result.split(separator: " ").joined(separator: " ")
    }

    /// The person's current exclusions, as stored by Preferences.
    static func current(defaults: UserDefaults = .standard) -> FoodExclusions {
        FoodExclusions(
            excludedGroups: FoodChainGroup.allCases.filter {
                !(defaults.object(forKey: $0.storageKey) as? Bool ?? $0.includedByDefault)
            },
            hiddenChainNames: HiddenChains.names(from: defaults.string(forKey: HiddenChains.storageKey) ?? "")
        )
    }
}

/// Chains the person hid from results, stored as one name per line.
enum HiddenChains {
    static let storageKey = "food.hiddenChains"

    static func names(from stored: String) -> [String] {
        stored.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    static func adding(_ name: String, to stored: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var names = names(from: stored)
        guard !trimmed.isEmpty, !FoodExclusions(hiddenChainNames: names).isHidden(trimmed) else { return stored }
        names.append(trimmed)
        return names.joined(separator: "\n")
    }

    static func removing(_ name: String, from stored: String) -> String {
        let target = FoodExclusions.normalized(name)
        return names(from: stored).filter { FoodExclusions.normalized($0) != target }.joined(separator: "\n")
    }
}

/// Which chain groups are included, for editing in Preferences and the search drawer.
struct ChainGroupSettings: DynamicProperty {
    @AppStorage(FoodChainGroup.fastCasual.storageKey)
    private var fastCasual = FoodChainGroup.fastCasual.includedByDefault
    @AppStorage(FoodChainGroup.fastFood.storageKey)
    private var fastFood = FoodChainGroup.fastFood.includedByDefault
    @AppStorage(FoodChainGroup.coffee.storageKey)
    private var coffee = FoodChainGroup.coffee.includedByDefault
    @AppStorage(FoodChainGroup.donutsAndSnacks.storageKey)
    private var donutsAndSnacks = FoodChainGroup.donutsAndSnacks.includedByDefault
    @AppStorage(FoodChainGroup.gasStation.storageKey)
    private var gasStation = FoodChainGroup.gasStation.includedByDefault

    func binding(for group: FoodChainGroup) -> Binding<Bool> {
        switch group {
        case .fastCasual: $fastCasual
        case .fastFood: $fastFood
        case .coffee: $coffee
        case .donutsAndSnacks: $donutsAndSnacks
        case .gasStation: $gasStation
        }
    }

    /// "All", "None", or the included groups by name.
    var summary: String {
        let included = FoodChainGroup.allCases.filter { binding(for: $0).wrappedValue }
        if included.count == FoodChainGroup.allCases.count { return "All" }
        if included.isEmpty { return "None" }
        return included.map(\.title).joined(separator: ", ")
    }
}
