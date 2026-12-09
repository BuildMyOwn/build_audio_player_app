import Foundation
import Testing
@testable import ProviderLibrary

/// `Track` 是跨插件传递的值快照：能编码、能比较、不带任何行为。
struct TrackTests {
    private func sample() -> Track {
        Track(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            title: "晨光",
            artist: "示例乐队",
            album: "第一张",
            duration: 12,
            fileURL: URL(fileURLWithPath: "/tmp/01-morning-light.wav"),
            artworkData: Data([0x01, 0x02, 0x03])
        )
    }

    @Test func codableRoundTripKeepsEveryField() throws {
        let original = sample()

        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(Track.self, from: data)

        #expect(decoded == original)
        #expect(decoded.id == original.id)
        #expect(decoded.fileURL == original.fileURL)
        #expect(decoded.artworkData == original.artworkData)
    }

    @Test func artworkIsOptional() throws {
        var track = sample()
        track.artworkData = nil

        let decoded = try JSONDecoder().decode(Track.self, from: JSONEncoder().encode(track))

        #expect(decoded.artworkData == nil)
    }

    @Test func equalityComparesEveryField() {
        let original = sample()
        var renamed = original
        renamed.title = "夜车"

        #expect(original != renamed)
        #expect(original == sample())
    }

    @Test func defaultIdentifierIsUniquePerTrack() {
        let first = Track(title: "A", artist: "B", duration: 1, fileURL: URL(fileURLWithPath: "/tmp/a.wav"))
        let second = Track(title: "A", artist: "B", duration: 1, fileURL: URL(fileURLWithPath: "/tmp/a.wav"))

        #expect(first.id != second.id)
    }

    @Test func libraryEventCarriesTheWholeSnapshot() {
        let tracks = [sample()]
        let event = LibraryEvent.libraryChanged(tracks)

        guard case let .libraryChanged(payload) = event else {
            Issue.record("事件载荷形态不对")
            return
        }
        #expect(payload == tracks)
    }
}
