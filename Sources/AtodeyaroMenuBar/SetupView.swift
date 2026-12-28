import AppKit
import AtodeyaroCore
import SwiftUI

/// Shown once at first, and again only when the token stops working or the user asks to change it.
@MainActor
struct SetupView: View {
    @Bindable var model: AppModel
    @FocusState private var focus: Field?

    private enum Field { case address, token }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Copy.setupTitle).font(.headline)

            field(Copy.addressLabel) {
                TextField(Copy.addressPlaceholder, text: $model.addressDraft)
                    .focused($focus, equals: .address)
                    .onSubmit { focus = .token }
            }
            field(Copy.tokenLabel) {
                SecureField(Copy.tokenPlaceholder, text: $model.tokenDraft)
                    .focused($focus, equals: .token)
                    .onSubmit(connect)
            }

            Text(model.setupProblem ?? Copy.tokenNote)
                .font(.subheadline)
                .foregroundStyle(model.setupProblem == nil ? Color.secondary : Color.red)
                .fixedSize(horizontal: false, vertical: true)

            HStack {
                if model.canCancelSetup {
                    Button(Copy.cancel) { model.cancelSetup() }
                } else {
                    Button(Copy.quit) { NSApp.terminate(nil) }
                }
                Spacer()
                if model.isConnecting { ProgressView().controlSize(.small) }
                Button(Copy.connect, action: connect)
                    .buttonStyle(.borderedProminent)
                    .disabled(model.isConnecting)
            }
        }
        .textFieldStyle(.roundedBorder)
        .padding(14)
        .onAppear { focus = model.addressDraft.isEmpty ? .address : .token }
    }

    private func field(_ label: String, @ViewBuilder input: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.subheadline).foregroundStyle(.secondary)
            input()
        }
    }

    private func connect() {
        Task { await model.connect() }
    }
}
