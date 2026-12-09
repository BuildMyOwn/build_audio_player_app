import SwiftUI

/// 跨平台的「窗口底色」：iOS 用 systemBackground，macOS 用 windowBackgroundColor。
public let platformBackground: Color = {
    #if canImport(UIKit)
    return Color(uiColor: .systemBackground)
    #else
    return Color(nsColor: .windowBackgroundColor)
    #endif
}()

/// 全局外观。宿主在清单里声明一次，所有插件从上下文里读同一份。
public struct Theme: Sendable, Equatable {
    public var accent: Color
    public var background: Color
    public var cardCornerRadius: CGFloat
    public var spacing: CGFloat

    public init(
        accent: Color = .accentColor,
        background: Color = platformBackground,
        cardCornerRadius: CGFloat = 16,
        spacing: CGFloat = 12
    ) {
        self.accent = accent
        self.background = background
        self.cardCornerRadius = cardCornerRadius
        self.spacing = spacing
    }

    public static let `default` = Theme()
}

/// 存储位置。插件不自己拼路径，统一由宿主给。
public struct StorageConfiguration: Sendable, Equatable {
    public enum Location: Sendable, Equatable {
        case applicationSupport
        case documents
        case inMemory
    }

    public let location: Location
    public let directoryName: String

    public init(location: Location = .applicationSupport, directoryName: String = "AudioPlayer") {
        self.location = location
        self.directoryName = directoryName
    }

    /// 解析成真实目录；`.inMemory` 返回 nil，表示数据只在内存里。
    public func resolveDirectory() throws -> URL? {
        switch location {
        case .inMemory:
            return nil
        case .applicationSupport:
            let base = try FileManager.default.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
            let directory = base.appendingPathComponent(directoryName, isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            return directory
        case .documents:
            let base = try FileManager.default.url(
                for: .documentDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
            let directory = base.appendingPathComponent(directoryName, isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            return directory
        }
    }
}
