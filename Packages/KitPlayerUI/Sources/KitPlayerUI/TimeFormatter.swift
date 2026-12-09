import Foundation

/// 秒数到文案的两套写法：界面上显示 `3:07`，读屏器念「3 分 7 秒」。
public enum TimeFormatter {
    public static func clock(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds > 0 else { return "0:00" }
        let total = Int(seconds.rounded(.down))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }

    public static func accessibilityClock(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds > 0 else { return "0 秒" }
        let total = Int(seconds.rounded(.down))
        let minutes = total / 60
        let secs = total % 60
        if minutes > 0 {
            return "\(minutes) 分 \(secs) 秒"
        }
        return "\(secs) 秒"
    }
}
