import Foundation

/// 播放位置的换算。
///
/// 引擎里的「当前时间」= 本次调度的锚点 + 节点已经渲染的样本数。这条式子本身很短，
/// 难的是边界：起点定在未来的 host time 时样本数是负的、播完回调会把锚点顶到末尾、
/// 时长在没加载时是 0。把这些抽成不碰 AVFoundation 的纯函数，无头环境也能逐个边界验证。
public struct AudioClock: Equatable, Sendable {
    /// 本次调度在文件里的起点（秒）。
    public let anchorOffset: TimeInterval
    /// 文件总时长（秒）。0 表示还没有加载任何文件。
    public let duration: TimeInterval

    public init(anchorOffset: TimeInterval = 0, duration: TimeInterval = 0) {
        let upperBound = AudioClock.normalize(duration)
        self.duration = upperBound
        // 锚点也可能来自一次已经作废的调度，构造时顺手收进合法区间，
        // 这样外面拿到的时钟永远是「自洽」的。
        self.anchorOffset = AudioClock.clamp(anchorOffset, to: upperBound)
    }

    /// 节点还没开始渲染时的读数：就是锚点。
    /// 未播放、刚调度完但还没到 host time 起点、节点时间尚未生效，都走这一条。
    public var idleTime: TimeInterval { anchorOffset }

    /// 节点渲染了 `sampleTime` 个样本之后的播放位置。
    public func elapsed(sampleTime: Int64, sampleRate: Double) -> TimeInterval {
        // sampleRate 为 0 或非有限值时除法没有意义，退回锚点而不是产生 inf。
        guard sampleRate.isFinite, sampleRate > 0 else { return anchorOffset }
        // 起点被安排在未来的 host time 上时，playerTime 的样本数可能是负数；
        // 按 0 处理，否则进度条会在开播瞬间往回跳。
        let played = Double(max(sampleTime, 0)) / sampleRate
        return AudioClock.clamp(anchorOffset + played, to: duration)
    }

    /// 按当前时长夹紧一个秒数。
    public func clamped(_ seconds: TimeInterval) -> TimeInterval {
        AudioClock.clamp(seconds, to: duration)
    }

    /// 把秒数夹进 `[0, duration]`。
    ///
    /// NaN 归零（跳转到「不知道哪儿」只能从头来），正无穷归末尾，负无穷归零。
    /// 顺序不能调换：`NaN` 与任何数比较都是 false，必须最先拦掉。
    public static func clamp(_ seconds: TimeInterval, to duration: TimeInterval) -> TimeInterval {
        let upperBound = normalize(duration)
        if seconds.isNaN { return 0 }
        if seconds <= 0 { return 0 }
        if seconds >= upperBound { return upperBound }
        return seconds
    }

    /// 时长本身可能是 0、负数或者 inf（没加载、格式坏掉），统一成「没有时长」。
    private static func normalize(_ duration: TimeInterval) -> TimeInterval {
        (duration.isFinite && duration > 0) ? duration : 0
    }

    /// 秒数换算成帧位置。
    ///
    /// 非有限值不能直接换算：NaN 和负无穷归零（只能从头来），正无穷归末尾。
    public static func frames(for seconds: TimeInterval, sampleRate: Double) -> Int64 {
        guard sampleRate.isFinite, sampleRate > 0 else { return 0 }
        if seconds.isNaN || seconds <= 0 { return 0 }
        if seconds == .infinity { return Int64.max }
        let raw = (seconds * sampleRate).rounded(.down)
        // Double 乘出来的值可能超出 Int64 的表示范围，直接转换会崩在运行时。
        guard raw < Double(Int64.max) else { return Int64.max }
        return Int64(raw)
    }

    /// 帧位置换算成秒数。
    public static func seconds(forFrames frames: Int64, sampleRate: Double) -> TimeInterval {
        guard sampleRate.isFinite, sampleRate > 0, frames > 0 else { return 0 }
        return Double(frames) / sampleRate
    }

    /// 算出一次 `scheduleSegment` 该用的区间；`nil` 表示锚点已经贴着文件末尾，没有可播的内容。
    public static func segment(
        from seconds: TimeInterval,
        totalFrames: Int64,
        sampleRate: Double
    ) -> AudioSegment? {
        guard sampleRate.isFinite, sampleRate > 0, totalFrames > 0 else { return nil }
        let start = frames(for: seconds, sampleRate: sampleRate)
        // 先比大小再相减：起点可能已经被换算成 Int64.max，直接减会溢出崩溃。
        guard start < totalFrames else { return nil }
        return AudioSegment(
            startFrame: start,
            // 正常情况下 `AudioFormatValidator` 已经拦掉了超长文件；这里是最后一道闸，
            // 因为 `AVAudioFrameCount` 是 UInt32，越界转换是运行时崩溃而不是报错。
            frameCount: min(totalFrames - start, AudioFormatValidator.maximumFrameCount)
        )
    }
}

/// 一次调度的区间。用 Int64 保存，交给 `AVAudioFrameCount` 之前已经保证不会越界。
public struct AudioSegment: Equatable, Sendable {
    public let startFrame: Int64
    public let frameCount: Int64

    public init(startFrame: Int64, frameCount: Int64) {
        self.startFrame = startFrame
        self.frameCount = frameCount
    }
}
