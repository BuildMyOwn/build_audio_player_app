import Foundation
import KitAudioEngine
import KitPluginRuntime
import ProviderLibrary
import ProviderPlayback
import Testing
@testable import PluginPlayback

@Suite(.serialized)
@MainActor
struct PlaybackControllerTests {
    // MARK: - 队列

    @Test func setQueuePublishesQueueAndTrack() {
        let harness = Harness()
        let tracks = makeTracks(3)

        harness.controller.setQueue(tracks, startAt: 1)

        #expect(harness.controller.queue == tracks)
        #expect(harness.controller.currentIndex == 1)
        #expect(harness.controller.currentTrack == tracks[1])
        #expect(harness.controller.state == .idle)
        #expect(harness.recorder.queues == [tracks])
        #expect(harness.recorder.tracks == [tracks[1]])
    }

    @Test func setQueueClampsStartIndex() {
        let harness = Harness()
        let tracks = makeTracks(3)

        harness.controller.setQueue(tracks, startAt: 99)
        #expect(harness.controller.currentIndex == 2)

        harness.controller.setQueue(tracks, startAt: -5)
        #expect(harness.controller.currentIndex == 0)

        harness.controller.setQueue([], startAt: 0)
        #expect(harness.controller.currentIndex == nil)
        #expect(harness.controller.currentTrack == nil)
    }

    @Test func emptyQueueIgnoresTransportCommands() {
        let harness = Harness()

        harness.controller.play()
        harness.controller.pause()
        harness.controller.next()
        harness.controller.previous()
        harness.controller.seek(to: 10)

        #expect(harness.controller.state == .idle)
        #expect(harness.engine.calls.isEmpty)
        #expect(harness.recorder.states.isEmpty)
    }

    @Test func nextAndPreviousAdvanceAndWrap() {
        let harness = Harness()
        let tracks = makeTracks(3)
        harness.controller.setQueue(tracks, startAt: 0)

        harness.controller.next()
        #expect(harness.controller.currentIndex == 1)
        harness.controller.next()
        #expect(harness.controller.currentIndex == 2)
        // 显式点下一首在末尾回绕；「停在末尾」只属于自然播完的顺序模式。
        harness.controller.next()
        #expect(harness.controller.currentIndex == 0)
        harness.controller.previous()
        #expect(harness.controller.currentIndex == 2)

        // 没有在播放时不装载新歌：切歌只挪队列指针，引擎要等 play() 才动。
        #expect(harness.engine.loadCount == 0)
        #expect(harness.engine.playCount == 0)
        #expect(harness.recorder.tracks == [tracks[0], tracks[1], tracks[2], tracks[0], tracks[2]])
    }

