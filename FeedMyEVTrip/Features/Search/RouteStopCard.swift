import MapKit
import SwiftUI

/// A route result led by the place to eat, with the charger as how you get there.
struct RouteStopCard: View {
    let stop: RouteStop
    let isSavedCharger: Bool
    let maximumWalkingMinutes: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 11) {
                HStack(alignment: .top) {
                    Image(systemName: icon)
                        .foregroundStyle(iconColor)
                        .frame(width: 22)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(stop.bestFood?.name ?? stop.charger.name)
                            .font(.headline)
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Image(systemName: "chevron.right")
                        .foregroundStyle(.tertiary)
                }

                ViewThatFits {
                    HStack(spacing: 8) { metrics }
                    VStack(alignment: .leading, spacing: 7) { metrics }
                }

                if let otherFood {
                    Label(otherFood, systemImage: "fork.knife")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Label {
                        Text(stop.charger.name)
                    } icon: {
                        Image(systemName: isSavedCharger ? "bookmark.fill" : "bolt.fill")
                            .foregroundStyle(isSavedCharger ? .purple : .green)
                    }
                    .font(.caption.weight(.medium))
                    if let metadata = stop.charger.metadataSummary {
                        Text(metadata)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(14)
            .background(.background.opacity(0.86), in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var metrics: some View {
        switch stop.placement {
        case let .route(arrivalMinutes, _, detourMinutes):
            ChargingResultMetric(systemImage: "clock", text: "\(Int(arrivalMinutes.rounded())) min ahead")
            ChargingResultMetric(systemImage: "arrow.triangle.branch", text: "+\(Int(detourMinutes.rounded(.up))) min detour")
        case let .nearby(meters):
            ChargingResultMetric(systemImage: "location", text: "\(RouteStop.milesDescription(meters)) away")
        }
    }

    private var icon: String {
        switch stop.bestFood?.match {
        case .savedPlace, .savedChain: "star.fill"
        case .preferredType: "fork.knife"
        case nil: "bolt.fill"
        }
    }

    private var iconColor: Color {
        switch stop.bestFood?.match {
        case .savedPlace, .savedChain: .yellow
        case .preferredType: .orange
        case nil: .green
        }
    }

    private var subtitle: String {
        guard let food = stop.bestFood else {
            return "No matching food within a \(maximumWalkingMinutes)-minute walk"
        }
        let walk = "\(food.walkingMinutes) min walk from the charger"
        switch food.match {
        case .savedPlace: return "Saved place · \(walk)"
        case .savedChain: return "Saved chain · \(walk)"
        case .preferredType: return walk.prefix(1).uppercased() + walk.dropFirst()
        }
    }

    /// Other places at this stop, by name, skipping repeats of the same chain.
    private var otherFood: String? {
        var names: [String] = []
        for food in stop.food.dropFirst() where food.name != stop.bestFood?.name && !names.contains(food.name) {
            names.append(food.name)
        }
        guard !names.isEmpty else { return nil }
        let shown = names.prefix(2).joined(separator: ", ")
        return names.count > 2 ? "Also \(shown), and \(names.count - 2) more" : "Also \(shown)"
    }
}

#Preview("Route stop card") {
    let charger = ChargerResult(
        mapItem: {
            let item = MKMapItem(location: CLLocation(latitude: 40.0, longitude: -75.0), address: nil)
            item.name = "Electrify America"
            return item
        }(),
        metadataSummary: "CCS · 6 DC-fast ports"
    )
    func food(_ name: String, _ meters: Double, _ match: StopFood.Match) -> StopFood {
        let item = MKMapItem(location: CLLocation(latitude: 40.0, longitude: -75.0), address: nil)
        item.name = name
        return StopFood(mapItem: item, walkingMeters: meters, match: match)
    }
    return RouteStopCard(
        stop: RouteStop(
            charger: charger,
            placement: .route(arrivalMinutes: 94, arrivalMiles: 82, detourMinutes: 5.2),
            food: [
                food("Shake Shack", 320, .savedChain),
                food("Chipotle", 150, .preferredType),
                food("Panera Bread", 400, .preferredType),
                food("Starbucks", 500, .preferredType),
            ]
        ),
        isSavedCharger: false,
        maximumWalkingMinutes: 15,
        action: {}
    )
    .padding()
    .background(Color(uiColor: .systemGroupedBackground))
}
