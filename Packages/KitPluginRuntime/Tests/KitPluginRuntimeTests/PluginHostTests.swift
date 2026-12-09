import SwiftUI
import Testing
@testable import KitPluginRuntime

/// 装配顺序由依赖拓扑决定，不是清单书写顺序；成环或缺依赖必须在装配前抛错。
@MainActor
struct PluginHostTests {
    private final class RecordingPlugin: Plugin {
        static let id = PluginID(rawValue: "recording")
        let log: ActivationLog
        let requires: [PluginID]

        init(log: ActivationLog, requires: [PluginID] = []) {
            self.log = log
            self.requires = requires
        }

        func activate(in context: PluginContext) {
            log.activated.append(Self.id)
        }

        func deactivate() {
            log.deactivated.append(Self.id)
        }
    }

    private final class RecordingViewPlugin: Plugin, ViewPlugin {
        static let id = PluginID(rawValue: "view")
        let log: ActivationLog

        init(log: ActivationLog) {
            self.log = log
        }

        func activate(in context: PluginContext) {
            log.activated.append(Self.id)
        }

        func deactivate() {
            log.deactivated.append(Self.id)
        }

        func makeView() -> AnyView {
            AnyView(EmptyView())
        }
    }

    @MainActor
    final class ActivationLog {
        var activated: [PluginID] = []
        var deactivated: [PluginID] = []
    }

    private func manifest(_ entries: [HostManifest.Entry]) -> HostManifest {
        HostManifest(entries: entries)
    }

    @Test func dependenciesAreActivatedBeforeDependents() throws {
        let log = ActivationLog()
        let host = PluginHost(
            manifest: manifest(
                [
                    .init(id: PluginID(rawValue: "ui"), requires: [PluginID(rawValue: "service")]) {
                        RecordingPlugin(log: log)
                    },
                    .init(id: PluginID(rawValue: "service")) {
                        RecordingPlugin(log: log)
                    },
                ]
            )
        )

        try host.activateAll()

        #expect(host.activatedOrder.map(\.rawValue) == ["service", "ui"])
        #expect(host.isActive)
    }

    @Test func deactivateRunsInReverseOrder() throws {
        let log = ActivationLog()
        let host = PluginHost(
            manifest: manifest(
                [
                    .init(id: PluginID(rawValue: "a")) { RecordingPlugin(log: log) },
                    .init(id: PluginID(rawValue: "b")) { RecordingPlugin(log: log) },
                ]
            )
        )

        try host.activateAll()
        host.deactivateAll()

        #expect(log.deactivated == log.activated.reversed())
        #expect(host.activatedOrder.isEmpty)
        #expect(host.isActive == false)
    }

    @Test func unmetDependencyIsReportedBeforeAnythingActivates() {
        let log = ActivationLog()
        let host = PluginHost(
            manifest: manifest(
                [
                    .init(id: PluginID(rawValue: "ui"), requires: [PluginID(rawValue: "missing")]) {
                        RecordingPlugin(log: log)
                    }
                ]
            )
        )

        #expect(throws: PluginError.unmetDependency(
            plugin: PluginID(rawValue: "ui"),
            requires: PluginID(rawValue: "missing")
        )) {
            try host.activateAll()
        }
        #expect(log.activated.isEmpty)
        #expect(host.isActive == false)
    }

    @Test func dependencyCycleIsRejected() {
        let log = ActivationLog()
        let a = PluginID(rawValue: "a")
        let b = PluginID(rawValue: "b")
        let host = PluginHost(
            manifest: manifest(
                [
                    .init(id: a, requires: [b]) { RecordingPlugin(log: log) },
                    .init(id: b, requires: [a]) { RecordingPlugin(log: log) },
                ]
            )
        )

        #expect(throws: PluginError.self) {
            try host.activateAll()
        }
        #expect(log.activated.isEmpty)
    }

    @Test func viewPluginsHandOutViewsAndServicePluginsDoNot() throws {
        let log = ActivationLog()
        let viewID = PluginID(rawValue: "view")
        let serviceID = PluginID(rawValue: "service")
        let host = PluginHost(
            manifest: manifest(
                [
                    .init(id: viewID) { RecordingViewPlugin(log: log) },
                    .init(id: serviceID) { RecordingPlugin(log: log) },
                ]
            )
        )

        try host.activateAll()

        #expect(host.view(viewID) != nil)
        #expect(host.view(serviceID) == nil)
        #expect(host.allViews().map(\.id) == [viewID])
        #expect(host.plugin(serviceID) != nil)
    }

    @Test func activateAllIsIdempotent() throws {
        let log = ActivationLog()
        let host = PluginHost(
            manifest: manifest(
                [.init(id: PluginID(rawValue: "only")) { RecordingPlugin(log: log) }]
            )
        )

        try host.activateAll()
        try host.activateAll()

        #expect(log.activated.count == 1)
    }
}
