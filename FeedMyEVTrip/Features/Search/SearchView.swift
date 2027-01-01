import MapKit
import SwiftData
import SwiftUI

// MARK: - Charger search

struct SearchView: View {
    private let startingRegion = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 40.3493, longitude: -74.6597),
        latitudinalMeters: 35_000,
        longitudinalMeters: 35_000
    )

    @Environment(\.modelContext) private var modelContext
    @Query private var savedStops: [SavedStop]
    @Query(sort: \SavedRestaurantChain.savedAt, order: .reverse) private var savedChains: [SavedRestaurantChain]
    @Query private var savedRestaurants: [SavedRestaurantLocation]
    @ObservedObject private var hiddenLocations = HiddenLocations.shared
    @StateObject private var locationService = LocationService()
    @StateObject private var searchService = MapSearchService()
    @StateObject private var stopService = RouteStopService()
    @StateObject private var locationCompleter = LocationSearchCompleter()
    @StateObject private var personalPlaces = PersonalPlacesService()
    @StateObject private var recentSearches = RecentSearches()
    @AppStorage(FoodPreferenceKeys.maximumWalkingMinutes)
    private var maximumWalkingMinutes = FoodPreferenceKeys.defaultWalkingMinutes
    @AppStorage(HiddenChains.storageKey) private var hiddenChains = ""
    @State private var cameraPosition: MapCameraPosition
    @State private var destination = ""
    @State private var isPlaceSearchPresented = false
    @State private var selectedDestinationPlace: SearchPlace?
    @State private var selectedDestinationSubtitle: String?
    @State private var destinationSelectionTask: Task<Void, Never>?
    @State private var routeStart = RouteEndpoint.current
    @State private var routeDestination = RouteEndpoint.current
    @State private var resultAreaName = "your location"
    @State private var isEditingSearch = true
    @State private var searchMode = SearchMode.nearby
    @State private var showsNearbyResults = false
    @State private var panelSize = SearchDrawerSize.compact
    @State private var resultsPanelSize = SearchDrawerSize.medium
    @State private var hasSearched = false
    @State private var waitingForNearbyLocation = false
    @State private var searchesAfterLocationRequest = false
    @State private var resultsRegion: MKCoordinateRegion?
    @State private var selectedDestinationDriveTime: String?
    @State private var driveTimeTask: Task<Void, Never>?
    private let preferenceValues = SearchPreferenceValues()

    private enum SearchMode: String, CaseIterable {
        case route = "Along a route", nearby = "Near a place"
    }
    private enum ResultsTab: CaseIterable, Identifiable {
        case results, restaurants, charging

        var id: Self { self }
        var systemImage: String {
            switch self {
            case .results: "list.bullet"
            case .restaurants: "fork.knife"
            case .charging: "bolt.fill"
            }
        }
        var accessibilityTitle: LocalizedStringKey {
            switch self {
            case .results: "Charging results"
            case .restaurants: "Restaurant preferences"
            case .charging: "Charging needs"
            }
        }
    }
    @State private var routeResults: RouteStopResults?
    /// Food-first results for a searched area, when not searching a route.
    @State private var nearbyResults: NearbyStopResults?
    @State private var resultsTab = ResultsTab.results
    @State private var isResultsStopWindowExpanded = false
    @State private var showsOtherChargers = false
    @State private var chargers: [ChargerResult] = []
    /// Result chargers opened since the current results appeared.
    @State private var seenChargerIDs: Set<UUID> = []
    @State private var selectedCharger: ChargerResult?
    @State private var nearbyFood: [MKMapItem] = []
    @State private var isSearching = false
    @State private var isLoadingFood = false
    @State private var message: String?
    @State private var visibleRegion: MKCoordinateRegion?
    @State private var showsSearchHere = false
    @State private var suppressesNextCameraPrompt = true
    @State private var isShowingStopArea = false
    @State private var selectedFoodDetails: SelectedFood?
    /// Restaurant details opened from the results list close back to the list.
    @State private var detailsReturnToResults = false
    @State private var feed: [RestaurantResult] = []
    @State private var highlightedFoodID: String?
    @State private var moreFeedback: String?
    @State private var nearbyCheckTask: Task<Void, Never>?
    @State private var chargerNoteDraft = ""
    @State private var isSyncingChargerNote = false
    @State private var areaSearchTask: Task<Void, Never>?
    @State private var foodSearchTask: Task<Void, Never>?
    /// Checks of route chargers the first search skipped. Each waits for the
    /// one before it, so they build on the latest results.
    @State private var routeCheckTask: Task<Void, Never>?
    @State private var isCheckingMoreChargers = false
    /// The route charger whose driving time is being checked.
    @State private var checkingChargerID: UUID?
    /// The selected charger whose food lookup failed.
    @State private var foodLookupFailedID: UUID?
    @AppStorage(RouteWindowSettings.unitKey) private var windowUnit = RouteWindowSettings.defaultUnit
    @AppStorage(RouteWindowSettings.lowerKey) private var windowLower = RouteWindowSettings.defaultLower
    @AppStorage(RouteWindowSettings.upperKey) private var windowUpper = RouteWindowSettings.defaultUpper
    @AppStorage(DrivingDetour.storageKey) private var maximumDetour = DrivingDetour.defaultMinutes

    init() {
        _cameraPosition = State(initialValue: .region(startingRegion))
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottom) {
                mapView
                    .ignoresSafeArea(edges: .top)

                if showsSearchHere && routeResults == nil && searchMode == .nearby && selectedCharger == nil && !isSearching {
                    Button("Search here", action: searchVisibleRegion)
                        .buttonStyle(.borderedProminent)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .padding(.top, geometry.safeAreaInsets.top + 10)
                }

                SearchDrawerSurface(
                    size: $panelSize,
                    availableHeight: geometry.size.height
                ) {
                    searchPanel
                }
            }
        }
        .onChange(of: locationService.location?.timestamp) { _, _ in
            guard waitingForNearbyLocation else { return }
            waitingForNearbyLocation = false
            if searchesAfterLocationRequest {
                searchesAfterLocationRequest = false
                centerOnCurrentLocation()
            } else {
                moveMapToCurrentLocation()
            }
        }
        .onChange(of: chargerNoteDraft) { _, newValue in
            if isSyncingChargerNote {
                isSyncingChargerNote = false
                return
            }
            persistChargerNote(newValue)
        }
        .onChange(of: destination) { _, query in
            guard isPlaceSearchPresented else { return }
            locationCompleter.update(query: query, region: visibleRegion)
        }
        .onChange(of: isLoadingFood) { _, isLoading in
            if !isLoading { persistChargerNote(chargerNoteDraft) }
        }
        .onChange(of: hiddenLocations.entries.map(\.id)) { old, new in
            guard new.count > old.count else { return }
            refreshFeed()
            moreFeedback = "Location hidden. Restore it in Preferences → Hidden Locations."
            if feed.isEmpty { message = nil }
        }
        .onChange(of: hiddenChains) { _, _ in removeHiddenFood() }
        .sheet(item: $selectedFoodDetails, onDismiss: foodDetailsDismissed) { selection in
            FoodDetailsView(
                food: selection.mapItem,
                charger: selection.charger,
                distanceAndWalk: selection.distanceAndWalk
            )
            .presentationDetents([.medium, .large])
        }
        .alert("Location unavailable", isPresented: Binding(
            get: { locationService.errorMessage != nil },
            set: { if !$0 { locationService.clearError(); waitingForNearbyLocation = false } }
        )) {
            Button("OK", role: .cancel) { locationService.clearError(); waitingForNearbyLocation = false }
        } message: {
            Text(locationService.errorMessage ?? "Please try again.")
        }
        .onDisappear {
            destinationSelectionTask?.cancel()
            locationCompleter.clear()
        }
    }

    private var mapView: some View {
        Map(position: $cameraPosition) {
            UserAnnotation()
            if let results = routeResults {
                MapPolyline(results.route.polyline).stroke(.blue.opacity(0.55), lineWidth: 5)
                MapPolyline(results.stopSegment).stroke(.orange, lineWidth: 7)
                Marker("Start", systemImage: "play.fill", coordinate: results.startCoordinate).tint(.blue)
                Marker("Destination: \(results.destinationName)", systemImage: "flag.checkered", coordinate: results.destinationCoordinate).tint(.red)
            }
            ForEach(chargers) { charger in
                let stop = routeStop(for: charger)
                if let stop, !stop.food.isEmpty {
                    let isSeen = seenChargerIDs.contains(charger.id)
                    let title = stop.bestFood?.name ?? charger.name
                    Annotation(title, coordinate: charger.coordinate) {
                        Button { previewResult(charger) } label: {
                            RestaurantCountBadge(
                                count: stop.food.count,
                                color: RestaurantCountBadge.color(for: stop, isSavedCharger: isSaved(charger)),
                                isSeen: isSeen,
                                size: selectedCharger?.id == charger.id ? 40 : 30
                            )
                            .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(title), \(RestaurantCountBadge.spokenCount(stop.food.count)), near \(charger.name)\(isSeen ? ", viewed" : "")")
                    }
                } else {
                    // A charger without matching food: a saved charger kept in the
                    // results opens as a result; any other charger is just selected.
                    Annotation(charger.name, coordinate: charger.coordinate) {
                        Button {
                            if stop != nil { previewResult(charger) } else { select(charger) }
                        } label: {
                            Image(systemName: isSaved(charger) ? "bookmark.circle.fill" : "bolt.circle.fill")
                                .font(selectedCharger?.id == charger.id ? .largeTitle : .title)
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, isSaved(charger) ? .purple : .green)
                                .padding(4)
                                .background(.black.opacity(0.7), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Select \(isSaved(charger) ? "saved charger " : "")\(charger.name)")
                    }
                }
            }
            if showsOtherChargers {
                ForEach(otherChargers) { other in
                    Annotation(other.charger.name, coordinate: other.charger.coordinate) {
                        Button { previewResult(other.charger) } label: {
                            RouteChargerPin(other: other, isSelected: selectedCharger?.id == other.id)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(other.charger.name), \(routeChargerStatus(other))")
                    }
                }
            }
            if isShowingStopArea {
                ForEach(nearbyFood, id: \.self) { food in
                    Annotation(food.name ?? "Food", coordinate: food.location.coordinate) {
                        Button { previewFood(food) } label: {
                            Image(systemName: "fork.knife.circle.fill")
                                .font(.title2).foregroundStyle(.orange)
                                .background(.white, in: Circle())
                        }
                        .accessibilityLabel("View \(food.name ?? "food option")")
                    }
                }
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .mapControls { MapCompass(); MapScaleView() }
        .onMapCameraChange(frequency: .onEnd) { context in
            visibleRegion = context.region
            if suppressesNextCameraPrompt { suppressesNextCameraPrompt = false }
            else if routeResults == nil && searchMode == .nearby && selectedCharger == nil {
                showsSearchHere = true
            }
        }
        .overlay(alignment: .bottomTrailing) {
            VStack(alignment: .trailing, spacing: 10) {
                if !otherChargers.isEmpty, selectedCharger == nil {
                    Toggle(isOn: $showsOtherChargers) {
                        Label("Show other chargers", systemImage: "bolt.fill")
                            .font(.subheadline.weight(.semibold))
                    }
                    .toggleStyle(.button)
                    .tint(.blue)
                    .padding(6)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
                Button {
                    searchesAfterLocationRequest = false
                    if locationService.location != nil {
                        moveMapToCurrentLocation()
                    } else {
                        waitingForNearbyLocation = true
                        locationService.requestCurrentLocation()
                    }
                } label: {
                    Image(systemName: "location.fill")
                        .font(.body.weight(.semibold))
                        .frame(width: 42, height: 42)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.blue)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                .shadow(color: .black.opacity(0.12), radius: 5, y: 2)
                .accessibilityLabel("Go to current location")
            }
            .padding(.trailing, 12)
            .padding(.bottom, panelSize.height(availableHeight: 800) + 12)
        }
    }

    private var searchPanel: some View {
        VStack(spacing: 0) {
            VStack(spacing: 10) {
                SearchDrawerHandle()

                if showsDrawerHeader {
                    HStack {
                        if selectedCharger != nil {
                            if isShowingStopArea {
                                Spacer()
                                drawerCloseButton("Close charging stop", action: returnToResults)
                            } else {
                                Button(action: returnToResults) {
                                    Label("Results", systemImage: "chevron.left")
                                }
                                Spacer()
                            }
                        } else if isEditingSearch && searchMode == .route {
                            Text("Route").font(.title3.bold())
                            Spacer()
                            drawerCloseButton("Close route", action: closeRoutePlanning)
                        } else if showsNearbyResults {
                            Text("Places to Eat").font(.title3.bold())
                            Spacer()
                            drawerCloseButton("Close nearby results", action: closeNearbyResults)
                        } else if !isEditingSearch, routeResults != nil {
                            Text("Places to Eat").font(.title3.bold())
                            Spacer()
                            drawerCloseButton("Close results", action: closeResults)
                        } else if selectedDestinationPlace != nil {
                            Text(destination).font(.title3.bold()).lineLimit(1)
                            Spacer()
                            drawerCloseButton("Clear destination", action: clearSelectedDestination)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                }
            }
            .contentShape(Rectangle())

            if isPlaceSearchPresented {
                PlaceSearchPanel(
                    personalPlaces: personalPlaces,
                    query: $destination,
                    suggestions: locationCompleter.suggestions,
                    contactSuggestions: personalPlaces.contactSuggestions(matching: destination),
                    upcoming: personalPlaces.upcoming,
                    recents: recentSearches.suggestions,
                    onCancel: cancelPlaceSearch,
                    onSelect: selectLocationSuggestion
                )
            } else if isEditingSearch && searchMode == .route {
                FindMyStopView(
                    locationService: locationService,
                    personalPlaces: personalPlaces,
                    searchService: searchService,
                    region: visibleRegion,
                    origin: $routeStart,
                    destination: $routeDestination,
                    onResults: showRouteResults
                )
            } else if selectedCharger != nil || showsNearbyResults
                        || (!isEditingSearch && routeResults != nil) {
                ZStack {
                    // Keep the results scroll view alive while showing charger details.
                    resultsList(includesStopWindow: !showsNearbyResults)
                        .opacity(selectedCharger == nil ? 1 : 0)
                        .allowsHitTesting(selectedCharger == nil)
                        .accessibilityHidden(selectedCharger != nil)

                    if selectedCharger != nil {
                        ScrollViewReader { proxy in
                            ScrollView {
                                if let selectedCharger, let stop = routeStop(for: selectedCharger) {
                                    Text(stop.summary).font(.caption).padding(.horizontal)
                                } else if let selectedCharger, let other = routeCharger(for: selectedCharger) {
                                    Text(routeChargerStatus(other))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal)
                                }
                                let foods = selectedFoods
                                ForEach(foods) { food in
                                    RestaurantCard(food: food) { selectFoodDetails($0.mapItem) }
                                        .padding(.horizontal)
                                        .id(food.id)
                                }
                                StopResultPanel(
                                    state: panelState,
                                    note: $chargerNoteDraft,
                                    showsFoodList: foods.isEmpty,
                                    onSave: saveSelectedCharger,
                                    onDirections: openSelectedChargerDirections,
                                    onViewDetails: showStopDetails,
                                    onSelectFood: selectFoodDetails
                                )
                                if let selectedCharger {
                                    ChargerMapsLink(charger: selectedCharger)
                                        .padding(.horizontal)
                                }
                            }
                            .onChange(of: highlightedFoodID) { _, id in
                                if let id {
                                    withAnimation(.snappy) { proxy.scrollTo(id, anchor: .top) }
                                    highlightedFoodID = nil
                                }
                            }
                        }
                    }
                }
            } else if let selectedDestinationPlace {
                SelectedDestinationPanel(
                    subtitle: selectedDestinationSubtitle,
                    distance: distanceDescription(to: selectedDestinationPlace),
                    driveTime: selectedDestinationDriveTime ?? "Route",
                    onRoute: startRouteToSelectedDestination,
                    onNearbyChargers: searchNearbySelectedDestination
                )
            } else {
                startingDrawer
            }
        }
    }

    private var startingDrawer: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SearchLocationBar(text: $destination, onSearch: search, onFocus: beginPlaceSearch)
                SearchPreferenceSections()
                    .padding(.horizontal, 16)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var showsDrawerHeader: Bool {
        selectedCharger != nil
            || (isEditingSearch && searchMode == .route)
            || showsNearbyResults
            || selectedDestinationPlace != nil
            || (!isEditingSearch && routeResults != nil)
    }

    private func drawerCloseButton(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(title, systemImage: "xmark", action: action)
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .layoutPriority(1)
    }

    private func resultsList(includesStopWindow: Bool) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                resultsTabs

                switch resultsTab {
                case .results:
                    if includesStopWindow {
                        DisclosureGroup(isExpanded: $isResultsStopWindowExpanded) {
                            VStack(alignment: .leading, spacing: 14) {
                                StopWindowEditor()
                                searchRouteAgainButton
                                Text("Places you’ve saved come first, then your saved chains, then other food you like. Each is within your walking limit of a charger that fits the stop window and detour limit.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.top, 12)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Target Stop Window").font(.headline)
                                Text(routeResults?.windowDescription ?? preferenceValues.stopWindow)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(14)
                        .background(.background.opacity(0.82), in: RoundedRectangle(cornerRadius: 16))
                    }

                    if isSearching { ProgressView(stopService.progress) }
                    if let message { Text(message).font(.subheadline).foregroundStyle(.secondary) }
                    LazyVStack(spacing: 12) {
                        ForEach(feed) { row in
                            RouteStopCard(
                                result: row,
                                isSavedCharger: isSaved(row.stop.charger),
                                maximumWalkingMinutes: maximumWalkingMinutes,
                                onOpenFood: { food in openResult(row.stop.charger, food: food) },
                                onOpenCharger: { previewResult(row.stop.charger) }
                            )
                        }
                    }
                    if let notice = routeResults?.notice ?? nearbyResults?.notice {
                        Text(notice).font(.caption).foregroundStyle(.secondary)
                    }
                    if let moreFeedback { Text(moreFeedback).font(.subheadline).foregroundStyle(.secondary) }
                    moreResultsButton
                case .restaurants:
                    SearchPreferenceSections()
                    searchRouteAgainButton
                case .charging:
                    ChargingPreferencesCard()
                    searchRouteAgainButton
                }
            }
            .padding()
        }
    }

    /// Searches the same drive again with the preferences as they are now.
    /// Only route results have it; it opens the results tab to show progress.
    @ViewBuilder
    private var searchRouteAgainButton: some View {
        if routeResults != nil {
            Button {
                withAnimation(.snappy) { resultsTab = .results }
                searchRouteAgain()
            } label: {
                Label("Search this drive again", systemImage: "arrow.clockwise")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(isSearching)
        }
    }

    @ViewBuilder
    private var moreResultsButton: some View {
        let count = routeResults?.uncheckedCount ?? nearbyResults?.pending.count ?? 0
        if isCheckingMoreChargers {
            ProgressView(stopService.progress).frame(maxWidth: .infinity)
        } else if count > 0 && !isSearching {
            Button(action: loadMoreResults) {
                Label("More results", systemImage: "plus.circle")
                    .font(.headline).frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .accessibilityHint("Checks up to \(count) remaining chargers")
        }
    }

    private var resultsTabs: some View {
        HStack(spacing: 8) {
            ForEach(ResultsTab.allCases) { tab in
                Button {
                    withAnimation(.snappy) { resultsTab = tab }
                } label: {
                    Image(systemName: tab.systemImage)
                        .font(.title3)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                }
                .buttonStyle(.plain)
                .foregroundStyle(resultsTab == tab ? .white : .primary)
                .background(resultsTab == tab ? Color.blue : Color.clear, in: Capsule())
                .accessibilityLabel(tab.accessibilityTitle)
                .accessibilityAddTraits(resultsTab == tab ? .isSelected : [])
            }
        }
        .padding(5)
        .background(.secondary.opacity(0.12), in: Capsule())
    }

    private func beginPlaceSearch() {
        destinationSelectionTask?.cancel()
        selectedDestinationPlace = nil
        clearDriveTime()
        selectedDestinationSubtitle = nil
        destination = ""
        showsNearbyResults = false
        isPlaceSearchPresented = true
        panelSize = .expanded
        locationCompleter.clear()
        personalPlaces.refresh(from: locationService.location, searchService: searchService)
    }

    private func cancelPlaceSearch() {
        destinationSelectionTask?.cancel()
        isPlaceSearchPresented = false
        destination = ""
        locationCompleter.clear()
        panelSize = .compact
    }

    private func selectLocationSuggestion(_ suggestion: LocationSearchSuggestion) {
        destinationSelectionTask?.cancel()
        destinationSelectionTask = Task {
            do {
                guard let place = try await searchService.resolve(suggestion) else {
                    message = "We couldn’t find that destination."
                    return
                }
                try Task.checkCancellation()
                recentSearches.record(suggestion)
                destination = suggestion.title
                selectedDestinationSubtitle = suggestion.subtitle.isEmpty ? nil : suggestion.subtitle
                selectedDestinationPlace = place
                loadDriveTime(to: place)
                isPlaceSearchPresented = false
                locationCompleter.clear()
                panelSize = .expanded
                suppressesNextCameraPrompt = true
                cameraPosition = .region(MKCoordinateRegion(
                    center: place.mapItem.location.coordinate,
                    latitudinalMeters: 10_000,
                    longitudinalMeters: 10_000
                ))
            } catch is CancellationError {
                return
            } catch {
                message = searchMessage(for: error)
            }
        }
    }

    /// Driving time from the current location to the selected destination,
    /// shown on the route button. Stays unset if Apple Maps can't estimate it.
    private func loadDriveTime(to place: SearchPlace) {
        clearDriveTime()
        driveTimeTask = Task {
            let request = MKDirections.Request()
            request.source = locationService.location.map { MKMapItem(location: $0, address: nil) }
                ?? MKMapItem.forCurrentLocation()
            request.destination = place.mapItem
            request.transportType = .automobile
            guard let estimate = try? await MKDirections(request: request).calculateETA(),
                  !Task.isCancelled else { return }
            selectedDestinationDriveTime = Duration.seconds(estimate.expectedTravelTime)
                .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
        }
    }

    private func clearDriveTime() {
        driveTimeTask?.cancel()
        driveTimeTask = nil
        selectedDestinationDriveTime = nil
    }

    private func clearSelectedDestination() {
        selectedDestinationPlace = nil
        clearDriveTime()
        selectedDestinationSubtitle = nil
        destination = ""
        showsNearbyResults = false
        hasSearched = false
        panelSize = .compact
    }

    private func distanceDescription(to place: SearchPlace) -> String {
        guard let location = locationService.location else {
            return "Distance from current location unavailable"
        }
        let miles = location.distance(from: place.mapItem.location) / 1_609.344
        return "\(Int(miles.rounded()).formatted()) miles away"
    }

    private func startRouteToSelectedDestination() {
        routeStart = .current
        routeDestination = RouteEndpoint(query: destination, place: selectedDestinationPlace, subtitle: selectedDestinationSubtitle)
        showsNearbyResults = false
        searchMode = .route
        hasSearched = true
        isEditingSearch = true
        panelSize = .expanded
    }

    private func closeRoutePlanning() {
        cancelActiveSearches()
        routeResults = nil
        nearbyResults = nil
        chargers = []
        feed = []
        selectedCharger = nil
        showsNearbyResults = false
        isEditingSearch = true
        searchMode = .nearby
        hasSearched = false
        panelSize = selectedDestinationPlace == nil ? .compact : .expanded
    }

    private func closeResults() {
        cancelActiveSearches()
        chargers = []
        feed = []
        selectedCharger = nil
        routeResults = nil
        nearbyResults = nil
        message = nil
        resultsTab = .results
        isResultsStopWindowExpanded = false
        showsNearbyResults = false
        hasSearched = false
        isEditingSearch = true
        searchMode = .nearby
        if selectedDestinationPlace == nil {
            destination = ""
            panelSize = .compact
        } else {
            panelSize = .expanded
        }
    }

    private func closeNearbyResults() {
        cancelActiveSearches()
        chargers = []
        feed = []
        nearbyResults = nil
        selectedCharger = nil
        message = nil
        resultsTab = .results
        showsNearbyResults = false
        isSearching = false
        isEditingSearch = true
        searchMode = .nearby
        hasSearched = false
        panelSize = selectedDestinationPlace == nil ? .compact : .expanded
    }

    private func searchNearbySelectedDestination() {
        searchMode = .nearby
        showsNearbyResults = true
        searchAroundSelectedDestination()
    }

    private func searchAroundSelectedDestination() {
        guard let selectedDestinationPlace else {
            search()
            return
        }

        let areaName = destination.trimmingCharacters(in: .whitespacesAndNewlines)
        let region = MKCoordinateRegion(
            center: selectedDestinationPlace.mapItem.location.coordinate,
            latitudinalMeters: 10_000,
            longitudinalMeters: 10_000
        )
        beginNearbySearch(in: region, areaName: areaName.isEmpty ? "this place" : areaName)
    }

    /// Returns to wherever the details were opened from: the results list,
    /// or the charger (with its restaurant card) for a pin or food row.
    private func foodDetailsDismissed() {
        if detailsReturnToResults {
            detailsReturnToResults = false
            returnToResults()
        }
    }

    private func returnToResults() {
        foodSearchTask?.cancel()
        searchService.cancelActiveSearch()
        selectedCharger = nil
        nearbyFood = []
        isLoadingFood = false
        isShowingStopArea = false
        suppressesNextCameraPrompt = true
        if let resultsRegion {
            withAnimation(.easeInOut(duration: 0.45)) {
                cameraPosition = .region(resultsRegion)
            }
        }
        panelSize = resultsPanelSize
    }

    private func showRouteResults(_ results: RouteStopResults) {
        cancelActiveSearches()
        routeResults = results
        showsOtherChargers = false
        nearbyResults = nil
        showsNearbyResults = false
        isEditingSearch = false
        hasSearched = true
        panelSize = .medium
        refreshFeed(reset: true)
        seenChargerIDs = []
        selectedCharger = nil
        nearbyFood = []
        isSearching = false
        isLoadingFood = false
        isShowingStopArea = false
        showsSearchHere = false
        suppressesNextCameraPrompt = true
        message = routeResults.flatMap(emptyRouteMessage)
        isResultsStopWindowExpanded = results.stops.isEmpty
        let rect = results.route.polyline.boundingMapRect
        cameraPosition = .rect(rect.insetBy(dx: -rect.width * 0.12, dy: -rect.height * 0.12))
        continueSparseRouteSearch(results)
    }

    private func continueSparseRouteSearch(_ results: RouteStopResults) {
        guard results.coverage.shouldContinue(distinctFoodStops: results.distinctFoodStopCount,
                                             additionalBatches: 0, paused: results.automaticChecksPaused) else { return }
        isCheckingMoreChargers = true
        stopService.progress = "Looking for more stops…"
        routeCheckTask = Task {
            defer { if !Task.isCancelled { isCheckingMoreChargers = false } }
            do {
                try await stopService.continueSparseSearch(results) { updated in
                    applyRouteUpdate(updated)
                }
            } catch {
                guard !Task.isCancelled else { return }
                message = searchMessage(for: error)
            }
        }
    }

    private func emptyRouteMessage(_ results: RouteStopResults) -> String? {
        guard results.stops.isEmpty else { return nil }
        if results.uncheckedCount > 0 {
            return "No food you like has turned up at the chargers checked so far. Tap More results, turn on Show other chargers and open a gray pin to check it, or change the stop window above or your food or charging preferences in the tabs, and search again."
        }
        return "No checked charger meets your food, stop window, and detour preferences. Change the stop window above, or your food or charging preferences in the tabs, and search again."
    }

    /// Searches the same drive again with the stop window, detour, and food
    /// preferences as they are now.
    private func searchRouteAgain() {
        guard let results = routeResults else { return }
        cancelActiveSearches()
        selectedCharger = nil
        message = nil
        isSearching = true
        stopService.progress = "Searching again…"
        let context = results.context.with(
            window: StopWindow(unit: windowUnit, lower: windowLower, upper: windowUpper),
            maximumDetour: maximumDetour,
            taste: currentTaste
        )
        let saved = savedStops.map { ChargerResult(savedStop: $0) }
        areaSearchTask = Task {
            do {
                let updated = try await stopService.search(context, savedChargers: saved)
                try Task.checkCancellation()
                showRouteResults(updated)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                message = searchMessage(for: error)
            }
            isSearching = false
        }
    }

    private func loadMoreResults() {
        let previousCount = feed.count
        moreFeedback = nil
        isCheckingMoreChargers = true
        if routeResults != nil {
            enqueueRouteCheck(onFinish: { isCheckingMoreChargers = false }) { results in
                let updated = try await stopService.checkMore(results)
                try Task.checkCancellation()
                if updated.uncheckedCount == results.uncheckedCount && updated.coverage.foodPending == results.coverage.foodPending {
                    moreFeedback = "Couldn’t finish checking. Try again later."
                } else if updated.stops.count == results.stops.count {
                    moreFeedback = "No new matches in this batch."
                }
                return updated
            }
        } else if let results = nearbyResults {
            nearbyCheckTask = Task {
                defer { if !Task.isCancelled { isCheckingMoreChargers = false } }
                do {
                    let completed = try await stopService.checkMore(results)
                    try Task.checkCancellation()
                    guard !completed.isEmpty else {
                        moreFeedback = "Couldn’t finish checking. Try again later."
                        return
                    }
                    guard var latest = nearbyResults else { return }
                    let hidden = FoodExclusions.current()
                    for candidate in latest.pending {
                        guard let food = completed[candidate.id] else { continue }
                        latest.applyFood(food.filter { $0.match == .savedPlace || !hidden.isHidden($0.name) }, to: candidate.id)
                    }
                    nearbyResults = latest
                    refreshFeed()
                    if !feed.isEmpty { message = nil }
                    if feed.count == previousCount {
                        moreFeedback = "No new matches in this batch."
                    }
                } catch {
                    if !Task.isCancelled { moreFeedback = searchMessage(for: error) }
                }
            }
        }
    }

    private func refreshFeed(reset: Bool = false) {
        // An in-flight batch can still contain a location hidden after it started.
        if !hiddenLocations.entries.isEmpty {
            func keep(_ food: StopFood) -> Bool { !hiddenLocations.contains(food.mapItem) }
            func saved(_ stop: RouteStop) -> Bool { isSaved(stop.charger) }
            if var results = routeResults {
                results.stops.removeAll { hiddenLocations.contains($0.charger) }
                results.otherChargers.removeAll { hiddenLocations.contains($0.charger) }
                routeResults = results.keepingFood(where: keep, keepsStop: saved)
            }
            if var results = nearbyResults {
                results.stops.removeAll { hiddenLocations.contains($0.charger) }
                results.otherChargers.removeAll { hiddenLocations.contains($0.charger) }
                results.pending.removeAll { hiddenLocations.contains($0.charger) }
                nearbyResults = results.keepingFood(where: keep, keepsStop: saved)
            }
        }
        chargers = currentStops.map(\.charger)
        feed = RestaurantResult.feed(currentStops, keeping: reset ? [] : feed)
    }

    /// Checks a route charger the person opened, using `food` when it was
    /// just looked up. It becomes a result if it fits.
    private func checkRouteCharger(_ id: UUID, food: [MKMapItem]?) {
        guard routeResults?.otherChargers.first(where: { $0.id == id })?.needsCheck == true else { return }
        checkingChargerID = id
        enqueueRouteCheck(onFinish: { if checkingChargerID == id { checkingChargerID = nil } }) { results in
            guard results.otherChargers.first(where: { $0.id == id })?.needsCheck == true else { return results }
            return try await stopService.check(id, food: food, in: results)
        }
    }

    /// Runs `update` on the latest route results after any check already
    /// running, then shows what it found.
    private func enqueueRouteCheck(
        onFinish: @escaping () -> Void,
        _ update: @escaping (RouteStopResults) async throws -> RouteStopResults
    ) {
        let previous = routeCheckTask
        routeCheckTask = Task {
            await withTaskCancellationHandler {
                await previous?.value
            } onCancel: {
                // The queued task owns cancellation of the work it waits for.
                previous?.cancel()
            }
            defer { if !Task.isCancelled { onFinish() } }
            guard !Task.isCancelled, let results = routeResults else { return }
            do {
                let updated = try await update(results)
                try Task.checkCancellation()
                applyRouteUpdate(updated)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                message = searchMessage(for: error)
            }
        }
    }

    private func applyRouteUpdate(_ results: RouteStopResults) {
        routeResults = results
        refreshFeed()
        message = routeResults.flatMap(emptyRouteMessage)
        // A charger that just became a result shows its food from the result.
        if let selectedCharger, let stop = routeStop(for: selectedCharger), !stop.food.isEmpty {
            nearbyFood = stop.food.map(\.mapItem)
        }
    }

    private var otherChargers: [RouteCharger] {
        routeResults?.otherChargers ?? nearbyResults?.otherChargers ?? []
    }

    private func routeCharger(for charger: ChargerResult) -> RouteCharger? {
        otherChargers.first { $0.id == charger.id }
    }

    /// Why a route charger isn't a result, or what's being checked.
    private func routeChargerStatus(_ other: RouteCharger) -> String {
        if checkingChargerID == other.id { return "Checking driving time…" }
        switch other.status {
        case .foodNotChecked:
            if selectedCharger?.id == other.id {
                if isLoadingFood { return "Checking food…" }
                if foodLookupFailedID == other.id { return "Couldn’t check food here. Apple Maps may be busy; open it again in a moment." }
            }
            return "Not checked yet"
        case .drivingNotChecked:
            return "\(RestaurantCountBadge.spokenCount(other.food.count)); driving time not checked yet"
        case .noFood:
            return "No matching food within a \(maximumWalkingMinutes)-minute walk"
        case let .outsideWindow(arrivalMinutes, arrivalMiles):
            return "Outside your stop window: \(Int(arrivalMinutes.rounded())) min · \(Int(arrivalMiles.rounded())) mi ahead"
        case let .overDetour(detourMinutes):
            let limit = Int(routeResults?.context.maximumDetour ?? maximumDetour)
            return "Adds about \(Int(detourMinutes.rounded(.up))) min of driving, over your \(limit)-minute detour limit"
        }
    }

    private var panelState: StopPanelState {
        guard let selectedCharger else {
            return message.map(StopPanelState.message) ?? .welcome
        }

        let foodOptions = nearbyFood.map { food in
            FoodSummary(
                id: foodIdentifier(food),
                name: food.name ?? "Food option",
                distanceAndWalk: walkingEstimate(from: selectedCharger, to: food)
            )
        }
        let stop = StopSummary(
            chargerName: selectedCharger.name,
            address: selectedCharger.address,
            foodOptions: foodOptions,
            metadata: selectedCharger.metadataSummary
        )
        return .selected(
            stop: stop,
            isLoadingFood: isLoadingFood,
            isSaved: isSaved(selectedCharger),
            isShowingStopArea: isShowingStopArea
        )
    }

    private func search() {
        let trimmedDestination = destination.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedDestination.isEmpty || trimmedDestination.localizedCaseInsensitiveCompare("My location") == .orderedSame {
            searchesAfterLocationRequest = true
            waitingForNearbyLocation = true
            locationService.requestCurrentLocation()
            return
        }

        beginNearbySearch(in: nil, areaName: trimmedDestination)
    }

    private func searchVisibleRegion() {
        guard let visibleRegion else { return }
        searchMode = .nearby
        showsNearbyResults = true
        beginNearbySearch(in: visibleRegion, areaName: "this area")
    }

    private func beginNearbySearch(in region: MKCoordinateRegion?, areaName: String) {
        cancelActiveSearches()
        resultAreaName = areaName
        resultsTab = .results
        isResultsStopWindowExpanded = false
        searchMode = .nearby
        showsNearbyResults = true
        isEditingSearch = false
        hasSearched = true
        panelSize = .medium
        routeResults = nil
        nearbyResults = nil
        isSearching = true
        stopService.progress = "Finding chargers…"
        message = nil
        chargers = []
        feed = []
        selectedCharger = nil
        nearbyFood = []
        isLoadingFood = false
        isShowingStopArea = false
        showsSearchHere = false

        areaSearchTask = Task {
            do {
                let searchRegion: MKCoordinateRegion
                if let region {
                    searchRegion = region
                } else {
                    guard let place = try await searchService.resolveDestination(areaName) else {
                        message = "We couldn’t find that destination."
                        isSearching = false
                        return
                    }
                    searchRegion = MKCoordinateRegion(
                        center: place.mapItem.location.coordinate,
                        latitudinalMeters: 10_000,
                        longitudinalMeters: 10_000
                    )
                }

                suppressesNextCameraPrompt = true
                withAnimation(.easeInOut(duration: 0.45)) {
                    cameraPosition = .region(searchRegion)
                }
                try Task.checkCancellation()
                await loadChargers(in: searchRegion, areaName: areaName)
            } catch is CancellationError {
                return
            } catch {
                message = searchMessage(for: error)
            }

            isSearching = false
        }
    }

    private func moveMapToCurrentLocation() {
        guard let location = locationService.location else { return }

        let region = MKCoordinateRegion(
            center: location.coordinate,
            latitudinalMeters: 10_000,
            longitudinalMeters: 10_000
        )
        searchMode = .nearby
        suppressesNextCameraPrompt = true
        withAnimation(.easeInOut(duration: 0.45)) {
            cameraPosition = .region(region)
        }
        showsSearchHere = true
    }

    private func centerOnCurrentLocation() {
        guard let location = locationService.location else { return }
        resultAreaName = "your location"
        searchMode = .nearby
        showsNearbyResults = true
        isEditingSearch = false
        hasSearched = true
        panelSize = .medium
        routeResults = nil
        nearbyResults = nil

        let region = MKCoordinateRegion(
            center: location.coordinate,
            latitudinalMeters: 10_000,
            longitudinalMeters: 10_000
        )
        suppressesNextCameraPrompt = true
        showsSearchHere = false
        selectedCharger = nil
        chargers = []
        feed = []
        nearbyFood = []
        isShowingStopArea = false
        isSearching = true
        stopService.progress = "Finding chargers…"

        withAnimation(.easeInOut(duration: 0.45)) {
            cameraPosition = .region(region)
        }

        cancelActiveSearches()
        areaSearchTask = Task {
            await loadChargers(
                in: region,
                areaName: "your location"
            )
            isSearching = false
        }
    }

    /// Chargers in the region with food the person would want nearby, led by
    /// the food. Food is checked here, before any charger is chosen.
    private func loadChargers(
        in region: MKCoordinateRegion,
        areaName: String
    ) async {
        do {
            let results = try await stopService.findNearby(
                in: region,
                areaName: areaName,
                savedChargers: savedStops.map { ChargerResult(savedStop: $0) },
                taste: currentTaste
            )
            try Task.checkCancellation()
            showsOtherChargers = false
            nearbyResults = results
            refreshFeed(reset: true)
            seenChargerIDs = []
            message = feed.isEmpty
                ? "No food you like is within a \(maximumWalkingMinutes)-minute walk of a charger near \(areaName). Try a longer walk, different food preferences, or another area."
                : nil
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            message = searchMessage(for: error)
        }
    }

    private func select(_ charger: ChargerResult) {
        let selectedID = charger.id
        if selectedCharger == nil {
            resultsRegion = visibleRegion
            resultsPanelSize = panelSize
        }
        isEditingSearch = false
        panelSize = .medium
        selectedCharger = charger
        highlightedFoodID = nil
        detailsReturnToResults = false
        seenChargerIDs.insert(charger.id)
        replaceChargerNoteDraft(matchingSavedStop(for: charger)?.note ?? "")
        nearbyFood = []
        isLoadingFood = true
        isShowingStopArea = false
        foodLookupFailedID = nil

        areaSearchTask?.cancel()
        isSearching = false
        foodSearchTask?.cancel()
        searchService.cancelActiveSearch()
        // Route results already found this stop's food, best match first.
        if let food = routeStop(for: charger)?.food ?? routeCharger(for: charger)?.food, !food.isEmpty {
            nearbyFood = food.map(\.mapItem)
            isLoadingFood = false
            checkRouteCharger(selectedID, food: nil)
            return
        }
        if nearbyResults != nil, let other = routeCharger(for: charger), !other.needsCheck {
            isLoadingFood = false
            return
        }
        foodSearchTask = Task {
            let taste = currentTaste

            do {
                let places = try await searchService.searchFood(
                    around: charger.coordinate,
                    radius: taste.maximumWalkingMeters
                )
                ChargerFoodIndex.shared.record(
                    places.map(\.mapItem),
                    for: charger,
                    walkingMeters: taste.maximumWalkingMeters
                )
                let localResults = StopFood.matching(
                    near: charger.mapItem.location,
                    from: places.map(\.mapItem),
                    taste: taste
                )

                guard !Task.isCancelled, selectedCharger?.id == selectedID else { return }
                nearbyFood = localResults.map(\.mapItem)
                if nearbyResults != nil, routeCharger(for: charger) != nil {
                    nearbyResults?.applyFood(localResults, to: selectedID)
                    refreshFeed()
                    if !localResults.isEmpty { message = nil }
                }
                if isShowingStopArea { showStopDetails() }
                checkRouteCharger(selectedID, food: places.map(\.mapItem))
            } catch is CancellationError {
                return
            } catch {
                guard selectedCharger?.id == selectedID else { return }
                nearbyFood = []
                foodLookupFailedID = selectedID
                message = searchMessage(for: error)
            }

            if selectedCharger?.id == selectedID {
                isLoadingFood = false
            }
        }
    }

    private func routeStop(for charger: ChargerResult) -> RouteStop? {
        currentStops.first { $0.id == charger.id }
    }

    /// Results from a route search, or from a nearby search.
    private var currentStops: [RouteStop] {
        routeResults?.stops ?? nearbyResults?.stops ?? []
    }

    private var currentTaste: FoodTaste {
        FoodTaste.current(savedChains: savedChains, savedPlaces: savedRestaurants)
    }

    /// Takes newly hidden chains out of the results on screen. A stop left
    /// with no food is removed unless its charger is saved.
    private func removeHiddenFood() {
        let exclusions = FoodExclusions.current()
        let taste = currentTaste
        func keep(_ food: StopFood) -> Bool {
            food.match == .savedPlace || !exclusions.isHidden(food.name)
        }
        func keepsStop(_ stop: RouteStop) -> Bool { isSaved(stop.charger) }
        routeResults = routeResults?.keepingFood(where: keep, keepsStop: keepsStop)
        nearbyResults = nearbyResults?.keepingFood(where: keep, keepsStop: keepsStop)
        if routeResults != nil || nearbyResults != nil {
            refreshFeed()
        }
        nearbyFood = nearbyFood.filter { taste.match(for: $0) != nil }
    }

    /// Opens a charger from its map pin or result row: zooms the map to it and
    /// its food, and shows the charger with its places to eat in the drawer.
    private func previewResult(_ charger: ChargerResult) {
        select(charger)
        showStopDetails()
    }

    /// Shows a restaurant from the stop area's map pins in the vertical list.
    private func previewFood(_ food: MKMapItem) {
        guard let selectedCharger else { return }
        let tapped = StopFood(
            mapItem: food,
            walkingMeters: selectedCharger.mapItem.location.distance(from: food.location),
            match: .preferredType
        )
        if let food = selectedFoods.first(where: { $0.isSamePlace(as: tapped) }) {
            highlightedFoodID = food.id
        }
    }

    /// The selected charger's places to eat, best first.
    private var selectedFoods: [StopFood] {
        guard let selectedCharger else { return [] }
        let location = selectedCharger.mapItem.location
        let taste = currentTaste
        return nearbyFood.map { item in
            StopFood(
                mapItem: item,
                walkingMeters: location.distance(from: item.location),
                match: taste.match(for: item) ?? .preferredType
            )
        }
    }

    /// Opens a result. A route stop opens its best restaurant, over the stop's
    /// details, so closing the restaurant shows the charger and other food there.
    /// Opens a restaurant from the results list, `food` or else the stop's
    /// best, over the charger's details; closing it returns to the list.
    private func openResult(_ charger: ChargerResult, food: StopFood? = nil) {
        select(charger)
        if let food = food ?? routeStop(for: charger)?.bestFood {
            selectFoodDetails(food.mapItem)
            detailsReturnToResults = true
        }
    }

    private func walkingEstimate(from charger: ChargerResult, to food: MKMapItem) -> String {
        let meters = charger.mapItem.location.distance(from: food.location)
        let feet = Int((meters * 3.28084).rounded())
        let minutes = max(1, Int(ceil(meters / FoodPreferenceKeys.walkingMetersPerMinute)))
        return "\(feet.formatted()) ft · ~\(minutes) min walk"
    }

    private func foodIdentifier(_ food: MKMapItem) -> String {
        let coordinate = food.location.coordinate
        return "\(coordinate.latitude):\(coordinate.longitude):\(food.name ?? "")"
    }

    private func selectFoodDetails(_ summary: FoodSummary) {
        guard let food = nearbyFood.first(where: { foodIdentifier($0) == summary.id }) else {
            return
        }
        selectFoodDetails(food)
    }

    private func selectFoodDetails(_ food: MKMapItem) {
        guard let selectedCharger else { return }
        selectedFoodDetails = SelectedFood(
            mapItem: food,
            charger: selectedCharger.mapItem,
            distanceAndWalk: walkingEstimate(from: selectedCharger, to: food)
        )
    }

    private func showStopDetails() {
        guard let selectedCharger else { return }

        let furthestDisplayedDistance = nearbyFood
            .map { selectedCharger.mapItem.location.distance(from: $0.location) }
            .max() ?? 200
        let visibleDiameter = max(furthestDisplayedDistance * 2, 400)
        let stopAreaRegion = MKCoordinateRegion(
            center: selectedCharger.coordinate,
            latitudinalMeters: visibleDiameter,
            longitudinalMeters: visibleDiameter
        )

        suppressesNextCameraPrompt = true
        showsSearchHere = false
        withAnimation(.easeInOut(duration: 0.45)) {
            cameraPosition = .region(stopAreaRegion)
        }
        isShowingStopArea = true
    }

    private func openSelectedChargerDirections() {
        guard let selectedCharger else { return }
        let options = [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving]
        if let routeResults, !routeStart.isCurrent {
            MKMapItem.openMaps(with: [routeResults.context.origin, selectedCharger.mapItem], launchOptions: options)
        } else {
            selectedCharger.mapItem.openInMaps(launchOptions: options)
        }
    }

    private func isSaved(_ charger: ChargerResult) -> Bool {
        savedStops.contains { charger.matches(ChargerResult(savedStop: $0)) }
    }

    private func saveSelectedCharger() {
        guard let selectedCharger, matchingSavedStop(for: selectedCharger) == nil else { return }
        insertSavedCharger(selectedCharger, note: chargerNoteDraft)
    }

    private func persistChargerNote(_ text: String) {
        guard let selectedCharger else { return }
        if let existing = matchingSavedStop(for: selectedCharger) {
            if existing.note != text { existing.note = text }
            return
        }
        guard !text.isEmpty, !isLoadingFood else { return }
        insertSavedCharger(selectedCharger, note: text)
    }

    private var savedNearbyFood: [SavedNearbyFood] {
        nearbyFood.prefix(3).compactMap { SavedNearbyFood(mapItem: $0) }
    }

    private func replaceChargerNoteDraft(_ text: String) {
        guard chargerNoteDraft != text else { return }
        isSyncingChargerNote = true
        chargerNoteDraft = text
    }

    private func matchingSavedStop(for charger: ChargerResult) -> SavedStop? {
        let stops = (try? modelContext.fetch(FetchDescriptor<SavedStop>())) ?? savedStops
        return stops.first { charger.matches(ChargerResult(savedStop: $0)) }
    }

    private func insertSavedCharger(_ charger: ChargerResult, note: String) {
        let stop = SavedStop(
            chargerName: charger.mapItem.name ?? "EV Charger",
            address: charger.address,
            latitude: charger.coordinate.latitude,
            longitude: charger.coordinate.longitude,
            mapItemIdentifier: ChargerMapsResolver.shared.identifier(for: charger),
            afdcStationID: charger.afdcStationID,
            foodNames: [],
            nearbyFood: savedNearbyFood,
            note: note
        )
        modelContext.insert(stop)
    }

    private func cancelActiveSearches() {
        nearbyCheckTask?.cancel()
        nearbyCheckTask = nil
        moreFeedback = nil
        routeCheckTask?.cancel()
        routeCheckTask = nil
        isCheckingMoreChargers = false
        checkingChargerID = nil
        areaSearchTask?.cancel()
        foodSearchTask?.cancel()
        searchService.cancelActiveSearch()
        stopService.cancel()
    }

    private func mergeChargers(
        existing: [ChargerResult],
        new: [ChargerResult]
    ) -> [ChargerResult] {
        var coordinateKeys = Set<String>()
        return (existing + new).filter { charger in
            let coordinate = charger.coordinate
            let key = "\(Int((coordinate.latitude * 100_000).rounded())):"
                + "\(Int((coordinate.longitude * 100_000).rounded()))"
            return coordinateKeys.insert(key).inserted
        }
    }

    private func searchMessage(for error: Error) -> String {
        switch error {
        case let error as AFDCCatalogError:
            return error.localizedDescription
        case let error as RouteFailure:
            return error.localizedDescription
        case MapSearchFailure.throttled:
            return "Map search is temporarily limited. Please try again shortly."
        case MapSearchFailure.networkUnavailable:
            return "You appear to be offline. Check your connection and try again."
        default:
            return "Map search isn’t available right now. Please try again."
        }
    }
}

#Preview {
    SearchView()
        .modelContainer(for: SavedStore.modelTypes, inMemory: true)
}
