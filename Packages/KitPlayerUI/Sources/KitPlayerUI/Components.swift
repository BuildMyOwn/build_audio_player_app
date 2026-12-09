import KitPluginRuntime
import SwiftUI

#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// 封面。`data` 为 nil 时退化成占位色块，列表滚动时不会因为解码大图而卡顿。
public struct ArtworkView: View {
    private let data: Data?
    private let size: CGFloat
    private let cornerRadius: CGFloat

    public init(data: Data?, size: CGFloat, cornerRadius: CGFloat = 12) {
        self.data = data
        self.size = size
        self.cornerRadius = cornerRadius
    }

    public var body: some View {
        Group {
            if let data, let image = Self.image(from: data) {
                image
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                Rectangle()
                    .fill(.quaternary)
                    .overlay {
                        Image(systemName: "music.note")
                            .font(.system(size: size * 0.32))
                            .foregroundStyle(.secondary)
                    }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .accessibilityHidden(true)
    }

    private static func image(from data: Data) -> Image? {
        #if canImport(UIKit)
        guard let uiImage = UIImage(data: data) else { return nil }
        return Image(uiImage: uiImage)
        #else
        guard let nsImage = NSImage(data: data) else { return nil }
        return Image(nsImage: nsImage)
        #endif
    }
}

/// 标题 + 艺人。标题最多两行，艺人一行，溢出时省略号。
public struct TrackTitleView: View {
    private let title: String
    private let artist: String
    private let alignment: HorizontalAlignment

    public init(title: String, artist: String, alignment: HorizontalAlignment = .leading) {
        self.title = title
        self.artist = artist
        self.alignment = alignment
    }

    public var body: some View {
        VStack(alignment: alignment, spacing: 4) {
            Text(title)
                .font(.headline)
                .lineLimit(2)
            Text(artist)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title)，\(artist)")
    }
}

/// 进度条：显示已播/总长，支持拖动与点击跳转。
public struct ProgressBar: View {
    private let fraction: Double
    private let elapsed: TimeInterval
    private let duration: TimeInterval
    private let onSeek: (Double) -> Void

    @State private var draggingFraction: Double?

    public init(
        fraction: Double,
        elapsed: TimeInterval,
        duration: TimeInterval,
        onSeek: @escaping (Double) -> Void
    ) {
        self.fraction = fraction
        self.elapsed = elapsed
        self.duration = duration
        self.onSeek = onSeek
    }

    private var shownFraction: Double {
        draggingFraction ?? min(max(fraction, 0), 1)
    }

    public var body: some View {
        VStack(spacing: 6) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.quaternary)
                    Capsule()
                        .fill(.tint)
                        .frame(width: proxy.size.width * shownFraction)
                }
                .frame(height: 6)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            draggingFraction = clamp(value.location.x / proxy.size.width)
                        }
                        .onEnded { value in
                            let target = clamp(value.location.x / proxy.size.width)
                            draggingFraction = nil
                            onSeek(target)
                        }
                )
            }
            .frame(height: 24)

            HStack {
                Text(TimeFormatter.clock(draggingFraction.map { $0 * duration } ?? elapsed))
                Spacer()
                Text(TimeFormatter.clock(duration))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("播放进度")
        .accessibilityValue(
            "\(TimeFormatter.accessibilityClock(elapsed))，共 \(TimeFormatter.accessibilityClock(duration))"
        )
        .accessibilityAdjustableAction { direction in
            let step = 0.05
            switch direction {
            case .increment:
                onSeek(clamp(shownFraction + step))
            case .decrement:
                onSeek(clamp(shownFraction - step))
            @unknown default:
                break
            }
        }
    }

    private func clamp(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 1)
    }
}

/// 播放/暂停主按钮。图标和读屏标签都跟着 `isPlaying` 变。
public struct PlayPauseButton: View {
    private let isPlaying: Bool
    private let action: () -> Void

    public init(isPlaying: Bool, action: @escaping () -> Void) {
        self.isPlaying = isPlaying
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                .font(.title2)
                .frame(width: 56, height: 56)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.circle)
        .accessibilityLabel(isPlaying ? "暂停" : "播放")
    }
}

/// 带主题圆角的卡片容器。插件里的界面块统一用它包一层，外观只改主题一处。
public struct CardContainer<Content: View>: View {
    private let theme: Theme
    private let content: Content

    public init(theme: Theme, @ViewBuilder content: () -> Content) {
        self.theme = theme
        self.content = content()
    }

    public var body: some View {
        content
            .padding(theme.spacing)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: theme.cardCornerRadius, style: .continuous))
    }
}

/// 空状态。列表为空、播放队列为空时都用它，别让页面一片空白。
public struct EmptyStateView: View {
    private let title: String
    private let message: String
    private let systemImage: String

    public init(title: String, message: String, systemImage: String = "music.note.list") {
        self.title = title
        self.message = message
        self.systemImage = systemImage
    }

    public var body: some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text(title)
                .font(.headline)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .accessibilityElement(children: .combine)
    }
}
