import Foundation
import Testing
@testable import KitAudioEngine

/// 只验证不依赖实时渲染的行为：加载、报错、夹紧、未播放时的读数。
/// 真正出声的路径（引擎启动、播完回调）在无头环境里不稳定，不进测试。
@MainActor
@Suite struct AudioEngineTests {
    @Test func loadReportsDurationOfTheFile() throws {
        let file = try TemporaryAudioFile(seconds: 1)
        let engine = AudioEngine()

        try engine.load(url: file.url)

        #expect(abs(engine.duration - 1) < 0.001)
        #expect(engine.isPlaying == false)
        #expect(engine.currentTime == 0)
    }

    @Test func loadKeepsDurationForOtherFormats() throws {
        let mono = try TemporaryAudioFile(sampleRate: 44_100, channels: 1, seconds: 1)
        let stereo = try TemporaryAudioFile(sampleRate: 48_000, channels: 2, seconds: 2)
        let engine = AudioEngine()

        try engine.load(url: mono.url)
        #expect(abs(engine.duration - 1) < 0.001)

        // 重复加载要断开旧连接再用新格式接回去，否则第二次 connect 会抛异常。
        try engine.load(url: stereo.url)
        #expect(abs(engine.duration - 2) < 0.001)
        #expect(engine.currentTime == 0)
    }

    @Test func loadingTwiceInARowKeepsTheLatestFile() throws {
        let file = try TemporaryAudioFile(seconds: 1)
        let engine = AudioEngine()

        try engine.load(url: file.url)
        try engine.load(url: file.url)

        #expect(abs(engine.duration - 1) < 0.001)
    }

    @Test func loadingMissingFileThrowsFileNotFound() {
        let engine = AudioEngine()
        let missing = FileManager.default.temporaryDirectory
            .appendingPathComponent("definitely-missing-\(UUID().uuidString).wav")

        #expect(throws: AudioEngineError.fileNotFound(missing.path)) {
            try engine.load(url: missing)
        }
    }

    @Test func loadingGarbageThrowsUnreadableFile() throws {
        let engine = AudioEngine()
        let broken = try TemporaryAudioFile.makeUnreadableFile()
        defer { try? FileManager.default.removeItem(at: broken.deletingLastPathComponent()) }

        #expect(throws: AudioEngineError.unreadableFile(broken.path)) {
            try engine.load(url: broken)
        }
    }

    @Test func durationIsZeroBeforeAnythingIsLoaded() {
        let engine = AudioEngine()

        #expect(engine.duration == 0)
        #expect(engine.currentTime == 0)
    }

    @Test func currentTimeEqualsAnchorWhenNotPlaying() throws {
        let file = try TemporaryAudioFile(seconds: 1)
        let engine = AudioEngine()
        try engine.load(url: file.url)

        #expect(engine.currentTime == 0)

        try engine.seek(to: 0.4)
        #expect(abs(engine.currentTime - 0.4) < 0.000_001)

        engine.stop()
        #expect(engine.currentTime == 0)
    }

    @Test func seekClampsToTheTrack() throws {
        let file = try TemporaryAudioFile(seconds: 1)
        let engine = AudioEngine()
        try engine.load(url: file.url)

        try engine.seek(to: -5)
        #expect(engine.currentTime == 0)

        try engine.seek(to: 99)
        #expect(engine.currentTime == engine.duration)

        try engine.seek(to: .nan)
        #expect(engine.currentTime == 0)

        try engine.seek(to: .infinity)
        #expect(engine.currentTime == engine.duration)

        try engine.seek(to: -.infinity)
        #expect(engine.currentTime == 0)
    }

    @Test func repeatedSeekAndStopAreSafe() throws {
        let file = try TemporaryAudioFile(seconds: 1)
        let engine = AudioEngine()
        try engine.load(url: file.url)

        try engine.seek(to: 0.2)
        try engine.seek(to: 0.6)
        #expect(abs(engine.currentTime - 0.6) < 0.000_001)

        engine.stop()
        engine.stop()
        #expect(engine.currentTime == 0)
        #expect(engine.isPlaying == false)
    }

    @Test func pauseAndStopWithoutPlaybackAreNoOps() throws {
        let file = try TemporaryAudioFile(seconds: 1)
        let engine = AudioEngine()
        try engine.load(url: file.url)

        engine.pause()
        engine.stop()

        #expect(engine.isPlaying == false)
        #expect(engine.currentTime == 0)
    }

    @Test func playingWithoutLoadingThrowsNotLoaded() {
        let engine = AudioEngine()

        #expect(throws: AudioEngineError.notLoaded) {
            try engine.play()
        }
        #expect(throws: AudioEngineError.notLoaded) {
            try engine.resume()
        }
        #expect(throws: AudioEngineError.notLoaded) {
            try engine.seek(to: 1)
        }
    }

    @Test func failedLoadLeavesTheEngineUsable() throws {
        let engine = AudioEngine()
        let missing = FileManager.default.temporaryDirectory
            .appendingPathComponent("definitely-missing-\(UUID().uuidString).wav")

        #expect(throws: AudioEngineError.self) {
            try engine.load(url: missing)
        }

        #expect(engine.duration == 0)
        #expect(engine.currentTime == 0)
        #expect(engine.isPlaying == false)
    }
}
