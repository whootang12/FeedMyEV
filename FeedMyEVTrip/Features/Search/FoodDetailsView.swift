import MapKit
import SwiftData
import SwiftUI

struct SelectedFood: Identifiable {
    let id = UUID()
    let mapItem: MKMapItem
    let charger: MKMapItem
    let distanceAndWalk: String
}

struct FoodDetailsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.modelContext) private var modelContext
    @Query private var savedChains: [SavedRestaurantChain]
    @Query private var savedLocations: [SavedRestaurantLocation]
    @AppStorage(HiddenChains.storageKey) private var hiddenChains = ""

    let food: MKMapItem
    let charger: MKMapItem
    let distanceAndWalk: String

    @State private var noteDraft = ""
    @State private var isSyncingNote = false
    @State private var isReporting = false

    var body: some View {
        NavigationStack {
            details
                .navigationTitle(food.name ?? "Food details")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(role: .close) { dismiss() }
                    }
                }
        }
    }

    private var details: some View {
            List {
                Section {
                    Label(distanceAndWalk, systemImage: "figure.walk")

                    Label(address, systemImage: "mappin.and.ellipse")

                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(foodTypesText)
                            Text(foodTypeSource)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "fork.knife")
                    }

                    Button {
                        isReporting = true
                    } label: {
                        Label("Report wrong food type", systemImage: "exclamationmark.bubble")
                    }

                    if let phoneNumber = food.phoneNumber {
                        Link(destination: phoneURL(phoneNumber)) {
                            Label(phoneNumber, systemImage: "phone")
                        }
                    }

                    if let website = food.url {
                        Link(destination: website) {
                            Label("Website", systemImage: "safari")
                        }
                    }
                }

                Section {
                    Button(action: toggleChain) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(isChainSaved ? "Saved chain" : "Save chain")
                                if let chainName {
                                    Text(chainName)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        } icon: {
                            Image(systemName: isChainSaved ? "bookmark.fill" : "bookmark")
                        }
                    }
                    .disabled(chainName == nil)

                    Button(action: toggleLocation) {
                        Label(
                            isLocationSaved ? "Saved location" : "Save this location",
                            systemImage: isLocationSaved ? "mappin.circle.fill" : "mappin.circle"
                        )
                    }

                    TextField("Notes", text: $noteDraft, axis: .vertical)
                        .lineLimit(3...8)
                } header: {
                    Text("Save")
                } footer: {
                    Text("A saved chain matches this restaurant’s name wherever it appears. Notes belong to this location.")
                }

                Section {
                    Button(role: isChainHidden ? nil : .destructive, action: toggleHidden) {
                        Label(
                            isChainHidden ? "Show this chain again" : "Hide this chain",
                            systemImage: isChainHidden ? "eye" : "eye.slash"
                        )
                    }
                    .disabled(chainName == nil)
                } footer: {
                    Text("A hidden chain is left out of results everywhere, unless you saved that exact location. Manage hidden chains in Preferences.")
                }

                Section("More details") {
                    Button {
                        MKMapItem.openMaps(with: [charger, food], launchOptions: [
                            MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking
                        ])
                    } label: {
                        Label("Open in Apple Maps", systemImage: "map.fill")
                    }

                    Button {
                        if let googleMapsURL { openURL(googleMapsURL) }
                    } label: {
                        Label("Open in Google Maps", systemImage: "globe")
                    }

                    Button {
                        if let yelpURL { openURL(yelpURL) }
                    } label: {
                        Label("Search on Yelp", systemImage: "star.bubble")
                    }
                }
            }
            .sheet(isPresented: $isReporting) {
                ReportFoodTypeView(
                    food: food,
                    appTypes: foodClassification.types,
                    recognizedBy: foodTypeSource
                )
            }
            .onAppear {
                replaceNoteDraft(matchingLocation()?.note ?? "")
            }
            .onChange(of: noteDraft) { _, newValue in
                if isSyncingNote {
                    isSyncingNote = false
                    return
                }
                persistLocationNote(newValue)
            }
    }

    private var foodClassification: (types: [FoodType], source: FoodType.ClassificationSource) {
        FoodType.classification(ofName: food.name, category: food.pointOfInterestCategory)
    }

    /// The matched types by name; a type turned off in Preferences is marked,
    /// since a saved chain or location can still show it.
    private var foodTypesText: String {
        let excluded = FoodExclusions.current().excludedTypes
        return foodClassification.types
            .map { excluded.contains($0) ? "\($0.title) (off)" : $0.title }
            .joined(separator: ", ")
    }

    private var foodTypeSource: String {
        switch foodClassification.source {
        case .name: "Recognized by name"
        case .appleMapsCategory(.cafe): "Apple Maps lists it as a café"
        case .appleMapsCategory(.bakery): "Apple Maps lists it as a bakery"
        case .appleMapsCategory: "From its Apple Maps category"
        case .unrecognized: "Name not recognized, so it counts as sit-down"
        }
    }

    private var chainName: String? {
        let trimmed = food.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    private var isChainSaved: Bool {
        savedChains.contains { $0.matches(placeName: food.name) }
    }

    private var isChainHidden: Bool {
        FoodExclusions(hiddenChainNames: HiddenChains.names(from: hiddenChains)).isHidden(food.name)
    }

    private var isLocationSaved: Bool {
        savedLocations.contains { matchesCurrentPlace($0) }
    }

    private var address: String {
        food.addressRepresentations?.fullAddress(
            includingRegion: true,
            singleLine: true
        ) ?? food.address?.fullAddress ?? "Address unavailable"
    }

    private func toggleChain() {
        guard let chainName else { return }
        let matches = fetchedChains().filter { $0.matches(placeName: chainName) }
        if matches.isEmpty {
            hiddenChains = HiddenChains.removing(chainName, from: hiddenChains)
            modelContext.insert(SavedRestaurantChain(name: chainName))
        } else {
            matches.forEach(modelContext.delete)
        }
    }

    /// Hiding a chain also stops saving it, since the two contradict each other.
    private func toggleHidden() {
        guard let chainName else { return }
        if isChainHidden {
            hiddenChains = HiddenChains.removing(chainName, from: hiddenChains)
        } else {
            fetchedChains().filter { $0.matches(placeName: chainName) }.forEach(modelContext.delete)
            hiddenChains = HiddenChains.adding(chainName, to: hiddenChains)
        }
    }

    private func toggleLocation() {
        let matches = fetchedLocations().filter(matchesCurrentPlace)
        if matches.isEmpty {
            modelContext.insert(makeLocation(note: noteDraft))
        } else {
            matches.forEach(modelContext.delete)
            replaceNoteDraft("")
        }
    }

    private func persistLocationNote(_ text: String) {
        if let location = fetchedLocations().first(where: matchesCurrentPlace) {
            if location.note != text { location.note = text }
            return
        }
        guard !text.isEmpty else { return }
        modelContext.insert(makeLocation(note: text))
    }

    private func replaceNoteDraft(_ text: String) {
        guard noteDraft != text else { return }
        isSyncingNote = true
        noteDraft = text
    }

    private func matchesCurrentPlace(_ location: SavedRestaurantLocation) -> Bool {
        location.matches(
            placeIdentifier: food.identifier?.rawValue,
            latitude: food.location.coordinate.latitude,
            longitude: food.location.coordinate.longitude
        )
    }

    private func makeLocation(note: String) -> SavedRestaurantLocation {
        let trimmedName = food.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return SavedRestaurantLocation(
            name: trimmedName.isEmpty ? "Restaurant" : trimmedName,
            address: storedAddress,
            latitude: food.location.coordinate.latitude,
            longitude: food.location.coordinate.longitude,
            mapItemIdentifier: food.identifier?.rawValue,
            note: note
        )
    }

    private var storedAddress: String {
        let formatted = food.addressRepresentations?.fullAddress(
            includingRegion: true,
            singleLine: true
        ) ?? food.address?.fullAddress ?? ""
        return formatted == "Address unavailable" ? "" : formatted
    }

    private func fetchedChains() -> [SavedRestaurantChain] {
        (try? modelContext.fetch(FetchDescriptor<SavedRestaurantChain>())) ?? []
    }

    private func fetchedLocations() -> [SavedRestaurantLocation] {
        (try? modelContext.fetch(FetchDescriptor<SavedRestaurantLocation>())) ?? []
    }

    private func matchingLocation() -> SavedRestaurantLocation? {
        fetchedLocations().first(where: matchesCurrentPlace)
    }

    private func phoneURL(_ phoneNumber: String) -> URL {
        let allowed = phoneNumber.filter { $0.isNumber || $0 == "+" }
        return URL(string: "tel:\(allowed)")!
    }

    private var googleMapsURL: URL? {
        let origin = charger.location.coordinate
        let destination = food.location.coordinate
        var components = URLComponents(string: "https://www.google.com/maps/dir/")
        components?.queryItems = [
            URLQueryItem(name: "api", value: "1"),
            URLQueryItem(name: "origin", value: "\(origin.latitude),\(origin.longitude)"),
            URLQueryItem(name: "destination", value: "\(destination.latitude),\(destination.longitude)"),
            URLQueryItem(name: "travelmode", value: "walking")
        ]
        return components?.url
    }

    private var yelpURL: URL? {
        let coordinate = food.location.coordinate
        var components = URLComponents(string: "https://www.yelp.com/search")
        components?.queryItems = [
            URLQueryItem(name: "find_desc", value: food.name ?? "Food"),
            URLQueryItem(
                name: "find_loc",
                value: "\(coordinate.latitude),\(coordinate.longitude)"
            )
        ]
        return components?.url
    }
}
