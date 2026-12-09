import AVFoundation
import Foundation
import ProviderLibrary

/// 把磁盘上的音频文件变成 `Track`。
@MainActor
public struct LibraryImporter {
    public static let supportedExtensions: Set<String> = ["mp3", "m4a", "wav", "flac", "aiff"]

    private let fileManager: FileManager

    public init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
    }

    /// 扫一个目录（含子目录）下的音频文件。
    ///
    /// 目录不存在返回空数组而不是抛错：首次启动时目录可能还没建出来，
    /// 「没有音频」本来就是合法状态，不该让插件激活失败。
    public func scan(_ directory: URL) async -> [Track] {
        let urls = audioFileURLs(in: directory)
        var tracks: [Track] = []
        tracks.reserveCapacity(urls.count)
        for url in urls {
            tracks.append(await track(from: url))
        }
        return tracks
    }

    /// 读单个文件。时长和元数据分开尝试，任何一项读不到都不影响另一项。
    public func track(from url: URL) async -> Track {
        await Self.readTrack(from: url)
    }

    private func audioFileURLs(in directory: URL) -> [URL] {
        guard let enumerator = fileManager.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else {
            return []
        }

        var urls: [URL] = []
        for case let url as URL in enumerator {
            let isRegularFile = (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) ?? false
            guard isRegularFile else { continue }
            guard Self.supportedExtensions.contains(url.pathExtension.lowercased()) else { continue }
            urls.append(url)
        }

        // 目录枚举顺序由文件系统决定，先排序让导入顺序可复现。
        return urls.sorted { $0.absoluteString < $1.absoluteString }
    }

    /// 元数据解析标成 `nonisolated`：`AVAsset`、`AVMetadataItem` 都不是 Sendable，
    /// 放在主 actor 里读会把它们跨并发边界传递；这里只在函数内部使用，不外泄。
    private nonisolated static func readTrack(from url: URL) async -> Track {
        let fallbackTitle = url.deletingPathExtension().lastPathComponent
        let asset = AVURLAsset(url: url)

        let duration = (try? await asset.load(.duration)).map { $0.isNumeric ? $0.seconds : 0 } ?? 0
        let items = (try? await asset.load(.commonMetadata)) ?? []

        var title = fallbackTitle
        var artist = ""
        var album = ""
        var artwork: Data?

        for item in items {
            guard let key = item.commonKey else { continue }
            switch key {
            case .commonKeyTitle:
                if let value = try? await item.load(.stringValue), !value.isEmpty {
                    title = value
                }
            case .commonKeyArtist:
                if let value = try? await item.load(.stringValue), !value.isEmpty {
                    artist = value
                }
            case .commonKeyAlbumName:
                if let value = try? await item.load(.stringValue), !value.isEmpty {
                    album = value
                }
            case .commonKeyArtwork:
                // 封面取不到就留 nil，界面会退化成占位图，不影响导入。
                artwork = try? await item.load(.dataValue)
            default:
                break
            }
        }

        return Track(
            title: title,
            artist: artist,
            album: album,
            duration: duration,
            fileURL: url,
            artworkData: artwork
        )
    }
}
