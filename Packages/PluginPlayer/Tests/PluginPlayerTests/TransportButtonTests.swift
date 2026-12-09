import ProviderPlayback
import Testing
@testable import PluginPlayer

@Test func eachModeHasItsOwnSymbolAndChineseLabel() {
    #expect(PlaybackMode.sequential.button.systemImage == "arrow.right.to.line")
    #expect(PlaybackMode.sequential.button.accessibilityLabel == "顺序播放")

    #expect(PlaybackMode.loopAll.button.systemImage == "repeat")
    #expect(PlaybackMode.loopAll.button.accessibilityLabel == "列表循环")

    #expect(PlaybackMode.loopOne.button.systemImage == "repeat.1")
    #expect(PlaybackMode.loopOne.button.accessibilityLabel == "单曲循环")

    #expect(PlaybackMode.shuffle.button.systemImage == "shuffle")
    #expect(PlaybackMode.shuffle.button.accessibilityLabel == "随机播放")
}

@Test func modeSymbolsAndLabelsAreAllDistinct() {
    let buttons = PlaybackMode.allCases.map(\.button)
    #expect(Set(buttons.map(\.systemImage)).count == PlaybackMode.allCases.count)
    #expect(Set(buttons.map(\.accessibilityLabel)).count == PlaybackMode.allCases.count)
}

@Test func transportButtonsCarryLabels() {
    #expect(TransportButton.previous.systemImage == "backward.fill")
    #expect(TransportButton.previous.accessibilityLabel == "上一首")
    #expect(TransportButton.next.systemImage == "forward.fill")
    #expect(TransportButton.next.accessibilityLabel == "下一首")
}
