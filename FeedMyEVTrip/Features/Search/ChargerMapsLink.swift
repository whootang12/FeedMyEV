import SwiftUI

struct ChargerMapsLink: View {
    let charger: ChargerResult

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Link(destination: ChargerMapsResolver.shared.url(for: charger)) {
                Label(ChargerMapsResolver.shared.identifier(for: charger) == nil
                      ? "Find charger in Apple Maps" : "Open in Apple Maps", systemImage: "map")
            }
            Text("See charger details and availability where provided.")
                .font(.caption)
                .foregroundStyle(.secondary)
            ChargerNetworkLink(charger: charger)
                .padding(.top, 8)
        }
        .buttonStyle(.borderless)
        .task(id: charger.afdcStationID.map(String.init) ?? "\(charger.coordinate.latitude),\(charger.coordinate.longitude)") {
            await ChargerMapsResolver.shared.resolve(charger)
        }
    }
}
