import Foundation

/// 加载前的格式体检。
///
/// `AVAudioEngine` 对离谱的格式不是返回错误，而是抛 Objective-C 异常，
/// Swift 侧拦不住、只能整个进程崩掉。所以必须在连接节点之前自己把住这一关。
public enum AudioFormatValidator {
    /// 采样率下限与上限取自 `AVAudioSession` 文档给出的可用范围。
    public static let minimumSampleRate: Double = 3_000
    public static let maximumSampleRate: Double = 384_000
    public static let maximumChannelCount: Int = 32
    /// 单次 `scheduleSegment` 能表达的最大帧数，因为 `AVAudioFrameCount` 是 UInt32。
    /// 超过它的文件不拒绝的话，只能静默截断成「播到一半就结束」，比直接报错更难排查。
    public static let maximumFrameCount = Int64(UInt32.max)

    /// 返回拒绝的理由；`nil` 表示格式合法。
    public static func rejection(channelCount: Int, sampleRate: Double, frameCount: Int64) -> String? {
        guard (1...maximumChannelCount).contains(channelCount) else {
            return "声道数 \(channelCount) 不在 1...\(maximumChannelCount) 之间"
        }
        // NaN 和任何数比较都是 false，所以这里靠区间判断同时拦掉 NaN 与 ±inf。
        guard sampleRate >= minimumSampleRate, sampleRate <= maximumSampleRate else {
            return "采样率 \(sampleRate) 不在 \(Int(minimumSampleRate))...\(Int(maximumSampleRate)) Hz 之间"
        }
        guard frameCount > 0 else {
            return "文件长度是 \(frameCount) 帧，没有可播的内容"
        }
        guard frameCount <= maximumFrameCount else {
            return "文件长度 \(frameCount) 帧超过单次调度上限 \(maximumFrameCount)"
        }
        return nil
    }

    /// 校验失败时抛 `.unsupportedFormat`，并把具体理由拼进名字里，方便日志直接看懂。
    public static func validate(
        channelCount: Int,
        sampleRate: Double,
        frameCount: Int64,
        name: String
    ) throws {
        guard let reason = rejection(
            channelCount: channelCount,
            sampleRate: sampleRate,
            frameCount: frameCount
        ) else { return }
        throw AudioEngineError.unsupportedFormat("\(name)：\(reason)")
    }
}
