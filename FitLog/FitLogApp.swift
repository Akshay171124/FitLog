import SwiftUI

@main
struct FitLogApp: App {
    @StateObject private var store = Store(fileURL: Store.legacyFileURL)

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.scenePhase) private var scenePhase
    // One selected day shared by the Food, Training and Body tabs.
    @State private var key: String = DayKit.latest
    @State private var seenToday: String = DayKit.today
    @State private var tab: TabTheme = .food

    var body: some View {
        TabView(selection: $tab) {
            FoodTab(key: $key)
                .tabItem { Label("Food", systemImage: "fork.knife") }
                .tag(TabTheme.food)
            TrainingTab(key: $key)
                .tabItem { Label("Training", systemImage: "dumbbell") }
                .tag(TabTheme.training)
            BodyTab(key: $key)
                .tabItem { Label("Body", systemImage: "figure.stand") }
                .tag(TabTheme.body)
            ProgressScreen()
                .tabItem { Label("Progress", systemImage: "chart.line.uptrend.xyaxis") }
                .tag(TabTheme.progress)
        }
        .tint(tab.tabBarTint.color)
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                store.saveNow()
            } else if DayKit.today != seenToday {
                // Opening the app on a new day jumps every tab to that day.
                seenToday = DayKit.today
                key = DayKit.latest
            }
        }
    }
}
