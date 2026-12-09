import Foundation
import KitPluginRuntime

/// 一首歌的领域模型。播放、曲库、锁屏三个插件都靠它对话，所以它必须是无状态的纯值。
public struct Track: Identifiable, Hashable, Sendable, Codable {
    public let id: UUID
    public var title: String
    public var artist: String
    public var album: String
    public var duration: TimeInterval
    public var fileURL: URL
    public var artworkData: Data?

    public init(
        id: UUID = UUID(),
        title: String,
        artist: String,
        album: String = "",
        duration: TimeInterval,
        fileURL: URL,
        artworkData: Data? = nil
    ) {
        self.id = id
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.fileURL = fileURL
        self.artworkData = artworkData
    }
}

/// 曲库能力契约。列表插件只认这个协议，不认背后是文件、数据库还是网络。
@MainActor
public protocol LibraryProviding: AnyObject {
    func allTracks() throws -> [Track]
    func add(_ track: Track) throws
    func remove(id: UUID) throws
    func search(_ query: String) throws -> [Track]
}

/// 曲库变化事件。增删改之后由实现方广播，列表插件收到后刷新。
public enum LibraryEvent: PluginEvent {
    case libraryChanged([Track])
}
