import KitPlayerUI
import KitPluginRuntime
import ProviderLibrary
import SwiftUI

/// 曲库插件：把存储目录里的音频文件变成可浏览、可搜索、可播放的列表。
@MainActor
public final class LibraryPlugin: Plugin, ViewPlugin {
    public static let id = PluginID.library

    private var context: PluginContext?
    private var store: LibraryStore?
    private var importTask: Task<Void, Never>?
    private(set) var activationError: Error?

    public init() {}

    public func activate(in context: PluginContext) {
        self.context = context
        activationError = nil

        do {
            let store = try LibraryStore(storage: context.storage, events: context.events)
            self.store = store
            // 先登记能力再导入：别的插件在激活后立刻就能拿到曲库，
            // 首次导入期间查到的是「暂时为空」，随后由事件补齐。
            context.services.register(store, as: LibraryProviding.self)
        } catch {
            // 装配错误不能吞：留一份错误给界面显示，同时保持未注册状态，
            // 调用方 `require` 时会明确报「服务未注册」。
            activationError = error
            return
        }

        // `activate` 是同步的，而读元数据必须异步；用任务接住，
        // 停用时取消，避免插件已经卸载还在往库里写。
        importTask = Task { [weak self] in
            guard let self, let store = self.store else { return }
            guard let directory = try? context.storage.resolveDirectory() else { return }
            let tracks = await LibraryImporter().scan(directory)
            for track in tracks where !Task.isCancelled {
                try? store.add(track)
            }
        }
    }

    public func deactivate() {
        importTask?.cancel()
        importTask = nil
        context?.services.unregister(LibraryProviding.self)
        store = nil
        context = nil
        activationError = nil
    }

    public func makeView() -> AnyView {
        guard let context else {
            return AnyView(
                EmptyStateView(
                    title: "曲库未启用",
                    message: "插件还没有激活，激活后才会出现曲目。",
                    systemImage: "music.note.list"
                )
            )
        }

        if let activationError {
            return AnyView(
                EmptyStateView(
                    title: "曲库无法打开",
                    message: String(describing: activationError),
                    systemImage: "exclamationmark.triangle"
                )
            )
        }

        return AnyView(LibraryListView(services: context.services, events: context.events, theme: context.theme))
    }
}
