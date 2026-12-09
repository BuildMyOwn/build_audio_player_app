import Foundation

/// 进度节拍源：控制器每隔一小段时间问一次「现在播到哪了」，再决定要不要广播进度。
///
/// 抽成协议是因为「每 0.25 秒一次」这件事在测试里不能靠真实时间：换成手动触发后，
/// 断言不再依赖机器快慢，CI 卡顿也不会让测试偶发失败。
@MainActor
public protocol PlaybackTicking: AnyObject {
    func start(_ handler: @escaping @MainActor () -> Void)
    func stop()
}

/// 默认节拍源，每 0.25 秒触发一次。
///
/// 用可取消的 `Task` 循环而不是 `Timer.scheduledTimer`：Timer 挂在 RunLoop 上，
/// 在没有 UI 事件驱动的环境里（比如 `swift test` 的命令行进程）根本不会触发，
/// 播放状态就会永远停在「播放中但进度不动」。
@MainActor
public final class SystemPlaybackTicker: PlaybackTicking {
    public static let interval: Duration = .milliseconds(250)

    private var task: Task<Void, Never>?

    public init() {}

    public func start(_ handler: @escaping @MainActor () -> Void) {
        stop()
        task = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.interval)
                // 节拍器被释放或被取消后必须立刻收手，否则循环会带着旧回调一直空转。
                guard !Task.isCancelled, self != nil else { return }
                handler()
            }
        }
    }

    public func stop() {
        task?.cancel()
        task = nil
    }
}
