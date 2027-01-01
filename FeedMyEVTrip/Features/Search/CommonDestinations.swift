import MapKit
import SwiftUI

/// A shortcut is saved only after the user confirms its label and address.
private struct CommonDestination: Codable, Identifiable {
    var id = UUID()
    var isHome = false
    var label = ""
    var address = ""
    var latitude: Double?
    var longitude: Double?

    var suggestion: LocationSearchSuggestion? {
        guard let latitude, let longitude else { return nil }
        let item = MKMapItem(location: CLLocation(latitude: latitude, longitude: longitude),
                             address: MKAddress(fullAddress: address, shortAddress: nil))
        item.name = label
        return LocationSearchSuggestion(title: label, subtitle: address, kind: .shortcut, searchQuery: address, mapItem: item)
    }
}

struct CommonDestinations: View {
    @ObservedObject var personalPlaces: PersonalPlacesService
    let onSelect: (LocationSearchSuggestion) -> Void
    @AppStorage("search.commonDestinations") private var data = Data()
    @State private var editing: CommonDestination?

    private var places: [CommonDestination] {
        (try? JSONDecoder().decode([CommonDestination].self, from: data)) ?? []
    }

    var body: some View {
        let home = places.first(where: \.isHome) ?? CommonDestination(isHome: true, label: "Home")
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                shortcut(home)
                Button { editing = CommonDestination() } label: {
                    Image(systemName: "plus").frame(width: 44, height: 44)
                }
                .background(.blue.opacity(0.1), in: Circle())
                .accessibilityLabel("Add a common location")
            }
            ForEach(places.filter { !$0.isHome }) { shortcut($0) }
        }
        .sheet(item: $editing) { place in
            DestinationEditor(personalPlaces: personalPlaces, draft: place) { updated in
                var list = places
                if let index = list.firstIndex(where: { $0.id == updated.id }) {
                    list[index] = updated
                } else {
                    list.append(updated)
                }
                save(list)
            }
        }
    }

    private func save(_ places: [CommonDestination]) {
        if let encoded = try? JSONEncoder().encode(places) { data = encoded }
    }

    private func shortcut(_ place: CommonDestination) -> some View {
        HStack(spacing: 0) {
            Button {
                if let suggestion = place.suggestion { onSelect(suggestion) }
                else { editing = place }
            } label: {
                HStack {
                    Image(systemName: place.isHome ? "house.fill" : "mappin.circle.fill")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(place.label).font(.headline)
                        Text(place.address.isEmpty ? "Set home address" : place.address)
                            .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                    Spacer()
                }
                .padding(12).contentShape(Rectangle())
            }
            if !place.address.isEmpty {
                Menu {
                    Button("Edit \(place.label)", systemImage: "pencil") { editing = place }
                    Button("Remove \(place.label)", systemImage: "trash", role: .destructive) {
                        save(places.filter { $0.id != place.id })
                    }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 44, height: 44)
                }
                .accessibilityLabel("Options for \(place.label)")
            }
        }
        .background(.background.opacity(0.85), in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct DestinationEditor: View {
    @ObservedObject var personalPlaces: PersonalPlacesService
    @State var draft: CommonDestination
    let onSave: (CommonDestination) -> Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var completer = LocationSearchCompleter()
    @StateObject private var search = MapSearchService()
    @State private var query = ""
    @State private var lookup: Task<Void, Never>?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                if !draft.isHome {
                    TextField("Name, e.g. Work", text: $draft.label)
                }
                if !draft.address.isEmpty {
                    Label(draft.address, systemImage: "mappin.circle.fill")
                }
                Section {
                    TextField("Address, place or contact", text: $query)
                        .textContentType(.fullStreetAddress)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .onSubmit { useTypedAddress() }
                        .onChange(of: query) { _, value in
                            errorMessage = nil
                            completer.update(query: value, region: nil)
                        }
                    if lookup != nil { ProgressView("Finding address…") }
                    if let errorMessage { Text(errorMessage).foregroundStyle(.red) }
                    if !trimmedQuery.isEmpty {
                        ForEach(personalPlaces.contactSuggestions(matching: query) + completer.suggestions) { suggestion in
                            PlaceSuggestionRow(suggestion: suggestion) { resolve(suggestion) }
                                .listRowInsets(EdgeInsets())
                        }
                        Button("Use typed address", action: useTypedAddress)
                    }
                } header: {
                    Text(draft.address.isEmpty ? "Choose a location" : "Change location")
                } footer: {
                    if draft.isHome { Text("Search for your name to choose an address from Contacts, or enter your home address.") }
                }
            }
            .disabled(lookup != nil)
            .navigationTitle(draft.isHome ? "Set Home" : "Common location")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        draft.label = draft.label.trimmingCharacters(in: .whitespacesAndNewlines)
                        onSave(draft)
                        dismiss()
                    }
                    .disabled(draft.suggestion == nil || lookup != nil || !trimmedQuery.isEmpty ||
                              draft.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onDisappear { lookup?.cancel() }
        }
    }

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func useTypedAddress() {
        guard !trimmedQuery.isEmpty else { return }
        resolve(LocationSearchSuggestion(title: trimmedQuery, subtitle: ""))
    }

    private func resolve(_ suggestion: LocationSearchSuggestion) {
        guard lookup == nil else { return }
        lookup = Task {
            defer { lookup = nil }
            do {
                guard let item = try await search.resolve(suggestion)?.mapItem else {
                    throw MapSearchFailure.serviceUnavailable
                }
                try Task.checkCancellation()
                draft.address = item.address?.fullAddress ?? suggestion.query
                draft.latitude = item.location.coordinate.latitude
                draft.longitude = item.location.coordinate.longitude
                query = ""
            } catch {
                if !Task.isCancelled { errorMessage = "Couldn’t find that address. Try a more specific place." }
            }
        }
    }
}
