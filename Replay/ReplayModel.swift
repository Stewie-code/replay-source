import Foundation
import Observation
import OSLog
#if !targetEnvironment(simulator)
@preconcurrency import ScreenCaptureKit
#endif

@MainActor
@Observable
final class ReplayModel: NSObject {
    static let requestedSeconds: TimeInterval = 15

    private(set) var phase = CapturePhase.idle
    private(set) var bufferingSince: Date?
    private(set) var clips: [ReplayClip] = []
    private(set) var isSaving = false
    private(set) var lastSaved: ReplayClip?
    private(set) var clipDeletionError: String?
    var presentedClip: ReplayClip?
    var errorMessage: String?

    @ObservationIgnored private let library: ClipLibrary
    @ObservationIgnored private let logger = Logger(subsystem: "tech.ignota.replay", category: "Capture")
    #if !targetEnvironment(simulator)
    @ObservationIgnored private let screenQueue = DispatchQueue(label: "tech.ignota.replay.screen")
    @ObservationIgnored private var stream: SCStream?
    @ObservationIgnored private var buffer: SCClipBufferingOutput?
    @ObservationIgnored private var startupTimeout: Task<Void, Never>?
    #endif

    init(library: ClipLibrary = ClipLibrary()) {
        self.library = library
        super.init()
        reloadLibrary()
    }

    var canSave: Bool { phase == .recording && !isSaving }

    func requestCapture() {
        guard phase == .idle, !isSaving else { return }
        #if targetEnvironment(simulator)
        errorMessage = "屏幕捕捉需要 iPhone 或 iPad 真机。"
        #else
        let picker = SCContentSharingPicker.shared
        guard picker.isAvailable else {
            report(ReplayError.pickerUnavailable)
            return
        }

        phase = .choosing
        errorMessage = nil
        lastSaved = nil

        var options = SCContentSharingPickerConfiguration()
        #if os(macOS)
        options.allowedPickerModes = [.singleDisplay, .singleWindow]
        options.allowsChangingSelectedContent = false
        if let bundleID = Bundle.main.bundleIdentifier {
            options.excludedBundleIDs = [bundleID]
        }
        picker.maximumStreamCount = 1
        #else
        options.showsMicrophoneControl = false
        #endif
        picker.defaultConfiguration = options
        picker.add(self)
        picker.isActive = true
        picker.present()
        #endif
    }

    func stopCapture() async {
        #if !targetEnvironment(simulator)
        guard phase != .stopping else { return }
        guard let stream else {
            resetCapture()
            return
        }
        phase = .stopping
        startupTimeout?.cancel()

        do {
            try await stream.stopCapture()
        } catch {
            guard self.stream === stream else { return }
            logger.error("Screen capture stop returned: \(error.localizedDescription, privacy: .public)")
            // A system stop may have ended the stream before this request arrived.
            if let error = error as? SCStreamError,
               [.userStopped, .systemStoppedStream, .attemptToStopStreamState].contains(error.code) {
                resetCapture()
            } else {
                report(error, action: "停止捕捉失败")
                if bufferingSince != nil {
                    phase = .recording
                } else {
                    resetCapture()
                }
            }
            return
        }

        if self.stream === stream { resetCapture() }
        #endif
    }

    @discardableResult
    func saveLatest(openPlayer: Bool) async -> ReplayClip? {
        #if !targetEnvironment(simulator)
        guard canSave, let buffer else { return nil }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }

