import MapKit
import SwiftUI
import SwiftData

struct FindMyStopView: View {
    private enum RouteTab: CaseIterable, Identifiable {
        case driving, restaurants, charging

        var id: Self { self }
        var systemImage: String {
            switch self {
            case .driving: "car.fill"
            case .restaurants: "fork.knife"
            case .charging: "bolt.fill"
            }
        }
        var accessibilityTitle: LocalizedStringKey {
            switch self {
            case .driving: "Driving"
            case .restaurants: "Restaurant preferences"
            case .charging: "Charging needs"
            }
        }
    }

    @Query private var savedStops: [SavedStop]
    @Query(sort: \SavedRestaurantChain.savedAt, order: .reverse) private var savedChains: [SavedRestaurantChain]
    @Query private var savedRestaurants: [SavedRestaurantLocation]
    @StateObject private var service = RouteStopService()
    /// Shared with the search screen so the route form starts with its location.
    @ObservedObject var locationService: LocationService
    @ObservedObject var personalPlaces: PersonalPlacesService
    let searchService: MapSearchService
    let region: MKCoordinateRegion?
    private enum Field { case start, end }
    @FocusState private var focusedField: Field?
    @StateObject private var completer = LocationSearchCompleter()
    @State private var selectionTask: Task<Void, Never>?
    @Binding var origin: RouteEndpoint
    @Binding var destination: RouteEndpoint
    private var needsLocation: Bool { origin.isCurrent || destination.isCurrent }
    private var hasEndpoints: Bool {
        (origin.isCurrent || !origin.trimmedQuery.isEmpty) &&
        (destination.isCurrent || !destination.trimmedQuery.isEmpty)
    }
    @AppStorage(RouteWindowSettings.unitKey) private var unit = RouteWindowSettings.defaultUnit
    @AppStorage(RouteWindowSettings.lowerKey) private var lower = RouteWindowSettings.defaultLower
    @AppStorage(RouteWindowSettings.upperKey) private var upper = RouteWindowSettings.defaultUpper
    @AppStorage(DrivingDetour.storageKey) private var maximumDetour = DrivingDetour.defaultMinutes
    @AppStorage(FoodPreferenceKeys.maximumWalkingMinutes) private var maximumWalkingMinutes = FoodPreferenceKeys.defaultWalkingMinutes
    @State private var selectedTab = RouteTab.driving
    @State private var isStopWindowExpanded = false
    @State private var isSearching = false
    @State private var errorMessage: String?
    @State private var options: [RouteSearchContext] = []
    @State private var searchTask: Task<Void, Never>?
    let onResults: (RouteStopResults) -> Void


    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                routeTabs