    @Test func nextKeepsPlayingWhenAlreadyPlaying() {
        let harness = Harness()
        let tracks = makeTracks(3)
        harness.controller.setQueue(tracks, startAt: 0)
        harness.controller.play()

        harness.controller.next()

        #expect(harness.controller.currentIndex == 1)
        #expect(harness.controller.state == .playing)
        #expect(harness.engine.calls == [
            .load(tracks[0].fileURL),
            .play,
            .stop,
            .load(tracks[1].fileURL),
            .play,
        ])
    }

    // MARK: - 播放状态机

    @Test func playLoadsEngineAndPublishesStateSequence() {
        let harness = Harness()
        let tracks = makeTracks(2)
        harness.controller.setQueue(tracks, startAt: 0)
        harness.recorder.reset()

        harness.controller.play()

        #expect(harness.controller.state == .playing)
        #expect(harness.engine.calls == [.load(tracks[0].fileURL), .play])
        #expect(harness.recorder.states == [.loading, .playing])
        #expect(harness.ticker.isRunning)
    }

    @Test func pauseThenPlayResumesInsteadOfRestarting() {
        let harness = Harness()
        harness.controller.setQueue(makeTracks(1), startAt: 0)
        harness.controller.play()

        harness.controller.pause()
        #expect(harness.controller.state == .paused)
        #expect(harness.ticker.isRunning == false)

        harness.controller.play()
        #expect(harness.controller.state == .playing)
        #expect(harness.engine.calls.last == .resume)
        #expect(harness.engine.loadCount == 1)
    }

    @Test func togglePlayPauseFlipsState() {
        let harness = Harness()
        harness.controller.setQueue(makeTracks(1), startAt: 0)

        harness.controller.togglePlayPause()
        #expect(harness.controller.state == .playing)
        harness.controller.togglePlayPause()
        #expect(harness.controller.state == .paused)
        harness.controller.togglePlayPause()
        #expect(harness.controller.state == .playing)
    }

    @Test func playWhilePlayingIsIgnored() {
        let harness = Harness()
        harness.controller.setQueue(makeTracks(1), startAt: 0)
        harness.controller.play()
        harness.recorder.reset()

        harness.controller.play()

        #expect(harness.engine.playCount == 1)
        #expect(harness.recorder.states.isEmpty)
    }

    @Test func stopReturnsToIdleAndResetsProgress() {
        let harness = Harness()
        harness.controller.setQueue(makeTracks(1), startAt: 0)
        harness.controller.play()
        harness.engine.currentTime = 42
        harness.ticker.fire()
        #expect(harness.controller.progress.elapsed == 42)

        harness.controller.stop()

        #expect(harness.controller.state == .idle)
        #expect(harness.controller.progress.elapsed == 0)
        #expect(harness.ticker.isRunning == false)
        #expect(harness.engine.calls.last == .stop)
    }

    // MARK: - 播完自动推进

    @Test func finishedAdvancesToNextTrackInSequential() {
        let harness = Harness()
        let tracks = makeTracks(3)
        harness.controller.setQueue(tracks, startAt: 0)
        harness.controller.play()

        harness.engine.finish()

        #expect(harness.controller.currentIndex == 1)
        #expect(harness.controller.currentTrack == tracks[1])
        #expect(harness.controller.state == .playing)
        #expect(harness.engine.calls.suffix(2) == [.load(tracks[1].fileURL), .play])
        #expect(harness.recorder.tracks.last == tracks[1])
    }

    @Test func sequentialStopsAtEndOfQueue() {
        let harness = Harness()
        let tracks = makeTracks(2)
        harness.controller.setQueue(tracks, startAt: 1)
        harness.controller.play()

        harness.engine.finish()

        #expect(harness.controller.currentIndex == 1)
        #expect(harness.controller.state == .idle)
        #expect(harness.controller.progress.elapsed == 0)
        #expect(harness.engine.playCount == 1)
        #expect(harness.engine.calls.last == .stop)
        #expect(harness.ticker.isRunning == false)
    }

    @Test func loopAllWrapsAroundAtEnd() {
        let harness = Harness()
        let tracks = makeTracks(2)
        harness.controller.setQueue(tracks, startAt: 1)
        harness.controller.setMode(.loopAll)
        harness.controller.play()

        harness.engine.finish()

        #expect(harness.controller.currentIndex == 0)
        #expect(harness.controller.currentTrack == tracks[0])
        #expect(harness.controller.state == .playing)
        #expect(harness.engine.calls.suffix(2) == [.load(tracks[0].fileURL), .play])
    }

    @Test func loopOneReplaysSameTrack() {
        let harness = Harness()
        let tracks = makeTracks(3)
        harness.controller.setQueue(tracks, startAt: 1)
        harness.controller.setMode(.loopOne)
        harness.controller.play()

        harness.engine.finish()

        #expect(harness.controller.currentIndex == 1)
        #expect(harness.controller.state == .playing)
        #expect(harness.engine.calls == [
            .load(tracks[1].fileURL),
            .play,
            .stop,
            .load(tracks[1].fileURL),
            .play,
        ])
    }

    @Test func loopOneStillAdvancesOnExplicitNext() {
        let harness = Harness()
        let tracks = makeTracks(3)
        harness.controller.setQueue(tracks, startAt: 1)
        harness.controller.setMode(.loopOne)

        harness.controller.next()

        #expect(harness.controller.currentIndex == 2)
    }

    @Test func shufflePicksFromInjectedRandomSource() {
        // 随机源固定返回 0，于是每次都落在「排除当前曲目后的第一个候选」。
        let harness = Harness(randomIndex: { _ in 0 })
        let tracks = makeTracks(4)
        harness.controller.setQueue(tracks, startAt: 0)
        harness.controller.setMode(.shuffle)
        harness.controller.play()

        harness.engine.finish()
        #expect(harness.controller.currentIndex == 1)

        harness.engine.finish()
        #expect(harness.controller.currentIndex == 0)

        harness.engine.finish()
        #expect(harness.controller.currentIndex == 1)
    }

    @Test func shuffleNeverRepeatsCurrentTrack() {
        let harness = Harness(randomIndex: { bound in bound - 1 })
        let tracks = makeTracks(3)
        harness.controller.setQueue(tracks, startAt: 0)
        harness.controller.setMode(.shuffle)
        harness.controller.play()

        for _ in 0..<5 {
            let before = harness.controller.currentIndex
            harness.engine.finish()
            #expect(harness.controller.currentIndex != before)
        }
    }

    @Test func shuffleWithSingleTrackReplaysIt() {
        let harness = Harness()
        let tracks = makeTracks(1)
        harness.controller.setQueue(tracks, startAt: 0)
        harness.controller.setMode(.shuffle)
        harness.controller.play()

        harness.engine.finish()

        #expect(harness.controller.currentIndex == 0)
        #expect(harness.controller.state == .playing)
        #expect(harness.engine.loadCount == 2)
    }

    @Test func explicitNextUsesShuffleSource() {
        let harness = Harness(randomIndex: { _ in 1 })
        let tracks = makeTracks(3)
        harness.controller.setQueue(tracks, startAt: 0)
        harness.controller.setMode(.shuffle)

        harness.controller.next()

        // 候选是 [1, 2]，随机源给 1，于是选中第 2 首。
        #expect(harness.controller.currentIndex == 2)
    }

    @Test func randomSourceOutOfRangeIsClamped() {
        let harness = Harness(randomIndex: { _ in 999 })
        let tracks = makeTracks(3)
        harness.controller.setQueue(tracks, startAt: 0)
        harness.controller.setMode(.shuffle)

        harness.controller.next()

        #expect(harness.controller.currentIndex == 2)
    }

    // MARK: - 失败

    @Test func engineFailureMovesStateToFailed() {
        let harness = Harness()
        harness.controller.setQueue(makeTracks(1), startAt: 0)
        harness.controller.play()

        harness.engine.fail(AudioEngineError.fileNotFound("/tmp/missing.m4a"))

        #expect(harness.controller.state == .failed("文件不存在：/tmp/missing.m4a"))
        #expect(harness.ticker.isRunning == false)
        #expect(harness.engine.calls.last == .stop)
        #expect(harness.recorder.states.last == .failed("文件不存在：/tmp/missing.m4a"))
    }

    @Test func loadFailureMovesStateToFailed() {
        let harness = Harness()
        harness.engine.loadError = AudioEngineError.unreadableFile("/tmp/broken.m4a")
        harness.controller.setQueue(makeTracks(1), startAt: 0)

        harness.controller.play()

        #expect(harness.controller.state == .failed("文件无法解码：/tmp/broken.m4a"))
        #expect(harness.engine.playCount == 0)
    }

    @Test func playAfterFailureRetriesFromScratch() {
        let harness = Harness()
        harness.controller.setQueue(makeTracks(1), startAt: 0)
        harness.engine.playError = AudioEngineError.engineStartFailed("模拟")
        harness.controller.play()
        #expect(harness.controller.state == .failed("音频引擎启动失败：模拟"))

        harness.engine.playError = nil
        harness.controller.play()

        #expect(harness.controller.state == .playing)
        #expect(harness.engine.loadCount == 2)
    }

    // MARK: - 进度与 seek

    @Test func seekClampsToValidRange() {
        let harness = Harness()
        let tracks = makeTracks(1, duration: 100)
        harness.controller.setQueue(tracks, startAt: 0)
        harness.controller.play()
        harness.recorder.reset()

        harness.controller.seek(to: 9999)
        #expect(harness.controller.progress.elapsed == 100)
        #expect(harness.engine.calls.last == .seek(100))

        harness.controller.seek(to: -10)
        #expect(harness.controller.progress.elapsed == 0)
        #expect(harness.engine.calls.last == .seek(0))

        harness.controller.seek(to: .nan)
        #expect(harness.controller.progress.elapsed == 0)

        harness.controller.seek(to: 30)
        #expect(harness.controller.progress.elapsed == 30)
        #expect(harness.engine.calls.last == .seek(30))
        #expect(harness.recorder.progressUpdates.last == PlaybackProgress(elapsed: 30, duration: 100))
    }

    @Test func seekBeforeLoadIsReplayedOnPlay() {
        let harness = Harness()
        let tracks = makeTracks(1, duration: 100)
        harness.controller.setQueue(tracks, startAt: 0)

        harness.controller.seek(to: 30)

        #expect(harness.controller.progress.elapsed == 30)
        #expect(harness.engine.calls.isEmpty)

        harness.controller.play()

        #expect(harness.engine.calls == [
            .load(tracks[0].fileURL),
            .seek(30),
            .play,
        ])
        #expect(harness.controller.state == .playing)
    }

    @Test func tickPublishesProgressOnlyWhenItChanges() {
        let harness = Harness()
        harness.controller.setQueue(makeTracks(1, duration: 100), startAt: 0)
        harness.controller.play()
        harness.engine.duration = 120
        harness.engine.currentTime = 12
        harness.recorder.reset()

        harness.ticker.fire()
        #expect(harness.recorder.progressUpdates == [PlaybackProgress(elapsed: 12, duration: 120)])

        // 进度没变就不重复广播，避免暂停或卡顿时界面白刷。
        harness.ticker.fire()
        #expect(harness.recorder.progressUpdates.count == 1)

        harness.engine.currentTime = 60
        harness.ticker.fire()
        #expect(harness.recorder.progressUpdates.count == 2)
        #expect(harness.controller.progress == PlaybackProgress(elapsed: 60, duration: 120))
    }

    @Test func tickIsIgnoredWhilePaused() {
        let harness = Harness()
        harness.controller.setQueue(makeTracks(1, duration: 100), startAt: 0)
        harness.controller.play()
        harness.controller.pause()
        harness.recorder.reset()

        harness.ticker.fire()

        #expect(harness.recorder.progressUpdates.isEmpty)
    }

    @Test func engineDurationWinsOverTrackMetadata() {
        let harness = Harness()
        harness.engine.durationOnLoad = 250
        harness.controller.setQueue(makeTracks(1, duration: 100), startAt: 0)

        harness.controller.play()

        #expect(harness.controller.progress.duration == 250)
    }

    // MARK: - 模式

    @Test func modeChangeIsBroadcastOnce() {
        let harness = Harness()

        harness.controller.setMode(.loopAll)
        harness.controller.setMode(.loopAll)
        harness.controller.setMode(.shuffle)

        #expect(harness.controller.mode == .shuffle)
        #expect(harness.recorder.modes == [.loopAll, .shuffle])
    }

    // MARK: - 停用

    @Test func shutdownStopsBroadcastingAndDetachesEngine() {
        let harness = Harness()
        harness.controller.setQueue(makeTracks(2), startAt: 0)
        harness.controller.play()

        harness.controller.shutdown()
        harness.recorder.reset()

        harness.ticker.fire()
        harness.engine.finish()
        harness.engine.fail(AudioEngineError.notLoaded)
        harness.controller.play()
        harness.controller.next()
        harness.controller.setMode(.loopAll)
        harness.controller.seek(to: 10)

        #expect(harness.recorder.events.isEmpty)
        #expect(harness.engine.onFinished == nil)
        #expect(harness.engine.onFailure == nil)
        #expect(harness.ticker.isRunning == false)
        #expect(harness.controller.currentIndex == 0)
        #expect(harness.controller.mode == .sequential)
    }
}
