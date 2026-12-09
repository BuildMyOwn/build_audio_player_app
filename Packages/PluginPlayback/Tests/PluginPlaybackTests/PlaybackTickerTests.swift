import Foundation
import Testing
@testable import PluginPlayback

@MainActor
final class TickCounter {
    private(set) var count = 0
    func bump() { count += 1 }
}

@Suite(.serialized)
@MainActor
struct PlaybackTickerTests {
    /// 默认节拍器必须在没有 RunLoop 的命令行环境里也能触发，否则 `swift test` 之外的场景无从验证，
    /// 课程里「用 Task 而不是 Timer」的结论也就站不住。
    @Test(.timeLimit(.minutes(1)))
    func systemTickerFiresWithoutRunLoop() async {
        let counter = TickCounter()
        let ticker = SystemPlaybackTicker()
        ticker.start { counter.bump() }

        try? await Task.sleep(for: .milliseconds(800))
        ticker.stop()

        #expect(counter.count >= 2)
    }

    @Test(.timeLimit(.minutes(1)))
    func systemTickerStopsFiring() async {
        let counter = TickCounter()
        let ticker = SystemPlaybackTicker()
        ticker.start { counter.bump() }

        try? await Task.sleep(for: .milliseconds(400))
        ticker.stop()
        let afterStop = counter.count
        try? await Task.sleep(for: .milliseconds(400))

        #expect(counter.count == afterStop)
    }

    @Test func restartReplacesPreviousLoop() async {
        let counter = TickCounter()
        let ticker = SystemPlaybackTicker()

        ticker.start { counter.bump() }
        ticker.start { counter.bump() }
        try? await Task.sleep(for: .milliseconds(600))
        ticker.stop()

        // 旧循环必须被取消，否则两套回调会同时跑，事件频率直接翻倍。
        #expect(counter.count <= 4)
    }
}
