import SwiftUI
import AuthenticationServices

/// Google’s sign-in page in the system web session, shared by sign-in and account deletion.
/// A cancelled page is a quiet end, not a failure.
extension WebAuthenticationSession {
    func fitLogAuthenticate(_ url: URL, scheme: String) async throws -> URL {
        do {
            if #available(iOS 18.0, *) {
                return try await authenticate(using: url, callbackURLScheme: scheme, preferredBrowserSession: .shared)
            }
            return try await authenticate(using: url, callbackURLScheme: scheme)
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            throw GoogleSignInError.cancelled
        }
    }
}

/// The first screen of a signed-out app, and the host of the questions that come with signing in.
struct SignInView: View {
    @EnvironmentObject private var session: Session
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    let phase: SessionPhase
    @State private var adoptStage = 0
    @State private var answering = false

    init(phase: SessionPhase) {
        self.phase = phase
    }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 24)
            VStack(spacing: 14) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(TabTheme.progress.onHeader.color)
                    .frame(width: 112, height: 112)
                    .background(Circle().fill(TabTheme.progress.headerGradient))
                    .accessibilityHidden(true)
                Text("FitLog")
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(Theme.text.color)
                Text("Your daily food and training log")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText.color)
            }
            Spacer(minLength: 24)
            VStack(spacing: 12) {
                if let text = messageText {
                    Text(text)
                        .font(.subheadline)
                        .foregroundStyle(Theme.text.color)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button { signIn() } label: {
                    Group {
                        if busy {
                            ProgressView().tint(TabTheme.progress.onHeader.color)
                        } else {
                            Text("Continue with Google")
                        }
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .foregroundStyle(TabTheme.progress.onHeader.color)
                    .background(RoundedRectangle(cornerRadius: 14).fill(TabTheme.progress.headerGradient))
                }
                .buttonStyle(.plain)
                .disabled(busy)
                Text("Your log is stored in FitLog’s private database. The app’s owner can see it.")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondaryText.color)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background.color.ignoresSafeArea())
        // One alert for every question, so a hand-over between questions only changes its content.
        .alert(alertTitle, isPresented: Binding(get: { question != nil && !answering }, set: { _ in })) {
            switch question {
            case .discard:
                Button("Remove and continue", role: .destructive) { answer { await session.answerDiscard(true) } }
                Button("Cancel", role: .cancel) { answer { await session.answerDiscard(false) } }
            case .add:
                Button("Add") { addTapped() }
                Button("Don’t add", role: .cancel) { answer { await session.answerAdopt(.skip) } }
            case .differ:
                Button("This phone’s") { answer { await session.answerAdopt(.add(keepPhone: true)) } }
                Button("Your account’s") { answer { await session.answerAdopt(.add(keepPhone: false)) } }
            case nil:
                EmptyView()
            }
        }
    }

    private enum Question { case discard, add, differ }

    /// The question to show now: from the phase, and for the adopt question, which step it is on.
    private var question: Question? {
        switch phase {
        case .confirmDiscard: return .discard
        case .adopt: return adoptStage == 0 ? .add : .differ
        default: return nil
        }
    }

    private var alertTitle: String {
        switch question {
        case .discard: return discardText
        case .add: return addText
        case .differ: return differText
        case nil: return ""
        }
    }

    private var busy: Bool {
        switch phase {
        case .signedOut: return false
        default: return true
        }
    }

    private var messageText: String? {
        guard case .signedOut(let message?) = phase else { return nil }
        switch message {
        case .notConfigured: return "Sign-in isn’t set up in this build."
        case .offline: return "Connect to the internet to sign in."
        case .sessionEnded: return "You were signed out. Sign in again to keep going."
        case .failed: return "Sign-in didn’t work. Try again."
        }
    }

    private var discardText: String {
        if case .confirmDiscard(let email) = phase {
            return "This phone still has a log for \(email) with changes that never reached that account. Remove it and continue?"
        }
        return ""
    }

    private var adoptQuestion: AdoptQuestion? {
        if case .adopt(let q) = phase { return q }
        return nil
    }

    private var addText: String {
        guard let q = adoptQuestion else { return "" }
        return "Add the \(q.dayCount) days on this phone to \(q.email)?"
    }

    private var differText: String {
        guard let q = adoptQuestion else { return "" }
        return "\(q.differing) days differ between this phone and your account. Which version should FitLog keep?"
    }

    private func addTapped() {
        if let q = adoptQuestion, q.differing > 0 {
            // Closes the first question, then shows the second as a fresh presentation of the same alert.
            answering = true
            Task {
                try? await Task.sleep(for: .milliseconds(400))
                adoptStage = 1
                answering = false
            }
        } else {
            answer { await session.answerAdopt(.add(keepPhone: true)) }
        }
    }

    /// Hides the question while its answer runs, then lets the next question start fresh.
    private func answer(_ run: @escaping () async -> Void) {
        answering = true
        Task {
            await run()
            answering = false
            adoptStage = 0
        }
    }

    private func signIn() {
        Task {
            await session.signIn { url, scheme in
                try await webAuthenticationSession.fitLogAuthenticate(url, scheme: scheme)
            }
        }
    }
}
