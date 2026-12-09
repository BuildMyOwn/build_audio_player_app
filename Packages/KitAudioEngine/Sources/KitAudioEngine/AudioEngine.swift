import AVFoundation
import Darwin
import Foundation

/// 基于 `AVAudioEngine` + `AVAudioPlayerNode` 的本地文件播放器。
///
/// 三个最容易踩的坑都写在这份实现里：
/// 1. 节点与混音器连接时必须用文件自己的 `processingFormat`，格式不一致会在启动引擎时抛异常；
/// 2. 调度之后不能立刻 `play()`，要指定一个稍后的 host time 起点，否则暂停/跳转后重启容易整段无声；
/// 3. `scheduleSegment` 的 `frameCount` 不能越过文件长度，越界了回调不会触发，进度条永远走不到头。
///
/// 凡是能脱离声卡验证的换算与校验，都放在 `AudioClock` / `AudioFormatValidator` 里，
/// 这里只负责和 `AVAudioEngine` 打交道。
@MainActor
public final class AudioEngine: AudioEngineDriving {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var file: AVAudioFile?
    private var isAttached = false

    /// 本次调度在文件里的起点（秒）。播放中由节点已经渲染的样本数叠加出当前时间。
    private var anchorOffset: TimeInterval = 0

    /// 每重新调度一次就换一个号。旧调度留下的完成回调可能晚到（停止节点也会触发它们），
    /// 靠这个号作废，否则暂停、跳转之后会莫名其妙收到「播完了」。
    private var generation = 0

    public var onFinished: (() -> Void)?
    public var onFailure: ((Error) -> Void)?
    public private(set) var isPlaying = false

    #if canImport(UIKit)
    private var sessionObserver: AudioSessionObserver?
    /// 中断开始时是否正在播放。系统打断结束后要不要自己接着播，靠它判断。
    private var shouldResumeAfterInterruption = false
    #endif

    public init() {
        #if canImport(UIKit)
        let observer = AudioSessionObserver()
        observer.onInterruptionBegan = { [weak self] in self?.handleInterruptionBegan() }
        observer.onInterruptionEnded = { [weak self] shouldResume in
            self?.handleInterruptionEnded(shouldResume: shouldResume)
        }
        observer.onRouteChanged = { [weak self] reason in self?.handleRouteChange(reason: reason) }
        sessionObserver = observer
        #endif
    }

    public var duration: TimeInterval {
        guard let file else { return 0 }
        return AudioClock.seconds(
            forFrames: file.length,
            sampleRate: file.processingFormat.sampleRate
        )
    }

    public var currentTime: TimeInterval {
        let clock = AudioClock(anchorOffset: anchorOffset, duration: duration)
        // 节点时间在真正开始渲染之前拿不到有效值（起点定在未来的 host time 上时，
        // `playerTime(forNodeTime:)` 会返回 nil），这时候读数就是锚点。
        guard isPlaying,
              let nodeTime = player.lastRenderTime,
              let playerTime = player.playerTime(forNodeTime: nodeTime),
              playerTime.isSampleTimeValid
        else {
            return clock.idleTime
        }
        return clock.elapsed(sampleTime: playerTime.sampleTime, sampleRate: playerTime.sampleRate)
    }

    public func load(url: URL) throws {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw AudioEngineError.fileNotFound(url.path)
        }

        let audioFile: AVAudioFile
        do {
            audioFile = try AVAudioFile(forReading: url)
        } catch {
            throw AudioEngineError.unreadableFile(url.path)
        }

        try AudioFormatValidator.validate(
            channelCount: Int(audioFile.processingFormat.channelCount),
            sampleRate: audioFile.processingFormat.sampleRate,
            frameCount: audioFile.length,
            name: url.lastPathComponent
        )

        stop()
        file = audioFile
        anchorOffset = 0

