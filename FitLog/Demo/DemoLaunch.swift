#if DEBUG
import Foundation

/// Demo mode’s launch arguments, for the README screenshots. Debug builds only.
///
/// `-FitLogDemo YES` turns it on. `-FitLogDemoTab food|training|body|progress` picks the tab (default Food) and
/// `-FitLogDemoSheet plan|recipe` opens Your plan or a recipe on top. Unknown values fall back to the defaults.
nonisolated struct DemoLaunch: Equatable, Sendable {
    enum Sheet: String, Identifiable, Sendable {
        case plan, recipe
        var id: String { rawValue }
    }

    var tab: TabTheme
    var sheet: Sheet?

    /// nil unless `-FitLogDemo` is followed by `YES`.
    static func parse(_ arguments: [String]) -> DemoLaunch? {
        func value(after flag: String) -> String? {
            guard let i = arguments.firstIndex(of: flag), arguments.indices.contains(i + 1) else { return nil }
            return arguments[i + 1]
        }
        guard value(after: "-FitLogDemo") == "YES" else { return nil }
        return DemoLaunch(tab: value(after: "-FitLogDemoTab").flatMap(TabTheme.init(rawValue:)) ?? .food,
                          sheet: value(after: "-FitLogDemoSheet").flatMap(Sheet.init(rawValue:)))
    }

    /// The running app’s demo launch, if any.
    static var current: DemoLaunch? { parse(ProcessInfo.processInfo.arguments) }
}
#endif
