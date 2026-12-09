import KitPluginRuntime
import SwiftUI

@main
struct AudioPlayerApp: App {
    @State private var host = PluginHost(manifest: AppManifest.make())
    @State private var failure: String?

    var body: some Scene {
        WindowGroup {
            Group {
                if let failure {
                    ContentUnavailableView(
                        "启动失败",
                        systemImage: "exclamationmark.triangle",
                        description: Text(failure)
                    )
                } else if host.isActive {
                    RootView(host: host)
                } else {
                    ProgressView("正在装配插件…")
                }
            }
            .task { activate() }
        }
    }

    private func activate() {
        guard !host.isActive else { return }
        do {
            try SampleSeeder.seedIfNeeded(storage: AppManifest.make().storage)
            try host.activateAll()
        } catch {
            failure = String(describing: error)
        }
    }
}
