import Foundation
import ProviderLibrary
import SwiftData

/// 曲库在数据库里的一行。
///
/// 为什么不直接拿 `Track` 当 `@Model`：
/// 1. `Track` 是 struct，值类型没有稳定身份，SwiftData 只能托管 `PersistentModel`（引用类型），
///    上下文没法追踪它的插入与删除；
/// 2. `Track` 是播放、曲库、锁屏三个插件共用的契约，让它继承持久化框架会把存储细节
///    泄漏给所有使用方，以后换存储实现就得改契约。
/// 所以持久化只认 `TrackRecord`，进出库时再和 `Track` 互转。
@Model
public final class TrackRecord {
    public var id: UUID
    public var title: String
    public var artist: String
    public var album: String
    public var duration: TimeInterval

    /// 文件地址的字符串形式。URL 交给 SwiftData 要走 transformable，
    /// 存字符串才能进谓词、去重时才能直接比较。
    public var fileURLString: String

    /// 封面单独外置：一张封面动辄几百 KB，混在行里会让每次查询都搬运大块数据。
    @Attribute(.externalStorage)
    public var artworkData: Data?

    public init(
        id: UUID,
        title: String,
        artist: String,
        album: String,
        duration: TimeInterval,
        fileURLString: String,
        artworkData: Data? = nil
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.fileURLString = fileURLString
        self.artworkData = artworkData
    }

    public convenience init(track: Track) {
        self.init(
            id: track.id,
            title: track.title,
            artist: track.artist,
            album: track.album,
            duration: track.duration,
            fileURLString: Self.storageKey(for: track.fileURL),
            artworkData: track.artworkData
        )
    }

    /// 地址的规范化形式，去重与读取都以它为准。
    ///
    /// 同一个文件在 macOS 上可能以 `/var/...` 和 `/private/var/...` 两种路径出现
    /// （`/var` 是符号链接），按原始字符串比较会把同一首歌当成两首。
    public static func storageKey(for url: URL) -> String {
        url.resolvingSymlinksInPath().standardizedFileURL.absoluteString
    }

    /// 还原成领域模型。`id` 原样带出，调用方才能用同一个 `id` 删除。
    public var track: Track {
        Track(
            id: id,
            title: title,
            artist: artist,
            album: album,
            duration: duration,
            fileURL: URL(string: fileURLString) ?? URL(fileURLWithPath: fileURLString),
            artworkData: artworkData
        )
    }
}
