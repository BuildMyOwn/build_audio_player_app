import KitPluginRuntime
import PluginLibrary
import PluginNowPlaying
import PluginPlayback
import PluginPlayer
import SwiftUI

/// 宿主清单：App 只声明「要哪些插件、谁依赖谁、什么外观、存哪儿」。
///
/// 装配顺序由 `PluginHost` 按 `requires` 拓扑排序决定，所以这里写成什么顺序都行；
/// 漏写依赖会在 `activateAll()` 时抛 `unmetDependency`，而不是留下半装配状态。
@MainActor
enum AppManifest {
    static func make() -> HostManifest {
        HostManifest(
            entries: [
                .init(id: .playback, make: { PlaybackPlugin() }),
                .init(id: .library, requires: [.playback], make: { LibraryPlugin() }),
                .init(id: .player, requires: [.playback], make: { PlayerPlugin() }),
                .init(id: .nowPlaying, requires: [.playback], make: { NowPlayingPlugin() }),
            ],
            theme: Theme(
                accent: .accentColor,
                cardCornerRadius: 20,
                spacing: 16
            ),
            storage: StorageConfiguration(location: .applicationSupport, directoryName: "AudioPlayer")
        )
    }
}
