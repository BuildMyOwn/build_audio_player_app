import Foundation
import ProviderLibrary
import ProviderPlayback

#if os(iOS)
import MediaPlayer
import UIKit
#endif

/// nowPlayingInfo 用到的键。iOS 上直接用 MediaPlayer 的常量；
/// macOS 上没有可用的锁屏中心，退回成同样的字面量，让纯逻辑在两个平台都能单测。
public enum NowPlayingInfoKey {
    public static let title: String = {
        #if os(iOS)
        MPMediaItemPropertyTitle
        #else
        "title"
        #endif
    }()

    public static let artist: String = {
        #if os(iOS)
        MPMediaItemPropertyArtist
        #else
        "artist"
        #endif
    }()

    public static let albumTitle: String = {
        #if os(iOS)
        MPMediaItemPropertyAlbumTitle
        #else
        "albumTitle"
        #endif
    }()

    public static let playbackDuration: String = {
        #if os(iOS)
        MPMediaItemPropertyPlaybackDuration
        #else
        "playbackDuration"
        #endif
    }()

    public static let artwork: String = {
        #if os(iOS)
        MPMediaItemPropertyArtwork
        #else
        "artwork"
        #endif
    }()

    public static let elapsedPlaybackTime: String = {
        #if os(iOS)
        MPNowPlayingInfoPropertyElapsedPlaybackTime
        #else
        "MPNowPlayingInfoPropertyElapsedPlaybackTime"
        #endif
    }()

    public static let playbackRate: String = {
        #if os(iOS)
        MPNowPlayingInfoPropertyPlaybackRate
        #else
        "MPNowPlayingInfoPropertyPlaybackRate"
        #endif
    }()
}

/// 封面工厂。抽成协议是因为 MPMediaItemArtwork 只能由 MediaPlayer 造出来，
/// 而纯逻辑层（以及 macOS 上的单测）不应该依赖 UIKit 与系统框架。
@MainActor
public protocol NowPlayingArtworkMaking: AnyObject {
    /// 返回值直接塞进 nowPlayingInfo；解不出图片就返回 nil，锁屏会退回默认占位图。
    func makeArtwork(from data: Data) -> Any?
}

/// 系统封面工厂。iOS 用 MPMediaItemArtwork，macOS 没有锁屏可写，直接返回 nil。
@MainActor
public final class SystemArtworkFactory: NowPlayingArtworkMaking {
    public init() {}

    public func makeArtwork(from data: Data) -> Any? {
        #if os(iOS)
        guard let image = UIImage(data: data) else { return nil }
        // 用闭包而不是固定尺寸：系统会按锁屏、控制中心、通知各自需要的尺寸回调，
        // 提前按某一种尺寸解码会让另外几种尺寸糊掉。
        return MPMediaItemArtwork(boundsSize: image.size) { _ in image }
        #else
        return nil
        #endif
    }
}

/// 把「当前曲目 + 进度 + 状态」翻译成锁屏要的那份字典。纯逻辑，不碰任何系统单例。
///
/// 抽成独立类型是为了让锁屏内容的规则可以被单测覆盖：
/// 哪些键该写、边界情况怎么退化，都不用真机就能验证。
@MainActor
public struct NowPlayingInfoBuilder {
    private let artworkFactory: any NowPlayingArtworkMaking

    public init(artworkFactory: any NowPlayingArtworkMaking = SystemArtworkFactory()) {
        self.artworkFactory = artworkFactory
    }

    /// 生成 nowPlayingInfo。没有当前曲目时返回空字典：锁屏上留着上一首歌的信息比空白更糟。
    ///
    /// `reusingArtwork` 用来复用上一次造好的封面实例：进度每秒都在变，
    /// 每次都重新造 MPMediaItemArtwork 会让锁屏封面反复重绘。
    public func build(
        track: Track?,
        progress: PlaybackProgress,
        state: PlaybackState,
        reusingArtwork: Any? = nil
    ) -> [String: Any] {
        guard let track else { return [:] }

        var info: [String: Any] = [
            NowPlayingInfoKey.title: track.title,
            NowPlayingInfoKey.artist: track.artist,
            // 速率必须跟着状态走：停在 1 会让锁屏进度条继续走，停在 0 会让暂停时进度条倒退。
            NowPlayingInfoKey.playbackRate: Self.playbackRate(for: state),
        ]

        // 专辑留空就不写：空字符串会在锁屏上占一行空白。
        if !track.album.isEmpty {
            info[NowPlayingInfoKey.albumTitle] = track.album
        }

        // 进度里的时长优先，元数据兜底：流式播放加载完之前 progress.duration 还是 0，
        // 但曲目本身可能早就带着时长。
        let duration = progress.duration > 0 ? progress.duration : track.duration
        // 时长未知就整段不写：写 0 会让锁屏显示 0:00 并且拖动条彻底失效。
        if duration > 0 {
            info[NowPlayingInfoKey.playbackDuration] = duration
            info[NowPlayingInfoKey.elapsedPlaybackTime] = min(max(progress.elapsed, 0), duration)
        }

        if let reusingArtwork {
            info[NowPlayingInfoKey.artwork] = reusingArtwork
        } else if let data = track.artworkData, let artwork = artworkFactory.makeArtwork(from: data) {
            info[NowPlayingInfoKey.artwork] = artwork
        }

        return info
    }

    /// 只有真正在播才算 1，其余（暂停、加载中、失败、空闲）一律 0。
    private static func playbackRate(for state: PlaybackState) -> Double {
        state == .playing ? 1 : 0
    }
}