                switch selectedTab {
                case .driving:
                    drivingContent
                case .restaurants:
                    VStack(spacing: 14) {
                        RestaurantPreferencesCard(includesWalking: false)
                        walkingCard
                    }
                case .charging:
                    ChargingPreferencesCard()
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(.subheadline)
                        .foregroundStyle(.red)
                }
            }
            .padding(16)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 8) {
                if selectionTask != nil {
                    ProgressView("Finding place…")
                } else if isSearching {
                    ProgressView(service.progress)
                    Button("Cancel search") { cancel(); isSearching = false }
                } else {
                    Button(action: { search() }) {
                        Label("Show routes", systemImage: "map")
                            .font(.headline).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!hasEndpoints || (needsLocation && locationService.location == nil))
                }
            }
            .padding().background(.regularMaterial)
        }
        .onAppear {
            if locationService.location == nil { locationService.requestCurrentLocation() }
        }
        .sheet(isPresented: Binding(get: { !options.isEmpty }, set: { if !$0 { options = [] } })) {
            RoutePicker(options: options, summary: stopWindowSummary) { choice in
                options = []
                search(choice)
            }
        }
        .onChange(of: focusedField) { _, _ in updateSuggestions() }
        .onChange(of: selectedTab) { _, _ in focusedField = nil }
        .onDisappear {
            selectionTask?.cancel()
            cancel()
        }
    }

    private var routeTabs: some View {
        HStack(spacing: 8) {
            ForEach(RouteTab.allCases) { tab in
                Button {
                    withAnimation(.snappy) { selectedTab = tab }
                } label: {
                    Image(systemName: tab.systemImage)
                        .font(.title3)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                }
                .buttonStyle(.plain)
                .foregroundStyle(selectedTab == tab ? .white : .primary)
                .background(selectedTab == tab ? Color.blue : Color.clear, in: Capsule())
                .accessibilityLabel(tab.accessibilityTitle)
                .accessibilityAddTraits(selectedTab == tab ? .isSelected : [])
            }
        }
        .padding(5)
        .background(.secondary.opacity(0.12), in: Capsule())
    }

    private var drivingContent: some View {
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                VStack(spacing: 8) {
                    routeField($origin, isStart: true)
                    routeField($destination, isStart: false)
                }
                Button {
                    focusedField = nil
                    let previousStart = origin
                    origin = destination
                    destination = previousStart
                    errorMessage = nil
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.title3.weight(.semibold))
                        .frame(width: 44, height: 44)
                        .background(.blue.opacity(0.1), in: Circle())
                }
                .accessibilityLabel("Swap start and destination")
                .disabled(isSearching || !hasEndpoints)
            }

            .disabled(selectionTask != nil)
            if let focusedField, !isSearching {
                let endpoint = focusedField == .start ? origin : destination
                if endpoint.place == nil && endpoint.trimmedQuery.count >= 2 {
                    VStack(spacing: 0) {
                        ForEach(personalPlaces.contactSuggestions(matching: endpoint.query) + completer.suggestions) { suggestion in
                            PlaceSuggestionRow(suggestion: suggestion) {
                                select(suggestion, for: focusedField)
                            }
                            Divider()
                        }
                    }
                }
            }

            if needsLocation, let error = locationService.errorMessage {
                Text(error).font(.caption).foregroundStyle(.red)
            }

            DisclosureGroup(isExpanded: $isStopWindowExpanded) {
                StopWindowEditor()
                    .padding(.top, 12)
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Target Stop Window").font(.headline)
                    Text(stopWindowSummary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(14)
            .background(.background.opacity(0.82), in: RoundedRectangle(cornerRadius: 16))
            .disabled(isSearching)
        }
    }

    private var walkingCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("How far are you willing to walk?").font(.headline)
            Picker("Maximum walking time", selection: $maximumWalkingMinutes) {
                ForEach(FoodPreferenceKeys.walkingMinuteChoices, id: \.self) { minutes in
                    Text("\(minutes) min").tag(minutes)
                }
            }
            .pickerStyle(.segmented)
        }
        .padding(14)
        .background(.background.opacity(0.82), in: RoundedRectangle(cornerRadius: 16))
    }

    private func updateSuggestions() {
        completer.clear()
        guard let focusedField else { return }
        let endpoint = focusedField == .start ? origin : destination
        guard endpoint.place == nil, endpoint.trimmedQuery.count >= 2 else { return }
        completer.update(query: endpoint.query, region: region)
    }

    private func select(_ suggestion: LocationSearchSuggestion, for field: Field) {
        focusedField = nil
        errorMessage = nil
        selectionTask?.cancel()
        selectionTask = Task {
            defer { if !Task.isCancelled { selectionTask = nil } }
            do {
                guard let place = try await searchService.resolve(suggestion) else {
                    errorMessage = "Couldn’t find that address. Try another place."
                    return
                }
                try Task.checkCancellation()
                let endpoint = RouteEndpoint(query: suggestion.title, place: place, subtitle: suggestion.subtitle)
                if field == .start { origin = endpoint } else { destination = endpoint }
            } catch {
                if !Task.isCancelled { errorMessage = "Couldn’t find that place. Try again." }
            }
        }
    }

    private func routeField(_ endpoint: Binding<RouteEndpoint>, isStart: Bool) -> some View {
        let value = endpoint.wrappedValue
        let defaultValue: RouteEndpoint = isStart && !destination.isCurrent ? .current : RouteEndpoint(query: "")
        let text = Binding(
            get: { endpoint.wrappedValue.query },
            set: { query in
                guard query != endpoint.wrappedValue.query else { return }
                endpoint.wrappedValue = query.isEmpty ? defaultValue : RouteEndpoint(query: query)
                errorMessage = nil
                updateSuggestions()
            }
        )
        return HStack(spacing: 10) {
            Image(systemName: value.isCurrent ? "location.fill" : "circle.fill")
                .foregroundStyle(value.isCurrent ? Color.blue : (isStart ? .green : .red))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                TextField(value.isCurrent ? "My location" : (isStart ? "Starting place" : "Destination"), text: text)
                    .focused($focusedField, equals: isStart ? .start : .end)
                    .textInputAutocapitalization(.words)
                    .font(.body.weight(.semibold))
                    .accessibilityLabel(isStart ? "Route start" : "Route destination")
                    .accessibilityValue(value.isCurrent ? "My location" : value.query)
                if let subtitle = value.subtitle, !subtitle.isEmpty {
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
            }
            if !value.query.isEmpty {
                Button { text.wrappedValue = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .accessibilityLabel(defaultValue.isCurrent ? "Use my location" : "Clear place")
            }
        }
        .padding(14)
        .background(.background.opacity(0.86), in: RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14).stroke(.secondary.opacity(0.2))
        }
        .disabled(isSearching)
    }

    private var stopWindowSummary: String {
        SearchPreferenceValues.stopWindowDescription(unit: unit, lower: lower, upper: upper)
    }

    private func search(_ choice: RouteSearchContext? = nil) {
        focusedField = nil
        isSearching = true
        errorMessage = nil
        let taste = FoodTaste.current(savedChains: savedChains, savedPlaces: savedRestaurants)
        searchTask = Task {
            do {
                if let choice {
                    let result = try await service.search(choice, savedChargers: savedStops.map { ChargerResult(savedStop: $0) })
                    try Task.checkCancellation()
                    onResults(result)
                } else {
                    let routes = try await service.routeOptions(
                        origin: origin,
                        location: locationService.location,
                        destination: destination,
                        window: StopWindow(unit: unit, lower: lower, upper: upper),
                        maximumDetour: maximumDetour,
                        taste: taste
                    )
                    try Task.checkCancellation()
                    options = routes
                }
            } catch {
                guard !Task.isCancelled else { return }
                switch error {
                case let failure as AFDCCatalogError:
                    errorMessage = failure.localizedDescription
                case MapSearchFailure.throttled:
                    errorMessage = "Apple Maps is limiting requests. Please wait a moment and try again."
                case MapSearchFailure.networkUnavailable:
                    errorMessage = "Check your internet connection and try again."
                case let failure as RouteFailure:
                    errorMessage = failure.localizedDescription
                default:
                    errorMessage = "The route search couldn’t finish. Check your connection and try again."
                }
            }
            isSearching = false
        }
    }

    private func cancel() {
        searchTask?.cancel()
        service.cancel()
    }
}

