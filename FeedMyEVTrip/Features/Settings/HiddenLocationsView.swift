import SwiftUI

struct HiddenLocationsView: View {
    @ObservedObject private var hidden = HiddenLocations.shared

    var body: some View {
        List {
            if hidden.entries.isEmpty {
                Text("Use the ••• menu on a search result to hide a restaurant or charger.")
                    .foregroundStyle(.secondary)
            } else {
                Section {
                    ForEach(hidden.entries) { entry in
                        HStack {
                            Label {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(entry.name)
                                    Text(entry.address.isEmpty ? "\(entry.latitude), \(entry.longitude)" : entry.address)
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: entry.isCharger ? "bolt.fill" : "fork.knife")
                            }
                            Spacer()
                            Button("Show") { hidden.restore(entry) }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Show \(entry.name)")
                        }
                    }
                } footer: {
                    Text("Restored locations can appear in your next search. Hiding a location doesn’t remove it from Saved.")
                }
            }
        }
        .navigationTitle("Hidden Locations")
    }
}
