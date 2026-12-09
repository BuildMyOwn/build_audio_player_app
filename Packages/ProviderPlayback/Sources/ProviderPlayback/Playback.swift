import Foundation
import KitPluginRuntime
import ProviderLibrary

public enum PlaybackState: Sendable, Equatable {
    case idle
    case loading
    case playing
    case paused
    case failed(String)
}

/// 播放进度快照。`duration` 为 0 表示还不知道时长（流式或元数据缺失）。
public struct PlaybackProgress: Sendable, Equatable {
    public var elapsed: TimeInterval
    public var duration: TimeInterval

    public init(elapsed: TimeInterval = 0, duration: TimeInterval = 0) {
        self.elapsed = elapsed
        self.duration = duration
    }

    public var fraction: Double {
        guard duration > 0 else { return 0 }
        return min(max(elapsed / duration, 0), 1)
    }
}

public enum PlaybackMode: Sendable, Equatable, CaseIterable {
    case sequential
    case loopAll
    case loopOne
    case shuffle
}

/// 播放能力契约。播放器界面、锁屏控制、进度条都只认这个协议。
@MainActor
public protocol PlaybackControlling: AnyObject {
    var state: PlaybackState { get }
    var currentTrack: Track? { get }
    var progress: PlaybackProgress { get }
    var mode: PlaybackMode { get }
    var queue: [Track] { get }

    func setQueue(_ tracks: [Track], startAt index: Int)
    func play()
    func pause()
    func togglePlayPause()
    func stop()
    func seek(to elapsed: TimeInterval)
    func next()
    func previous()
    func setMode(_ mode: PlaybackMode)
}

/// 播放事件。状态、切歌、进度三件事分开广播，监听方只订阅自己关心的那种。
public enum PlaybackEvent: PluginEvent {
    case stateChanged(PlaybackState)
    case trackChanged(Track?)
    case progressUpdated(PlaybackProgress)
    case queueChanged([Track])
    case modeChanged(PlaybackMode)
}
