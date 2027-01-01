import Combine
import MapKit

struct LocationSearchSuggestion: Identifiable, Equatable {
    enum Kind: Equatable {
        case place
        case contact
        case event
        case recent
        case shortcut

        var systemImage: String {
            switch self {
            case .shortcut: "mappin.circle.fill"
            case .recent: "clock.arrow.circlepath"
            case .place: "mappin.and.ellipse"
            case .contact: "person.crop.circle.fill"
            case .event: "calendar"
            }
        }
    }

    let title: String
    let subtitle: String
    var kind = Kind.place
    /// Text to look up when it differs from the shown title, such as a
    /// contact's address rather than their name.
    var searchQuery: String? = nil
    /// The MapKit completion this suggestion came from. Resolving it directly
    /// returns the place the person chose instead of re-searching the text.
    var completion: MKLocalSearchCompletion? = nil
    /// A place already found for this suggestion, used without another lookup.
    var mapItem: MKMapItem? = nil

    var id: String { "\(kind)|\(title)|\(subtitle)" }
    var query: String { searchQuery ?? (subtitle.isEmpty ? title : "\(title), \(subtitle)") }
}

@MainActor
final class LocationSearchCompleter: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {
    @Published private(set) var suggestions: [LocationSearchSuggestion] = []

    private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
    }

    func update(query: String, region: MKCoordinateRegion?) {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else {
            suggestions = []
            completer.queryFragment = ""
            return
        }
        if let region {
            completer.region = region
        }
        completer.queryFragment = trimmedQuery
    }

    func clear() {
        completer.queryFragment = ""
        suggestions = []
    }

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        // MKLocalSearchCompleter calls its delegate on the main thread.
        MainActor.assumeIsolated {
            self.suggestions = completer.results.prefix(12).map {
                LocationSearchSuggestion(title: $0.title, subtitle: $0.subtitle, completion: $0)
            }
        }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        Task { @MainActor in
            suggestions = []
        }
    }
}
