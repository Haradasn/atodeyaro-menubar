import AppKit
import AtodeyaroCore
import SwiftUI
import XCTest
@testable import AtodeyaroMenuBar

/// Draws the panel in each state, off screen, and leaves the pictures in build/pictures to look at.
/// The memos are made up.
@MainActor
final class PanelPictureTests: XCTestCase {
    private struct FixedAPI: MemoAPI {
        let memos: [Memo]
        let failure: APIFailure?

        func openMemos() async throws -> [Memo] {
            if let failure { throw failure }
            return memos
        }

        func create(text: String, idempotencyKey: String) async throws -> Memo {
            if let failure { throw failure }
            return Memo(id: UUID().uuidString, rawText: text)
        }
    }

    private struct OneToken: TokenStore {
        func token(for origin: String) -> String? { nil }
        func save(_ token: String, for origin: String) -> Bool { true }
        func remove(for origin: String) {}
    }

    private let memos = [
        Memo(id: "1", rawText: "", title: "保育園の書類を提出する", deadline: "2026-12-29T14:59:00.000Z", priorityReason: "あと1日・20分くらい", organizeStatus: "done"),
        Memo(id: "2", rawText: "", title: "来週の発表で使う資料の構成を決めて、先に見てもらう人へ送っておく", deadline: "2027-01-01T14:59:00.000Z", priorityReason: "あと4日・2時間くらい", organizeStatus: "done"),
        Memo(id: "3", rawText: "はいしゃ よやく"),
        Memo(id: "4", rawText: "", title: "自転車の空気を入れる", organizeStatus: "done"),
    ]

    private var failure: APIFailure?
    private var list: [Memo] = []

    private func connectedModel(_ list: [Memo]) async -> AppModel {
        self.list = list
        let model = makeModel()
        model.addressDraft = "https://memo.example.com"
        model.tokenDraft = "test"
        await model.connect()
        XCTAssertFalse(model.needsSetup)
        return model
    }

    private func makeModel() -> AppModel {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("atodeyaro-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        return AppModel(environment: .init(folder: folder, tokens: OneToken(), api: { [unowned self] _ in
            FixedAPI(memos: self.list, failure: self.failure)
        }))
    }

    func testSetup() async throws {
        let model = makeModel()
        try draw(PanelView(model: model), as: "setup")
        await model.connect()
        try draw(PanelView(model: model), as: "setup-problem")
    }

    func testToday() async throws {
        let model = await connectedModel(memos)
        try draw(PanelView(model: model), as: "today")
        model.draft = "牛乳を買う"
        try draw(PanelView(model: model), as: "typing")
    }

    func testEmptyAndOffline() async throws {
        let model = await connectedModel([])
        try draw(PanelView(model: model), as: "empty")
        failure = .offline
        model.draft = "牛乳を買う"
        await model.submit()
        try draw(PanelView(model: model), as: "offline")
    }

    private func draw(_ view: some View, as name: String) throws {
        let folder = URL(fileURLWithPath: #filePath).appending(path: "../../../build/pictures").standardizedFileURL
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (suffix, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
            let window = NSWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: appearance)
            window.contentView = host
            window.setContentSize(host.fittingSize)
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))

            XCTAssertEqual(host.bounds.width, 320, "\(name) does not fit the panel")
            // Twice as many pixels as points, like a Retina screen.
            let picture = try XCTUnwrap(NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: Int(host.bounds.width) * 2,
                pixelsHigh: Int(host.bounds.height) * 2,
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
            ))
            picture.size = host.bounds.size
            host.cacheDisplay(in: host.bounds, to: picture)
            let png = try XCTUnwrap(picture.representation(using: .png, properties: [:]))
            try png.write(to: folder.appending(path: "\(name)-\(suffix).png"))
            window.close()
        }
    }
}
