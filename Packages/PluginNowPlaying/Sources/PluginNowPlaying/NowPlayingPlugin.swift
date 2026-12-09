import Foundation
import KitPluginRuntime
import ProviderLibrary
import ProviderPlayback

/// 后台播放与锁屏控制插件。
///
/// 它不做播放，只做三件事：把音频会话切到可后台播放、把播放状态翻译给锁屏、
/// 把锁屏/耳机线控上的按键翻译回播放能力。所有外部依赖都通过构造注入，
/// 所以整条链路不需要真机就能测。
@MainActor
public final class NowPlayingPlugin: Plugin {
    public static let id = PluginID.nowPlaying

    private let audioSession: any AudioSessionConfiguring
    private let remoteCommands: any RemoteCommandHandling
    private let infoCenter: any NowPlayingInfoPublishing
    private let builder: NowPlayingInfoBuilder

    private var observers: [ObserverHandle] = []
    private var controller: (any PlaybackControlling)?
    private var track: Track?
    private var progress = PlaybackProgress()
    private var state: PlaybackState = .idle
    private var cachedArtwork: Any?
    private var cachedArtworkTrackID: UUID?

    public init(
        audioSession: any AudioSessionConfiguring = AudioSessionConfigurator(),
        remoteCommands: any RemoteCommandHandling = RemoteCommandCenter(),
        infoCenter: any NowPlayingInfoPublishing = SystemNowPlayingInfoCenter(),
        builder: NowPlayingInfoBuilder = NowPlayingInfoBuilder()
    ) {
        self.audioSession = audioSession
        self.remoteCommands = remoteCommands
        self.infoCenter = infoCenter
        self.builder = builder
    }

    /// 是否已经接上播放能力。宿主用它判断装配是否成功，测试用它断言缺能力时的降级。
    public var isAttached: Bool { controller != nil }

    public func activate(in context: PluginContext) {
        guard observers.isEmpty else { return }

        // 会话激活失败不阻断其余部分：锁屏信息与远程命令仍然可用，
        // 真正出声时播放引擎会再试一次，插件不应该因此整体罢工。
        try? audioSession.activate()

        // activate 不是 throwing，装配错误由宿主清单的依赖校验负责；
        // 这里拿不到能力就保持惰性，避免锁屏指向一个不存在的播放实现。
        guard let controller = try? context.services.require(PlaybackControlling.self) else { return }
        self.controller = controller

        track = controller.currentTrack
        progress = controller.progress
        state = controller.state

        // 三种事件分开订阅：切歌要换封面与元信息，进度与状态只需要刷新数字。
        observers.append(context.events.observe(PlaybackEvent.self) { [weak self] event in
            guard case let .trackChanged(newTrack) = event else { return }
            self?.apply(track: newTrack)
        })
        observers.append(context.events.observe(PlaybackEvent.self) { [weak self] event in
            guard case let .progressUpdated(newProgress) = event else { return }
            self?.apply(progress: newProgress)
        })
        observers.append(context.events.observe(PlaybackEvent.self) { [weak self] event in
            guard case let .stateChanged(newState) = event else { return }
            self?.apply(state: newState)
        })

        remoteCommands.activate(with: controller)

        // 激活时先推一次：用户可能是在别的界面切到后台的，锁屏不能空着。
        publish()
    }

    public func deactivate() {
        // 先撤监听再撤能力，避免停用过程中又收到事件把锁屏内容写回去。
        observers.forEach { $0.cancel() }
        observers.removeAll()

        remoteCommands.deactivate()
        infoCenter.nowPlayingInfo = nil
        audioSession.deactivate()

        controller = nil
        track = nil
        progress = PlaybackProgress()
        state = .idle
        cachedArtwork = nil
        cachedArtworkTrackID = nil
    }

    private func apply(track newTrack: Track?) {
        track = newTrack
        publish()
    }

    private func apply(progress newProgress: PlaybackProgress) {
        progress = newProgress
        publish()
    }

    private func apply(state newState: PlaybackState) {
        state = newState
        publish()
    }

    private func publish() {
        // 同一首歌复用同一个封面实例，避免进度刷新时锁屏封面反复重绘。
        let reusableArtwork = cachedArtworkTrackID == track?.id ? cachedArtwork : nil
        let info = builder.build(
            track: track,
            progress: progress,
            state: state,
            reusingArtwork: reusableArtwork
        )

        if reusableArtwork == nil {
            cachedArtwork = info[NowPlayingInfoKey.artwork]
            cachedArtworkTrackID = track?.id
        }

        infoCenter.nowPlayingInfo = info
    }
}
