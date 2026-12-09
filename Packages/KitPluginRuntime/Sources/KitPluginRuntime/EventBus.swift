import Foundation

/// 事件的标记协议。事件是插件之间「只通知、不索取」的通道：
/// 发送方不需要知道谁在听，监听方拿到的是值类型快照。
public protocol PluginEvent: Sendable {}

/// 监听凭证。持有它就持有监听；丢弃它，监听自动失效（总线在下次派发时清理）。
@MainActor
public final class ObserverHandle {
    public let id: UUID
    fileprivate let key: ObjectIdentifier
    private weak var bus: EventBus?

    init(id: UUID, key: ObjectIdentifier, bus: EventBus) {
        self.id = id
        self.key = key
        self.bus = bus
    }

    /// 提前取消监听。取消后的事件不会再回调。
    public func cancel() {
        bus?.remove(id: id, key: key)
    }
}

/// 事件总线：按事件类型分发，监听方自己决定要不要响应。
@MainActor
public final class EventBus {
    private final class Registration {
        let id: UUID
        let handler: @MainActor (any PluginEvent) -> Void
        weak var handle: ObserverHandle?

        init(id: UUID, handler: @escaping @MainActor (any PluginEvent) -> Void) {
            self.id = id
            self.handler = handler
        }
    }

    private var registrations: [ObjectIdentifier: [Registration]] = [:]

    public init() {}

    /// 派发事件。同步派发，监听方在同一个主线程上下文里执行。
    public func send<E: PluginEvent>(_ event: E) {
        let key = ObjectIdentifier(E.self)
        guard let list = registrations[key] else { return }

        // 凭证被释放的监听顺手清掉，避免长生命周期页面不断堆积闭包。
        let alive = list.filter { $0.handle != nil }
        registrations[key] = alive.isEmpty ? nil : alive

        for registration in alive {
            registration.handler(event)
        }
    }

    /// 监听某一种事件。返回的凭证要留着，丢了监听就失效。
    @discardableResult
    public func observe<E: PluginEvent>(
        _ type: E.Type,
        handler: @escaping @MainActor (E) -> Void
    ) -> ObserverHandle {
        let key = ObjectIdentifier(E.self)
        let id = UUID()
        let handle = ObserverHandle(id: id, key: key, bus: self)

        let registration = Registration(id: id) { event in
            guard let typed = event as? E else { return }
            handler(typed)
        }
        registration.handle = handle
        registrations[key, default: []].append(registration)

        return handle
    }

    func remove(id: UUID, key: ObjectIdentifier) {
        registrations[key]?.removeAll { $0.id == id }
        if registrations[key]?.isEmpty == true {
            registrations[key] = nil
        }
    }

    /// 当前有效监听数量，测试里用来断言「停用后监听确实清干净了」。
    public func observerCount<E: PluginEvent>(for type: E.Type) -> Int {
        registrations[ObjectIdentifier(E.self)]?.filter { $0.handle != nil }.count ?? 0
    }
}
