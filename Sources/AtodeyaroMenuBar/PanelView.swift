import AppKit
import AtodeyaroCore
import SwiftUI

@MainActor
struct PanelView: View {
    let model: AppModel

    var body: some View {
        Group {
            if model.needsSetup {
                SetupView(model: model)
            } else {
                TodayView(model: model)
            }
        }
        .frame(width: 320)
        .tint(.action)
        .onAppear(perform: opened)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in opened() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in model.panelClosed() }
    }

    private func opened() {
        Task { await model.panelOpened() }
    }
}

@MainActor
struct TodayView: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 8)

            content

            if let status = model.statusLine {
                Label(status, systemImage: "wifi.exclamationmark")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.top, 6)
            }

            Divider().padding(.top, 10)

            ComposerView(model: model)
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(Copy.todayTop).font(.headline)
            Text(Today.label(.now)).font(.subheadline).foregroundStyle(.secondary)
            Spacer()
            if let remaining = model.remaining, remaining > 0 {
                Text(Copy.remaining(remaining))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            MoreMenu(model: model)
        }
    }

    @ViewBuilder
    private var content: some View {
        if model.isEmpty {
            VStack(spacing: 2) {
                Text(Copy.empty)
                Text(Copy.emptyHint).font(.subheadline).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)
        } else if model.isFirstLoad {
            Text(Copy.loading)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(model.todaysThree.enumerated()), id: \.element.id) { index, memo in
                    MemoRow(rank: index + 1, memo: memo, url: model.webURL(for: memo))
                }
            }
            .padding(.horizontal, 6)
        }
    }
}

/// One memo. Clicking it opens the memo in the web app, where it can be finished or edited.
@MainActor
struct MemoRow: View {
    let rank: Int
    let memo: Memo
    let url: URL?

    @Environment(\.openURL) private var openURL
    @State private var isHovered = false

    var body: some View {
        Button {
            if let url { openURL(url) }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: "\(rank).circle")
                    .font(.title3)
                    .foregroundStyle(Color.action)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(memo.displayTitle)
                        .fontWeight(.semibold)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if let detail {
                        Text(detail)
                            .font(.subheadline)
                            .foregroundStyle(memo.deadline == nil ? Color.secondary : Color.deadline)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.primary.opacity(isHovered && url != nil ? 0.08 : 0))
            )
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .help(url == nil ? "" : Copy.openMemo)
    }

    private var detail: String? {
        memo.isOrganizing ? Copy.organizing : memo.priorityReason
    }
}

@MainActor
struct ComposerView: View {
    @Bindable var model: AppModel
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                TextField(Copy.composerPlaceholder, text: $model.draft)
                    .textFieldStyle(.plain)
                    .focused($isFocused)
                    .onSubmit(submit)
                if let flash = model.flash, model.draft.isEmpty {
                    Label(flash, systemImage: "checkmark")
                        .font(.callout)
                        .foregroundStyle(Color.action)
                        .transition(.opacity)
                }
                Button(action: submit) {
                    Image(systemName: "arrow.up.circle.fill").font(.title2)
                }
                .buttonStyle(.plain)
                .foregroundStyle(model.canSubmit ? Color.action : Color.secondary.opacity(0.4))
                .disabled(!model.canSubmit)
                .accessibilityLabel(Copy.send)
            }
            if let problem {
                Text(problem)
                    .font(.subheadline)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .animation(.easeOut(duration: 0.15), value: model.flash)
        .onAppear { isFocused = true }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in isFocused = true }
    }

    private var problem: String? {
        model.draftExcess > 0 ? Copy.charsOver(model.draftExcess) : model.composerProblem
    }

    private func submit() {
        Task { await model.submit() }
        isFocused = true
    }
}
