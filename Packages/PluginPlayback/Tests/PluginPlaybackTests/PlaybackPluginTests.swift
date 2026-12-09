import Foundation
import KitAudioEngine
import KitPluginRuntime
import ProviderPlayback
import Testing
@testable import PluginPlayback

@Suite(.serialized)
@MainActor
struct PlaybackPluginTests {
    private func makeContext() -> (PluginContext, ServiceRegistry, EventBus) {
        let services = ServiceRegistry()
        let events = EventBus()
        let context = PluginContext(
            services: services,
            events: events,
            theme: .default,
            storage: StorageConfiguration(location: .inMemory)
        )
        return (context, services, events)
    }

    @Test func pluginIDMatchesRuntimeContract() {
        #expect(PlaybackPlugin.id == PluginID.playback)
        #expect(PlaybackPlugin.id.rawValue == "playback")
    }

    @Test func activateRegistersPlaybackControlling() {
        let (context, services, _) = makeContext()
        let engine = FakeEngine()
        let plugin = PlaybackPlugin(engine: engine)

        plugin.activate(in: context)

        let resolved = services.resolve(PlaybackControlling.self)
        #expect(resolved != nil)
        #expect(resolved is PlaybackController)
    }

    @Test func registeredControllerDrivesTheInjectedEngine() throws {
        let (context, services, _) = makeContext()
        let engine = FakeEngine()
        let ticker = ManualTicker()
        PlaybackPlugin(engine: engine, ticker: ticker).activate(in: context)

        let playback = try #require(services.resolve(PlaybackControlling.self))
        playback.setQueue(makeTracks(2), startAt: 0)
        playback.play()

        #expect(playback.state == .playing)
        #expect(engine.playCount == 1)
        #expect(ticker.isRunning)
    }

    @Test func deactivateUnregistersAndStopsPlayback() {
        let (context, services, events) = makeContext()
        let engine = FakeEngine()
        let ticker = ManualTicker()
        let recorder = EventRecorder(bus: events)
        let plugin = PlaybackPlugin(engine: engine, ticker: ticker)
        plugin.activate(in: context)

        let playback = services.resolve(PlaybackControlling.self)
        playback?.setQueue(makeTracks(2), startAt: 0)
        playback?.play()
        #expect(recorder.states == [.loading, .playing])

        plugin.deactivate()

        #expect(services.resolve(PlaybackControlling.self) == nil)
        #expect(services.contains(PlaybackControlling.self) == false)
        #expect(engine.calls.last == .stop)
        #expect(engine.onFinished == nil)
        #expect(engine.onFailure == nil)
        #expect(ticker.isRunning == false)
    }

    @Test func deactivatedControllerStopsBroadcasting() {
        let (context, services, events) = makeContext()
        let engine = FakeEngine()
        let ticker = ManualTicker()
        let recorder = EventRecorder(bus: events)
        let plugin = PlaybackPlugin(engine: engine, ticker: ticker)
        plugin.activate(in: context)

        let playback = services.resolve(PlaybackControlling.self)
        playback?.setQueue(makeTracks(2), startAt: 0)
        playback?.play()

        plugin.deactivate()
        recorder.reset()

        ticker.fire()
        engine.finish()
        engine.fail(AudioEngineError.notLoaded)
        playback?.play()
        playback?.next()
        playback?.setMode(.shuffle)

        #expect(recorder.events.isEmpty)
    }

    @Test func deactivateTwiceIsSafe() {
        let (context, services, _) = makeContext()
        let plugin = PlaybackPlugin(engine: FakeEngine())
        plugin.activate(in: context)

        plugin.deactivate()
        plugin.deactivate()

        #expect(services.resolve(PlaybackControlling.self) == nil)
    }

    @Test func activateTwiceKeepsTheFirstController() {
        let (context, services, _) = makeContext()
        let first = FakeEngine()
        let plugin = PlaybackPlugin(engine: first)
        plugin.activate(in: context)
        plugin.activate(in: context)

        let playback = services.resolve(PlaybackControlling.self)
        playback?.setQueue(makeTracks(1), startAt: 0)
        playback?.play()

        #expect(first.playCount == 1)
        #expect(playback?.state == .playing)
    }
}
