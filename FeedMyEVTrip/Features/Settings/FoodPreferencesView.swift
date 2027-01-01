import SwiftUI

struct FoodPreferencesView: View {
    @AppStorage(FoodPreferenceKeys.maximumWalkingMinutes)
    private var maximumWalkingMinutes = FoodPreferenceKeys.defaultWalkingMinutes

    @AppStorage(DrivingDetour.storageKey)
    private var maximumDetour = DrivingDetour.defaultMinutes

    @AppStorage(DealershipFilter.storageKey)
    private var excludesDealerships = DealershipFilter.defaultValue

    @AppStorage(TeslaAccess.storageKey)
    private var hidesTeslaOnly = TeslaAccess.defaultValue

    private let foodTypes = FoodTypeSettings()

    @AppStorage(ChargerConnector.ccs.storageKey)
    private var includesCCS = true

    @AppStorage(ChargerConnector.nacs.storageKey)
    private var includesNACS = true

    @AppStorage(ChargerConnector.chademo.storageKey)
    private var includesCHAdeMO = true

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink("Hidden Locations") { HiddenLocationsView() }
                    NavigationLink("Charger Data") { ChargerDataView() }
                }
                Section {
                    Toggle("CCS", isOn: $includesCCS)
                        .disabled(includesCCS && !includesNACS && !includesCHAdeMO)
                    Toggle("NACS", isOn: $includesNACS)
                        .disabled(includesNACS && !includesCCS && !includesCHAdeMO)
                    Toggle("CHAdeMO", isOn: $includesCHAdeMO)
                        .disabled(includesCHAdeMO && !includesCCS && !includesNACS)
                } header: {
                    Text("Charger connectors")
                } footer: {
                    Text("A stop is included when it has at least one selected connector. At least one type must remain selected.")
                }
                Section {
                    Toggle("Exclude dealership chargers", isOn: $excludesDealerships)
                } header: {
                    Text("Charger locations")
                } footer: {
                    Text("Hide chargers tagged as dealerships or whose names include a car brand, except Tesla and Rivian. Name matching can also hide non-dealer locations. Applies to your next nearby or route search.")
                }
                Section {
                    Toggle("Hide Tesla-only chargers", isOn: $hidesTeslaOnly)
                } header: {
                    Text("Vehicle access")
                } footer: {
                    Text("Hide sites explicitly listed as Tesla vehicles only. Sites with unknown access remain visible. NACS does not guarantee compatibility; check your vehicle in the network app. Applies to your next nearby or route search.")
                }
                Section {
                    Picker("Maximum walk", selection: $maximumWalkingMinutes) {
                        ForEach(FoodPreferenceKeys.walkingMinuteChoices, id: \.self) { Text("\($0) minutes").tag($0) }
                    }
                } header: {
                    Text("Walking distance")
                } footer: {
                    Text("Walking times are initial estimates based on straight-line distance.")
                }

                Section {
                    Picker("Driving detour", selection: $maximumDetour) {
                        ForEach(DrivingDetour.choices, id: \.self) { Text(DrivingDetour.title($0)).tag($0) }
                    }
                } header: {
                    Text("Route stops")
                } footer: {
                    Text("The most extra driving time a stop may add to your trip, not counting charging or meal time.")
                }

                Section {
                    ForEach(FoodType.allCases) { type in
                        Toggle(isOn: foodTypes.binding(for: type)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(type.title)
                                Text(type.examples)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .disabled(foodTypes.isLastIncluded(type))
                    }
                    NavigationLink("Hidden chains") { HiddenChainsView() }
                    NavigationLink("Food Type Reports") { FoodTypeReportsView() }
                } header: {
                    Text("Food types")
                } footer: {
                    Text("Apple Maps doesn’t label fast food, so most types are recognized by name. Sit-down is everything else. Saved places and chains override food types unless you hide a location. At least one type must stay on.")
                }
            }
            .navigationTitle("Preferences")
        }
    }
}
