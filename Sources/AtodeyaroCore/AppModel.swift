import Foundation
import Observation

/// Everything behind the menu-bar panel. It has no UI code, so it is tested without a Mac.
@MainActor
@Observable
public final class AppModel {
    public struct Environment {
        public var folder: URL
        public var tokens: any TokenStore
        public var api: (Connection) -> any MemoAPI
        public var sleep: @Sendable (Duration) async throws -> Void

        public init(
            folder: URL,
            tokens: any TokenStore,
            api: @escaping (Connection) -> any MemoAPI = { HTTPMemoAPI(connection: $0) },
            sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
        ) {
            self.folder = folder
            self.tokens = tokens
            self.api = api
            self.sleep = sleep
        }
    }

    private struct Cache: Codable {
        let origin: String
        let memos: [Memo]
    }

    static let pollInterval: Duration = .seconds(3)
    static let maxPolls = 10
    static let retryInterval: Duration = .seconds(60)
    static let flashTime: Duration = .milliseconds(1500)

    // MARK: What the panel shows

    /// What is being typed. Empty again as soon as the memo is safe on disk.
    public var draft = ""
    public var addressDraft = ""
    public var tokenDraft = ""
    public private(set) var setupProblem: String?
    public private(set) var isConnecting = false
    public private(set) var isSetupOpen = false
    /// A short confirmation that goes away by itself.
    public private(set) var flash: String?
    /// Something about the text box that needs reading. Goes away with the next memo.
    public private(set) var composerProblem: String?

    private var connection: Connection?
    private var memos: [Memo]?
    private var unsent: [UnsentMemo] = []
    private var trouble: APIFailure?

    // MARK: Plumbing

    @ObservationIgnored private let environment: Environment
    @ObservationIgnored private let outbox: Outbox
    @ObservationIgnored private let addressFile: JSONFile<ServerAddress>
    @ObservationIgnored private let cacheFile: JSONFile<Cache>
    @ObservationIgnored private var isPanelOpen = false
    @ObservationIgnored private var running: Task<Void, Never>?
    @ObservationIgnored private var runAgain = false
    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private var retryTask: Task<Void, Never>?
    @ObservationIgnored private var flashTask: Task<Void, Never>?

    public init(environment: Environment) {
        self.environment = environment
        outbox = Outbox(file: JSONFile(folder: environment.folder, name: "unsent.json"))
        addressFile = JSONFile(folder: environment.folder, name: "address.json")
        cacheFile = JSONFile(folder: environment.folder, name: "memos.json")
        unsent = outbox.memos

        guard let address = addressFile.read() else { return }
        addressDraft = address.origin
        if let cache = cacheFile.read(), cache.origin == address.origin { memos = cache.memos }
        if let token = environment.tokens.token(for: address.origin) {
            connection = Connection(address: address, token: token)
        }
    }

    // MARK: Derived

    public var needsSetup: Bool { connection == nil || isSetupOpen }
    public var canCancelSetup: Bool { connection != nil }

    /// The server's order, then what this Mac has not sent yet (the server also adds new memos at the end).
    private var shown: [Memo] {
        (memos ?? []) + unsent.map { Memo(id: "unsent:" + $0.idempotencyKey, rawText: $0.text) }
    }

    /// The web app's 「今日の3つ」 is the first three of the list, so this is too.
    public var todaysThree: [Memo] { Array(shown.prefix(3)) }

    /// nil until a list has been read once.
    public var remaining: Int? { memos == nil ? nil : shown.count }

    public var isEmpty: Bool { memos != nil && shown.isEmpty }
    public var isFirstLoad: Bool { memos == nil && trouble == nil && unsent.isEmpty }

    public var canSubmit: Bool { !MemoText.trimmed(draft).isEmpty && draftExcess == 0 }
    public var draftExcess: Int { MemoText.excess(draft) }

    /// One line about the connection, or nil when all is well.
    public var statusLine: String? {
        guard let trouble else { return nil }
        if !unsent.isEmpty { return Copy.unsent(unsent.count) }
        switch trouble {
        case .offline: return memos == nil ? Copy.offlineNothing : Copy.offline
        case .serverTrouble: return Copy.serverTrouble
        case .notThisApp, .rejected, .unauthorized: return Copy.wrongAnswer
        }
    }

    public var webURL: URL? { connection?.address.homeURL }

    /// nil for a memo that is not on the server yet: there is nothing to open.
    public func webURL(for memo: Memo) -> URL? {
        memo.id.hasPrefix("unsent:") ? nil : connection?.address.webURL(memoID: memo.id)
    }

    // MARK: Actions

    /// Call once at launch: sends what an earlier run could not.
    public func launched() async {
        if !unsent.isEmpty { await sync() }
    }

    public func panelOpened() async {
        isPanelOpen = true
        await sync()
        startPolling()
    }

    public func panelClosed() {
        isPanelOpen = false
        pollTask?.cancel()
        pollTask = nil
    }

    public func submit() async {
        guard canSubmit else { return }
        guard outbox.add(UnsentMemo(text: MemoText.trimmed(draft))) else {
            composerProblem = Copy.notSaved // the text stays in the box
            return
        }
        unsent = outbox.memos
        draft = ""
        composerProblem = nil
        show(flash: Copy.saved)
        await sync()
        startPolling()
    }

