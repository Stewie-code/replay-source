import SwiftUI

enum ReplayColors {
    static let background = Color(red: 0.05, green: 0.075, blue: 0.069)
    static let surface = Color(red: 0.10, green: 0.13, blue: 0.117)
    static let raised = Color(red: 0.135, green: 0.177, blue: 0.15)
    static let line = Color(red: 0.22, green: 0.27, blue: 0.235)
    static let text = Color(red: 0.95, green: 0.975, blue: 0.94)
    static let secondary = Color(red: 0.68, green: 0.74, blue: 0.69)
    static let accent = Color(red: 0.81, green: 0.97, blue: 0.43)
}

struct ReplayView: View {
    @Bindable var model: ReplayModel
    @State private var selection: Set<ReplayClip.ID>?
    @State private var pendingDeletion: [ReplayClip] = []

    var body: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width >= 820
            ScrollView {
                VStack(alignment: .leading, spacing: wide ? 32 : 24) {
                    header
                    if wide {
                        HStack(alignment: .top, spacing: 26) {
                            CapturePanel(model: model, compact: false)
                                .frame(maxWidth: 590)
                            library
                                .frame(minWidth: 256, maxWidth: .infinity, alignment: .topLeading)
                        }
                    } else {
                        CapturePanel(model: model, compact: true)
                        library
                    }
                }
                .frame(maxWidth: 1120)
                .padding(.horizontal, wide ? 40 : 20)
                .padding(.vertical, wide ? 38 : 20)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let selection, !model.clips.isEmpty {
                selectionBar(selection)
            }
        }
        .background {
            ReplayColors.background
                .overlay(alignment: .topLeading) {
                    RadialGradient(colors: [ReplayColors.raised.opacity(0.85), .clear],
                                   center: .topLeading, startRadius: 5, endRadius: 650)
                }
                .ignoresSafeArea()
        }
        .foregroundStyle(ReplayColors.text)
        .tint(ReplayColors.accent)
        .preferredColorScheme(.dark)
        .sheet(item: $model.presentedClip) { clip in
            ClipPlayerView(clip: clip)
        }
        .onChange(of: model.clips.map(\.id)) { _, clipIDs in
            guard let selection else { return }
            self.selection = clipIDs.isEmpty ? nil : selection.intersection(clipIDs)
        }
        .confirmationDialog(
            pendingDeletion.count == 1 ? "删除这个回放片段？" : "删除所选的 \(pendingDeletion.count) 个回放片段？",
            isPresented: Binding(
                get: { !pendingDeletion.isEmpty },
                set: { if !$0 { pendingDeletion = [] } }
            ),
            titleVisibility: .visible,
            presenting: pendingDeletion
        ) { clips in
            Button(clips.count == 1 ? "删除片段" : "删除 \(clips.count) 个片段", role: .destructive) {
                let deleted = model.delete(clips)
                if let selection {
                    let remaining = selection.subtracting(deleted)
                    self.selection = remaining.isEmpty ? nil : remaining
                }
            }
            .accessibilityIdentifier("clips.confirmDelete")
            Button("取消", role: .cancel) { }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "backward.end.fill")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(ReplayColors.background)
                .frame(width: 42, height: 42)
                .background(ReplayColors.accent, in: RoundedRectangle(cornerRadius: 13))
                .accessibilityHidden(true)
            Text("Replay")
                .font(.system(size: 29, weight: .bold, design: .rounded))
                .tracking(-1.4)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private var library: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("已保存")
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if !model.clips.isEmpty {
                    Text("\(model.clips.count) 个片段")
                        .font(.footnote)
                        .foregroundStyle(ReplayColors.secondary)
                    Button(selection == nil ? "选择" : "完成") {
                        selection = selection == nil ? [] : nil
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("clips.selectionMode")
                }
            }
            if let error = model.clipDeletionError {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(.footnote)
                    .foregroundStyle(Color(red: 1, green: 0.76, blue: 0.60))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if model.clips.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Image(systemName: "film.stack")
                        .font(.system(size: 22))
                        .foregroundStyle(ReplayColors.accent)
                        .accessibilityHidden(true)
                    Text("暂无回放片段")
                        .font(.subheadline.weight(.semibold))
                    Text("保存后的 MP4 会出现在这里。")
                        .font(.footnote)
                        .foregroundStyle(ReplayColors.secondary)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(ReplayColors.surface, in: RoundedRectangle(cornerRadius: 17))
                .overlay {
                    RoundedRectangle(cornerRadius: 17).strokeBorder(ReplayColors.line, lineWidth: 1)
                }
            } else {
                LazyVStack(spacing: 8) {
                    ForEach(model.clips) { clip in
                        ClipRow(clip: clip, isSelected: selection?.contains(clip.id)) {
                            activate(clip)
                        } delete: {
                            pendingDeletion = [clip]
                        }
                    }
                }
            }
        }
        .accessibilityIdentifier("clip.library")
    }

    private func selectionBar(_ selection: Set<ReplayClip.ID>) -> some View {
        let selectedClips = model.clips.filter { selection.contains($0.id) }
        let allSelected = selectedClips.count == model.clips.count

        return HStack {
            Button(allSelected ? "取消全选" : "全选") {
                self.selection = allSelected ? [] : Set(model.clips.map(\.id))
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("clips.selectAll")

            Spacer()

            Button("删除所选（\(selectedClips.count)）", role: .destructive) {
                pendingDeletion = selectedClips
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .disabled(selectedClips.isEmpty)
            .accessibilityIdentifier("clips.deleteSelected")
        }
        .controlSize(.large)
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .frame(maxWidth: 1120)
        .frame(maxWidth: .infinity)
        .background(ReplayColors.surface)
        .overlay(alignment: .top) {
            Divider()
        }
    }

    private func activate(_ clip: ReplayClip) {
        guard var selection else {
            model.presentedClip = clip
            return
        }

        if selection.remove(clip.id) == nil {
            selection.insert(clip.id)
        }
        self.selection = selection
    }
}

private struct ClipRow: View {
    let clip: ReplayClip
    let isSelected: Bool?
    let activate: () -> Void
    let delete: () -> Void

    private var icon: String {
        switch isSelected {
        case true?: "checkmark.circle.fill"
        case false?: "circle"
        case nil: "play.fill"
        }
    }

    var body: some View {
        HStack(spacing: 2) {
            Button(action: activate) {
                HStack(spacing: 11) {
                    Image(systemName: icon)
                        .font(.system(size: isSelected == nil ? 13 : 18, weight: .semibold))
                        .foregroundStyle(isSelected == false ? ReplayColors.secondary : ReplayColors.accent)
                        .frame(width: 38, height: 40)
                        .background(ReplayColors.raised, in: RoundedRectangle(cornerRadius: 9))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(clip.createdAt.formatted(.dateTime.month().day().hour().minute().second()))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(ReplayColors.text)
                        Text("\(clipDuration(clip.duration)) · MP4")
                            .font(.caption)
                            .foregroundStyle(ReplayColors.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 8)
                .padding(.leading, 9)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(isSelected == nil ? "播放片段" : "切换选中状态")
            .accessibilityAddTraits(isSelected == true ? .isSelected : [])
            .accessibilityIdentifier("clips.row.\(clip.id.uuidString)")

            if isSelected == nil {
                Menu {
                    ShareLink(item: clip.url) { Label("分享 MP4", systemImage: "square.and.arrow.up") }
                    Button("删除片段", systemImage: "trash", role: .destructive, action: delete)
                } label: {
                    Image(systemName: "ellipsis")
                        .frame(width: 42, height: 44)
                        .contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel("片段操作")
                .padding(.trailing, 5)
            }
        }
        .background(ReplayColors.surface, in: RoundedRectangle(cornerRadius: 13))
    }
}

private struct CapturePanel: View {
    let model: ReplayModel
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            status

            VStack(alignment: .leading, spacing: 7) {
                Text("回看刚刚的画面")
                    .font(.system(size: compact ? 28 : 36, weight: .semibold))
                    .tracking(-1)
                    .accessibilityAddTraits(.isHeader)
                Text(instructions)
                    .font(.subheadline)
                    .foregroundStyle(ReplayColors.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(3)
            }

            BufferDisplay(since: model.bufferingSince, compact: compact)

            VStack(spacing: 9) {
                if model.phase == .recording {
                    Button {
                        Task { await model.saveLatest(openPlayer: true) }
                    } label: {
                        Label(model.isSaving ? "正在保存…" : "保存并回看", systemImage: "backward.end.fill")
                    }
                    .buttonStyle(ReplayActionStyle(primary: true))
                    .disabled(!model.canSave)
                    .accessibilityIdentifier("clip.save")

                    Button {
                        Task { await model.stopCapture() }
                    } label: {
                        Label("停止缓冲", systemImage: "stop.fill")
                    }
                    .buttonStyle(ReplayActionStyle(primary: false))
                    .disabled(model.isSaving)
                    .accessibilityIdentifier("capture.stop")
                } else {
                    Button {
                        model.requestCapture()
                    } label: {
                        if model.phase.busy {
                            HStack(spacing: 8) {
                                ProgressView().controlSize(.small).tint(ReplayColors.background)
                                Text(model.phase.label)
                            }
                        } else {
                            Label("开始缓冲", systemImage: "record.circle")
                        }
                    }
                    .buttonStyle(ReplayActionStyle(primary: true))
                    .disabled(model.phase.busy || model.isSaving)
                    .accessibilityIdentifier("capture.start")
                }
            }

            if let error = model.errorMessage {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(.footnote)
                    .foregroundStyle(Color(red: 1, green: 0.76, blue: 0.60))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("capture.error")
            } else if let clip = model.lastSaved {
                Label("已保存 \(clipDuration(clip.duration))", systemImage: "checkmark.circle")
                    .font(.footnote)
                    .foregroundStyle(ReplayColors.accent)
            }
        }
        .padding(compact ? 19 : 26)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ReplayColors.surface, in: RoundedRectangle(cornerRadius: 24))
        .overlay {
            RoundedRectangle(cornerRadius: 24).strokeBorder(ReplayColors.line, lineWidth: 1)
        }
    }

    private var status: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(model.phase == .recording ? ReplayColors.accent : ReplayColors.secondary)
                .frame(width: 7, height: 7)
            Text(model.phase.label)
                .font(.system(.footnote, weight: .medium))
        }
        .foregroundStyle(model.phase == .recording ? ReplayColors.accent : ReplayColors.secondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(ReplayColors.raised, in: Capsule())
        .accessibilityIdentifier("capture.status")
    }

    private var instructions: String {
        if model.phase == .recording {
            return "切换到其他 App。需要找回之前的画面时，回来点「保存并回看」。"
        }
        #if os(macOS)
        return "在系统面板选择整块屏幕以跨 App 回看，也可以只捕捉一个窗口。"
        #else
        return "在系统面板开始捕捉后，即可切换到 Safari 或其他 App。"
        #endif
    }
}

private struct BufferDisplay: View {
    let since: Date?
    let compact: Bool

    var body: some View {
        TimelineView(.periodic(from: since ?? .now, by: 0.5)) { timeline in
            let fraction = since.map { min(1, max(0, timeline.date.timeIntervalSince($0) / ReplayModel.requestedSeconds)) } ?? 0
            VStack(alignment: .leading, spacing: 11) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("回放窗口")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(ReplayColors.secondary)
                    Text("00:15")
                        .font(.system(size: compact ? 50 : 61, weight: .medium, design: .monospaced))
                        .tracking(-3)
                        .foregroundStyle(ReplayColors.accent)
                        .accessibilityLabel("15 秒")
                }
                HStack(spacing: 4) {
                    ForEach(0..<30) { index in
                        Capsule()
                            .fill(Double(index + 1) / 30 <= fraction ? ReplayColors.accent : ReplayColors.line)
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 11)
                .accessibilityHidden(true)

                HStack {
                    Text("15 秒前")
                    Spacer()
                    Text("现在")
                }
                .font(.caption)
                .foregroundStyle(ReplayColors.secondary)
                .accessibilityHidden(true)
            }
            .padding(compact ? 14 : 18)
            .background(ReplayColors.background, in: RoundedRectangle(cornerRadius: 14))
        }
    }
}

private struct ReplayActionStyle: ButtonStyle {
    let primary: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(primary ? ReplayColors.background : ReplayColors.text)
            .frame(maxWidth: .infinity, minHeight: 46)
            .padding(.horizontal, 8)
            .background(primary ? ReplayColors.accent : ReplayColors.raised, in: RoundedRectangle(cornerRadius: 12))
            .opacity(isEnabled ? (configuration.isPressed ? 0.76 : 1) : 0.52)
            .contentShape(RoundedRectangle(cornerRadius: 12))
    }
}

func clipDuration(_ duration: TimeInterval) -> String {
    "\(duration.formatted(.number.precision(.fractionLength(0...1)))) 秒"
}

#if DEBUG
#Preview {
    ReplayView(model: ReplayModel(library: ClipLibrary(root: .temporaryDirectory.appending(path: "Replay-preview"))))
}
#endif
