import Foundation
import KitPluginRuntime
import ProviderLibrary
import Testing
@testable import PluginLibrary

@MainActor
@Test func scanningMissingDirectoryReturnsNothing() async {
    let missing = FileManager.default.temporaryDirectory
        .appendingPathComponent("PluginLibraryMissing-\(UUID().uuidString)", isDirectory: true)

    let tracks = await LibraryImporter().scan(missing)

    #expect(tracks.isEmpty)
}

@MainActor
@Test func scanningSkipsNonAudioFiles() async throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    try Data("hello".utf8).write(to: directory.appendingPathComponent("notes.txt"))
    try Data("hello".utf8).write(to: directory.appendingPathComponent("cover.png"))

    let tracks = await LibraryImporter().scan(directory)

    #expect(tracks.isEmpty)
}

@MainActor
@Test func extensionMatchingIgnoresCaseAndCoversSubdirectories() async throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let nested = directory.appendingPathComponent("Album", isDirectory: true)
    try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
    try writeSilentWav(at: directory.appendingPathComponent("upper.WAV"))
    try writeSilentWav(at: nested.appendingPathComponent("nested.wav"))

    let titles = await LibraryImporter().scan(directory).map(\.title)

    #expect(titles == ["nested", "upper"])
}

@MainActor
@Test func unreadableAudioFallsBackToFileName() async throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent("My Song.mp3")
    try Data("this is not audio at all".utf8).write(to: url)

    let tracks = await LibraryImporter().scan(directory)
    let track = try #require(tracks.first)

    #expect(tracks.count == 1)
    #expect(track.title == "My Song")
    #expect(track.artist.isEmpty)
    #expect(track.album.isEmpty)
    #expect(track.duration == 0)
    #expect(track.artworkData == nil)
}

@MainActor
@Test func readsDurationFromRealAudioFile() async throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    try writeSilentWav(at: directory.appendingPathComponent("silence.wav"), seconds: 1)

    let tracks = await LibraryImporter().scan(directory)
    let track = try #require(tracks.first)

    #expect(track.title == "silence")
    #expect(track.duration > 0.5)
}

@MainActor
@Test func rescanningDirectoryDoesNotDuplicateRows() async throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    try writeSilentWav(at: directory.appendingPathComponent("once.wav"))
    let store = try LibraryStore(inMemory: EventBus())
    let importer = LibraryImporter()

    for track in await importer.scan(directory) {
        try store.add(track)
    }
    for track in await importer.scan(directory) {
        try store.add(track)
    }

    let count = try store.allTracks().count
    #expect(count == 1)
}
