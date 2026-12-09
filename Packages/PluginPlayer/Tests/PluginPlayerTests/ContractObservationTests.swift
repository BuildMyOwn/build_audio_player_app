import Foundation
import Observation
import ProviderPlayback
import Testing
@testable import PluginPlayer

/// 视图持有的是 `any PlaybackControlling`，不是具体实现。
/// 这里确认一件事：通过契约类型读属性，Observation 的依赖登记照样生效——否则界面永远不刷新。
@MainActor
@Test func stateReadThroughContractIsStillObserved() {
    let stub = StubPlaybackController()
    let recorder = ChangeRecorder()

    withObservationTracking {
        _ = (stub as any PlaybackControlling).state
    } onChange: {
        recorder.record()
    }

    stub.state = .playing
    #expect(recorder.didRecord)
}

/// 观察回调可能在任意线程触发，用锁保护一下计数。
private final class ChangeRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    var didRecord: Bool {
        lock.withLock { count > 0 }
    }

    func record() {
        lock.withLock { count += 1 }
    }
}
