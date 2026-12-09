import KitPluginRuntime
import SwiftUI

/// 装配状态面板：在插件交出界面之前，宿主先把「谁被装配了、按什么顺序」摊开给人看。
///
/// 装配顺序由依赖拓扑决定，不是清单书写顺序——面板的价值就在于让这件事可见。
struct RootView: View {
    let host: PluginHost

    var body: some View {
        // 插件交出来的视图自带导航栈，宿主不能再包一层。
        if let library = host.view(.library) {
            library
        } else {
            statusPanel
        }
    }

    private var statusPanel: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                Text("已装配插件")
                    .font(.headline)

                if host.activatedOrder.isEmpty {
                    Text("清单里还没有插件。")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(host.activatedOrder.enumerated()), id: \.element) { index, id in
                        Text("\(index + 1). \(id.rawValue)")
                            .font(.body.monospaced())
                    }
                }

                Spacer()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .navigationTitle("音频播放器")
        }
    }
}
