import MapKit
import SwiftUI

/// Reports a place whose food type looks wrong, with the types it should be
/// and a reason, to the person's report sheet.
struct ReportFoodTypeView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var reports = FoodTypeReportService.shared

    let food: MKMapItem
    let appTypes: [FoodType]
    let recognizedBy: String

    @State private var suggested: Set<FoodType> = []
    @State private var reason = ""
    @State private var isSending = false
    @State private var outcome: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Place", value: food.name ?? "Unnamed place")
                    LabeledContent("Listed as", value: appTypes.map(\.title).joined(separator: ", "))
                    Text(recognizedBy)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section {
                    ForEach(FoodType.allCases) { type in
                        Button {
                            if suggested.contains(type) { suggested.remove(type) } else { suggested.insert(type) }
                        } label: {
                            HStack {
                                Text(type.title).foregroundStyle(.primary)
                                Spacer()
                                if suggested.contains(type) {
                                    Image(systemName: "checkmark").foregroundStyle(.tint)
                                }
                            }
                        }
                    }
                } header: {
                    Text("Should be")
                } footer: {
                    Text("Optional. Choose every type that fits, or leave it blank if you’re not sure.")
                }

                Section("Reason") {
                    TextField("What’s wrong with it?", text: $reason, axis: .vertical)
                        .lineLimit(3...6)
                }

                if !reports.hasEndpoint {
                    Section {
                        Text(FoodTypeReportError.missingURL.localizedDescription)
                            .foregroundStyle(.orange)
                    }
                }
                if let outcome {
                    Section { Text(outcome) }
                }
            }
            .navigationTitle("Report Food Type")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSending {
                        ProgressView()
                    } else {
                        Button("Send", action: send)
                            .disabled(!canSend)
                    }
                }
            }
        }
    }

    private var trimmedReason: String { reason.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var canSend: Bool {
        reports.hasEndpoint && (!trimmedReason.isEmpty || !suggested.isEmpty)
    }

    private func send() {
        let report = FoodTypeReport(
            name: food.name ?? "",
            address: food.addressRepresentations?.fullAddress(includingRegion: true, singleLine: true)
                ?? food.address?.fullAddress ?? "",
            latitude: food.location.coordinate.latitude,
            longitude: food.location.coordinate.longitude,
            appleMapsID: food.identifier?.rawValue,
            appleMapsCategory: food.pointOfInterestCategory?.rawValue,
            appTypes: appTypes.map(\.title),
            recognizedBy: recognizedBy,
            suggestedTypes: FoodType.allCases.filter(suggested.contains).map(\.title),
            reason: trimmedReason
        )
        isSending = true
        Task {
            let sent = await reports.submit(report)
            isSending = false
            if sent {
                dismiss()
            } else {
                outcome = "Couldn’t reach your report sheet. The report is saved on this phone and will be sent next time."
                try? await Task.sleep(for: .seconds(2))
                dismiss()
            }
        }
    }
}
