import AppKit
import AtodeyaroCore
import SwiftUI

@main
struct AtodeyaroMenuBarApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        MenuBarExtra(Copy.appName, systemImage: "checkmark.circle") {
            PanelView(model: delegate.model)
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static let identifier = "io.github.haradasn.atodeyaro-menubar"

    let model = AppModel(environment: .init(
        folder: URL.applicationSupportDirectory.appending(path: AppDelegate.identifier, directoryHint: .isDirectory),
        tokens: KeychainTokenStore(service: AppDelegate.identifier)
    ))

    private var keyMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated { EditingKeys.handle(event) } ? nil : event
        }
        Task { await model.launched() }
    }
}

/// An app that lives only in the menu bar may have no Edit menu, and without one ⌘V does nothing in a text field.
/// Pasting the token is the first thing anyone does here, so the usual editing keys are wired up directly.
@MainActor
enum EditingKeys {
    static func handle(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        let action: Selector
        switch (flags, event.charactersIgnoringModifiers?.lowercased()) {
        case (.command, "v"): action = #selector(NSText.paste(_:))
        case (.command, "c"): action = #selector(NSText.copy(_:))
        case (.command, "x"): action = #selector(NSText.cut(_:))
        case (.command, "a"): action = #selector(NSText.selectAll(_:))
        case (.command, "z"): action = Selector(("undo:"))
        case ([.command, .shift], "z"): action = Selector(("redo:"))
        default: return false
        }
        return NSApp.sendAction(action, to: nil, from: nil)
    }
}
