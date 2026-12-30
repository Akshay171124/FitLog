#if DEBUG
import Testing
import Foundation
@testable import FitLog

/// Demo mode’s services: a made-up account in its own folder, with nothing real behind it.
@MainActor
struct DemoServicesTests {
    private struct NoTokens: IDTokenSource {
        func idToken() async throws -> String { throw AuthError.server("No tokens") }
        func invalidate() async {}
    }

    @Test func aDemoLaunchOpensReadyOnTheMadeUpPerson() throws {
        let folder = StoreTests.Folder()
        try DemoServices.prepare(root: folder.url, today: DayKit.today)
        let box = PlanBox(.signedOut)
        let session = Session(deps: DemoServices.deps(root: folder.url, planBox: box))
        session.start()
        #expect(session.phase == .ready)
        #expect(session.user?.uid == "demo-person")
        #expect(box.current == DemoData.plan(today: DayKit.today))
        #expect(session.store?.days[DayKit.today] != nil)
    }

    @Test func prepareStartsFromScratch() throws {
        let folder = StoreTests.Folder()
        let stray = folder.url.appendingPathComponent("stray.txt")
        try Data("x".utf8).write(to: stray)
        try DemoServices.prepare(root: folder.url, today: DayKit.today)
        #expect(!FileManager.default.fileExists(atPath: stray.path(percentEncoded: false)))
    }

    @Test func demoDepsNeverPointAtTheLiveAccount() {
        let folder = StoreTests.Folder()
        let deps = DemoServices.deps(root: folder.url, planBox: PlanBox(.signedOut))
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let liveAccounts = support.appendingPathComponent("Accounts", isDirectory: true)
        #expect(deps.accountsRoot.standardizedFileURL != liveAccounts.standardizedFileURL)
        #expect(deps.legacyFileURL.standardizedFileURL != Store.legacyFileURL.standardizedFileURL)
        #expect(deps.accountsRoot.path.hasPrefix(folder.url.path) && deps.legacyFileURL.path.hasPrefix(folder.url.path))
        #expect(deps.exportsFolder.path.hasPrefix(folder.url.path))
        #expect(!(deps.vault is KeychainVault) && !deps.isTestHost && !deps.mealWriter.isConfigured)
        #expect(deps.config == AppConfig(apiKey: "demo", projectID: "demo", googleClientID: "demo", bundleID: "demo"))
        #expect(DemoServices.root.path.hasPrefix(FileManager.default.temporaryDirectory.path))
    }

    @Test func theDemoServerAcceptsEverythingAndKeepsNothing() async throws {
        let folder = StoreTests.Folder()
        try DemoServices.prepare(root: folder.url, today: DayKit.today)
        let remote = DemoServices.deps(root: folder.url, planBox: PlanBox(.signedOut)).makeRemote("demo-person", NoTokens())
        #expect(try await remote.fetchProfile()?.personalPlan.numbers.startKey == DemoData.startKey(today: DayKit.today))
        try await remote.saveDays([])
        #expect(try await remote.fetchDays(since: nil).records.isEmpty)
    }
}
#endif
