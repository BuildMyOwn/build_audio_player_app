import Foundation

/// 播放引擎的抽象。播放服务插件只认这个协议，所以测试里可以塞一个不出声的假引擎。
@MainActor
public protocol AudioEngineDriving: AnyObject {
    var isPlaying: Bool { get }
    var currentTime: TimeInterval { get }
    var duration: TimeInterval { get }

    /// 播完一次调度时回调（主线程）。
    var onFinished: (() -> Void)? { get set }
    /// 引擎自己起不来、路由变化后恢复失败等情况的回调（主线程）。
    var onFailure: ((Error) -> Void)? { get set }

    func load(url: URL) throws
    func play() throws
    func pause()
    func resume() throws
    func stop()
    func seek(to seconds: TimeInterval) throws
}

public enum AudioEngineError: Error, Equatable, CustomStringConvertible {
    case fileNotFound(String)
    case unreadableFile(String)
    case unsupportedFormat(String)
    case notLoaded
    case engineStartFailed(String)

    public var description: String {
        switch self {
        case let .fileNotFound(path):
            return "文件不存在：\(path)"
        case let .unreadableFile(path):
            return "文件无法解码：\(path)"
        case let .unsupportedFormat(name):
            return "不支持的音频格式：\(name)"
        case .notLoaded:
            return "还没有加载音频文件"
        case let .engineStartFailed(reason):
            return "音频引擎启动失败：\(reason)"
        }
    }
}
