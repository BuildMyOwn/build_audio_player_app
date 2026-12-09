import Foundation
import KitPluginRuntime
import ProviderLibrary
import Testing
@testable import PluginLibrary

@MainActor
private func makeContext(
    storage: StorageConfiguration = StorageConfiguration(location: .inMemory, directoryName: "Unused")
) -> PluginContext {
    PluginContext(
        services: ServiceRegistry(),
        events: EventBus(),
        theme: .default,
        storage: storage
    )
}

@MainActor
@Test func pluginIdIsLibrary() {
    #expect(LibraryPlugin.id == PluginID.library)
}

@MainActor
@Test func activateRegistersLibraryCapability() throws {
    let context = makeContext()
    let plugin = LibraryPlugin()

    plugin.activate(in: context)

    #expect(plugin.activationError == nil)
    #expect(context.services.contains(LibraryProviding.self))

    let library = try context.services.require(LibraryProviding.self)
    try library.add(
        Track(title: "Song", artist: "", duration: 1, fileURL: URL(fileURLWithPath: "/tmp/song.mp3"))
    )
    let count = try library.allTracks().count
    #expect(count == 1)
}

@MainActor
@Test func deactivateUnregistersLibraryCapability() throws {
    let context = makeContext()
    let plugin = LibraryPlugin()
    plugin.activate(in: context)
    #expect(context.services.contains(LibraryProviding.self))

    plugin.deactivate()

    #expect(!context.services.contains(LibraryProviding.self))
    #expect(throws: PluginError.self) {
        try context.services.require(LibraryProviding.self)
    }
}

@MainActor
@Test func makeViewWorksBeforeAndAfterActivation() {
    let plugin = LibraryPlugin()

    // 未激活时也要交得出视图，宿主不会因为拿不到视图而崩。
    _ = plugin.makeView()

    let context = makeContext()
    plugin.activate(in: context)
    _ = plugin.makeView()
    plugin.deactivate()
}

@MainActor
@Test func activationImportsAudioFromStorageDirectory() async throws {
    let storage = StorageConfiguration(
        location: .applicationSupport,
        directoryName: "PluginLibraryTests-\(UUID().uuidString)"
    )
    let directory = try #require(try storage.resolveDirectory())
    defer { try? FileManager.default.removeItem(at: directory) }
    try writeSilentWav(at: directory.appendingPathComponent("first.wav"), seconds: 1)

    let context = makeContext(storage: storage)
    let plugin = LibraryPlugin()
    plugin.activate(in: context)
    defer { plugin.deactivate() }

    let library = try context.services.require(LibraryProviding.self)
    // 首次导入是异步的：轮询到有数据为止，超过期限就说明装配有问题。
    let deadline = Date().addingTimeInterval(20)
    while Date() < deadline, (try? library.allTracks().isEmpty) ?? true {
        try await Task.sleep(for: .milliseconds(50))
    }

    let tracks = try library.allTracks()
    #expect(tracks.map(\.title) == ["first"])
    #expect(tracks.first?.duration ?? 0 > 0.5)
}
