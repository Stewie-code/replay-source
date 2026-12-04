import Foundation

enum CapturePhase: Equatable {
    case idle
    case choosing
    case starting
    case recording
    case stopping

    var busy: Bool {
        self == .choosing || self == .starting || self == .stopping
    }

    var label: String {
        switch self {
        case .idle: "待机"
        case .choosing: "等待系统确认"
        case .starting: "正在启动"
        case .recording: "正在缓冲"
        case .stopping: "正在停止"
        }
    }
}

struct ReplayClip: Identifiable, Sendable {
    let id: UUID
    let createdAt: Date
    let duration: TimeInterval
    let url: URL
}

enum ReplayError: LocalizedError {
    case emptyClip
    case pickerUnavailable

    var errorDescription: String? {
        switch self {
        case .emptyClip: "缓冲中还没有可播放的画面。请稍等片刻后再试。"
        case .pickerUnavailable: "系统屏幕捕捉当前不可用。"
        }
    }
}
