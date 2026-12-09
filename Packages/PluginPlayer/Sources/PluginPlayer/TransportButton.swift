import ProviderPlayback

/// 一个按钮对外呈现的全部信息：SF Symbol 名 + 读屏器念的中文标签。
///
/// 图标名和文案都是「写死的数据」，抽成纯值类型后可以在单测里逐个断言；
/// 留在视图里就只能在真机上人肉点一遍才能确认四个模式都没贴错图标。
public struct TransportButton: Equatable, Sendable {
    public let systemImage: String
    public let accessibilityLabel: String

    public init(systemImage: String, accessibilityLabel: String) {
        self.systemImage = systemImage
        self.accessibilityLabel = accessibilityLabel
    }
}

public extension TransportButton {
    static let previous = TransportButton(systemImage: "backward.fill", accessibilityLabel: "上一首")
    static let next = TransportButton(systemImage: "forward.fill", accessibilityLabel: "下一首")
}

public extension PlaybackMode {
    /// 当前模式在模式按钮上的样子。图标跟着模式换，标签让读屏器用户知道现在是什么模式。
    var button: TransportButton {
        switch self {
        case .sequential:
            return TransportButton(systemImage: "arrow.right.to.line", accessibilityLabel: "顺序播放")
        case .loopAll:
            return TransportButton(systemImage: "repeat", accessibilityLabel: "列表循环")
        case .loopOne:
            return TransportButton(systemImage: "repeat.1", accessibilityLabel: "单曲循环")
        case .shuffle:
            return TransportButton(systemImage: "shuffle", accessibilityLabel: "随机播放")
        }
    }
}
