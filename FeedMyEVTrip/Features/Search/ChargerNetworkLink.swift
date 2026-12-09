import SwiftUI
import UIKit
import MapKit

struct ChargerNetworkLink: View {
    let charger: ChargerResult
    @State private var failedToOpen = false

    var body: some View {
        if let network = charger.network {
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    Task { await open(network) }
                } label: {
                    Label(network.appURL == nil ? "Visit \(network.rawValue)" : "Open \(network.rawValue)",
                          systemImage: "arrow.up.forward.app")
                }
                Text(network.appURL == nil
                     ? "Opens the network website for charging information and its app."
                     : "Opens the network app when available, otherwise its website. Find this charger by name or address.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Copy charger name and address", systemImage: "doc.on.doc") {
                    UIPasteboard.general.string = "\(charger.mapItem.name ?? charger.name)\n\(charger.address)"
                }
                Text(charger.teslaAccess.label)
                    .font(.caption).foregroundStyle(.secondary)
                if let notes = charger.accessNotes, !notes.isEmpty {
                    Text(notes).font(.caption).foregroundStyle(.secondary)
                }
            }
            .alert("Couldn’t open the network", isPresented: $failedToOpen) {
                Button("OK", role: .cancel) { }
            } message: {
                Text("Try again, or use Apple Maps to find the charger.")
            }
        }
    }

    private func open(_ network: ChargingNetwork) async {
        if let url = network.appURL {
            let options: [UIApplication.OpenExternalURLOptionsKey: Any] =
                url.scheme == "https" ? [.universalLinksOnly: true] : [:]
            if await UIApplication.shared.open(url, options: options) { return }
        }
        if !(await UIApplication.shared.open(network.websiteURL)) { failedToOpen = true }
    }
}
