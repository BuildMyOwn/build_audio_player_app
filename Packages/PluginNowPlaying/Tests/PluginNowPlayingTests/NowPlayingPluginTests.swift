import Foundation
import Testing
@testable import PluginNowPlaying
import KitPluginRuntime
import ProviderLibrary
import ProviderPlayback

@MainActor
private struct Harness {
    let controller = FakePlaybackController()
    let session = FakeAudioSession()
    let infoCenter = FakeInfoCenter()
    let commands = RemoteCommandCenter()
    let services = ServiceRegistry()
    let events = EventBus()
    let plugin: NowPlayingPlugin

    init(registerController: Bool = true) {
        if registerController {
            services.register(controller, as: PlaybackControlling.self)
        }
        plugin = NowPlayingPlugin(
            audioSession: session,
            remoteCommands: commands,
            infoCenter: infoCenter,
            builder: NowPlayingInfoBuilder(artworkFactory: FakeArtworkFactory())
        )
    }

    func activate() {
        plugin.activate(in: TestFixtures.context(services: services, events: events))
    }
}

@Test @MainActor func activateConfiguresSessionCommandsAndSeedsLockScreen() {
    let harness = Harness()
    harness.controller.currentTrack = TestFixtures.track()
    harness.controller.progress = PlaybackProgress(elapsed: 12, duration: 269)
    harness.controller.state = .playing

    harness.activate()

    #expect(harness.session.activateCount == 1)
    #expect(harness.plugin.isAttached)
    #expect(harness.events.observerCount(for: PlaybackEvent.self) == 3)

    let info = harness.infoCenter.nowPlayingInfo
    #expect(info?[NowPlayingInfoKey.title] as? String == "晴天")
    #expect(info?[NowPlayingInfoKey.elapsedPlaybackTime] as? TimeInterval == 12)
    #expect(info?[NowPlayingInfoKey.playbackRate] as? Double == 1)
}

@Test @MainActor func activateStaysInertWithoutPlaybackCapability() {
    let harness = Harness(registerController: false)

    harness.activate()

    #expect(!harness.plugin.isAttached)
    #expect(harness.events.observerCount(for: PlaybackEvent.self) == 0)
    #expect(harness.infoCenter.nowPlayingInfo == nil)
    #expect(harness.commands.receive(.play) == .commandFailed)
}

@Test @MainActor func eventsRefreshLockScreen() {
    let harness = Harness()
    harness.activate()

    let next = TestFixtures.track(title: "稻香", duration: 223)
    harness.events.send(PlaybackEvent.trackChanged(next))
    #expect(harness.infoCenter.nowPlayingInfo?[NowPlayingInfoKey.title] as? String == "稻香")

    harness.events.send(PlaybackEvent.progressUpdated(PlaybackProgress(elapsed: 60, duration: 223)))
    #expect(harness.infoCenter.nowPlayingInfo?[NowPlayingInfoKey.elapsedPlaybackTime] as? TimeInterval == 60)

    harness.events.send(PlaybackEvent.stateChanged(.paused))
    #expect(harness.infoCenter.nowPlayingInfo?[NowPlayingInfoKey.playbackRate] as? Double == 0)
}

@Test @MainActor func unrelatedEventsLeaveLockScreenUntouched() {
    let harness = Harness()
    harness.controller.currentTrack = TestFixtures.track()
    harness.activate()
    let writesAfterActivate = harness.infoCenter.writeCount

    harness.events.send(PlaybackEvent.queueChanged([TestFixtures.track()]))
    harness.events.send(PlaybackEvent.modeChanged(.shuffle))

    #expect(harness.infoCenter.writeCount == writesAfterActivate)
}

@Test @MainActor func trackChangedToNilClearsLockScreen() {
    let harness = Harness()
    harness.controller.currentTrack = TestFixtures.track()
    harness.activate()

    harness.events.send(PlaybackEvent.trackChanged(nil))

    #expect(harness.infoCenter.nowPlayingInfo?.isEmpty == true)
}

@Test @MainActor func deactivateTearsEverythingDown() {
    let harness = Harness()
    harness.controller.currentTrack = TestFixtures.track()
    harness.activate()
    _ = harness.commands.receive(.play)

    harness.plugin.deactivate()

    #expect(harness.events.observerCount(for: PlaybackEvent.self) == 0)
    #expect(harness.infoCenter.nowPlayingInfo == nil)
    #expect(harness.session.deactivateCount == 1)
    #expect(!harness.plugin.isAttached)

    // 撤销之后锁屏按键不再驱动播放能力。
    #expect(harness.commands.receive(.play) == .commandFailed)
    #expect(harness.commands.receive(.changePlaybackPosition(30)) == .commandFailed)
    #expect(harness.controller.calls == ["play"])

    // 订阅已经取消，停用后到达的事件不会再把锁屏内容写回去。
    harness.events.send(PlaybackEvent.trackChanged(TestFixtures.track(title: "稻香")))
    #expect(harness.infoCenter.nowPlayingInfo == nil)
}

@Test @MainActor func deactivateWithoutActivateIsSafe() {
    let harness = Harness()

    harness.plugin.deactivate()

    #expect(harness.session.deactivateCount == 1)
    #expect(harness.events.observerCount(for: PlaybackEvent.self) == 0)
}

@Test @MainActor func activateTwiceDoesNotDuplicateObservers() {
    let harness = Harness()

    harness.activate()
    harness.activate()

    #expect(harness.events.observerCount(for: PlaybackEvent.self) == 3)
    #expect(harness.session.activateCount == 1)
}

@Test @MainActor func artworkInstanceIsReusedAcrossProgressUpdates() {
    let factory = FakeArtworkFactory()
    let controller = FakePlaybackController()
    let infoCenter = FakeInfoCenter()
    let plugin = NowPlayingPlugin(
        audioSession: FakeAudioSession(),
        remoteCommands: FakeRemoteCommandHandler(),
        infoCenter: infoCenter,
        builder: NowPlayingInfoBuilder(artworkFactory: factory)
    )
    let services = ServiceRegistry()
    let events = EventBus()
    services.register(controller, as: PlaybackControlling.self)

    controller.currentTrack = TestFixtures.track(artworkData: Data([0x01]))
    plugin.activate(in: TestFixtures.context(services: services, events: events))
    let first = infoCenter.nowPlayingInfo?[NowPlayingInfoKey.artwork]

    events.send(PlaybackEvent.progressUpdated(PlaybackProgress(elapsed: 5, duration: 269)))
    let second = infoCenter.nowPlayingInfo?[NowPlayingInfoKey.artwork]

    #expect(factory.callCount == 1)
    #expect(first != nil)
    #expect(second != nil)
    #expect((first as AnyObject) === (second as AnyObject))

    // 换歌之后封面要跟着换，不能沿用上一首的实例。
    events.send(PlaybackEvent.trackChanged(TestFixtures.track(title: "稻香", artworkData: Data([0x02]))))
    #expect(factory.callCount == 2)
}
