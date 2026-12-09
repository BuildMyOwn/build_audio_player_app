import Testing
@testable import KitAudioEngine

@Suite struct AudioFormatValidatorTests {
    @Test func acceptsOrdinaryFormats() {
        #expect(AudioFormatValidator.rejection(channelCount: 1, sampleRate: 44_100, frameCount: 44_100) == nil)
        #expect(AudioFormatValidator.rejection(channelCount: 2, sampleRate: 48_000, frameCount: 96_000) == nil)
        #expect(AudioFormatValidator.rejection(channelCount: 32, sampleRate: 384_000, frameCount: 1) == nil)
        #expect(AudioFormatValidator.rejection(channelCount: 1, sampleRate: 3_000, frameCount: 1) == nil)
    }

    @Test func rejectsImpossibleChannelCount() {
        #expect(AudioFormatValidator.rejection(channelCount: 0, sampleRate: 44_100, frameCount: 44_100) != nil)
        #expect(AudioFormatValidator.rejection(channelCount: -1, sampleRate: 44_100, frameCount: 44_100) != nil)
        #expect(
            AudioFormatValidator.rejection(
                channelCount: AudioFormatValidator.maximumChannelCount + 1,
                sampleRate: 44_100,
                frameCount: 44_100
            ) != nil
        )
    }

    @Test func rejectsImpossibleSampleRate() {
        #expect(AudioFormatValidator.rejection(channelCount: 1, sampleRate: 0, frameCount: 44_100) != nil)
        #expect(AudioFormatValidator.rejection(channelCount: 1, sampleRate: -44_100, frameCount: 44_100) != nil)
        #expect(AudioFormatValidator.rejection(channelCount: 1, sampleRate: .nan, frameCount: 44_100) != nil)
        #expect(AudioFormatValidator.rejection(channelCount: 1, sampleRate: .infinity, frameCount: 44_100) != nil)
        #expect(AudioFormatValidator.rejection(channelCount: 1, sampleRate: 100, frameCount: 44_100) != nil)
        #expect(AudioFormatValidator.rejection(channelCount: 1, sampleRate: 1_000_000, frameCount: 44_100) != nil)
    }

    @Test func rejectsEmptyFile() {
        #expect(AudioFormatValidator.rejection(channelCount: 1, sampleRate: 44_100, frameCount: 0) != nil)
        #expect(AudioFormatValidator.rejection(channelCount: 1, sampleRate: 44_100, frameCount: -1) != nil)
    }

    @Test func rejectsFilesTooLongForOneSegment() {
        #expect(
            AudioFormatValidator.rejection(
                channelCount: 1,
                sampleRate: 44_100,
                frameCount: AudioFormatValidator.maximumFrameCount + 1
            ) != nil
        )
    }

    @Test func validatePassesForOrdinaryFormat() throws {
        try AudioFormatValidator.validate(
            channelCount: 2,
            sampleRate: 48_000,
            frameCount: 48_000,
            name: "silence.wav"
        )
    }

    @Test func validateThrowsUnsupportedFormatWithTheReason() {
        #expect(throws: AudioEngineError.self) {
            try AudioFormatValidator.validate(
                channelCount: 0,
                sampleRate: 44_100,
                frameCount: 44_100,
                name: "silence.wav"
            )
        }
    }

    @Test func validateKeepsTheFileNameInTheMessage() {
        do {
            try AudioFormatValidator.validate(
                channelCount: 1,
                sampleRate: 44_100,
                frameCount: 0,
                name: "silence.wav"
            )
            Issue.record("期望抛出 unsupportedFormat")
        } catch let error as AudioEngineError {
            guard case let .unsupportedFormat(message) = error else {
                Issue.record("期望 unsupportedFormat，实际是 \(error)")
                return
            }
            #expect(message.contains("silence.wav"))
        } catch {
            Issue.record("抛出了意料之外的错误：\(error)")
        }
    }
}
