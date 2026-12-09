import Foundation
import KitPluginRuntime
import ProviderLibrary
import Testing
@testable import PluginLibrary

@MainActor
private func makeStore() throws -> (store: LibraryStore, events: EventBus) {
    let events = EventBus()
    return (try LibraryStore(inMemory: events), events)
}

private func makeTrack(
    title: String,
    artist: String = "",
    album: String = "",
    path: String
) -> Track {
    Track(
        title: title,
        artist: artist,
        album: album,
        duration: 187,
        fileURL: URL(fileURLWithPath: path)
    )
}

@MainActor
@Test func addsAndReadsBackTracks() throws {
    let (store, _) = try makeStore()
    let track = makeTrack(title: "Alpha", artist: "Ann", path: "/tmp/alpha.mp3")

    try store.add(track)

    let all = try store.allTracks()
    #expect(all.count == 1)
    #expect(all.first?.id == track.id)
    #expect(all.first?.title == "Alpha")
    #expect(all.first?.artist == "Ann")
    #expect(all.first?.duration == 187)
}

@MainActor
@Test func removesTrackById() throws {
    let (store, _) = try makeStore()
    let keep = makeTrack(title: "Keep", path: "/tmp/keep.mp3")
    let drop = makeTrack(title: "Drop", path: "/tmp/drop.mp3")
    try store.add(keep)
    try store.add(drop)

    try store.remove(id: drop.id)

    let all = try store.allTracks()
    #expect(all.map(\.title) == ["Keep"])
}

@MainActor
@Test func removingUnknownIdThrows() throws {
    let (store, _) = try makeStore()
    let missing = UUID()

    #expect(throws: LibraryStoreError.trackNotFound(missing)) {
        try store.remove(id: missing)
    }
}

@MainActor
@Test func searchIsCaseInsensitiveAcrossTitleArtistAlbum() throws {
    let (store, _) = try makeStore()
    try store.add(makeTrack(title: "Blue Train", artist: "Coltrane", album: "Blue", path: "/tmp/1.mp3"))
    try store.add(makeTrack(title: "So What", artist: "Miles", album: "Kind Of Blue", path: "/tmp/2.mp3"))
    try store.add(makeTrack(title: "Naima", artist: "Coltrane", album: "Giant Steps", path: "/tmp/3.mp3"))

    let byTitle = try store.search("BLUE").map(\.title)
    let byArtist = try store.search("coltrane").map(\.title)
    let byAlbum = try store.search("kind of").map(\.title)
    let missing = try store.search("不存在")
    // 空搜索词等于不过滤，搜索框清空后要回到完整列表。
    let blank = try store.search("   ")

    #expect(byTitle == ["Blue Train", "So What"])
    #expect(byArtist == ["Blue Train", "Naima"])
    #expect(byAlbum == ["So What"])
    #expect(missing.isEmpty)
    #expect(blank.count == 3)
}

@MainActor
@Test func importingSameFileTwiceKeepsOneRow() throws {
    let (store, events) = try makeStore()
    let first = makeTrack(title: "Song", path: "/tmp/song.mp3")
    // 同一个文件再导入一次：即使标题变了也只认文件地址。
    let second = makeTrack(title: "Song（重命名）", path: "/tmp/song.mp3")

    var broadcasts = 0
    // 凭证要自己留到作用域结束：`EventBus` 只弱引用它，一丢监听就失效。
    let handle = events.observe(LibraryEvent.self) { _ in broadcasts += 1 }
    defer { handle.cancel() }

    try store.add(first)
    try store.add(second)

    let all = try store.allTracks()
    #expect(all.count == 1)
    #expect(all.first?.title == "Song")
    // 去重不算写入，所以只广播了一次。
    #expect(broadcasts == 1)
}

@MainActor
@Test func importingSameFileThroughSymlinkedPathStillDeduplicates() throws {
    let (store, _) = try makeStore()
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("PluginLibraryDedup-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let real = directory.appendingPathComponent("real.mp3")
    let link = directory.appendingPathComponent("link.mp3")
    try Data("x".utf8).write(to: real)
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: real)

    try store.add(makeTrack(title: "A", path: real.path))
    try store.add(makeTrack(title: "B", path: link.path))

    let all = try store.allTracks()
    #expect(all.count == 1)
}

@MainActor
@Test func everyWriteBroadcastsFullSnapshot() throws {
    let (store, events) = try makeStore()
    var received: [[Track]] = []
    // 凭证要自己留到作用域结束：`EventBus` 只弱引用它，一丢监听就失效。
    let handle = events.observe(LibraryEvent.self) { event in
        guard case let .libraryChanged(tracks) = event else { return }
        received.append(tracks)
    }
    defer { handle.cancel() }

    let first = makeTrack(title: "First", path: "/tmp/first.mp3")
    let second = makeTrack(title: "Second", path: "/tmp/second.mp3")
    try store.add(first)
    try store.add(second)
    try store.remove(id: first.id)

    #expect(received.map { $0.map(\.title) } == [["First"], ["First", "Second"], ["Second"]])
}

@MainActor
@Test func diskContainerKeepsTracksAcrossStores() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("PluginLibraryDisk-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let first = try LibraryStore(directory: directory, events: EventBus())
    try first.add(makeTrack(title: "Persisted", path: "/tmp/persisted.mp3"))

    // 换一个新实例重新打开同一个文件：读得到说明确实落盘了。
    let reopened = try LibraryStore(directory: directory, events: EventBus())
    let titles = try reopened.allTracks().map(\.title)
    #expect(titles == ["Persisted"])
}

@MainActor
@Test func storageConfigurationPicksContainerByLocation() throws {
    let store = try LibraryStore(
        storage: StorageConfiguration(location: .inMemory, directoryName: "Unused"),
        events: EventBus()
    )
    try store.add(makeTrack(title: "Memory", path: "/tmp/memory.mp3"))

    let count = try store.allTracks().count
    #expect(count == 1)
}
