import Combine
import Foundation

/// Destinations the person chose in place search, most recent first. Only the
/// shown text and the text to look up again are kept; choosing a recent looks
/// the place up again instead of reusing stored map data.
@MainActor
final class RecentSearches: ObservableObject {
    private struct Entry: Codable, Equatable {
        let title: String
        let subtitle: String
        let query: String
    }

    static let storageKey = "search.recentDestinations"
    private static let limit = 16

    @Published private var entries: [Entry]
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        entries = defaults.data(forKey: Self.storageKey)
            .flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
    }

    var suggestions: [LocationSearchSuggestion] {
        entries.map {
            LocationSearchSuggestion(title: $0.title, subtitle: $0.subtitle, kind: .recent, searchQuery: $0.query)
        }
    }

    /// Moves the chosen destination to the front, removing an older copy.
    func record(_ suggestion: LocationSearchSuggestion) {
        let query = suggestion.query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        // Event rows lead with their date, which doesn't belong in a recent.
        let subtitle = suggestion.kind == .event ? query : suggestion.subtitle
        let entry = Entry(title: suggestion.title, subtitle: subtitle, query: query)
        entries.removeAll { $0.query.caseInsensitiveCompare(query) == .orderedSame && $0.title == entry.title }
        entries.insert(entry, at: 0)
        if entries.count > Self.limit { entries.removeLast(entries.count - Self.limit) }
        if let data = try? JSONEncoder().encode(entries) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }
}
