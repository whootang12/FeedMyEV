import SwiftData
import SwiftUI

struct RootView: View {
    var body: some View {
        TabView {
            SearchView()
                .toolbarBackgroundVisibility(.visible, for: .tabBar)
                .tabItem {
                    Label("Search", systemImage: "map")
                }

            SavedStopsView()
                .tabItem {
                    Label("Saved", systemImage: "bookmark")
                }

            FoodPreferencesView()
                .tabItem {
                    Label("Preferences", systemImage: "slider.horizontal.3")
                }
        }
        // Send food-type reports that couldn't be sent earlier.
        .task { await FoodTypeReportService.shared.sendPending() }
    }
}

#Preview {
    RootView()
        .modelContainer(for: SavedStore.modelTypes, inMemory: true)
}