    public func openSetup() {
        setupProblem = nil
        tokenDraft = ""
        addressDraft = connection?.address.origin ?? addressDraft
        isSetupOpen = true
    }

    public func cancelSetup() {
        guard canCancelSetup else { return }
        tokenDraft = ""
        setupProblem = nil
        isSetupOpen = false
    }

    /// Nothing is stored until the address and token have actually worked once.
    public func connect() async {
        guard !isConnecting else { return }
        let address: ServerAddress
        do {
            address = try ServerAddress(parsing: addressDraft)
        } catch {
            setupProblem = error as? ServerAddress.Problem == .notHTTPS ? Copy.addressNotHTTPS : Copy.addressUnreadable
            return
        }
        let token = Connection.cleanToken(tokenDraft)
        guard !token.isEmpty else {
            setupProblem = Copy.tokenMissing
            return
        }

        isConnecting = true
        setupProblem = nil
        defer { isConnecting = false }
        let candidate = Connection(address: address, token: token)
        do {
            let list = try await environment.api(candidate).openMemos()
            guard environment.tokens.save(token, for: address.origin), addressFile.write(address) else {
                setupProblem = Copy.keychainFailed
                return
            }
            if let old = connection?.address.origin, old != address.origin { environment.tokens.remove(for: old) }
            connection = candidate
            tokenDraft = ""
            addressDraft = address.origin
            isSetupOpen = false
            received(list, from: candidate)
        } catch {
            setupProblem = Self.setupProblem(for: error)
            return
        }
        await sync() // sends anything written before the connection worked
        startPolling()
    }

    private static func setupProblem(for error: Error) -> String {
        switch error as? APIFailure {
        case .unauthorized: Copy.tokenWrong
        case .notThisApp, .rejected: Copy.notThisApp
        case .serverTrouble: Copy.serverTroubleSetup
        case .offline, nil: Copy.cannotReach
        }
    }

    // MARK: Talking to the server

    /// Sends what is waiting, then reads the list. Only one runs at a time;
    /// a call made meanwhile makes the running one go round again and waits for it.
    public func sync() async {
        if let running {
            runAgain = true
            await running.value
            return
        }
        let task = Task { await self.syncLoop() }
        running = task
        await task.value
    }

    private func syncLoop() async {
        defer { running = nil }
        repeat {
            runAgain = false
            guard let connection else { return }
            let api = environment.api(connection)
            do {
                try await sendWaiting(through: api, on: connection)
                let list = try await api.openMemos()
                if self.connection == connection { received(list, from: connection) } else { runAgain = true }
            } catch {
                if self.connection == connection { failed(error as? APIFailure ?? .offline) } else { runAgain = true }
            }
        } while runAgain
    }

    private func sendWaiting(through api: any MemoAPI, on connection: Connection) async throws {
        while let next = outbox.memos.first, self.connection == connection {
            do {
                let memo = try await api.create(text: next.text, idempotencyKey: next.idempotencyKey)
                // Swap the waiting copy for the real memo in one step, so the list never shows both or neither.
                if self.connection == connection, let list = memos, !list.contains(where: { $0.id == memo.id }) { memos = list + [memo] }
            } catch APIFailure.rejected {
                // Never throw the words away: put them back where they can be fixed.
                draft = [next.text, draft].filter { !$0.isEmpty }.joined(separator: " ")
                composerProblem = Copy.givenBack
            }
            outbox.remove(key: next.idempotencyKey)
            unsent = outbox.memos
        }
    }

    private func received(_ list: [Memo], from connection: Connection) {
        memos = list
        trouble = nil
        cacheFile.write(Cache(origin: connection.address.origin, memos: list))
    }

    private func failed(_ failure: APIFailure) {
        if failure == .unauthorized {
            connection = nil
            setupProblem = Copy.tokenStale
            return
        }
        trouble = failure
        if !unsent.isEmpty { startRetrying() }
    }

    /// The server's AI titles and ranks a new memo a few seconds after it is saved. Look again until it has.
    private func startPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self, sleep = environment.sleep] in
            for _ in 0..<Self.maxPolls {
                try? await sleep(Self.pollInterval)
                guard !Task.isCancelled, let self, self.isPanelOpen,
                      self.memos?.contains(where: \.isOrganizing) == true
                else { return }
                await self.sync()
            }
        }
    }

    /// Keeps trying in the background, even with the panel closed, until nothing is waiting.
    private func startRetrying() {
        guard retryTask == nil else { return }
        retryTask = Task { [weak self, sleep = environment.sleep] in
            while true {
                try? await sleep(Self.retryInterval)
                guard !Task.isCancelled, let self else { return }
                if !self.unsent.isEmpty, self.connection != nil { await self.sync() }
                if self.unsent.isEmpty || self.connection == nil {
                    self.retryTask = nil
                    return
                }
            }
        }
    }

    private func show(flash text: String) {
        flash = text
        flashTask?.cancel()
        flashTask = Task { [weak self, sleep = environment.sleep] in
            try? await sleep(Self.flashTime)
            guard !Task.isCancelled else { return }
            self?.flash = nil
        }
    }
}
