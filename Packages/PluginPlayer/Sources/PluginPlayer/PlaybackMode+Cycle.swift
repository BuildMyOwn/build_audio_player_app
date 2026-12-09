import ProviderPlayback

/// 播放模式的「下一个是谁」。纯值计算，单测直接覆盖，不需要起界面。
public extension PlaybackMode {
    /// 循环顺序：顺序 → 列表循环 → 单曲循环 → 随机 → 回到顺序。
    ///
    /// 用穷举 `switch` 而不是 `allCases` 取模：新加一个模式时编译器会逼着人先决定它排在哪，
    /// 而不是悄悄被接到队尾，导致顺序变成没人设计过的样子。
    var next: PlaybackMode {
        switch self {
        case .sequential:
            return .loopAll
        case .loopAll:
            return .loopOne
        case .loopOne:
            return .shuffle
        case .shuffle:
            return .sequential
        }
    }
}
