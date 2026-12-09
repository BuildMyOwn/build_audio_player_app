import Foundation
import KitAudioEngine
import KitPluginRuntime
import Observation
import ProviderLibrary
import ProviderPlayback

/// 播放控制器：把「队列 + 模式 + 状态机」翻译成对音频引擎的调用，并把变化广播出去。
///
/// 界面、锁屏、进度条都只认 `PlaybackControlling`，所以这里刻意不暴露引擎：
/// 引擎是构造注入的，测试里塞一个不出声的假引擎就能跑完整套状态流转。
@MainActor
@Observable
public final class PlaybackController: PlaybackControlling {
    // MARK: - 可观察状态

    public private(set) var state: PlaybackState = .idle
    public private(set) var mode: PlaybackMode = .sequential
    public private(set) var queue: [Track] = []
    /// 队列为空时为 nil，其余时候一定是合法下标。
    public private(set) var currentIndex: Int?
    /// 存成快照而不是每次读引擎：界面靠观察这个属性刷新，引擎时间不会主动通知别人。
    public private(set) var progress = PlaybackProgress()

    public var currentTrack: Track? {
        guard let currentIndex, queue.indices.contains(currentIndex) else { return nil }
        return queue[currentIndex]
    }

    // MARK: - 依赖

    private let engine: any AudioEngineDriving
    private let events: EventBus
    private let ticker: any PlaybackTicking
    /// 输入候选数量、输出一个下标。默认走系统随机源，测试里换成固定值就能预测随机播放的走向。
    private let randomIndex: (Int) -> Int

    // MARK: - 内部状态

    /// 引擎里当前装载的是哪首歌。切歌后必须清空，否则 `play()` 会拿旧文件继续播。
    private var loadedTrackID: UUID?
    /// 引擎处于「已装载但暂停」。决定 `play()` 该调 `resume()` 还是重新 `play()`。
    private var engineIsPaused = false
    /// 引擎还没装载时用户就拖了进度条：先记着，装载后补上这次跳转。
    private var pendingSeek: TimeInterval?
    /// 停用后所有入口都变成空操作，引擎迟到的回调也不会再冒泡成事件。
    private var isShutDown = false

    public init(
        engine: any AudioEngineDriving,
        events: EventBus,
        ticker: (any PlaybackTicking)? = nil,
        randomIndex: @escaping (Int) -> Int = { Int.random(in: 0..<$0) }
    ) {
        self.engine = engine
        self.events = events
        self.ticker = ticker ?? SystemPlaybackTicker()
        self.randomIndex = randomIndex

        // 回调必须弱引用自己：引擎持有回调，回调持有控制器就会形成环，插件停用后控制器也释放不掉。
        engine.onFinished = { [weak self] in self?.handleFinished() }
        engine.onFailure = { [weak self] error in self?.handleFailure(error) }
    }

    // MARK: - 队列

    public func setQueue(_ tracks: [Track], startAt index: Int) {
        guard !isShutDown else { return }

        unloadEngine()
        pendingSeek = nil
        queue = tracks
        currentIndex = tracks.isEmpty ? nil : min(max(index, 0), tracks.count - 1)

        events.send(PlaybackEvent.queueChanged(tracks))
        events.send(PlaybackEvent.trackChanged(currentTrack))
        resetProgress()
        transition(to: .idle)
    }

    public func next() {
        guard !isShutDown, let index = currentIndex, !queue.isEmpty else { return }
        // 用户显式点的「下一首」一律前进：loopOne 也照走，否则单曲循环下按钮会看起来失灵。
        let autoplay = state == .playing
        switch mode {
        case .shuffle:
            if let picked = randomIndexExcludingCurrent() { move(to: picked, autoplay: autoplay) }
        case .sequential, .loopAll, .loopOne:
            move(to: (index + 1) % queue.count, autoplay: autoplay)
        }
    }

