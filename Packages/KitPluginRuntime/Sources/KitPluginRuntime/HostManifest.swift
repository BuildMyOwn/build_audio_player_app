import Foundation

/// 宿主清单：App 只声明「我要哪些插件、什么外观、存哪儿」，具体怎么装配交给运行时。
///
/// 清单是宿主与插件之间唯一的耦合点：换插件、增减功能都只改这一份声明。
@MainActor
public struct HostManifest {
    public struct Entry {
        public let id: PluginID
        public let requires: [PluginID]
        public let make: @MainActor () -> any Plugin

        public init(
            id: PluginID,
            requires: [PluginID] = [],
            make: @escaping @MainActor () -> any Plugin
        ) {
            self.id = id
            self.requires = requires
            self.make = make
        }
    }

    public let entries: [Entry]
    public let theme: Theme
    public let storage: StorageConfiguration

    public init(entries: [Entry], theme: Theme = .default, storage: StorageConfiguration = .init()) {
        self.entries = entries
        self.theme = theme
        self.storage = storage
    }
}
