import KitPlayerUI
import KitPluginRuntime
import ProviderPlayback
import SwiftUI

/// 播放器界面。只吃 `PlaybackControlling` 契约和主题，不知道背后是谁在放音乐。
///
/// 整个类型标 `@MainActor`：`PlaybackControlling` 的成员都在主线程上，读它的计算属性
/// （`isPlaying`、`transportControls` 这些）必须一起在主线程上，否则 Swift 6 直接拒绝编译。
@MainActor
public struct PlayerView: View {
    private let controller: any PlaybackControlling
    private let theme: Theme

    /// 封面用固定边长：不去测量容器宽度，避免布局在进度更新时跟着抖动。
    private let artworkSize: CGFloat = 240

    public init(controller: any PlaybackControlling, theme: Theme) {
        self.controller = controller
        self.theme = theme
    }

    public var body: some View {
        VStack(spacing: theme.spacing) {
            CardContainer(theme: theme) {
                VStack(spacing: theme.spacing) {
                    if let track = controller.currentTrack {
                        ArtworkView(
                            data: track.artworkData,
                            size: artworkSize,
                            cornerRadius: theme.cardCornerRadius
                        )
                        TrackTitleView(
                            title: track.title,
                            artist: track.artist,
                            alignment: .center
                        )
                        progressBar
                    } else {
                        EmptyStateView(
                            title: "还没有在播放的音乐",
                            message: "去曲库选一首，再回来播放。"
                        )
                    }
                }
            }

            if case let .failed(reason) = controller.state {
                failureCard(reason: reason)
            }

            if showsTransportControls {
                transportControls
            }
        }
        .padding(theme.spacing)
        // 主题是唯一的外观来源：强调色只在这里设一次，下面所有按钮都跟着走。
        .tint(theme.accent)
    }

    private var progressBar: some View {
        // 先把快照取出来：闭包里的时长要和进度条上显示的时长是同一份，
        // 否则拖动过程中重新读一次，比例和秒数会错位。
        let progress = controller.progress
        return ProgressBar(
            fraction: progress.fraction,
            elapsed: progress.elapsed,
            duration: progress.duration,
            onSeek: { fraction in
                // 时长为 0 表示流式或元数据缺失，跳转没有意义。
                guard progress.duration > 0 else { return }
                controller.seek(to: fraction * progress.duration)
            }
        )
    }

    private func failureCard(reason: String) -> some View {
        CardContainer(theme: theme) {
            VStack(alignment: .leading, spacing: 4) {
                Label("播放失败", systemImage: "exclamationmark.triangle.fill")
                    .font(.headline)
                Text(reason)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("播放失败：\(reason)")
        }
    }

    /// 失败态必须留着传输控制：那里的播放按钮是唯一的「重试」入口。
    private var showsTransportControls: Bool {
        if case .failed = controller.state {
            return true
        }
        return controller.currentTrack != nil
    }

    private var isPlaying: Bool {
        controller.state == .playing
    }

    private func handlePlayPause() {
        // 失败态下按播放是「重试」而不是「切换」：切回暂停没有任何意义。
        if case .failed = controller.state {
            controller.play()
        } else {
            controller.togglePlayPause()
        }
    }

    private var transportControls: some View {
        HStack(spacing: theme.spacing) {
            Button {
                controller.previous()
            } label: {
                Image(systemName: TransportButton.previous.systemImage)
                    .font(.title3)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .accessibilityLabel(TransportButton.previous.accessibilityLabel)

            PlayPauseButton(isPlaying: isPlaying) {
                handlePlayPause()
            }

            Button {
                controller.next()
            } label: {
                Image(systemName: TransportButton.next.systemImage)
                    .font(.title3)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .accessibilityLabel(TransportButton.next.accessibilityLabel)
        }
        .frame(maxWidth: .infinity)
        // 传输键居中，模式键靠右：两者职责不同，挤在一排里读屏顺序会混。
        .overlay(alignment: .trailing) {
            Button {
                controller.setMode(controller.mode.next)
            } label: {
                Image(systemName: controller.mode.button.systemImage)
                    .font(.title3)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .accessibilityLabel(controller.mode.button.accessibilityLabel)
        }
    }
}
