import MapKit
import SwiftUI

/// How many matching places to eat are within a walk of a charger, shared
/// by a result's card and its map pins. Color shows the best match: yellow
/// for saved food, orange for other food. A seen result is drawn paler.
struct RestaurantCountBadge: View {
    let count: Int
    let color: Color
    var isSeen = false
    var size: CGFloat = 26

    var body: some View {
        // More than 9 reads 9+ so every badge stays a circle.
        Text(count > 9 ? "9+" : "\(count)")
            .font(.system(size: size * 0.5, weight: .bold).monospacedDigit())
            .minimumScaleFactor(0.6)
            .lineLimit(1)
            .foregroundStyle(textColor)
            .frame(width: size, height: size)
            .background {
                // Seen: the same color, paled, so it recedes without looking different in kind.
                Circle().fill(.white)
                Circle().fill(color.opacity(isSeen ? 0.4 : 1))
            }
            .overlay(Circle().strokeBorder(.black.opacity(isSeen ? 0.3 : 0.7), lineWidth: 1.5))
    }

    /// Spoken after a restaurant's name, such as “4 places to eat within a walk”.
    static func spokenCount(_ count: Int) -> String {
        "\(count) \(count == 1 ? "place" : "places") to eat within a walk"
    }

    /// Yellow and pale fills need dark text to stay readable.
    private var textColor: Color {
        if color == .yellow { return .black.opacity(isSeen ? 0.6 : 1) }
        return isSeen ? .black.opacity(0.6) : .white
    }

    static func color(for stop: RouteStop?, isSavedCharger: Bool) -> Color {
        switch stop?.bestFood?.match {
        case .savedPlace, .savedChain: .yellow
        case .preferredType: .orange
        case nil: isSavedCharger ? .purple : .green
        }
    }
}

/// A single restaurant and the charger used for its walking estimate.
struct RouteStopCard: View {
    let result: RestaurantResult
    private var stop: RouteStop { result.stop }
    let isSavedCharger: Bool
    let maximumWalkingMinutes: Int
    let onOpenFood: (StopFood) -> Void
    let onOpenCharger: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                if !stop.food.isEmpty {
                    RestaurantCountBadge(
                        count: stop.food.count,
                        color: RestaurantCountBadge.color(for: stop, isSavedCharger: isSavedCharger),
                        size: 24
                    )
                    .accessibilityLabel(RestaurantCountBadge.spokenCount(stop.food.count))
                }
                ViewThatFits {
                    HStack(spacing: 8) { metrics }
                    VStack(alignment: .leading, spacing: 7) { metrics }
                }
                Spacer(minLength: 0)
                Menu {
                    if let food = result.food {
                        Button("Hide this restaurant", systemImage: "eye.slash") {
                            HiddenLocations.shared.hide(food)
                        }
                    }
                    Button("Hide this charger", systemImage: "bolt.slash") {
                        HiddenLocations.shared.hide(stop.charger)
                    }
                } label: {
                    Image(systemName: "ellipsis").font(.headline)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("Options for \(result.food?.name ?? stop.charger.name)")
            }

            if let food = result.food {
                RestaurantCard(food: food, onOpen: onOpenFood)
            } else {
                Text("No matching food within a \(maximumWalkingMinutes)-minute walk")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Button(action: onOpenCharger) {
                HStack(alignment: .center) {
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
                        if result.additionalChargers > 0 {
                            let count = result.additionalChargers
                            Text("\(count) more \(count == 1 ? "charger" : "chargers") within a walk of this restaurant")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows the charger and its food")
        }
        .padding(14)
        .background(.background.opacity(0.86), in: RoundedRectangle(cornerRadius: 16))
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
    let stop = RouteStop(
        charger: charger,
        placement: .route(arrivalMinutes: 94, arrivalMiles: 82, detourMinutes: 5.2),
        food: [
            food("Shake Shack", 320, .savedChain),
            food("Chipotle", 150, .preferredType),
            food("Panera Bread", 400, .preferredType),
            food("Starbucks", 500, .preferredType),
        ]
    )
    return RouteStopCard(
        result: RestaurantResult(stop: stop, food: stop.bestFood),
        isSavedCharger: false,
        maximumWalkingMinutes: 15,
        onOpenFood: { _ in },
        onOpenCharger: {}
    )
    .padding()
    .background(Color(uiColor: .systemGroupedBackground))
}

/// A route charger that isn't a result: gray, with its count of places to
/// eat when it has food, or a charger symbol when it doesn't. Chargers that
/// were checked and turned down are paler than ones still to check.
struct RouteChargerPin: View {
    let other: RouteCharger
    var isSelected = false

    var body: some View {
        Group {
            if !other.food.isEmpty {
                RestaurantCountBadge(
                    count: other.food.count,
                    color: .gray,
                    isSeen: !other.needsCheck,
                    size: isSelected ? 36 : 24
                )
            } else {
                Image(systemName: other.needsCheck ? "questionmark.circle.fill" : "bolt.circle.fill")
                    .font(isSelected ? .title : .body)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(.white, .gray)
                    .padding(2)
                    .background(.black.opacity(0.6), in: Circle())
                    .opacity(other.needsCheck ? 1 : 0.55)
            }
        }
        .shadow(color: .black.opacity(0.2), radius: 1.5, y: 1)
    }
}
