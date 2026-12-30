import SwiftUI

/// What the app opens with: the real services, or, in a Debug build launched with `-FitLogDemo YES`, demo mode’s
/// made-up account (see `DemoLaunch`). A Release build has no demo mode.
@MainActor
enum AppLaunch {
    /// True in a Debug build launched with `-FitLogDemo YES`, outside the unit test host.
    static var isDemo: Bool {
        #if DEBUG
        return DemoLaunch.current != nil && !AppEnvironment.isTestHost
        #else
        return false
        #endif
    }

    /// The session’s services. Demo mode writes its account folder afresh first; if that fails it says so in
    /// Xcode’s console, and with no account to open the app shows sign-in on the demo services, still with
    /// nothing real behind it.
    static func sessionDeps() -> SessionDeps {
        #if DEBUG
        if isDemo {
            do {
                try DemoServices.prepare(root: DemoServices.root, today: DayKit.today)
            } catch {
                print("Demo mode couldn’t write its account: \(error.localizedDescription)")
            }
            return DemoServices.deps(root: DemoServices.root, planBox: ActivePlan.shared)
        }
        #endif
        return .live()
    }

    /// Firebase starts only for real meal writing: never in the test host or demo mode.
    static var configuresFirebase: Bool { !AppEnvironment.isTestHost && !isDemo }

    /// The tab the app opens on: Food, or demo mode’s chosen tab.
    static var openingTab: TabTheme {
        #if DEBUG
        if isDemo, let launch = DemoLaunch.current { return launch.tab }
        #endif
        return .food
    }
}

extension View {
    /// Demo mode’s sheet on top of the tabs, when one was asked for. Nothing otherwise, and nothing in Release.
    @MainActor @ViewBuilder
    func demoSheet() -> some View {
        #if DEBUG
        if AppLaunch.isDemo, let launch = DemoLaunch.current, launch.sheet != nil {
            modifier(DemoSheet(launch: launch))
        } else {
            self
        }
        #else
        self
        #endif
    }
}
