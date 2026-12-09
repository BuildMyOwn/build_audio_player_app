import Foundation
import Observation
import ProviderLibrary
import ProviderPlayback

/// 假的播放能力。实现契约的最小动作集合，用来验证插件的装配与释放行为。
@MainActor
@Observable
final class StubPlaybackController: PlaybackControlling {
    var state: PlaybackState = .idle
    var currentTrack: Track?
    var progress = PlaybackProgress()
    var mode: PlaybackMode = .sequential
    var queue: [Track] = []

    func setQueue(_ tracks: [Track], startAt index: Int) {
        queue = tracks
        currentTrack = tracks.indices.contains(index) ? tracks[index] : nil
    }

    func play() {
        state = .playing
    }

    func pause() {
        state = .paused
    }

    func togglePlayPause() {
        state = state == .playing ? .paused : .playing
    }

    func stop() {
        state = .idle
    }

    func seek(to elapsed: TimeInterval) {
        progress.elapsed = elapsed
    }

    func next() {}

    func previous() {}

    func setMode(_ mode: PlaybackMode) {
        self.mode = mode
    }
}
