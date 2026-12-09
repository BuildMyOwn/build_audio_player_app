import Foundation
import KitPluginRuntime
import ProviderLibrary
import SwiftData

public enum LibraryStoreError: Error, Equatable, CustomStringConvertible {
    case trackNotFound(UUID)

    public var description: String {
        switch self {
        case let .trackNotFound(id):
            return "曲库里没有这首歌：\(id)"
        }
    }
}

/// 曲库能力的 SwiftData 实现。对外只暴露 `LibraryProviding`，调用方不需要知道背后是数据库。
@MainActor
public final class LibraryStore: LibraryProviding {
    private let container: ModelContainer
    private let context: ModelContext
    private let events: EventBus

    /// 磁盘容器。数据库文件放在宿主给的目录里，进程重启后曲库还在。
    public init(directory: URL, events: EventBus) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let schema = Schema([TrackRecord.self])
        let configuration = ModelConfiguration(
            "Library",
            schema: schema,
            url: directory.appendingPathComponent("Library.store")
        )
        container = try ModelContainer(for: schema, configurations: configuration)
        context = ModelContext(container)
        // 关掉自动保存：写操作后立刻手动落盘再广播，监听方拿到的快照才一定等于已保存的数据。
        context.autosaveEnabled = false
        self.events = events
    }

    /// 内存容器。测试用，数据随进程消失，不会污染用户磁盘。
    public init(inMemory events: EventBus) throws {
        let schema = Schema([TrackRecord.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        container = try ModelContainer(for: schema, configurations: configuration)
        context = ModelContext(container)
        context.autosaveEnabled = false
        self.events = events
    }

    /// 按宿主的存储配置建库：`.inMemory` 用内存容器，其余落盘到 `resolveDirectory()` 给的目录。
    public convenience init(storage: StorageConfiguration, events: EventBus) throws {
        if let directory = try storage.resolveDirectory() {
            try self.init(directory: directory, events: events)
        } else {
            try self.init(inMemory: events)
        }
    }

    public func allTracks() throws -> [Track] {
        try fetchRecords().map(\.track)
    }

    public func add(_ track: Track) throws {
        let key = TrackRecord.storageKey(for: track.fileURL)
        let duplicated = try context.fetch(
            FetchDescriptor<TrackRecord>(predicate: #Predicate { $0.fileURLString == key })
        )
        // 同一个文件再导入一次不算写入：既不插行也不广播，
        // 否则重复扫描会把界面刷一遍却什么都没变。
        guard duplicated.isEmpty else { return }

        context.insert(TrackRecord(track: track))
        try context.save()
        try broadcast()
    }

    public func remove(id: UUID) throws {
        let matched = try context.fetch(
            FetchDescriptor<TrackRecord>(predicate: #Predicate { $0.id == id })
        )
        guard let record = matched.first else {
            throw LibraryStoreError.trackNotFound(id)
        }

        context.delete(record)
        try context.save()
        try broadcast()
    }

    public func search(_ query: String) throws -> [Track] {
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines)
        // 空搜索词按「不过滤」处理：搜索框清空时界面应该回到完整列表。
        guard !keyword.isEmpty else { return try allTracks() }

        // 匹配放在内存里做：`#Predicate` 的字符串匹配最终落到 SQLite，
        // 大小写与变音符的处理跟着系统 collation 走，跨平台行为不一致；
        // 本地曲库规模有限，取回后用 Foundation 匹配更可控。
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        return try fetchRecords()
            .filter { record in
                record.title.range(of: keyword, options: options) != nil
                    || record.artist.range(of: keyword, options: options) != nil
                    || record.album.range(of: keyword, options: options) != nil
            }
            .map(\.track)
    }

    private func fetchRecords() throws -> [TrackRecord] {
        let records = try context.fetch(FetchDescriptor<TrackRecord>())
        // SQLite 的返回顺序不保证稳定，取回后自己排；同标题时用 id 兜底，
        // 否则列表每次刷新都可能换位置。
        return records.sorted { lhs, rhs in
            let byTitle = lhs.title.localizedCaseInsensitiveCompare(rhs.title)
            guard byTitle == .orderedSame else { return byTitle == .orderedAscending }
            return lhs.id.uuidString < rhs.id.uuidString
        }
    }

    private func broadcast() throws {
        events.send(LibraryEvent.libraryChanged(try allTracks()))
    }
}
