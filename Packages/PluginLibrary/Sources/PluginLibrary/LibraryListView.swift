import KitPlayerUI
import KitPluginRuntime
import Observation
import ProviderLibrary
import ProviderPlayback
import SwiftUI

/// 列表的数据源。只通过 `ServiceRegistry` 拿契约，不认识 `LibraryStore`。
@MainActor
@Observable
final class LibraryListModel {
    private(set) var tracks: [Track] = []
    private(set) var isLibraryAvailable = true

    private let services: ServiceRegistry
    private let events: EventBus
    private var handle: ObserverHandle?
    private var query = ""

    init(services: ServiceRegistry, events: EventBus) {
        self.services = services
        self.events = events
    }

    func start() {
        guard handle == nil else { return }
        // 凭证必须自己留着：`EventBus` 对它只持弱引用，丢了监听就失效。
        handle = events.observe(LibraryEvent.self) { [weak self] event in
            guard case let .libraryChanged(snapshot) = event else { return }
            self?.apply(snapshot)
        }
        reload()
    }

    func stop() {
        handle?.cancel()
        handle = nil
    }

    func setQuery(_ text: String) {
        guard text != query else { return }
        query = text
        reload()
    }

    func delete(at offsets: IndexSet) {
        guard let library = services.resolve(LibraryProviding.self) else { return }
        for index in offsets where tracks.indices.contains(index) {
            // 删除失败时库不会广播事件，列表自然保持原样，这里不需要再处理错误。
            try? library.remove(id: tracks[index].id)
        }
    }

    func play(_ track: Track) {
        guard let playback = services.resolve(PlaybackControlling.self) else { return }
        // 队列用当前可见列表：搜索结果里点歌，播完自然接上搜索结果里的下一首。
        let index = tracks.firstIndex(of: track) ?? 0
        playback.setQueue(tracks, startAt: index)
        playback.play()
    }

    private func apply(_ snapshot: [Track]) {
        // 事件带的是全量快照；带着搜索词时仍然回契约重新过滤，匹配规则只有一份。
        if query.isEmpty {
            tracks = snapshot
        } else {
            reload()
        }
    }

    private func reload() {
        guard let library = services.resolve(LibraryProviding.self) else {
            isLibraryAvailable = false
            tracks = []
            return
        }

        isLibraryAvailable = true
        tracks = (try? (query.isEmpty ? library.allTracks() : library.search(query))) ?? []
    }
}

/// 曲库列表。行内元素来自 `KitPlayerUI`，外观来自宿主主题，能力来自 `ServiceRegistry`。
struct LibraryListView: View {
    private let theme: Theme
    @State private var model: LibraryListModel
    @State private var query = ""

    init(services: ServiceRegistry, events: EventBus, theme: Theme) {
        self.theme = theme
        _model = State(initialValue: LibraryListModel(services: services, events: events))
    }

    var body: some View {
        // 搜索框需要导航栏才显示得出来，插件交出去的视图必须是自洽的，
        // 不能假设宿主一定会包一层 `NavigationStack`。
        NavigationStack {
            content
                .navigationTitle("曲库")
                .searchable(text: $query, prompt: "搜索标题、艺人或专辑")
                .onChange(of: query) { _, newValue in
                    model.setQuery(newValue)
                }
        }
        .task { model.start() }
        .onDisappear { model.stop() }
    }

    @ViewBuilder
    private var content: some View {
        if model.tracks.isEmpty {
            if model.isLibraryAvailable {
                EmptyStateView(
                    title: "曲库是空的",
                    message: "把音频文件放进存储目录，重新打开应用即可。",
                    systemImage: "music.note.list"
                )
            } else {
                EmptyStateView(
                    title: "曲库不可用",
                    message: "宿主里没有注册曲库能力。",
                    systemImage: "exclamationmark.triangle"
                )
            }
        } else {
            List {
                ForEach(model.tracks) { track in
                    Button {
                        model.play(track)
                    } label: {
                        row(track)
                    }
                    .buttonStyle(.plain)
                }
                .onDelete { offsets in
                    model.delete(at: offsets)
                }
            }
        }
    }

    private func row(_ track: Track) -> some View {
        HStack(spacing: theme.spacing) {
            ArtworkView(data: track.artworkData, size: 48, cornerRadius: theme.cardCornerRadius / 2)
            TrackTitleView(title: track.title, artist: track.artist.isEmpty ? "未知艺人" : track.artist)
            Spacer(minLength: 8)
            Text(TimeFormatter.clock(track.duration))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
    }
}
