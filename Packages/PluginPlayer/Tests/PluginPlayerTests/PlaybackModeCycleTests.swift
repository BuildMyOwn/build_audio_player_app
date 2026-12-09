import ProviderPlayback
import Testing
@testable import PluginPlayer

@Test func modeCyclesInFixedOrder() {
    #expect(PlaybackMode.sequential.next == .loopAll)
    #expect(PlaybackMode.loopAll.next == .loopOne)
    #expect(PlaybackMode.loopOne.next == .shuffle)
    #expect(PlaybackMode.shuffle.next == .sequential)
}

@Test func cycleIsClosedForEveryMode() {
    for mode in PlaybackMode.allCases {
        var current = mode
        for _ in PlaybackMode.allCases {
            current = current.next
        }
        #expect(current == mode)
    }
}

@Test func cycleNeverStaysOnSameMode() {
    for mode in PlaybackMode.allCases {
        #expect(mode.next != mode)
    }
}
