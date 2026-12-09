import Foundation
import Testing
@testable import ProviderPlayback

/// 进度条、锁屏拖动条都直接用 `fraction`，所以它的边界必须钉死。
struct PlaybackProgressTests {
    @Test func fractionIsElapsedOverDuration() {
        let progress = PlaybackProgress(elapsed: 30, duration: 120)

        #expect(progress.fraction == 0.25)
    }

    @Test func unknownDurationYieldsZeroInsteadOfNaN() {
        let progress = PlaybackProgress(elapsed: 30, duration: 0)

        #expect(progress.fraction == 0)
    }

    @Test func negativeElapsedIsClampedToZero() {
        let progress = PlaybackProgress(elapsed: -5, duration: 120)

        #expect(progress.fraction == 0)
    }

    @Test func elapsedBeyondDurationIsClampedToOne() {
        let progress = PlaybackProgress(elapsed: 240, duration: 120)

        #expect(progress.fraction == 1)
    }

    @Test func defaultSnapshotIsEmpty() {
        let progress = PlaybackProgress()

        #expect(progress.elapsed == 0)
        #expect(progress.duration == 0)
        #expect(progress.fraction == 0)
    }
}

struct PlaybackModeTests {
    @Test func fourModesAreAvailable() {
        #expect(PlaybackMode.allCases.count == 4)
        #expect(PlaybackMode.allCases == [.sequential, .loopAll, .loopOne, .shuffle])
    }
}

struct PlaybackStateTests {
    @Test func failureCarriesItsReason() {
        #expect(PlaybackState.failed("文件不存在") == .failed("文件不存在"))
        #expect(PlaybackState.failed("文件不存在") != .failed("格式不支持"))
        #expect(PlaybackState.failed("文件不存在") != .idle)
    }
}