private struct RoutePicker: View {
    @Environment(\.dismiss) private var dismiss
    let options: [RouteSearchContext]
    let summary: String
    let onSearch: (RouteSearchContext) -> Void
    @State private var selection: Int?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Label {
                        Text("Estimated stop window · \(summary)")
                    } icon: {
                        Image(systemName: "circle.fill").foregroundStyle(.orange)
                    }
                    .font(.subheadline)
                    ForEach(options.indices, id: \.self) { index in
                        let option = options[index]
                        let fits = option.windowTotal > option.window.lower
                        Button { selection = index } label: {
                            RoutePreview(option: option, number: index + 1, selected: selection == index)
                        }
                        .buttonStyle(.plain)
                        .disabled(!fits)
                        .accessibilityAddTraits(selection == index ? .isSelected : [])
                    }
                }
                .padding()
            }
            .navigationTitle(options.count == 1 ? "Review route" : "Choose a route")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Back") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button {
                    if let selection { onSearch(options[selection]) }
                } label: {
                    Text("Search for food and chargers").bold().frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(selection == nil)
                .padding().background(.regularMaterial)
            }
            .onAppear {
                if options.count == 1, let only = options.first, only.windowTotal > only.window.lower {
                    selection = 0
                }
            }
        }
    }
}

private struct RoutePreview: View {
    let option: RouteSearchContext
    let number: Int
    let selected: Bool

    var body: some View {
        let route = option.route
        let rect = route.polyline.boundingMapRect
        let fits = option.windowTotal > option.window.lower
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading) {
                    Text(route.name.isEmpty ? "Route \(number)" : "Via \(route.name)").font(.headline)
                    let duration = Duration.seconds(route.expectedTravelTime).formatted(.units(allowed: [.hours, .minutes]))
                    Text("\(duration) · \(Int((route.distance / 1609.344).rounded())) mi")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title2).foregroundStyle(selected ? Color.blue : .secondary)
            }
            Map(initialPosition: .rect(rect.insetBy(dx: -rect.width * 0.12, dy: -rect.height * 0.12)), interactionModes: []) {
                MapPolyline(route.polyline).stroke(.blue, lineWidth: 4)
                if fits {
                    MapPolyline(RouteGeometry(polyline: route.polyline).stopSegment(option.window, total: option.windowTotal))
                        .stroke(.orange, lineWidth: 7)
                }
            }
            .frame(height: 180)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            if !fits {
                Text("This drive ends before your stop window. Go back to choose an earlier window.")
                    .font(.subheadline)
            }
        }
        .padding(12)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(selected ? Color.blue : .secondary.opacity(0.3), lineWidth: 2))
        .contentShape(Rectangle())
    }
}
