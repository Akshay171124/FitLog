#if DEBUG
import SwiftUI

/// Opens Your plan or today’s recipe on top of the tabs, for a demo screenshot. Debug builds only.
struct DemoSheet: ViewModifier {
    let launch: DemoLaunch
    @State private var shown: DemoLaunch.Sheet?

    init(launch: DemoLaunch) {
        self.launch = launch
    }

    func body(content: Content) -> some View {
        content
            .task {
                // A sheet asked for before the tabs are on screen may not present.
                try? await Task.sleep(for: .milliseconds(300))
                shown = launch.sheet
            }
            .sheet(item: $shown) { sheet in
                switch sheet {
                case .plan:
                    PlanSheet()
                case .recipe:
                    if let recipe = DemoData.recipe(plan: ActivePlan.shared.current, today: DayKit.today) {
                        RecipeSheet(meal: recipe.meal, slotId: recipe.slotId, portion: 1, canReplace: true)
                    }
                }
            }
    }
}
#endif
