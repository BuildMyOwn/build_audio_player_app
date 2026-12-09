import KitPluginRuntime
import ProviderPlayback
import Testing
@testable import PluginPlayer

@MainActor
private func makeContext(services: ServiceRegistry = ServiceRegistry()) -> PluginContext {
    PluginContext(
        services: services,
        events: EventBus(),
        theme: .default,
        storage: StorageConfiguration(location: .inMemory)
    )
}

// `PlayerPlugin` 是 `@MainActor` 类型，它的 `id` 也跟着主线程，测试函数必须一起标上。
@MainActor
@Test func pluginIDIsPlayer() {
    #expect(PlayerPlugin.id == .player)
}

@MainActor
@Test func makeViewWithoutPlaybackServiceDoesNotCrash() {
    let plugin = PlayerPlugin()
    plugin.activate(in: makeContext())

    #expect(plugin.controller === nil)
    #expect(plugin.activationIssue == "服务未注册：PlaybackControlling")

    // 交不出播放器界面，但必须交得出一个能渲染的视图。
    _ = plugin.makeView()

    plugin.deactivate()
    #expect(plugin.controller === nil)
}

@MainActor
@Test func pluginKeepsServiceAndThemeThenReleasesOnDeactivate() {
    let stub = StubPlaybackController()
    let services = ServiceRegistry()
    services.register(stub, as: PlaybackControlling.self)

    let theme = Theme(cardCornerRadius: 24, spacing: 20)
    let plugin = PlayerPlugin()
    plugin.activate(
        in: PluginContext(
            services: services,
            events: EventBus(),
            theme: theme,
            storage: StorageConfiguration(location: .inMemory)
        )
    )

    #expect(plugin.controller === stub)
    #expect(plugin.theme == theme)
    #expect(plugin.activationIssue == nil)

    _ = plugin.makeView()

    plugin.deactivate()
    #expect(plugin.controller === nil)
}
