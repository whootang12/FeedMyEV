import SwiftUI

struct FoodPreferencesView: View {
    @AppStorage(FoodPreferenceKeys.maximumWalkingMinutes)
    private var maximumWalkingMinutes = 15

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
                    Picker("Maximum walk", selection: $maximumWalkingMinutes) {
                        Text("5 minutes").tag(5)
                        Text("10 minutes").tag(10)
                        Text("15 minutes").tag(15)
                        Text("20 minutes").tag(20)
                    }
                } header: {
                    Text("Walking distance")
                } footer: {
                    Text("Walking times are initial estimates based on straight-line distance.")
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
                } header: {
                    Text("Food types")
                } footer: {
                    Text("Apple Maps doesn’t label fast food, so most types are recognized by name. Sit-down is everything else. Chains and places you saved are always included. At least one type must stay on.")
                }
            }
            .navigationTitle("Preferences")
        }
    }
}
