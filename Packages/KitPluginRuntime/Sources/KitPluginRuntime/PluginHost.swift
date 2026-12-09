import Observation
import SwiftUI

/// 解释宿主清单的装配引擎：按依赖顺序实例化并激活插件，卸载时逆序停用。
@MainActor
@Observable
public final class PluginHost {
    public private(set) var activatedOrder: [PluginID] = []
    public private(set) var isActive = false

    private let manifest: HostManifest
    private let services: ServiceRegistry
    private let events: EventBus
    private var instances: [PluginID: any Plugin] = [:]

    public init(manifest: HostManifest, services: ServiceRegistry = .init(), events: EventBus = .init()) {
        self.manifest = manifest
        self.services = services
        self.events = events
    }

    public var context: PluginContext {
        PluginContext(
            services: services,
            events: events,
            theme: manifest.theme,
            storage: manifest.storage
        )
    }

    /// 按依赖拓扑排序后的激活顺序。成环或缺依赖时抛错，而不是留下半装配状态。
    public func resolvedOrder() throws -> [PluginID] {
        let entries = Dictionary(manifest.entries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

        var order: [PluginID] = []
        var state: [PluginID: VisitState] = [:]
        var stack: [PluginID] = []

        func visit(_ id: PluginID) throws {
            switch state[id] {
            case .done:
                return
            case .visiting:
                throw PluginError.dependencyCycle(stack + [id])
            case .none:
                break
            }

            guard let entry = entries[id] else {
                throw PluginError.unknownPlugin(id)
            }

            state[id] = .visiting
            stack.append(id)

            for dependency in entry.requires {
                guard entries[dependency] != nil else {
                    throw PluginError.unmetDependency(plugin: id, requires: dependency)
                }
                try visit(dependency)
            }

            stack.removeLast()
            state[id] = .done
            order.append(id)
        }

        for entry in manifest.entries {
            try visit(entry.id)
        }

        return order
    }

    public func activateAll() throws {
        guard !isActive else { return }

        let order = try resolvedOrder()
        let context = self.context

        for id in order {
            guard let entry = manifest.entries.first(where: { $0.id == id }) else {
                throw PluginError.unknownPlugin(id)
            }
            let plugin = entry.make()
            plugin.activate(in: context)
            instances[id] = plugin
            activatedOrder.append(id)
        }

        isActive = true
    }

    public func deactivateAll() {
        for id in activatedOrder.reversed() {
            instances[id]?.deactivate()
        }
        instances.removeAll()
        activatedOrder.removeAll()
        isActive = false
    }

    public func plugin(_ id: PluginID) -> (any Plugin)? {
        instances[id]
    }

    /// 取插件交出来的视图。非视图插件返回 nil。
    public func view(_ id: PluginID) -> AnyView? {
        (instances[id] as? any ViewPlugin)?.makeView()
    }

    /// 全部视图插件的视图，按激活顺序。
    public func allViews() -> [(id: PluginID, view: AnyView)] {
        activatedOrder.compactMap { id in
            guard let view = view(id) else { return nil }
            return (id, view)
        }
    }

    private enum VisitState {
        case visiting
        case done
    }
}
