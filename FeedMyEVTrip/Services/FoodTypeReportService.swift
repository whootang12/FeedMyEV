import Combine
import Foundation
import MapKit
import Security

/// A place whose food type looks wrong, sent to the person's own Google Sheet.
struct FoodTypeReport: Codable, Equatable, Identifiable {
    var id = UUID()
    var reportedAt = Date()
    let name: String
    let address: String
    let latitude: Double
    let longitude: Double
    let appleMapsID: String?
    let appleMapsCategory: String?
    /// The types the app assigned, by title.
    let appTypes: [String]
    let recognizedBy: String
    /// The types the person says it should be, by title. Empty when unsure.
    let suggestedTypes: [String]
    let reason: String

    var appleMapsURL: String {
        var components = URLComponents(string: "https://maps.apple.com/")!
        components.queryItems = [
            URLQueryItem(name: "ll", value: "\(latitude),\(longitude)"),
            URLQueryItem(name: "q", value: name)
        ]
        return components.url?.absoluteString ?? ""
    }

    /// The JSON body posted to the sheet's Apps Script.
    var payload: [String: Any] {
        [
            "id": id.uuidString,
            "reportedAt": ISO8601DateFormatter().string(from: reportedAt),
            "name": name,
            "address": address,
            "latitude": latitude,
            "longitude": longitude,
            "appleMapsID": appleMapsID ?? "",
            "appleMapsCategory": appleMapsCategory ?? "",
            "appTypes": appTypes.joined(separator: ", "),
            "recognizedBy": recognizedBy,
            "suggestedTypes": suggestedTypes.joined(separator: ", "),
            "reason": reason,
            "appleMapsURL": appleMapsURL,
            "appVersion": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        ]
    }
}

enum FoodTypeReportError: LocalizedError {
    case missingURL, invalidURL

    var errorDescription: String? {
        switch self {
        case .missingURL: "This build has no report sheet. Add a web app URL in Preferences → Food Type Reports."
        case .invalidURL: "Enter the https web app URL from Apps Script."
        }
    }
}

/// Sends food-type reports to a Google Apps Script web app that appends them to
/// a sheet. A URL saved in Preferences is kept in the Keychain; otherwise the
/// URL in the bundled `FoodReportEndpoint.txt` is used. That file is ignored
/// by git, so the URL ships only in local builds. Reports that can't be sent,
/// for example without signal on a road trip, wait on the device and are sent
/// next time.
@MainActor
final class FoodTypeReportService: ObservableObject {
    static let shared = FoodTypeReportService()

    @Published private(set) var pending: [FoodTypeReport]
    @Published private(set) var hasEndpoint: Bool
    /// Whether a URL saved in Preferences overrides the built-in one.
    @Published private(set) var hasSavedEndpoint: Bool
    @Published private(set) var isSending = false

    private let pendingKey = "foodTypeReports.pending"
    private let keychain: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.colinwhooten.FeedMyEVTrip.reports",
        kSecAttrAccount as String: "sheet-url"
    ]

    private init() {
        pending = UserDefaults.standard.data(forKey: pendingKey)
            .flatMap { try? JSONDecoder().decode([FoodTypeReport].self, from: $0) } ?? []
        hasEndpoint = false
        hasSavedEndpoint = false
        hasSavedEndpoint = savedEndpoint() != nil
        hasEndpoint = endpoint() != nil
    }

    // MARK: Endpoint

    /// The report sheet's web app URL bundled with this build, if any.
    static let builtInEndpoint: URL? = Bundle.main.url(forResource: "FoodReportEndpoint", withExtension: "txt")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        .flatMap { URL(string: $0.trimmingCharacters(in: .whitespacesAndNewlines)) }
        .flatMap { $0.scheme == "https" ? $0 : nil }

    func endpoint() -> URL? {
        savedEndpoint() ?? Self.builtInEndpoint
    }

    private func savedEndpoint() -> URL? {
        var query = keychain
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data, let text = String(data: data, encoding: .utf8) else { return nil }
        return URL(string: text)
    }

    func saveEndpoint(_ text: String) throws {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), url.scheme == "https", url.host() != nil else {
            throw FoodTypeReportError.invalidURL
        }
        let data = Data(url.absoluteString.utf8)
        var status = SecItemUpdate(keychain as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            var query = keychain
            query[kSecValueData as String] = data
            query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            status = SecItemAdd(query as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw FoodTypeReportError.invalidURL }
        hasSavedEndpoint = true
        hasEndpoint = true
    }

    /// Removes the saved URL; the built-in one, if any, is used again.
    func removeEndpoint() {
        SecItemDelete(keychain as CFDictionary)
        hasSavedEndpoint = false
        hasEndpoint = endpoint() != nil
    }

    // MARK: Sending

    /// Queues the report and tries to send everything waiting. Returns true
    /// when this report reached the sheet.
    @discardableResult
    func submit(_ report: FoodTypeReport) async -> Bool {
        pending.append(report)
        savePending()
        await sendPending()
        return !pending.contains { $0.id == report.id }
    }

    /// Sends waiting reports in order, stopping at the first failure.
    func sendPending() async {
        guard !isSending, let url = endpoint() else { return }
        isSending = true
        defer { isSending = false }
        while let report = pending.first {
            guard await post(report, to: url) else { return }
            pending.removeAll { $0.id == report.id }
            savePending()
        }
    }

    func discardPending() {
        pending = []
        savePending()
    }

    private func post(_ report: FoodTypeReport, to url: URL) async -> Bool {
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = "POST"
        // Apps Script reads the body from e.postData.contents; text/plain avoids a CORS preflight.
        request.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: report.payload)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return false }
        // The script answers {"ok": true}. A Google sign-in page means the web app isn't shared with "Anyone".
        let body = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        return body?["ok"] as? Bool == true
    }

    private func savePending() {
        UserDefaults.standard.set(try? JSONEncoder().encode(pending), forKey: pendingKey)
    }
}
