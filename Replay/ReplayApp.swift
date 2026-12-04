import SwiftUI
#if os(macOS)
import AppKit
#endif

@main
struct ReplayApp: App {
    @State private var model = ReplayModel()

    var body: some Scene {
        #if os(macOS)
        Window("Replay", id: "replay") {
            ReplayView(model: model)
                .frame(minWidth: 420, minHeight: 500)
        }
        .defaultSize(width: 980, height: 640)

        MenuBarExtra {
            ReplayMenu(model: model)
        } label: {
            Image(systemName: model.phase == .recording ? "record.circle.fill" : "backward.end")
                .accessibilityLabel("Replay，\(model.phase.label)")
        }
        #else
        WindowGroup {
            ReplayView(model: model)
        }
        #endif
    }
}

#if os(macOS)
private struct ReplayMenu: View {
    let model: ReplayModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("打开 Replay") { showWindow() }
        Divider()
        Text(model.phase.label)

        if model.phase == .recording {
            Button("立即回看") {
                Task {
                    if let clip = await model.saveLatest(openPlayer: false) {
                        showClip(clip)
                    }
                }
            }
            .disabled(!model.canSave)

            Button(model.isSaving ? "正在保存…" : "保存最近 15 秒") {
                Task { await model.saveLatest(openPlayer: false) }
            }
            .disabled(!model.canSave)

            Button("停止缓冲") {
                Task { await model.stopCapture() }
            }
            .disabled(model.isSaving)
        } else {
            Button("开始缓冲") { model.requestCapture() }
                .disabled(model.phase.busy || model.isSaving)
        }

        if let last = model.lastSaved {
            Button("回看刚保存的片段") {
                showClip(last)
            }
        }

        if let error = model.errorMessage {
            Text(error)
        }

        Divider()
        Button("退出 Replay", role: .destructive) { NSApplication.shared.terminate(nil) }
            .disabled(model.isSaving)
    }

    private func showWindow() {
        openWindow(id: "replay")
        NSApplication.shared.activate()
    }

    private func showClip(_ clip: ReplayClip) {
        showWindow()
        model.presentedClip = clip
    }
}
#endif
