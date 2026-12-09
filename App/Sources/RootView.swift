import SwiftUI

/// 第 1 章只有骨架：先把 App 跑起来，确认工程、签名与部署目标都没问题。
struct RootView: View {
    var body: some View {
        ContentUnavailableView(
            "还没有功能",
            systemImage: "music.note",
            description: Text("第 1 章只搭工程骨架，插件从第 2 章开始接入。")
        )
    }
}
