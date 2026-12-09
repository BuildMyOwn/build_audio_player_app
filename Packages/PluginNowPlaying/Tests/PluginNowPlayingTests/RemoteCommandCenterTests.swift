import Foundation
import Testing
@testable import PluginNowPlaying

@Test @MainActor func commandsMapToPlaybackController() {
    let controller = FakePlaybackController()
    let center = RemoteCommandCenter()
    center.activate(with: controller)

    #expect(center.receive(.play) == .success)
    #expect(center.receive(.pause) == .success)
    #expect(center.receive(.togglePlayPause) == .success)
    #expect(center.receive(.nextTrack) == .success)
    #expect(center.receive(.previousTrack) == .success)

    #expect(controller.calls == ["play", "pause", "togglePlayPause", "next", "previous"])
}

@Test @MainActor func changePlaybackPositionSeeksToRequestedTime() {
    let controller = FakePlaybackController()
    let center = RemoteCommandCenter()
    center.activate(with: controller)

    #expect(center.receive(.changePlaybackPosition(87.5)) == .success)
    #expect(controller.seekTargets == [87.5])
    #expect(controller.calls == ["seek"])
}

@Test @MainActor func commandsDoNothingAfterDeactivate() {
    let controller = FakePlaybackController()
    let center = RemoteCommandCenter()
    center.activate(with: controller)
    _ = center.receive(.play)
    center.deactivate()

    #expect(center.receive(.play) == .commandFailed)
    #expect(center.receive(.changePlaybackPosition(10)) == .commandFailed)
    #expect(controller.calls == ["play"])
    #expect(controller.seekTargets.isEmpty)
}

@Test @MainActor func reactivatingRestoresCommandHandling() {
    let controller = FakePlaybackController()
    let center = RemoteCommandCenter()
    center.activate(with: controller)
    center.deactivate()
    center.activate(with: controller)

    #expect(center.receive(.play) == .success)
    #expect(controller.calls == ["play"])
}

@Test @MainActor func commandsFailWithoutActivation() {
    let center = RemoteCommandCenter()

    #expect(center.receive(.play) == .commandFailed)
}