        do {
            let clip = try await library.save(at: .now) { destination in
                try await buffer.exportClip(to: destination, duration: Self.requestedSeconds)
            }
            clips.insert(clip, at: 0)
            lastSaved = clip
            if openPlayer { presentedClip = clip }
            return clip
        } catch {
            report(error, action: "保存失败")
        }
        #endif
        return nil
    }

    func delete(_ requested: [ReplayClip]) -> Set<ReplayClip.ID> {
        clipDeletionError = nil
        let requestedIDs = Set(requested.map(\.id))
        var deleted: Set<ReplayClip.ID> = []
        var failures: [Error] = []

        for clip in clips where requestedIDs.contains(clip.id) {
            do {
                try library.delete(clip)
                deleted.insert(clip.id)
            } catch {
                failures.append(error)
            }
        }

        clips.removeAll { deleted.contains($0.id) }
        if let lastSaved, deleted.contains(lastSaved.id) { self.lastSaved = nil }
        if let presentedClip, deleted.contains(presentedClip.id) { self.presentedClip = nil }

        if let error = failures.first {
            let action = deleted.isEmpty ? "删除失败" : "已删除 \(deleted.count) 个片段，\(failures.count) 个删除失败"
            logger.error("Clip deletion failed: \(error.localizedDescription, privacy: .private)")
            clipDeletionError = "\(action)。\(error.localizedDescription)"
        }
        return deleted
    }

    private func reloadLibrary() {
        do {
            try library.prepare()
            clips = try library.list()
        } catch {
            report(error, action: "读取片段失败")
        }
    }

    #if !targetEnvironment(simulator)
    private func startCapture(with filter: SCContentFilter) async {
        guard phase == .choosing else { return }
        phase = .starting

        let config = SCStreamConfiguration()
        config.capturesAudio = false
        #if os(macOS)
        config.captureMicrophone = false
        let size = filter.contentRect.size
        if size.width > 0, size.height > 0 {
            let scale = min(CGFloat(filter.pointPixelScale), 2400 / max(size.width, size.height))
            config.width = max(2, Int(size.width * scale) / 2 * 2)
            config.height = max(2, Int(size.height * scale) / 2 * 2)
        }
        config.preservesAspectRatio = true
        config.showsCursor = true
        #endif

        let capture = SCStream(filter: filter, configuration: config, delegate: self)
        stream = capture

        do {
            try capture.addStreamOutput(self, type: .screen, sampleHandlerQueue: screenQueue)
            try await capture.startCapture()
            guard stream === capture, phase == .starting else { return }

            let output = SCClipBufferingOutput(delegate: self)
            buffer = output
            try capture.addClipBufferingOutput(output)
            startupTimeout = Task { [weak self] in
                try? await Task.sleep(for: .seconds(8))
                guard !Task.isCancelled, let self, self.phase == .starting else { return }
                self.errorMessage = "屏幕捕捉已连接，但缓冲未能启动。请重试。"
                await self.stopCapture()
            }
        } catch {
            guard stream === capture else { return }
            report(error, action: "开始捕捉失败")
            await stopCapture()
        }
    }

    private func resetCapture() {
        startupTimeout?.cancel()
        startupTimeout = nil
        stream = nil
        buffer = nil
        bufferingSince = nil

        let picker = SCContentSharingPicker.shared
        picker.remove(self)
        picker.isActive = false
        phase = .idle
    }
    #endif

    private func report(_ error: Error, action: String? = nil) {
        let detail = error.localizedDescription
        logger.error("\(action ?? "Replay", privacy: .public): \(detail, privacy: .public)")
        errorMessage = action.map { "\($0)。\(detail)" } ?? detail
    }
}

#if !targetEnvironment(simulator)
extension ReplayModel: SCContentSharingPickerObserver {
    nonisolated func contentSharingPicker(
        _ picker: SCContentSharingPicker,
        didUpdateWith filter: SCContentFilter,
        for stream: SCStream?
    ) {
        // The stream's source is fixed until capture is stopped.
        guard stream == nil else { return }
        Task { @MainActor [weak self] in
            await self?.startCapture(with: filter)
        }
    }

    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        guard stream == nil else { return }
        Task { @MainActor [weak self] in
            guard let self, self.phase == .choosing else { return }
            self.resetCapture()
        }
    }

    nonisolated func contentSharingPickerStartDidFailWithError(_ error: Error) {
        Task { @MainActor [weak self] in
            guard let self, self.phase == .choosing else { return }
            self.report(error, action: "无法打开系统捕捉面板")
            self.resetCapture()
        }
    }
}

extension ReplayModel: SCStreamOutput, SCStreamDelegate {
    // The native clip output receives and encodes the screen frames.
    nonisolated func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {}

    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor [weak self] in
            guard let self, self.stream === stream else { return }
            if self.phase != .stopping, (error as? SCStreamError)?.code != .userStopped {
                self.report(error, action: "屏幕捕捉已中断")
            }
            self.resetCapture()
        }
    }
}

extension ReplayModel: SCClipBufferingOutputDelegate {
    nonisolated func clipBufferingOutputDidStartBuffering(_ clipBufferingOutput: SCClipBufferingOutput) {
        Task { @MainActor [weak self] in
            guard let self, self.buffer === clipBufferingOutput, self.phase == .starting else { return }
            self.startupTimeout?.cancel()
            self.bufferingSince = .now
            self.phase = .recording
        }
    }

    nonisolated func clipBufferingOutputDidStopBuffering(_ clipBufferingOutput: SCClipBufferingOutput) {
        Task { @MainActor [weak self] in
            guard let self, self.buffer === clipBufferingOutput, self.phase != .stopping else { return }
            self.bufferingSince = nil
            await self.stopCapture()
        }
    }

    nonisolated func clipBufferingOutput(_ clipBufferingOutput: SCClipBufferingOutput, didFailWithError error: Error) {
        Task { @MainActor [weak self] in
            guard let self, self.buffer === clipBufferingOutput, self.phase != .stopping else { return }
            self.report(error, action: "回放缓冲已中断")
            self.bufferingSince = nil
            await self.stopCapture()
        }
    }
}
#endif
