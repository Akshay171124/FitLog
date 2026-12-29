import SwiftUI

/// Whether this device’s App Check debug token is registered, as the Account screen’s Meal writing card shows it.
nonisolated enum MealDeviceState: Equatable, Sendable {
    case checking, registered, notRegistered, offline

    var line: String {
        switch self {
        case .checking: return "Checking…"
        case .registered: return "This phone can write meals."
        case .notRegistered:
            return "This phone isn’t registered for meal writing yet. Copy its token and add it in the Firebase console: App Check, Apps, your iOS app, Manage debug tokens."
        case .offline: return "Connect to the internet to check meal writing."
        }
    }

    /// The token is offered only while the device still needs registering.
    var showsCopy: Bool { self == .notRegistered }

    var showsCheckAgain: Bool { self == .notRegistered || self == .offline }
}

/// The Account screen’s Meal writing card: whether App Check accepts this device, and the token to register it.
/// The token itself is never shown; Copy puts it on the clipboard.
struct MealDeviceCard: View {
    let token: String
    let check: @Sendable () async -> MealDeviceState
    @State private var state: MealDeviceState = .checking
    /// Each check takes the next number; only the newest check’s result is shown.
    @State private var checkID = 0
    @State private var copied = false

    init(token: String, check: @escaping @Sendable () async -> MealDeviceState) {
        self.token = token
        self.check = check
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Meal writing")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.text.color)
            Text(state.line)
                .font(.subheadline)
                .foregroundStyle(state == .registered ? Theme.success.color : Theme.secondaryText.color)
                .fixedSize(horizontal: false, vertical: true)
            if state.showsCopy || state.showsCheckAgain {
                // Side by side when they fit, stacked at large text sizes.
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 18) { buttons }
                    VStack(alignment: .leading, spacing: 8) { buttons }
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(TabTheme.progress.accentText.color)
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        // Closing the screen cancels the first check.
        .task { await runCheck() }
    }

    @ViewBuilder
    private var buttons: some View {
        if state.showsCopy {
            Button(copied ? "Copied" : "Copy this phone’s token") {
                UIPasteboard.general.string = token
                copied = true
            }
        }
        if state.showsCheckAgain {
            Button("Check again") { Task { await runCheck() } }
        }
    }

    private func runCheck() async {
        checkID += 1
        let id = checkID
        state = .checking
        let result = await check()
        guard id == checkID, !Task.isCancelled else { return }
        state = result
    }
}
