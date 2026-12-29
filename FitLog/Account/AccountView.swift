import SwiftUI
import AuthenticationServices

/// Who is signed in, whether the log has reached the account, and the plan, sign-out and delete actions.
struct AccountView: View {
    @EnvironmentObject private var session: Session
    @EnvironmentObject private var sync: SyncEngine
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @Environment(\.dismiss) private var dismiss
    @State private var showingPlan = false
    @State private var working = false
    @State private var confirmUnsent = false
    @State private var confirmDelete = false
    @State private var message: String?
    /// This device’s App Check token, read once: nil hides the Meal writing card (meal writing isn’t set up).
    @State private var deviceToken: String?

    init() {}

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        if let name = session.user?.displayName, !name.isEmpty {
                            Text(name)
                                .font(.title3.weight(.semibold))
                                .foregroundStyle(Theme.text.color)
                        }
                        Text(session.user?.email ?? "")
                            .font(.subheadline)
                            .foregroundStyle(Theme.secondaryText.color)
                        statusLine
                            .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()

                    VStack(spacing: 0) {
                        actionRow("Your plan", role: nil) { showingPlan = true }
                        Divider().overlay(Theme.divider.color)
                        actionRow("Sign out", role: nil) { signOut(force: false) }
                        Divider().overlay(Theme.divider.color)
                        actionRow("Delete account", role: .destructive) { confirmDelete = true }
                    }
                    .card(padding: 0)

                    if let deviceToken {
                        MealDeviceCard(token: deviceToken, check: { await FirebaseSetup.checkDevice() })
                    }

                    if working { ProgressView().frame(maxWidth: .infinity) }
                    if let message {
                        Text(message)
                            .font(.subheadline)
                            .foregroundStyle(Theme.text.color)
                    }
                }
                .padding(14)
            }
            .background(Theme.background.color.ignoresSafeArea())
            .onAppear { if deviceToken == nil { deviceToken = FirebaseSetup.deviceToken() } }
            .navigationTitle("Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .sheet(isPresented: $showingPlan) {
            PlanSheet()
        }
        .unsentChangesAlert(isPresented: $confirmUnsent) { signOut(force: true) }
        .alert(deleteText, isPresented: $confirmDelete) {
            Button("Delete account", role: .destructive) { deleteAccount() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var deleteText: String {
        let base = "Delete your account? This removes your log and plan from your account and this iPhone. Export a backup first if you might want it."
        return session.hasPreSignInCopy ? base + " A copy of your log from before you signed in stays on this iPhone." : base
    }

    @ViewBuilder
    private var statusLine: some View {
        switch sync.status {
        case .saved:
            Label("All changes saved to your account", systemImage: "checkmark.circle.fill")
                .foregroundStyle(Theme.success.color)
        case .saving:
            Label("Saving…", systemImage: "arrow.triangle.2.circlepath")
                .foregroundStyle(Theme.secondaryText.color)
        case .waiting:
            Label("Waiting for a connection. Your changes are safe on this phone.", systemImage: "wifi.slash")
                .foregroundStyle(Theme.secondaryText.color)
        case .failed:
            VStack(alignment: .leading, spacing: 6) {
                Label("Couldn’t reach your account", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(Theme.over.color)
                Button("Try again") { Task { await sync.syncNow() } }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(TabTheme.progress.accentText.color)
            }
        }
    }

    private func actionRow(_ title: String, role: ButtonRole?, action: @escaping () -> Void) -> some View {
        Button(role: role, action: action) {
            HStack {
                Text(title)
                Spacer()
                Image(systemName: "chevron.right").font(.footnote)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
            .foregroundStyle(role == .destructive ? Theme.over.color : Theme.text.color)
        }
        .buttonStyle(.plain)
        .disabled(working)
    }

    private func signOut(force: Bool) {
        working = true
        message = nil
        Task {
            let result = await session.signOut(force: force)
            working = false
            switch result {
            case .done: break
            case .unsentChanges: confirmUnsent = true
            case .failed: message = SignOutText.failed
            }
        }
    }

    private func deleteAccount() {
        working = true
        message = nil
        Task {
            let result = await session.deleteAccount { url, scheme in
                try await webAuthenticationSession.fitLogAuthenticate(url, scheme: scheme)
            }
            working = false
            if result == .failed { message = "Couldn’t delete your account. Try again." }
        }
    }
}

/// The sign-out failure line, shared by the Account screen and setup’s Sign out.
enum SignOutText {
    static let failed = "Couldn’t sign out. Try again."
}

extension View {
    /// Asks before a sign-out that would lose changes not yet in the account.
    /// Shared by the Account screen and setup’s Sign out, so both ask the same way.
    func unsentChangesAlert(isPresented: Binding<Bool>, signOut: @escaping @MainActor () -> Void) -> some View {
        alert("Some changes haven’t reached your account yet. Sign out anyway and lose them on this phone?",
              isPresented: isPresented) {
            Button("Sign out", role: .destructive, action: signOut)
            Button("Cancel", role: .cancel) {}
        }
    }
}
