import Testing
@testable import KitAudioEngine

@Suite struct AudioClockTests {
    @Test func clampKeepsValuesInsideTrack() {
        #expect(AudioClock.clamp(0, to: 10) == 0)
        #expect(AudioClock.clamp(4.5, to: 10) == 4.5)
        #expect(AudioClock.clamp(10, to: 10) == 10)
    }

    @Test func clampPushesOutOfRangeValuesToTheEdges() {
        #expect(AudioClock.clamp(-0.001, to: 10) == 0)
        #expect(AudioClock.clamp(10.001, to: 10) == 10)
        #expect(AudioClock.clamp(-.infinity, to: 10) == 0)
        #expect(AudioClock.clamp(.infinity, to: 10) == 10)
    }

    @Test func clampTreatsNaNAsStart() {
        #expect(AudioClock.clamp(.nan, to: 10) == 0)
    }

    @Test func clampCollapsesWhenDurationIsMissing() {
        #expect(AudioClock.clamp(5, to: 0) == 0)
        #expect(AudioClock.clamp(5, to: -1) == 0)
        #expect(AudioClock.clamp(5, to: .nan) == 0)
        #expect(AudioClock.clamp(5, to: .infinity) == 0)
    }

    @Test func initNormalizesAnchorIntoTrack() {
        #expect(AudioClock(anchorOffset: 99, duration: 10).anchorOffset == 10)
        #expect(AudioClock(anchorOffset: -3, duration: 10).anchorOffset == 0)
        #expect(AudioClock(anchorOffset: .nan, duration: 10).anchorOffset == 0)
        #expect(AudioClock(anchorOffset: 3, duration: 10).duration == 10)
    }

    @Test func idleTimeIsTheAnchor() {
        #expect(AudioClock(anchorOffset: 3, duration: 10).idleTime == 3)
    }

    @Test func elapsedAddsRenderedSamples() {
        let clock = AudioClock(anchorOffset: 2, duration: 10)
        #expect(clock.elapsed(sampleTime: 44_100, sampleRate: 44_100) == 3)
        #expect(clock.elapsed(sampleTime: 22_050, sampleRate: 44_100) == 2.5)
        #expect(clock.elapsed(sampleTime: 0, sampleRate: 44_100) == 2)
    }

    @Test func elapsedNeverLeavesTheTrack() {
        let clock = AudioClock(anchorOffset: 9, duration: 10)
        #expect(clock.elapsed(sampleTime: 441_000, sampleRate: 44_100) == 10)
        #expect(clock.elapsed(sampleTime: -4_410, sampleRate: 44_100) == 9)
    }

    @Test func elapsedFallsBackToAnchorWithoutUsableSampleRate() {
        let clock = AudioClock(anchorOffset: 2, duration: 10)
        #expect(clock.elapsed(sampleTime: 44_100, sampleRate: 0) == 2)
        #expect(clock.elapsed(sampleTime: 44_100, sampleRate: -44_100) == 2)
        #expect(clock.elapsed(sampleTime: 44_100, sampleRate: .nan) == 2)
    }

    @Test func clampedUsesTheClockDuration() {
        let clock = AudioClock(anchorOffset: 0, duration: 10)
        #expect(clock.clamped(11) == 10)
        #expect(clock.clamped(.nan) == 0)
    }

    @Test func frameConversionRoundsDownAndGuardsOverflow() {
        #expect(AudioClock.frames(for: 1, sampleRate: 44_100) == 44_100)
        #expect(AudioClock.frames(for: 0.5, sampleRate: 44_100) == 22_050)
        #expect(AudioClock.frames(for: 1, sampleRate: 0) == 0)
        #expect(AudioClock.frames(for: -1, sampleRate: 44_100) == 0)
        #expect(AudioClock.frames(for: .nan, sampleRate: 44_100) == 0)
        #expect(AudioClock.frames(for: .greatestFiniteMagnitude, sampleRate: 44_100) == Int64.max)
        #expect(AudioClock.frames(for: .infinity, sampleRate: 44_100) == Int64.max)
    }

    @Test func secondsConversionIgnoresNonsenseInput() {
        #expect(AudioClock.seconds(forFrames: 44_100, sampleRate: 44_100) == 1)
        #expect(AudioClock.seconds(forFrames: 0, sampleRate: 44_100) == 0)
        #expect(AudioClock.seconds(forFrames: -1, sampleRate: 44_100) == 0)
        #expect(AudioClock.seconds(forFrames: 44_100, sampleRate: 0) == 0)
    }

    @Test func segmentStaysInsideTheFile() {
        let segment = AudioClock.segment(from: 1, totalFrames: 88_200, sampleRate: 44_100)
        #expect(segment == AudioSegment(startFrame: 44_100, frameCount: 44_100))
    }

    @Test func segmentFromTheBeginningCoversEverything() {
        let segment = AudioClock.segment(from: 0, totalFrames: 88_200, sampleRate: 44_100)
        #expect(segment == AudioSegment(startFrame: 0, frameCount: 88_200))
    }

    @Test func segmentIsNilOnceTheAnchorReachesTheEnd() {
        #expect(AudioClock.segment(from: 2, totalFrames: 88_200, sampleRate: 44_100) == nil)
        #expect(AudioClock.segment(from: .infinity, totalFrames: 88_200, sampleRate: 44_100) == nil)
        #expect(AudioClock.segment(from: .nan, totalFrames: 88_200, sampleRate: 44_100) != nil)
    }

    @Test func segmentIsNilForUnusableFile() {
        #expect(AudioClock.segment(from: 0, totalFrames: 0, sampleRate: 44_100) == nil)
        #expect(AudioClock.segment(from: 0, totalFrames: -1, sampleRate: 44_100) == nil)
        #expect(AudioClock.segment(from: 0, totalFrames: 88_200, sampleRate: 0) == nil)
    }

    @Test func segmentNeverExceedsTheSchedulableFrameCount() {
        let totalFrames = AudioFormatValidator.maximumFrameCount + 1_000
        let segment = AudioClock.segment(from: 0, totalFrames: totalFrames, sampleRate: 44_100)
        #expect(segment?.frameCount == AudioFormatValidator.maximumFrameCount)
    }
}
