import MapKit
import SwiftUI

struct RestaurantCard: View {
    let food: StopFood
    let onOpen: (StopFood) -> Void

    var body: some View {
        Button { onOpen(food) } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Image(systemName: food.match == .preferredType ? "fork.knife" : "star.fill")
                        .foregroundStyle(food.match == .preferredType ? .orange : .yellow)
                    Text(food.name)
                        .font(.headline)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                Text(subtitle(food))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(types(food))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.secondary.opacity(0.2)))
            .shadow(color: .black.opacity(0.08), radius: 4, y: 2)
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(food.name), \(subtitle(food))")
        .accessibilityHint("Opens restaurant details")
    }

    private func subtitle(_ food: StopFood) -> String {
        let walk = "\(food.walkingMinutes) min walk from the charger"
        switch food.match {
        case .savedPlace: return "Saved place · \(walk)"
        case .savedChain: return "Saved chain · \(walk)"
        case .preferredType: return walk.prefix(1).uppercased() + walk.dropFirst()
        }
    }

    private func types(_ food: StopFood) -> String {
        FoodType.types(ofName: food.mapItem.name, category: food.mapItem.pointOfInterestCategory)
            .map(\.title).joined(separator: ", ")
    }
}
