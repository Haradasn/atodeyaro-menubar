import Foundation
import XCTest
@testable import AtodeyaroCore

@MainActor
final class AppModelTests: XCTestCase {
    private let origin = "https://memo.example.com"
    private var folder: URL!
    private var tokens: MemoryTokens!
    private var clock: ManualClock!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("atodeyaro-\(UUID().uuidString)")
        tokens = MemoryTokens()
        clock = ManualClock()
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: folder)
    }

    private func makeModel(_ server: FakeServer) -> AppModel {
        AppModel(environment: .init(folder: folder, tokens: tokens, api: { _ in server }, sleep: clock.sleep))
    }

    private func connectedModel(_ server: FakeServer) async -> AppModel {
        let model = makeModel(server)
        model.addressDraft = origin
        model.tokenDraft = "secret"
        await model.connect()
        XCTAssertFalse(model.needsSetup)
        return model
    }

    // MARK: Connecting

    func testStartsWithSetupAndConnects() async {
        let model = makeModel(FakeServer([memo(1), memo(2), memo(3), memo(4)]))
        XCTAssertTrue(model.needsSetup)
        XCTAssertFalse(model.canCancelSetup)

        model.addressDraft = "memo.example.com/settings"
        model.tokenDraft = " Bearer secret\n"
        await model.connect()

        XCTAssertFalse(model.needsSetup)
        XCTAssertEqual(tokens.saved, [origin: "secret"])
        XCTAssertEqual(model.tokenDraft, "", "the token does not linger in the text field")
        XCTAssertEqual(model.todaysThree, [memo(1), memo(2), memo(3)])
        XCTAssertEqual(model.remaining, 4)
    }

    func testWrongTokenStoresNothing() async {
        let server = FakeServer()
        await server.fail(with: .unauthorized)
        let model = makeModel(server)
        model.addressDraft = origin
        model.tokenDraft = "wrong"
        await model.connect()
        XCTAssertTrue(model.needsSetup)
        XCTAssertEqual(model.setupProblem, Copy.tokenWrong)
        XCTAssertTrue(tokens.saved.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("address.json").path))
    }

    func testSetupProblemsAreNamed() async {
        let server = FakeServer()
        let model = makeModel(server)
        await model.connect()
        XCTAssertEqual(model.setupProblem, Copy.addressUnreadable)
        model.addressDraft = "http://memo.example.com"
        await model.connect()
        XCTAssertEqual(model.setupProblem, Copy.addressNotHTTPS)
        model.addressDraft = origin
        await model.connect()
        XCTAssertEqual(model.setupProblem, Copy.tokenMissing)
        model.tokenDraft = "secret"
        for (failure, text) in [
            (APIFailure.offline, Copy.cannotReach), (.notThisApp, Copy.notThisApp), (.serverTrouble, Copy.serverTroubleSetup),
        ] {
            await server.fail(with: failure)
            await model.connect()
            XCTAssertEqual(model.setupProblem, text)
        }
        await server.fail(with: nil)
        tokens.refuses = true
        await model.connect()
        XCTAssertEqual(model.setupProblem, Copy.keychainFailed)
        XCTAssertTrue(model.needsSetup)
    }

    func testTokenIsNeverWrittenToAFile() async throws {
        let model = await connectedModel(FakeServer([memo(1)]))
        model.draft = "牛乳"
        await model.submit()
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        XCTAssertFalse(files.isEmpty)
        for file in files {
            XCTAssertFalse(try String(contentsOf: file, encoding: .utf8).contains("secret"), file.lastPathComponent)
        }
    }

    func testChangingServerForgetsTheOldTokenAndCancelKeepsIt() async {
        let model = await connectedModel(FakeServer())
        model.openSetup()
        XCTAssertTrue(model.needsSetup)
        model.cancelSetup()
        XCTAssertFalse(model.needsSetup)
        XCTAssertEqual(tokens.saved, [origin: "secret"])

        model.openSetup()
        model.addressDraft = "https://other.example.com"
        model.tokenDraft = "second"
        await model.connect()
        XCTAssertEqual(tokens.saved, ["https://other.example.com": "second"])
    }

    func testRevokedTokenAsksAgainAndKeepsTheMemo() async {
        let server = FakeServer([memo(1)])
        let model = await connectedModel(server)
        await server.fail(with: .unauthorized)
        model.draft = "牛乳"
        await model.submit()
        XCTAssertTrue(model.needsSetup)
        XCTAssertEqual(model.setupProblem, Copy.tokenStale)
        XCTAssertEqual(model.addressDraft, origin, "only the token has to be typed again")

        await server.fail(with: nil)
        model.tokenDraft = "new"
        await model.connect()
        let texts = await server.memos.map(\.rawText)
        XCTAssertEqual(texts, ["raw 1", "牛乳"])
    }

    // MARK: Reading

    func testShowsTheLastListBeforeTheNetworkAnswers() async {
        _ = await connectedModel(FakeServer([memo(1), memo(2)]))

        let offline = FakeServer()
        await offline.fail(with: .offline)
        let model = makeModel(offline)
        XCTAssertFalse(model.needsSetup)
        XCTAssertEqual(model.todaysThree, [memo(1), memo(2)])
        XCTAssertNil(model.statusLine)
        await model.panelOpened()
        XCTAssertEqual(model.todaysThree, [memo(1), memo(2)])
        XCTAssertEqual(model.statusLine, Copy.offline)
    }

    func testNeverClaimsEmptyBeforeAListArrived() async throws {
        _ = await connectedModel(FakeServer())
        try FileManager.default.removeItem(at: folder.appendingPathComponent("memos.json"))
        let server = FakeServer()
        await server.fail(with: .offline)
        let model = makeModel(server)
        XCTAssertTrue(model.isFirstLoad)
        await model.panelOpened()
        XCTAssertFalse(model.isEmpty)
        XCTAssertNil(model.remaining)
        XCTAssertEqual(model.statusLine, Copy.offlineNothing)

        await server.fail(with: nil)
        await model.panelOpened()
        XCTAssertTrue(model.isEmpty)
        XCTAssertNil(model.statusLine)
    }

    func testLooksAgainUntilTheMemoIsOrganized() async {
        let server = FakeServer()
        let model = await connectedModel(server)
        await model.panelOpened()
        model.draft = "ぎゅうにゅう"
        await model.submit()
        XCTAssertEqual(model.todaysThree.first?.displayTitle, "「ぎゅうにゅう」")

        await server.set([memo(1, title: "牛乳を買う")])
        await clock.finish(AppModel.pollInterval)
        await eventually("title") { model.todaysThree.first?.displayTitle == "牛乳を買う" }
        await clock.finish(AppModel.pollInterval)
        let reads = await server.reads
        try? await Task.sleep(for: .milliseconds(30))
        let later = await server.reads
        XCTAssertEqual(reads, later, "nothing is being organized any more")
        XCTAssertFalse(clock.isWaiting(AppModel.pollInterval))
    }

    // MARK: Adding

    func testSubmitClearsTheBoxAndSends() async {
        let server = FakeServer([memo(1)])
        let model = await connectedModel(server)
        model.draft = "  牛乳 "
        await model.submit()
        XCTAssertEqual(model.draft, "")
        XCTAssertEqual(model.flash, Copy.saved)
        XCTAssertEqual(model.todaysThree.map(\.rawText), ["raw 1", "牛乳"])
        XCTAssertEqual(model.remaining, 2)
        await clock.finish(AppModel.flashTime)
        await eventually("flash gone") { model.flash == nil }
    }

    func testBlankAndTooLongAreNotSent() async {
        let server = FakeServer()
        let model = await connectedModel(server)
        for text in ["", " \n　", String(repeating: "あ", count: MemoText.maxLength + 1)] {
            model.draft = text
            XCTAssertFalse(model.canSubmit)
            await model.submit()
            XCTAssertEqual(model.draft, text)
        }
        let attempts = await server.attempts
        XCTAssertTrue(attempts.isEmpty)
    }

    func testOfflineMemoSurvivesARestartAndIsSentOnce() async {
        let server = FakeServer([memo(1)])
        var model = await connectedModel(server)
        await server.fail(with: .offline)
        model.draft = "牛乳"
        await model.submit()
        XCTAssertEqual(model.draft, "")
        XCTAssertEqual(model.statusLine, Copy.unsent(1))
        XCTAssertEqual(model.todaysThree.map(\.rawText), ["raw 1", "牛乳"])
        XCTAssertNil(model.webURL(for: model.todaysThree[1]), "not on the server yet: nothing to open")

        model = makeModel(server) // the app was quit and opened again
        XCTAssertEqual(model.remaining, 2)
        await server.fail(with: nil)
        await model.launched()
        XCTAssertNil(model.statusLine)
        let (texts, attempts) = await (server.memos.map(\.rawText), server.attempts)
        XCTAssertEqual(texts, ["raw 1", "牛乳"])
        XCTAssertEqual(Set(attempts).count, 1)
    }

    func testLostAnswerDoesNotCreateASecondMemo() async {
        let server = FakeServer()
        let model = await connectedModel(server)
        await server.loseNextAnswer() // saved there, but this Mac never hears about it
        model.draft = "牛乳"
        await model.submit()
        XCTAssertEqual(model.statusLine, Copy.unsent(1))

        await clock.finish(AppModel.retryInterval) // by itself, with the panel closed
        await eventually("sent") { model.statusLine == nil }
        let (memos, attempts) = await (server.memos, server.attempts)
        XCTAssertEqual(memos.count, 1)
        XCTAssertEqual(attempts.count, 2)
        XCTAssertEqual(Set(attempts).count, 1)
        XCTAssertEqual(model.remaining, 1)
    }

    func testRefusedMemoGoesBackIntoTheBox() async {
        let server = FakeServer()
        let model = await connectedModel(server)
        await server.fail(with: .rejected)
        model.draft = "だめな内容"
        await model.submit()
        XCTAssertEqual(model.draft, "だめな内容")
        XCTAssertEqual(model.composerProblem, Copy.givenBack)
    }

    func testUnwritableDiskKeepsTheTextInTheBox() async throws {
        let server = FakeServer()
        let model = await connectedModel(server)
        try FileManager.default.removeItem(at: folder)
        try Data().write(to: folder) // a file where the folder should be
        model.draft = "牛乳"
        await model.submit()
        XCTAssertEqual(model.draft, "牛乳")
        XCTAssertEqual(model.composerProblem, Copy.notSaved)
        XCTAssertNil(model.flash)
    }

    func testMemoAddedDuringARefreshIsNotLost() async {
        let server = FakeServer([memo(1)])
        let model = await connectedModel(server)
        await server.duringNextRead { // this read's answer is already decided and will not include the new memo
            await MainActor.run {
                model.draft = "牛乳"
                Task { await model.submit() }
            }
            try? await Task.sleep(for: .milliseconds(20))
        }
        await model.sync()
        await eventually("shown") { model.todaysThree.map(\.rawText) == ["raw 1", "牛乳"] && model.statusLine == nil }
        let count = await server.memos.count
        XCTAssertEqual(count, 2)
    }
}
