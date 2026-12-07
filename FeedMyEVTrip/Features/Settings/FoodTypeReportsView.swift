import SwiftUI

/// Where food-type reports go, and reports still waiting to be sent.
struct FoodTypeReportsView: View {
    @ObservedObject private var reports = FoodTypeReportService.shared
    @State private var urlText = ""
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section {
                LabeledContent("Sending to", value: destination)
                SecureField(reports.hasEndpoint ? "Replace web app URL" : "Apps Script web app URL", text: $urlText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                Button("Save URL", action: save)
                    .disabled(urlText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if reports.hasSavedEndpoint {
                    Button(FoodTypeReportService.builtInEndpoint == nil ? "Remove URL" : "Use built-in sheet",
                           role: .destructive) { reports.removeEndpoint() }
                }
                if let errorMessage {
                    Text(errorMessage).foregroundStyle(.red)
                }
            } header: {
                Text("Report sheet")
            } footer: {
                Text("Reports are added as rows to a Google Sheet through an Apps Script web app. \(FoodTypeReportService.builtInEndpoint == nil ? "This build has no built-in report sheet." : "This build includes the report sheet’s URL; enter another only to send reports elsewhere.") A URL you enter is stored securely on this device. Setup steps are in the food-type reports requirement in the project docs.")
            }

            Section {
                LabeledContent("Waiting to send", value: reports.pending.count.formatted())
                if !reports.pending.isEmpty {
                    if reports.isSending {
                        ProgressView("Sending…")
                    } else {
                        Button("Send now") { Task { await reports.sendPending() } }
                            .disabled(!reports.hasEndpoint)
                    }
                    Button("Discard waiting reports", role: .destructive) { reports.discardPending() }
                }
            } footer: {
                Text("Reports that can’t be sent, such as without signal, are kept on this phone and sent when the app opens or the next report is sent.")
            }
        }
        .navigationTitle("Food Type Reports")
    }

    private var destination: String {
        if reports.hasSavedEndpoint { return "Your saved URL" }
        return reports.hasEndpoint ? "Built-in report sheet" : "Not set up"
    }

    private func save() {
        do {
            try reports.saveEndpoint(urlText)
            urlText = ""
            errorMessage = nil
            Task { await reports.sendPending() }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
