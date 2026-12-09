import Foundation
import KitPluginRuntime
import ProviderLibrary
import ProviderPlayback
@testable import PluginNowPlaying

/// 不出声的播放能力：记录收到的调用，供命令映射与插件测试断言。
@MainActor
final class FakePlaybackController: PlaybackControlling {
    var state: PlaybackState = .idle
    var currentTrack: Track?
    var progress = PlaybackProgress()
    var mode: PlaybackMode = .sequential
    var queue: [Track] = []

    private(set) var calls: [String] = []
    private(set) var seekTargets: [TimeInterval] = []

    func setQueue(_ tracks: [Track], startAt index: Int) {
        queue = tracks
        calls.append("setQueue(\(index))")
    }

    func play() { calls.append("play") }
    func pause() { calls.append("pause") }
    func togglePlayPause() { calls.append("togglePlayPause") }
    func stop() { calls.append("stop") }

    func seek(to elapsed: TimeInterval) {
        seekTargets.append(elapsed)
        calls.append("seek")
    }

    func next() { calls.append("next") }
    func previous() { calls.append("previous") }
    func setMode(_ mode: PlaybackMode) { calls.append("setMode") }
}

/// 不碰硬件的音频会话：记录调用次数，可以指定激活是否抛错。
@MainActor
final class FakeAudioSession: AudioSessionConfiguring {
    struct ActivationFailure: Error {}

    var shouldFailActivation = false
    private(set) var activateCount = 0
    private(set) var deactivateCount = 0

    func activate() throws {
        activateCount += 1
        if shouldFailActivation { throw ActivationFailure() }
    }

    func deactivate() {
        deactivateCount += 1
    }
}

/// 不依赖 MediaPlayer 的封面工厂：每次返回一个可辨认的对象，并记录被调用次数。
@MainActor
final class FakeArtworkFactory: NowPlayingArtworkMaking {
    final class Artwork {}

    private(set) var callCount = 0
    var result: Any? = Artwork()

    func makeArtwork(from data: Data) -> Any? {
        callCount += 1
        return result
    }
}

/// 内存里的锁屏信息中心，方便断言插件写了什么、停用后有没有清空。
@MainActor
final class FakeInfoCenter: NowPlayingInfoPublishing {
    private(set) var writeCount = 0

    var nowPlayingInfo: [String: Any]? {
        didSet { writeCount += 1 }
    }

    init(nowPlayingInfo: [String: Any]? = nil) {
        self.nowPlayingInfo = nowPlayingInfo
    }
}

/// 记录激活/停用次数的远程命令中心，用来断言插件确实把能力交出去又收回来。
@MainActor
final class FakeRemoteCommandHandler: RemoteCommandHandling {
    private(set) var activateCount = 0
    private(set) var deactivateCount = 0
    private(set) var lastController: (any PlaybackControlling)?

    func activate(with controller: any PlaybackControlling) {
        activateCount += 1
        lastController = controller
    }

    func deactivate() {
        deactivateCount += 1
    }
}

enum TestFixtures {
    @MainActor
    static func track(
        title: String = "晴天",
        artist: String = "周杰伦",
        album: String = "叶惠美",
        duration: TimeInterval = 269,
        artworkData: Data? = nil
    ) -> Track {
        Track(
            title: title,
            artist: artist,
            album: album,
            duration: duration,
            fileURL: URL(fileURLWithPath: "/tmp/\(title).m4a"),
            artworkData: artworkData
        )
    }

    @MainActor
    static func context(
        services: ServiceRegistry = ServiceRegistry(),
        events: EventBus = EventBus()
    ) -> PluginContext {
        PluginContext(services: services, events: events, theme: .default, storage: .init())
    }
}
