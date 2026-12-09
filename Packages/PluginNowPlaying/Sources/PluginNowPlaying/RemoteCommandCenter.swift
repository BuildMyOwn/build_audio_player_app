import Foundation
import ProviderPlayback

#if os(iOS)
import MediaPlayer
#endif

/// 远程命令的抽象：把「用户按了锁屏上的哪个按钮」变成一个不依赖系统框架的值。
public enum RemoteCommand: Sendable, Equatable {
    case play
    case pause
    case togglePlayPause
    case nextTrack
    case previousTrack
    case changePlaybackPosition(TimeInterval)
}

/// 命令的处理结果，对应 MPRemoteCommandHandlerStatus 的三档常用取值。
public enum RemoteCommandResult: Sendable, Equatable {
    case success
    case noSuchContent
    case commandFailed
}

/// 远程命令中心的抽象。插件只认这个协议，所以测试里不需要真机就能验证命令映射。
@MainActor
public protocol RemoteCommandHandling: AnyObject {
    func activate(with controller: any PlaybackControlling)
    func deactivate()
}

/// 封装 MPRemoteCommandCenter：把锁屏/耳机线控命令映射成对 `PlaybackControlling` 的调用。
///
/// 映射只写在 `receive(_:)` 一处，iOS 适配层和测试都从这里进，
/// 所以「命令 → 播放能力」的对应关系不需要真机就能测。
@MainActor
public final class RemoteCommandCenter: RemoteCommandHandling {
    private var controller: (any PlaybackControlling)?

    #if os(iOS)
    /// 记下注册时拿到的凭证，停用时按凭证撤销，避免误删别的插件注册的处理。
    private var registrations: [(command: MPRemoteCommand, token: Any)] = []
    #endif

    public init() {}

    public func activate(with controller: any PlaybackControlling) {
        self.controller = controller
        #if os(iOS)
        // 重复激活时先撤销上一次的注册，否则同一个按键会被处理两次。
        unregisterSystemCommands()
        registerSystemCommands()
        #endif
    }

    public func deactivate() {
        controller = nil
        #if os(iOS)
        unregisterSystemCommands()
        #endif
    }

    /// 处理一条远程命令。系统适配层把 MPRemoteCommandEvent 翻译成这里的形式，测试直接调用它。
    /// 停用后没有播放能力可驱动，一律回 `.commandFailed`，不再产生任何调用。
    public func receive(_ command: RemoteCommand) -> RemoteCommandResult {
        guard let controller else { return .commandFailed }

        switch command {
        case .play:
            controller.play()
        case .pause:
            controller.pause()
        case .togglePlayPause:
            controller.togglePlayPause()
        case .nextTrack:
            controller.next()
        case .previousTrack:
            controller.previous()
        case let .changePlaybackPosition(position):
            controller.seek(to: position)
        }

        return .success
    }

    #if os(iOS)
    private func registerSystemCommands() {
        let center = MPRemoteCommandCenter.shared()
        let plainCommands: [(MPRemoteCommand, RemoteCommand)] = [
            (center.playCommand, .play),
            (center.pauseCommand, .pause),
            (center.togglePlayPauseCommand, .togglePlayPause),
            (center.nextTrackCommand, .nextTrack),
            (center.previousTrackCommand, .previousTrack),
        ]

        for (command, mapped) in plainCommands {
            add(command) { [weak self] _ in
                guard let self else { return .commandFailed }
                return self.receive(mapped)
            }
        }

        add(center.changePlaybackPositionCommand) { [weak self] event in
            guard let self, let event = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            return self.receive(.changePlaybackPosition(event.positionTime))
        }
    }

    private func unregisterSystemCommands() {
        for registration in registrations {
            registration.command.removeTarget(registration.token)
            // 关掉可用性：命令还留着的话，锁屏上会出现点了没反应的按钮。
            registration.command.isEnabled = false
        }
        registrations.removeAll()
    }

    private func add(
        _ command: MPRemoteCommand,
        handler: @escaping @MainActor (MPRemoteCommandEvent?) -> RemoteCommandResult
    ) {
        // 系统默认把大部分命令置为不可用，不显式打开的话锁屏上根本看不到按钮。
        command.isEnabled = true
        // 回调是 Objective-C 的普通闭包，不带 actor 隔离；而它必须在主线程同步返回状态码，
        // 所以用 assumeIsolated 把隔离交还给主 actor（不能用 Task，那会丢掉同步返回值）。
        let token = command.addTarget { event in
            MainActor.assumeIsolated {
                handler(event)
            }.handlerStatus
        }
        registrations.append((command, token))
    }
    #endif
}

#if os(iOS)
private extension RemoteCommandResult {
    var handlerStatus: MPRemoteCommandHandlerStatus {
        switch self {
        case .success:
            return .success
        case .noSuchContent:
            return .noSuchContent
        case .commandFailed:
            return .commandFailed
        }
    }
}
#endif
