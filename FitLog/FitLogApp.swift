import SwiftUI

@main
struct FitLogApp: App {
    @StateObject private var session = Session(deps: AppLaunch.sessionDeps())
    @Environment(\.scenePhase) private var scenePhase
    private let connectivity = Connectivity.shared
    private let background = BackgroundWork()

    init() {
        if AppLaunch.configuresFirebase { FirebaseSetup.configure(AIConfig.current()) }
    }

    var body: some Scene {
        WindowGroup {
            ScreenForPhase(session: session)
                .environmentObject(session)
                .task {
                    session.start()
                    if !AppEnvironment.isTestHost {
                        let session = session
                        connectivity.start { Task { await session.connectionCameBack() } }
                    }
                }
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .active:
                        Task { await session.appBecameActive() }
                    case .background:
                        background.run(session)
                    default:
                        break
                    }
                }
        }
    }
}

/// Keeps the app alive for a short while after it leaves the screen, so a pending upload can finish.
@MainActor
final class BackgroundWork {
    private var id = UIBackgroundTaskIdentifier.invalid

    func run(_ session: Session) {
        end()
        id = UIApplication.shared.beginBackgroundTask(withName: "FitLogSync") { [weak self] in
            MainActor.assumeIsolated { self?.end() }
        }
        session.appWentToBackground()
        Task {
            _ = await session.sync?.uploadPending()
            end()
        }
    }

    private func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}

/// The screen for the session’s phase. A different account rebuilds the whole tree.
struct ScreenForPhase: View {
    @ObservedObject var session: Session

    var body: some View {
        switch session.phase {
        case .starting:
            Theme.background.color.ignoresSafeArea()
        case .signedOut, .signingIn, .confirmDiscard, .adopt:
            SignInView(phase: session.phase)
        case .setup(let start):
            // The session opens meal writing with the account, before this phase.
            if let meals = session.meals {
                SetupFlowView(start: start, mode: .firstPlan,
                              onDraft: { session.saveSetupDraft($0) },
                              onStart: { await session.savePlan($0) },
                              onSignOut: { await session.signOut(force: $0) })
                    .environmentObject(meals)
            }
        case .ready:
            if let store = session.store, let sync = session.sync, let meals = session.meals {
                RootView(openingDay: store.openingDay(today: DayKit.today), tab: AppLaunch.openingTab)
                    .demoSheet()
                    .environmentObject(store)
                    .environmentObject(sync)
                    .environmentObject(meals)
                    .id(session.user?.uid)
            }
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.scenePhase) private var scenePhase
    // One selected day shared by the Food, Training and Body tabs.
    @State private var key: String
    @State private var seenToday: String = DayKit.today
    @State private var tab: TabTheme = .food

    /// `openingDay` is the day the tabs open on (see `DayKit.openingDay`); `tab` is the tab, Food unless demo mode
    /// asks for another.
    init(openingDay: String, tab: TabTheme = .food) {
        _key = State(initialValue: openingDay)
        _tab = State(initialValue: tab)
    }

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
                key = store.openingDay(today: seenToday)
            }
        }
    }
}
