#if canImport(UIKit)
import AVFoundation
import UIKit

/// 把 `AVAudioSession` 的系统通知翻译成「发生了什么」，不决定「怎么办」。
///
/// 决定权留给引擎：会话的 category 由 `PluginNowPlaying` 负责，这里只听不说，
/// 免得两个插件互相覆盖对方的配置。
@MainActor
final class AudioSessionObserver {
    var onInterruptionBegan: (@MainActor () -> Void)?
    var onInterruptionEnded: (@MainActor (_ shouldResume: Bool) -> Void)?
    var onRouteChanged: (@MainActor (_ reason: AVAudioSession.RouteChangeReason) -> Void)?

    /// 令牌只在主线程读写，但 `deinit` 不是主线程隔离的，所以显式放弃隔离检查。
    nonisolated(unsafe) private var tokens: [NSObjectProtocol] = []

    init() {
        let center = NotificationCenter.default

        tokens.append(
            center.addObserver(
                forName: AVAudioSession.interruptionNotification,
                object: nil,
                queue: .main
            ) { [weak self] note in
                // 通知体不是 Sendable，跨隔离域搬运会报错；这里先取出纯数值再回主线程。
                let typeRaw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
                let optionRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
                Task { @MainActor [weak self] in
                    guard let self, let typeRaw else { return }
                    switch AVAudioSession.InterruptionType(rawValue: typeRaw) {
                    case .began:
                        self.onInterruptionBegan?()
                    case .ended:
                        let options = AVAudioSession.InterruptionOptions(rawValue: optionRaw ?? 0)
                        self.onInterruptionEnded?(options.contains(.shouldResume))
                    default:
                        break
                    }
                }
            }
        )

        tokens.append(
            center.addObserver(
                forName: AVAudioSession.routeChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] note in
                let reasonRaw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
                Task { @MainActor [weak self] in
                    guard let self, let reasonRaw,
                          let reason = AVAudioSession.RouteChangeReason(rawValue: reasonRaw)
                    else { return }
                    self.onRouteChanged?(reason)
                }
            }
        )
    }

    deinit {
        // 闭包持有的是弱引用，但令牌不归还的话通知中心会一直留着它们。
        for token in tokens {
            NotificationCenter.default.removeObserver(token)
        }
    }
}
#endif