        // 重复加载时不能直接再 connect 一次：节点已经接在混音器上，
        // 再连会抛异常。先断开输出，再用新文件的格式接回去。
        if isAttached {
            engine.disconnectNodeOutput(player)
        } else {
            engine.attach(player)
            isAttached = true
        }
        engine.connect(player, to: engine.mainMixerNode, format: audioFile.processingFormat)
    }

    public func play() throws {
        // 调用方可能在已经播放时重复触发 play()，重新调度会把进度打回锚点。
        guard !isPlaying else { return }
        try startPlayback()
    }

    public func pause() {
        guard isPlaying else { return }
        anchorOffset = currentTime
        isPlaying = false
        generation &+= 1
        // 只暂停节点、引擎继续跑：恢复时不用重新启动硬件，代价是暂停期间占着输出设备。
        // 真正释放硬件是 stop() 的事。
        player.pause()
    }

    public func resume() throws {
        guard !isPlaying else { return }
        try startPlayback()
    }

    public func stop() {
        generation &+= 1
        player.stop()
        engine.stop()
        anchorOffset = 0
        isPlaying = false
    }

    public func seek(to seconds: TimeInterval) throws {
        guard let file else { throw AudioEngineError.notLoaded }

        let target = AudioClock.clamp(seconds, to: duration)
        let wasPlaying = isPlaying

        generation &+= 1
        // 停节点会把时间线重置掉；暂停状态下也要停，否则下一次调度会和旧的那段排在一起。
        player.stop()
        anchorOffset = target
        isPlaying = false

        guard wasPlaying else { return }
        try startEngine()
        // 目标位置贴着文件末尾时没有区间可调度，停在终点而不是空转。
        guard schedule(from: target, in: file) else { return }
        startPlayer()
        isPlaying = true
    }

    private func startPlayback() throws {
        guard let file else { throw AudioEngineError.notLoaded }
        try startEngine()

        if !schedule(from: anchorOffset, in: file) {
            // 锚点已经在末尾（播完之后又点了播放）：没有区间可调度，按从头再来处理。
            anchorOffset = 0
            schedule(from: 0, in: file)
        }
        startPlayer()
        isPlaying = true
    }

    private func startEngine() throws {
        guard !engine.isRunning else { return }
        do {
            try engine.start()
        } catch {
            throw AudioEngineError.engineStartFailed(String(describing: error))
        }
    }

    /// 重新调度并作废旧回调。返回 `false` 表示起点已经在文件末尾。
    @discardableResult
    private func schedule(from offset: TimeInterval, in file: AVAudioFile) -> Bool {
        generation &+= 1
        let token = generation
        // 暂停时旧的那段还排在节点里，不清掉就会和新的这段首尾相接连播两遍。
        player.stop()

        guard let segment = AudioClock.segment(
            from: offset,
            totalFrames: file.length,
            sampleRate: file.processingFormat.sampleRate
        ) else { return false }

        // `.dataPlayedBack` 才是「这段真的放完了」；默认的 `.dataConsumed` 在缓冲被节点读走时就回调，
        // 进度条会比耳朵早走到头。
        player.scheduleSegment(
            file,
            startingFrame: segment.startFrame,
            frameCount: AVAudioFrameCount(segment.frameCount),
            at: nil,
            completionCallbackType: .dataPlayedBack
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.handleFinished(generation: token)
            }
        }
        return true
    }

    private func handleFinished(generation token: Int) {
        // 过期回调、以及重复到达的回调，都靠这两个条件挡掉。
        guard token == generation, isPlaying else { return }
        isPlaying = false
        anchorOffset = duration
        onFinished?()
    }

    /// 指定一个稍后的 host time 作为起点：调度是异步生效的，立刻 `play()` 可能在第一段音频还没排上时就开跑。
    private func startPlayer() {
        let startHostTime = mach_absolute_time() + AVAudioTime.hostTime(forSeconds: 0.02)
        player.play(at: AVAudioTime(hostTime: startHostTime))
    }
}

#if canImport(UIKit)
private extension AudioEngine {
    func handleInterruptionBegan() {
        guard isPlaying else { return }
        anchorOffset = currentTime
        isPlaying = false
        generation &+= 1
        player.stop()
        shouldResumeAfterInterruption = true
    }

    func handleInterruptionEnded(shouldResume: Bool) {
        guard shouldResumeAfterInterruption else { return }
        shouldResumeAfterInterruption = false
        // 系统说不要恢复（来电还没挂断）就老实停着，别跟系统抢。
        guard shouldResume else { return }
        recoverPlayback()
    }

    func handleRouteChange(reason: AVAudioSession.RouteChangeReason) {
        switch reason {
        case .oldDeviceUnavailable:
            // 耳机被拔掉：把声音突然甩到外放是最招人烦的行为，按暂停处理。
            pause()
        default:
            // 其余变化（接入新设备、唤醒、category 被改）之后引擎常常已经被系统停掉，
            // 正在播放就重新拉起来。
            guard isPlaying else { return }
            recoverPlayback()
        }
    }

    /// 中断或路由变化之后把播放接回去；接不回去就通过 `onFailure` 上报，不闷在引擎里。
    func recoverPlayback() {
        guard let file else { return }
        do {
            // 会话的 category 不是我们设的，但中断结束后会话会被系统停用，
            // 不重新激活就起不来引擎。
            try AVAudioSession.sharedInstance().setActive(true)
            try startEngine()
            guard schedule(from: anchorOffset, in: file) else {
                isPlaying = false
                anchorOffset = duration
                return
            }
            startPlayer()
            isPlaying = true
        } catch {
            isPlaying = false
            onFailure?(error)
        }
    }
}
#endif