    public func previous() {
        guard !isShutDown, let index = currentIndex, !queue.isEmpty else { return }
        // 这里不做「先回到开头、再点一次才切上一首」的三秒规则：那是产品口味，
        // 控制器只负责把队列指针挪回去，规则留给上层。
        let autoplay = state == .playing
        switch mode {
        case .shuffle:
            if let picked = randomIndexExcludingCurrent() { move(to: picked, autoplay: autoplay) }
        case .sequential, .loopAll, .loopOne:
            move(to: (index - 1 + queue.count) % queue.count, autoplay: autoplay)
        }
    }

    // MARK: - 播放控制

    public func play() {
        guard !isShutDown, let track = currentTrack else { return }
        // 只在「正在播的就是引擎里这一首」时才跳过：切歌时状态还停在 .playing，
        // 但引擎已经卸载，这时必须重新装载，不能当成重复点击。
        guard state != .playing || loadedTrackID != track.id else { return }

        if loadedTrackID != track.id {
            transition(to: .loading)
            do {
                try engine.load(url: track.fileURL)
            } catch {
                fail(with: error)
                return
            }
            loadedTrackID = track.id
            engineIsPaused = false

            if let pendingSeek {
                self.pendingSeek = nil
                do {
                    try engine.seek(to: pendingSeek)
                } catch {
                    fail(with: error)
                    return
                }
            }

            // 装载之后引擎才报出真实时长，进度快照要立刻跟上，否则界面上的总长还是元数据里的旧值。
            updateProgress(PlaybackProgress(elapsed: max(engine.currentTime, 0), duration: knownDuration))
        }

        do {
            if engineIsPaused {
                try engine.resume()
            } else {
                try engine.play()
            }
        } catch {
            fail(with: error)
            return
        }

        engineIsPaused = false
        transition(to: .playing)
        startTicker()
    }

    public func pause() {
        guard !isShutDown, state == .playing else { return }
        engine.pause()
        engineIsPaused = true
        stopTicker()
        transition(to: .paused)
    }

    public func togglePlayPause() {
        if state == .playing {
            pause()
        } else {
            play()
        }
    }

    public func stop() {
        guard !isShutDown else { return }
        unloadEngine()
        pendingSeek = nil
        resetProgress()
        transition(to: .idle)
    }

    public func seek(to elapsed: TimeInterval) {
        guard !isShutDown, let track = currentTrack else { return }
        let target = clamp(elapsed)

        guard loadedTrackID == track.id else {
            // 引擎里还没有文件，硬跳会抛错；先记下来，等 `play()` 装载完再补。
            pendingSeek = target
            updateProgress(PlaybackProgress(elapsed: target, duration: knownDuration))
            return
        }

        do {
            try engine.seek(to: target)
        } catch {
            fail(with: error)
            return
        }
        updateProgress(PlaybackProgress(elapsed: target, duration: knownDuration))
    }

    public func setMode(_ mode: PlaybackMode) {
        guard !isShutDown, mode != self.mode else { return }
        self.mode = mode
        events.send(PlaybackEvent.modeChanged(mode))
    }

    // MARK: - 停用

    /// 插件停用时调用。停用后不再广播任何事件：宿主已经把这个能力撤下来了，
    /// 再发事件只会让订阅方拿到过期状态。
    public func shutdown() {
        guard !isShutDown else { return }
        isShutDown = true

        // 回调要主动摘掉：引擎的完成回调可能排在主线程队列里，停用后照样会送达。
        engine.onFinished = nil
        engine.onFailure = nil
        unloadEngine()
        pendingSeek = nil
    }

    // MARK: - 引擎回调

    private func handleFinished() {
        guard !isShutDown, let index = currentIndex, !queue.isEmpty else { return }

        switch mode {
        case .loopOne:
            restartCurrentTrack()
        case .loopAll:
            move(to: (index + 1) % queue.count, autoplay: true)
        case .sequential:
            let next = index + 1
            // 顺序播放的自然终点是「停在最后一首」，而不是回绕；回绕是 loopAll 的语义。
            if next < queue.count {
                move(to: next, autoplay: true)
            } else {
                finishQueue()
            }
        case .shuffle:
            if let picked = randomIndexExcludingCurrent() {
                move(to: picked, autoplay: true)
            }
        }
    }

