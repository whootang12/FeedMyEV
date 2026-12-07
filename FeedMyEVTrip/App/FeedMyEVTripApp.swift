import SwiftUI
import SwiftData

@main struct FeedMyEVTripApp: App {
    init() {
        RouteWindowSettings.preserveLegacyMilesWindow()
        FoodPreferenceKeys.migrateWalkingMinutes()
        DrivingDetour.migrate()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(for: SavedStore.modelTypes)
    }
}
