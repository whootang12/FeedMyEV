import SwiftUI

/// The stop window's unit, range, and driving detour, edited in place. Used
/// by the route form and by route results, which can search again with it.
struct StopWindowEditor: View {
    @AppStorage(RouteWindowSettings.unitKey) private var unit = RouteWindowSettings.defaultUnit
    @AppStorage(RouteWindowSettings.lowerKey) private var lower = RouteWindowSettings.defaultLower
    @AppStorage(RouteWindowSettings.upperKey) private var upper = RouteWindowSettings.defaultUpper
    @AppStorage(DrivingDetour.storageKey) private var maximumDetour = DrivingDetour.defaultMinutes

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("Range unit", selection: $unit) {
                Text("Hours").tag(StopWindowUnit.minutes)
                Text("Miles").tag(StopWindowUnit.miles)
            }
            .pickerStyle(.segmented)
            .onChange(of: unit) { _, newUnit in
                if newUnit == .miles {
                    lower = 100
                    upper = 150
                } else {
                    lower = RouteWindowSettings.defaultLower
                    upper = RouteWindowSettings.defaultUpper
                }
            }

            rangeRow(title: "From", value: $lower)
            rangeRow(title: "To", value: $upper)

            Picker("Driving detour", selection: $maximumDetour) {
                ForEach(DrivingDetour.choices, id: \.self) { value in
                    Text(DrivingDetour.title(value)).tag(value)
                }
            }
        }
    }

    private func rangeRow(title: LocalizedStringKey, value: Binding<Double>) -> some View {
        HStack {
            Text(title).font(.headline).frame(width: 48, alignment: .leading)
            Button {
                value.wrappedValue = max(rangeIncrement, value.wrappedValue - rangeIncrement)
            } label: { Image(systemName: "minus") }
                .buttonStyle(.bordered)

            Text(formattedRangeValue(value.wrappedValue))
                .monospacedDigit()
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))

            Button { value.wrappedValue += rangeIncrement } label: { Image(systemName: "plus") }
                .buttonStyle(.bordered)
        }
    }

    private var rangeIncrement: Double { unit == .miles ? 25 : 30 }

    private func formattedRangeValue(_ value: Double) -> String {
        if unit == .miles { return value.formatted(.number.precision(.fractionLength(0))) }
        return (value / 60).formatted(.number.precision(.fractionLength(0...1)))
    }
}
