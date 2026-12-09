import Foundation

#if os(iOS)
import MediaPlayer
#endif

/// 锁屏信息中心的抽象。插件只认这个协议，测试里就能断言「停用后确实清空了」。
@MainActor
public protocol NowPlayingInfoPublishing: AnyObject {
    var nowPlayingInfo: [String: Any]? { get set }
}

/// 系统锁屏信息中心。
///
/// macOS 上没有可写的锁屏/控制中心，这里退化成内存里的一份副本：
/// 对系统而言是空实现，但插件的写入与清空仍然可以被观察到。
@MainActor
public final class SystemNowPlayingInfoCenter: NowPlayingInfoPublishing {
    private var storage: [String: Any]?

    public init() {}

    public var nowPlayingInfo: [String: Any]? {
        get {
            #if os(iOS)
            MPNowPlayingInfoCenter.default().nowPlayingInfo
            #else
            storage
            #endif
        }
        set {
            #if os(iOS)
            MPNowPlayingInfoCenter.default().nowPlayingInfo = newValue
            #else
            storage = newValue
            #endif
        }
    }
}
