import AppKit
import AtodeyaroCore
import ServiceManagement
import SwiftUI

@MainActor
struct MoreMenu: View {
    let model: AppModel
    @Environment(\.openURL) private var openURL
    @State private var opensAtLogin = false

    var body: some View {
        Menu {
            if let url = model.webURL {
                Button(Copy.openWeb) { openURL(url) }
            }
            Divider()
            Toggle(Copy.launchAtLogin, isOn: launchAtLogin)
            Button(Copy.changeConnection) { model.openSetup() }
            Divider()
            Button(Copy.quit) { NSApp.terminate(nil) }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(Copy.menu)
        .onAppear(perform: readLoginItem)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in readLoginItem() }
    }

    private var launchAtLogin: Binding<Bool> {
        Binding {
            opensAtLogin
        } set: { isOn in
            if isOn {
                try? SMAppService.mainApp.register()
                // macOS may want the user's own OK for this; show them where.
                if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            } else {
                try? SMAppService.mainApp.unregister()
            }
            readLoginItem()
        }
    }

    /// The user can also change this in System Settings, so it is read again each time the panel opens.
    private func readLoginItem() {
        opensAtLogin = SMAppService.mainApp.status == .enabled
    }
}
