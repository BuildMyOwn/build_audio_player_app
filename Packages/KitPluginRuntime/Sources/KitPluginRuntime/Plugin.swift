import Foundation
import SwiftUI

/// 插件的唯一标识。宿主用它登记插件，插件用它声明自己依赖谁。
public struct PluginID: RawRepresentable, Hashable, Sendable, CustomStringConvertible {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }

    public var description: String { rawValue }
}

public extension PluginID {
    static let playback = PluginID(rawValue: "playback")
    static let player = PluginID(rawValue: "player")
    static let library = PluginID(rawValue: "library")
    static let nowPlaying = PluginID(rawValue: "nowPlaying")
}

/// 一个功能就是一个插件。插件只做两件事：激活时把自己需要的能力接上，停用时收拾干净。
///
/// 插件之间不允许互相引用：需要别的功能时，通过 `PluginContext.services`
/// 拿对方的 **Provider 契约**，而不是拿对方的具体类型。
@MainActor
public protocol Plugin: AnyObject {
    static var id: PluginID { get }

    func activate(in context: PluginContext)
    func deactivate()
}

/// 带界面的插件。除了激活，还要能交出一个视图给宿主摆放。
@MainActor
public protocol ViewPlugin: Plugin {
    func makeView() -> AnyView
}

/// 插件在激活时拿到的全部上下文：能力、事件、主题、存储位置。
@MainActor
public struct PluginContext {
    public let services: ServiceRegistry
    public let events: EventBus
    public let theme: Theme
    public let storage: StorageConfiguration

    public init(
        services: ServiceRegistry,
        events: EventBus,
        theme: Theme,
        storage: StorageConfiguration
    ) {
        self.services = services
        self.events = events
        self.theme = theme
        self.storage = storage
    }
}
