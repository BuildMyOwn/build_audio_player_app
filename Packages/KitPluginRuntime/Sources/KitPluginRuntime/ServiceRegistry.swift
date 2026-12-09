import Foundation

/// 插件之间通信用的「能力登记表」。
///
/// 登记表里存的是 **协议类型**，不是具体实现：注册方写 `register(controller, as: PlaybackControlling.self)`，
/// 使用方写 `services.require(PlaybackControlling.self)`。于是播放器插件不需要知道
/// 播放能力背后是 AVAudioEngine 还是别的实现。
@MainActor
public final class ServiceRegistry {
    private var storage: [ObjectIdentifier: Any] = [:]

    public init() {}

    public func register<S>(_ service: S, as type: S.Type = S.self) {
        storage[ObjectIdentifier(type)] = service
    }

    public func resolve<S>(_ type: S.Type) -> S? {
        storage[ObjectIdentifier(type)] as? S
    }

    /// 拿不到就抛错：缺能力属于装配错误，不该被静默吞掉。
    public func require<S>(_ type: S.Type) throws -> S {
        guard let service = storage[ObjectIdentifier(type)] as? S else {
            throw PluginError.missingService(String(describing: type))
        }
        return service
    }

    public func contains<S>(_ type: S.Type) -> Bool {
        storage[ObjectIdentifier(type)] != nil
    }

    /// 插件停用时把自己的能力撤下来，避免宿主拿到已经失效的实现。
    public func unregister<S>(_ type: S.Type) {
        storage[ObjectIdentifier(type)] = nil
    }
}

public enum PluginError: Error, Equatable, CustomStringConvertible {
    case missingService(String)
    case unknownPlugin(PluginID)
    case unmetDependency(plugin: PluginID, requires: PluginID)
    case dependencyCycle([PluginID])

    public var description: String {
        switch self {
        case let .missingService(name):
            return "服务未注册：\(name)"
        case let .unknownPlugin(id):
            return "宿主里没有登记插件：\(id)"
        case let .unmetDependency(plugin, requires):
            return "插件 \(plugin) 依赖的 \(requires) 没有登记"
        case let .dependencyCycle(ids):
            return "插件依赖成环：\(ids.map(\.rawValue).joined(separator: " → "))"
        }
    }
}
