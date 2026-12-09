import KitPlayerUI
import KitPluginRuntime
import ProviderPlayback
import SwiftUI

/// 播放器界面插件。
///
/// 它对播放功能一无所知：激活时从登记表里取 `PlaybackControlling` 契约，界面全程只认这个协议。
/// 取不到也不崩——宿主可能把播放插件关掉了，这时交一个说明性的空状态给宿主。
@MainActor
public final class PlayerPlugin: Plugin, ViewPlugin {
    public static let id = PluginID.player

    /// 播放能力。强持有：宿主只保证激活期间登记表里有它，视图自己活多久没人保证。
    public private(set) var controller: (any PlaybackControlling)?

    /// 宿主给的外观。视图全部从这里取，不写死颜色和圆角。
    public private(set) var theme: Theme = .default

    /// 装配时缺能力的原因，留给宿主排查；不缺能力时为 nil。
    public private(set) var activationIssue: String?

    public init() {}

    public func activate(in context: PluginContext) {
        theme = context.theme

        guard let resolved = context.services.resolve(PlaybackControlling.self) else {
            // 缺能力是宿主装配问题，不是崩溃理由：降级成空状态并把原因记下来。
            activationIssue = "服务未注册：PlaybackControlling"
            return
        }

        controller = resolved
        activationIssue = nil
    }

    public func deactivate() {
        // 只放掉播放能力这一份引用：主题是值类型，不存在泄漏。
        controller = nil
    }

    public func makeView() -> AnyView {
        guard let controller else {
            return AnyView(
                EmptyStateView(
                    title: "播放服务未就绪",
                    message: "宿主里没有注册播放能力，请先激活播放插件。",
                    systemImage: "exclamationmark.triangle"
                )
            )
        }

        return AnyView(PlayerView(controller: controller, theme: theme))
    }
}
