# 从零开发插件化 SwiftUI 音频播放器

配套仓库：[BuildMyOwn/build_audio_player_app](https://github.com/BuildMyOwn/build_audio_player_app)
课程页面：<https://kuaiyizhi.com/zh-cn/lessons/build_audio_player_app>

这个仓库是课程《从零开发插件化 SwiftUI 音频播放器》的完整工程：本地曲库、播放队列、锁屏与控制中心控制、后台播放，全部自己写；骨架是插件化的——每个功能是一个独立的 Swift Package，插件之间谁也不认识谁，只通过契约和事件对话。

## 环境

| 项目 | 版本（2026-12 实测） |
| --- | --- |
| Xcode | 27.2 |
| Swift | 6.0（严格并发） |
| 部署目标 | iOS 17.0 / macOS 14.0（包级测试在 macOS 上跑） |
| 工程生成 | XcodeGen |

## 运行

```bash
brew install xcodegen          # 只需一次
xcodegen generate              # 生成 AudioPlayerApp.xcodeproj（不进版本库）
open AudioPlayerApp.xcodeproj  # 选一个 iOS 17+ 模拟器，Run
```

命令行构建：

```bash
xcodebuild -project AudioPlayerApp.xcodeproj -scheme AudioPlayerApp \
  -destination 'generic/platform=iOS Simulator' \
  -configuration Debug CODE_SIGNING_ALLOWED=NO build
```

首次启动时 App 会把随包附带的示例音频（`App/Resources/SampleAudio/*.wav`）复制进曲库目录，所以一跑起来就有三首歌可播。示例音频由 `scripts/make-sample-audio.py` 生成，需要重新生成时：

```bash
python3 scripts/make-sample-audio.py App/Resources/SampleAudio
```

## 章节与 tag

每一章结束时的完整代码都打了 tag，可以随时 `git checkout` 对照：

| 章 | 内容 | tag |
| --- | --- | --- |
| 1 | 工程骨架：XcodeGen、SwiftPM 多包、四层分包 | `ch01-skeleton` |
| 2 | 插件运行时：协议、服务登记表、事件总线、宿主装配 | `ch02-plugin-runtime` |
| 3 | Provider 契约：领域模型、曲库与播放契约 | `ch03-providers` |
| 4 | 音频内核：AVAudioEngine、host time 调度、seek 与中断 | `ch04-audio-engine` |
| 5 | 播放服务插件：状态机、进度节拍器、播放模式 | `ch05-playback` |
| 6 | 曲库与持久化：SwiftData、目录导入、列表界面 | `ch06-library` |
| 7 | 播放器界面：共享 UI 组件包、播放器插件 | `ch07-ui` |
| 8 | 后台与锁屏：AVAudioSession、Now Playing、远程控制 | `ch08-now-playing` |
| 9 | 测试与上架：包级测试、验证脚本、签名与 Archive | `ch09-ship` |

`main` 分支是最终成品。

## 目录结构

```
App/                    宿主：只声明清单、摆放插件视图
  Sources/              AudioPlayerApp / AppManifest / RootView / SampleSeeder
  Resources/            示例音频
Packages/               每个功能一个 Swift Package，按章累积出现
  KitPluginRuntime/     插件协议、服务登记表、事件总线、宿主装配引擎
  ProviderLibrary/      曲库契约与 Track 模型
  ProviderPlayback/     播放契约、进度、模式、事件
  KitAudioEngine/       AVAudioEngine 内核
  KitPlayerUI/          共享 UI 组件
  PluginPlayback/       播放服务插件
  PluginLibrary/        曲库插件（SwiftData + 目录导入 + 列表）
  PluginPlayer/         播放器界面插件
  PluginNowPlaying/     锁屏与远程控制插件
scripts/                示例音频生成、验证脚本
project.yml             XcodeGen 工程描述
```

依赖方向只有一条：**Kit ← Provider ← Plugin ← Host**。插件之间不允许互相引用，需要别的功能时只拿对方的 Provider 契约。

## 测试

每个包都可以单独跑：

```bash
cd Packages/KitPluginRuntime && swift test
```

一次跑完全部包并构建 App（第 9 章加入 `scripts/verify.sh`）：

```bash
bash scripts/verify.sh
```

## 与 Cisum 的关系

这套四层分包、契约与事件解耦、宿主清单装配的骨架，来自真实上架产品 [Cisum](https://apps.apple.com/cn/app/cisum/id6466401036) 的工程实践。课程工程在两处做了教学化的取舍，正文里都写明了原因：

- 播放内核用 `AVAudioEngine` + `AVAudioPlayerNode`，而 Cisum 线上用的是 `AVPlayer`——自己排程才能讲清 host time、节点格式、完成回调这些真实坑。
- 状态管理用 `@Observable`，而 Cisum 线上用的是 `ObservableObject` / `@Published`——Observation 的依赖登记更适合讲「通过契约类型读状态也能刷新」。
