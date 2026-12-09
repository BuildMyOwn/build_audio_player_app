import Foundation
import KitAudioEngine
import KitPluginRuntime
import ProviderLibrary
import ProviderPlayback
@testable import PluginPlayback

/// 不出声的假引擎：记录每一次调用，并让测试手动触发完成/失败回调。
///
/// 真实引擎的回调来自音频线程调度，改成手动触发后，测试才能精确控制「播完了」这件事发生的时刻。
@MainActor
final class FakeEngine: AudioEngineDriving {
    enum Call: Equatable {
        case load(URL)
        case play
        case resume
        case pause
        case stop
        case seek(TimeInterval)
    }

    var isPlaying = false
    var currentTime: TimeInterval = 0
    var duration: TimeInterval = 0
    var onFinished: (() -> Void)?
    var onFailure: ((Error) -> Void)?

    private(set) var calls: [Call] = []

    var loadError: Error?
    var playError: Error?
    var resumeError: Error?
    var seekError: Error?
    /// 装载成功后引擎自己报告的时长，用来模拟「引擎才知道真实时长」。
    var durationOnLoad: TimeInterval?

    func load(url: URL) throws {
        calls.append(.load(url))
        if let loadError { throw loadError }
        isPlaying = false
        currentTime = 0
        if let durationOnLoad { duration = durationOnLoad }
    }

    func play() throws {
        calls.append(.play)
        if let playError { throw playError }
        isPlaying = true
    }

    func pause() {
        calls.append(.pause)
        isPlaying = false
    }

    func resume() throws {
        calls.append(.resume)
        if let resumeError { throw resumeError }
        isPlaying = true
    }

    func stop() {
        calls.append(.stop)
        isPlaying = false
        currentTime = 0
    }

    func seek(to seconds: TimeInterval) throws {
        calls.append(.seek(seconds))
        if let seekError { throw seekError }
        currentTime = seconds
    }

    func finish() {
        onFinished?()
    }

    func fail(_ error: Error) {
        onFailure?(error)
    }

    var playCount: Int {
        calls.filter { $0 == .play }.count
    }

    var loadCount: Int {
        calls.filter { if case .load = $0 { return true } else { return false } }.count
    }
}

/// 手动节拍器：把「每 0.25 秒一次」换成测试自己点一下。
@MainActor
final class ManualTicker: PlaybackTicking {
    private var handler: (@MainActor () -> Void)?
    private(set) var isRunning = false

    func start(_ handler: @escaping @MainActor () -> Void) {
        self.handler = handler
        isRunning = true
    }

    func stop() {
        handler = nil
        isRunning = false
    }

    func fire() {
        handler?()
    }
}

/// 事件记录器：把总线上的播放事件攒起来，测试里按类型切片断言。
@MainActor
final class EventRecorder {
    private(set) var events: [PlaybackEvent] = []
    private var handle: ObserverHandle?

    init(bus: EventBus) {
        handle = bus.observe(PlaybackEvent.self) { [weak self] event in
            self?.events.append(event)
        }
    }

    var states: [PlaybackState] {
        events.compactMap { if case let .stateChanged(state) = $0 { return state } else { return nil } }
    }

    var tracks: [Track?] {
        events.compactMap { if case let .trackChanged(track) = $0 { return track } else { return nil } }
    }

    var progressUpdates: [PlaybackProgress] {
        events.compactMap { if case let .progressUpdated(value) = $0 { return value } else { return nil } }
    }

    var modes: [PlaybackMode] {
        events.compactMap { if case let .modeChanged(mode) = $0 { return mode } else { return nil } }
    }

    var queues: [[Track]] {
        events.compactMap { if case let .queueChanged(tracks) = $0 { return tracks } else { return nil } }
    }

    func reset() {
        events.removeAll()
    }
}

func makeTracks(_ count: Int, duration: TimeInterval = 100) -> [Track] {
    (0..<count).map { index in
        Track(
            title: "track-\(index)",
            artist: "artist-\(index)",
            duration: duration,
            fileURL: URL(fileURLWithPath: "/tmp/track-\(index).m4a")
        )
    }
}

/// 一套现成的测试装配：控制器 + 假引擎 + 手动节拍器 + 事件记录器。
@MainActor
struct Harness {
    let controller: PlaybackController
    let engine: FakeEngine
    let ticker: ManualTicker
    let recorder: EventRecorder
    let bus: EventBus

    init(randomIndex: @escaping (Int) -> Int = { _ in 0 }) {
        let bus = EventBus()
        let engine = FakeEngine()
        let ticker = ManualTicker()
        let recorder = EventRecorder(bus: bus)
        let controller = PlaybackController(
            engine: engine,
            events: bus,
            ticker: ticker,
            randomIndex: randomIndex
        )
        self.controller = controller
        self.engine = engine
        self.ticker = ticker
        self.recorder = recorder
        self.bus = bus
    }
}
