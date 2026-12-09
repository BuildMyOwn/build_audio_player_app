import KitPluginRuntime
import SwiftUI

/// 宿主只负责摆放插件交出来的视图，自己不写任何业务界面。
///
/// 这里刻意**不**给插件视图再包一层 `NavigationStack`：插件交出来的视图必须自洽
/// （曲库插件自己带导航栈和搜索框），宿主再包一层会出现两层导航栏。
struct RootView: View {
    let host: PluginHost

    @State private var selection: Tab = .library

    private enum Tab: Hashable {
        case library
        case player
    }

    var body: some View {
        TabView(selection: $selection) {
            tab(.library, title: "曲库", systemImage: "music.note.list", as: .library)
            tab(.player, title: "播放器", systemImage: "play.circle", as: .player)
        }
    }

    @ViewBuilder
    private func tab(_ id: PluginID, title: String, systemImage: String, as tab: Tab) -> some View {
        Group {
            if let view = host.view(id) {
                view
            } else {
                ContentUnavailableView(
                    "插件未提供界面",
                    systemImage: "questionmark.square.dashed",
                    description: Text("\(id.rawValue) 没有交出视图")
                )
            }
        }
        .tabItem { Label(title, systemImage: systemImage) }
        .tag(tab)
    }
}
