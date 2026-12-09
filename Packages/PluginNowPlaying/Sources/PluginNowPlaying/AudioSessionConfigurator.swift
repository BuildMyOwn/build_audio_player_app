import Foundation

#if canImport(UIKit)
import AVFoundation
#endif

/// 音频会话的抽象。插件只认这个协议，所以测试里可以塞一个不碰硬件的假会话。
@MainActor
public protocol AudioSessionConfiguring: AnyObject {
    /// 切到可后台播放的 category 并激活。
    func activate() throws
    /// 归还音频会话，让其他 App 有机会接着播。
    func deactivate()
}

/// 系统音频会话。只有 iOS 侧真的去动 AVAudioSession；macOS 上没有这套概念，实现留空。
///
/// 留空而不是报错：macOS 的播放走的是 Core Audio 默认输出，不需要抢占会话，
/// 插件在两个平台上的行为差异被压在这一处，不会散到插件的其他部分。
@MainActor
public final class AudioSessionConfigurator: AudioSessionConfiguring {
    public init() {}

    public func activate() throws {
        #if canImport(UIKit)
        let session = AVAudioSession.sharedInstance()
        // 必须是 .playback：.ambient / .soloAmbient 一进后台就会被系统静音，
        // 锁屏上虽然有按钮但听不到声音，这是最常见的「后台不响」原因。
        try session.setCategory(.playback, mode: .default)
        try session.setActive(true)
        #endif
    }

    public func deactivate() {
        #if canImport(UIKit)
        // 停用不抛错：停用流程不该被音频硬件的错误打断，notifyOthersOnDeactivation
        // 是为了让之前被我们打断的 App 能恢复播放。
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }
}
