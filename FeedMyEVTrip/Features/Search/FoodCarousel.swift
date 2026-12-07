import MapKit
import SwiftUI

/// The places to eat at one charger as swipeable cards. The next card peeks
/// in from the edge so it's clear there are more, and tapping a card opens
/// that restaurant's details.
struct FoodCarousel: View {
    let foods: [StopFood]
    /// The card showing, when the caller wants to follow or set it.
    var index: Binding<Int>?
    let onOpen: (StopFood) -> Void

    @State private var position: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(foods.indices, id: \.self) { offset in
                        card(foods[offset])
                            .containerRelativeFrame(.horizontal) { width, _ in
                                foods.count > 1 ? width * 0.86 : width
                            }
                            .id(offset)
                    }
                }
                .scrollTargetLayout()
                // Room for the card shadows inside the scroll view's clip.
                .padding(.vertical, 6)
            }
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $position)

            if foods.count > 1 {
                HStack(spacing: 6) {
                    Text("\(current + 1) of \(foods.count) places to eat")
                        .contentTransition(.numericText())
                    if foods.count <= 8 {
                        HStack(spacing: 4) {
                            ForEach(foods.indices, id: \.self) { offset in
                                Circle()
                                    .fill(offset == current ? Color.primary.opacity(0.7) : Color.secondary.opacity(0.3))
                                    .frame(width: 5, height: 5)
                            }
                        }
                    }
                }
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            }
        }
        .onAppear { position = index?.wrappedValue ?? 0 }
        .onChange(of: position) { _, new in
            if let index, index.wrappedValue != new ?? 0 { index.wrappedValue = new ?? 0 }
        }
        .onChange(of: index?.wrappedValue ?? 0) { _, new in
            if position != new { withAnimation(.snappy) { position = new } }
        }
    }

    private var current: Int { min(max(position ?? 0, 0), max(foods.count - 1, 0)) }

    private func card(_ food: StopFood) -> some View {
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
