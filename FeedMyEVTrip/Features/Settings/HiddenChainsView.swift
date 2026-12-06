import SwiftUI

/// Chains the person hid from results, with a way to show each again.
struct HiddenChainsView: View {
    @AppStorage(HiddenChains.storageKey) private var hiddenChains = ""

    var body: some View {
        let names = HiddenChains.names(from: hiddenChains)
        List {
            if names.isEmpty {
                Text("No hidden chains. Hide one from a restaurant’s details.")
                    .foregroundStyle(.secondary)
            } else {
                Section {
                    ForEach(names, id: \.self) { Text($0) }
                        .onDelete { offsets in
                            for name in offsets.map({ names[$0] }) {
                                hiddenChains = HiddenChains.removing(name, from: hiddenChains)
                            }
                        }
                } footer: {
                    Text("Swipe to show a chain in results again.")
                }
            }
        }
        .navigationTitle("Hidden Chains")
    }
}

#Preview {
    NavigationStack { HiddenChainsView() }
}
