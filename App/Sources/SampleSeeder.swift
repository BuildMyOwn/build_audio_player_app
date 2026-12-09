import Foundation
import KitPluginRuntime

/// 首次启动时把随包附带的示例音频复制到曲库目录。
///
/// 插件只认「目录里有哪些音频文件」，不关心文件从哪来；种子数据放在宿主这一层，
/// 是为了让曲库插件保持对来源无感（真实用户可以用「文件」App 往同一目录里丢歌）。
enum SampleSeeder {
    private static let markerName = ".seeded"

    static func seedIfNeeded(storage: StorageConfiguration) throws {
        guard let directory = try storage.resolveDirectory() else { return }

        let marker = directory.appendingPathComponent(markerName)
        guard !FileManager.default.fileExists(atPath: marker.path) else { return }

        // 找不到示例音频就什么都不做：写标记会让「资源没进包」变成永久的空曲库，
        // 下次启动也不会再试。
        guard let samples = Bundle.main.urls(forResourcesWithExtension: "wav", subdirectory: "SampleAudio"),
              !samples.isEmpty
        else { return }

        for sample in samples {
            let destination = directory.appendingPathComponent(sample.lastPathComponent)
            guard !FileManager.default.fileExists(atPath: destination.path) else { continue }
            try FileManager.default.copyItem(at: sample, to: destination)
        }

        try Data().write(to: marker)
    }
}