    private func handleFailure(_ error: Error) {
        guard !isShutDown else { return }
        fail(with: error)
    }

    // MARK: - 内部推进

    private func move(to index: Int, autoplay: Bool) {
        guard queue.indices.contains(index) else { return }

        unloadEngine()
        pendingSeek = nil
        currentIndex = index
        events.send(PlaybackEvent.trackChanged(currentTrack))
        resetProgress()

        if autoplay {
            play()
        } else {
            // 新歌还没装载，继续挂着 `.paused` 会让界面以为可以立刻恢复。
            transition(to: .idle)
        }
    }

    private func restartCurrentTrack() {
        // 播完之后引擎的播放头停在末尾，直接 `play()` 会从末尾排程，结果是整段无声，必须重新装载。
        unloadEngine()
        pendingSeek = nil
        resetProgress()
        play()
    }

    private func finishQueue() {
        unloadEngine()
        pendingSeek = nil
        resetProgress()
        transition(to: .idle)
    }

    private func randomIndexExcludingCurrent() -> Int? {
        guard !queue.isEmpty else { return nil }
        guard queue.count > 1 else { return 0 }

        // 排除当前曲目，否则随机播放会连续两遍播同一首，看起来就像没换歌。
        let candidates = queue.indices.filter { $0 != currentIndex }
        let picked = min(max(randomIndex(candidates.count), 0), candidates.count - 1)
        return candidates[picked]
    }

    // MARK: - 引擎与节拍

    private func unloadEngine() {
        stopTicker()
        // 引擎里没有文件时别多按一次 stop：真实引擎无所谓，但会让调用记录失真，掩盖真正的时序问题。
        if loadedTrackID != nil {
            engine.stop()
        }
        loadedTrackID = nil
        engineIsPaused = false
    }

    private func startTicker() {
        ticker.start { [weak self] in self?.handleTick() }
    }

    private func stopTicker() {
        ticker.stop()
    }

    private func handleTick() {
        guard !isShutDown, state == .playing else { return }

        let duration = knownDuration
        var elapsed = max(engine.currentTime, 0)
        if duration > 0 {
            elapsed = min(elapsed, duration)
        }
        updateProgress(PlaybackProgress(elapsed: elapsed, duration: duration))
    }

    // MARK: - 状态与事件

    private func transition(to newState: PlaybackState) {
        guard state != newState else { return }
        state = newState
        events.send(PlaybackEvent.stateChanged(newState))
    }

    private func updateProgress(_ newValue: PlaybackProgress) {
        // 暂停时进度不会变，照样广播只会让订阅方白刷一遍界面。
        guard newValue != progress else { return }
        progress = newValue
        events.send(PlaybackEvent.progressUpdated(newValue))
    }

    private func resetProgress() {
        updateProgress(PlaybackProgress(elapsed: 0, duration: knownDuration))
    }

    private func fail(with error: Error) {
        unloadEngine()
        pendingSeek = nil
        transition(to: .failed(describe(error)))
    }

    private func describe(_ error: Error) -> String {
        // 引擎错误自带中文描述，其余错误只有系统那串英文兜底文案，分开取才不会把中文错误信息冲掉。
        if let engineError = error as? AudioEngineError {
            return engineError.description
        }
        return error.localizedDescription
    }

    // MARK: - 时间换算

    private var knownDuration: TimeInterval {
        // 引擎没装载时它报的时长是上一次的残留值，不能当真，退回曲目元数据。
        if loadedTrackID != nil, engine.duration > 0 {
            return engine.duration
        }
        return currentTrack?.duration ?? 0
    }

    private func clamp(_ elapsed: TimeInterval) -> TimeInterval {
        guard elapsed.isFinite else { return 0 }
        let duration = knownDuration
        guard duration > 0 else { return max(elapsed, 0) }
        return min(max(elapsed, 0), duration)
    }
}
