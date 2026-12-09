import Testing
@testable import KitPluginRuntime

private struct TrackStarted: PluginEvent {
    let title: String
}

private struct QueueCleared: PluginEvent {}

/// 监听凭证被总线弱引用：没人接住凭证，监听当场失效。
@MainActor
struct EventBusTests {
    @Test func deliversEventsToTypedObservers() {
        let bus = EventBus()
        var received: [String] = []
        let handle = bus.observe(TrackStarted.self) { received.append($0.title) }

        bus.send(TrackStarted(title: "第一首"))
        bus.send(TrackStarted(title: "第二首"))

        #expect(received == ["第一首", "第二首"])
        #expect(bus.observerCount(for: TrackStarted.self) == 1)
        handle.cancel()
    }

    @Test func unrelatedEventTypesAreNotDelivered() {
        let bus = EventBus()
        var received = 0
        let handle = bus.observe(TrackStarted.self) { _ in received += 1 }

        bus.send(QueueCleared())

        #expect(received == 0)
        #expect(bus.observerCount(for: QueueCleared.self) == 0)
        handle.cancel()
    }

    @Test func droppingTheHandleSilencesTheObserver() {
        let bus = EventBus()
        var received = 0
        var handle: ObserverHandle? = bus.observe(TrackStarted.self) { _ in received += 1 }

        bus.send(TrackStarted(title: "还在听"))
        handle = nil
        bus.send(TrackStarted(title: "已经不听"))

        if handle != nil {
            Issue.record("凭证应当已经释放")
        }
        #expect(received == 1)
        #expect(bus.observerCount(for: TrackStarted.self) == 0)
    }

    @Test func cancelStopsDeliveryImmediately() {
        let bus = EventBus()
        var received = 0
        let handle = bus.observe(TrackStarted.self) { _ in received += 1 }

        handle.cancel()
        bus.send(TrackStarted(title: "取消之后"))

        #expect(received == 0)
        #expect(bus.observerCount(for: TrackStarted.self) == 0)
    }

    @Test func everyObserverOfTheSameTypeGetsTheEvent() {
        let bus = EventBus()
        var first = 0
        var second = 0
        let handleA = bus.observe(TrackStarted.self) { _ in first += 1 }
        let handleB = bus.observe(TrackStarted.self) { _ in second += 1 }

        bus.send(TrackStarted(title: "广播"))

        #expect(first == 1)
        #expect(second == 1)
        #expect(bus.observerCount(for: TrackStarted.self) == 2)
        handleA.cancel()
        handleB.cancel()
    }
}
