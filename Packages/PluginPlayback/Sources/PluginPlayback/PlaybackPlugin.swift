import Foundation
import KitAudioEngine
import KitPluginRuntime
import ProviderPlayback

/// 播放插件：把 `PlaybackController` 登记成 `PlaybackControlling` 能力。
///
/// 插件自己不实现任何播放逻辑，只做装配和收尾。引擎是 Kit 而不是插件，
/// 所以这里可以直接用它的具体类型；换成别家插件就得走契约了。
@MainActor
public final class PlaybackPlugin: Plugin {
    public static let id = PluginID.playback

    private let injectedEngine: (any AudioEngineDriving)?
    private let injectedTicker: (any PlaybackTicking)?
    private var controller: PlaybackController?
    private var services: ServiceRegistry?

    public init(engine: (any AudioEngineDriving)? = nil, ticker: (any PlaybackTicking)? = nil) {
        self.injectedEngine = engine
        self.injectedTicker = ticker
    }

    public func activate(in context: PluginContext) {
        // 重复激活会盖掉上一个控制器，旧控制器的定时器还在跑，等于多了一个隐形播放源。
        guard controller == nil else { return }

        let controller = PlaybackController(
            engine: injectedEngine ?? AudioEngine(),
            events: context.events,
            ticker: injectedTicker
        )
        self.controller = controller
        self.services = context.services
        context.services.register(controller, as: PlaybackControlling.self)
    }

    public func deactivate() {
        // 先撤能力再停播放：订阅方在停用过程中已经拿不到这个能力了，
        // 也就不会在最后几帧里又去调一个正在收尾的控制器。
        services?.unregister(PlaybackControlling.self)
        controller?.shutdown()
        controller = nil
        services = nil
    }
}
