import Foundation
import Testing
@testable import PluginNowPlaying
import ProviderLibrary
import ProviderPlayback

@MainActor
private func makeBuilder(factory: FakeArtworkFactory = FakeArtworkFactory()) -> (NowPlayingInfoBuilder, FakeArtworkFactory) {
    (NowPlayingInfoBuilder(artworkFactory: factory), factory)
}

@Test @MainActor func builderWritesMetadataProgressAndRate() {
    let (builder, _) = makeBuilder()
    let track = TestFixtures.track()

    let info = builder.build(
        track: track,
        progress: PlaybackProgress(elapsed: 30, duration: 269),
        state: .playing
    )

    #expect(info[NowPlayingInfoKey.title] as? String == "晴天")
    #expect(info[NowPlayingInfoKey.artist] as? String == "周杰伦")
    #expect(info[NowPlayingInfoKey.albumTitle] as? String == "叶惠美")
    #expect(info[NowPlayingInfoKey.playbackDuration] as? TimeInterval == 269)
    #expect(info[NowPlayingInfoKey.elapsedPlaybackTime] as? TimeInterval == 30)
    #expect(info[NowPlayingInfoKey.playbackRate] as? Double == 1)
}

@Test @MainActor func builderReturnsEmptyDictionaryWithoutTrack() {
    let (builder, factory) = makeBuilder()

    let info = builder.build(
        track: nil,
        progress: PlaybackProgress(elapsed: 42, duration: 269),
        state: .playing
    )

    #expect(info.isEmpty)
    #expect(factory.callCount == 0)
}

@Test @MainActor func builderOmitsTimelineWhenDurationUnknown() {
    let (builder, _) = makeBuilder()
    // 曲目元数据也没有时长：锁屏必须整段不写，否则拖动条会失效。
    let track = TestFixtures.track(duration: 0)

    let info = builder.build(
        track: track,
        progress: PlaybackProgress(elapsed: 12, duration: 0),
        state: .playing
    )

    #expect(info[NowPlayingInfoKey.title] as? String == "晴天")
    #expect(info[NowPlayingInfoKey.playbackDuration] == nil)
    #expect(info[NowPlayingInfoKey.elapsedPlaybackTime] == nil)
    #expect(info[NowPlayingInfoKey.playbackRate] as? Double == 1)
}

@Test @MainActor func builderFallsBackToTrackDuration() {
    let (builder, _) = makeBuilder()

    let info = builder.build(
        track: TestFixtures.track(duration: 200),
        progress: PlaybackProgress(elapsed: 10, duration: 0),
        state: .playing
    )

    #expect(info[NowPlayingInfoKey.playbackDuration] as? TimeInterval == 200)
    #expect(info[NowPlayingInfoKey.elapsedPlaybackTime] as? TimeInterval == 10)
}

@Test @MainActor func builderUsesZeroRateUnlessPlaying() {
    let (builder, _) = makeBuilder()
    let track = TestFixtures.track()

    let paused = builder.build(track: track, progress: .init(elapsed: 1, duration: 2), state: .paused)
    let loading = builder.build(track: track, progress: .init(elapsed: 1, duration: 2), state: .loading)
    let failed = builder.build(track: track, progress: .init(elapsed: 1, duration: 2), state: .failed("解码失败"))
    let idle = builder.build(track: track, progress: .init(elapsed: 1, duration: 2), state: .idle)
    let playing = builder.build(track: track, progress: .init(elapsed: 1, duration: 2), state: .playing)

    #expect(paused[NowPlayingInfoKey.playbackRate] as? Double == 0)
    #expect(loading[NowPlayingInfoKey.playbackRate] as? Double == 0)
    #expect(failed[NowPlayingInfoKey.playbackRate] as? Double == 0)
    #expect(idle[NowPlayingInfoKey.playbackRate] as? Double == 0)
    #expect(playing[NowPlayingInfoKey.playbackRate] as? Double == 1)
}

@Test @MainActor func builderClampsElapsedTime() {
    let (builder, _) = makeBuilder()
    let track = TestFixtures.track(duration: 100)

    let overshoot = builder.build(track: track, progress: .init(elapsed: 500, duration: 100), state: .playing)
    let negative = builder.build(track: track, progress: .init(elapsed: -20, duration: 100), state: .playing)

    #expect(overshoot[NowPlayingInfoKey.elapsedPlaybackTime] as? TimeInterval == 100)
    #expect(negative[NowPlayingInfoKey.elapsedPlaybackTime] as? TimeInterval == 0)
}

@Test @MainActor func builderOmitsEmptyAlbum() {
    let (builder, _) = makeBuilder()

    let info = builder.build(
        track: TestFixtures.track(album: ""),
        progress: .init(elapsed: 0, duration: 269),
        state: .playing
    )

    #expect(info[NowPlayingInfoKey.albumTitle] == nil)
}

@Test @MainActor func builderWritesArtworkWhenDataAvailable() {
    let (builder, factory) = makeBuilder()

    let info = builder.build(
        track: TestFixtures.track(artworkData: Data([0x01, 0x02])),
        progress: .init(elapsed: 0, duration: 269),
        state: .playing
    )

    #expect(factory.callCount == 1)
    #expect(info[NowPlayingInfoKey.artwork] as? FakeArtworkFactory.Artwork != nil)
}

@Test @MainActor func builderSkipsArtworkWhenFactoryReturnsNil() {
    let factory = FakeArtworkFactory()
    factory.result = nil
    let (builder, _) = makeBuilder(factory: factory)

    let info = builder.build(
        track: TestFixtures.track(artworkData: Data([0x01])),
        progress: .init(elapsed: 0, duration: 269),
        state: .playing
    )

    #expect(factory.callCount == 1)
    #expect(info[NowPlayingInfoKey.artwork] == nil)
}

@Test @MainActor func builderSkipsArtworkWithoutData() {
    let (builder, factory) = makeBuilder()

    let info = builder.build(
        track: TestFixtures.track(artworkData: nil),
        progress: .init(elapsed: 0, duration: 269),
        state: .playing
    )

    #expect(factory.callCount == 0)
    #expect(info[NowPlayingInfoKey.artwork] == nil)
}
