import SwiftUI
import LilacShared

/// The desktop layout (ott.css): a header across the top with the brand, the destinations as words, search and
/// settings, and the page under it. A phone gets the same header, as the desktop's narrow window does.
struct DesktopWorkspace: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var downloads: DownloadStore
    @EnvironmentObject private var playback: PlaybackRouter
    @Environment(\.horizontalSizeClass) private var sizeClass
    @EnvironmentObject private var navigation: DesktopNavigation
    @State private var search = ""
    private let destinations: [(String, String)] = [("home", "홈"), ("catalog", "전체"), ("history", "시청기록"), ("favorites", "내 목록")]
    var body: some View {
        Group {
            if #available(iOS 26.0, *) { tabWorkspace }
            else { legacyWorkspace }
        }
            .background(LilacStyle.background)
            .environmentObject(navigation)
            .task(id: library.preferences.source) {
                // The saved catalog is read after launch: until then it looks empty and would be gathered again from the start.
                if !UIShowcase.enabled { await DesktopCatalog.shared.load() }
                // desktop catalog-title-retry: a source no longer chosen is not gathered, nor its title retry scheduled.
                if !UIShowcase.enabled && !DesktopCatalog.shared.source.isEmpty && DesktopCatalog.shared.source != library.preferences.source {
                    DesktopCatalog.shared.stop()
                }
                if !UIShowcase.enabled && !DesktopCatalog.shared.running &&
                    ((DesktopCatalog.shared.catalogs[library.preferences.source] ?? []).isEmpty || DesktopCatalog.shared.needsRefresh(library.preferences.source)) {
                    DesktopCatalog.shared.start(library.preferences.source)
                }
            }
            .onChange(of: navigation.query) { search = $0 }
            .alert("다운로드", isPresented: Binding(get: { downloads.notice != nil && playback.presentation == nil }, set: { if !$0 { downloads.notice = nil } })) {
                Button("확인") { downloads.notice = nil }
                Button("다운로드 보기") { downloads.notice = nil; navigation.section = "favorites"; navigation.showDownloads = true }
            } message: { Text(downloads.notice ?? "") }
    }
    /// The desktop layout for systems before iOS 26: the header across the top, the page under it.
    private var legacyWorkspace: some View {
        VStack(spacing: 0) {
            header
            // A source chosen is the desktop's location.reload(): each page (its lists, errors and open series) starts
            // again for it. 설정 stays where it is scrolled to.
            page.id(navigation.section == "settings" ? navigation.section : navigation.section + "|" + library.preferences.source)
                .modifier(LilacAppearMotion()).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
    /// iOS 26: the destinations as the liquid-glass tab bar, 검색 in the system's search tab. A source chosen still
    //  reloads the pages for it; switching tabs keeps each page where it was.
    @available(iOS 26.0, *)
    private var tabWorkspace: some View {
        TabView(selection: Binding(
            // 시청기록 is a chip of 내 목록 in the tab layout: heading for it still lights up this tab.
            get: { navigation.section == "history" ? "favorites" : navigation.section },
            set: { navigation.section = $0 })) {
            Tab("홈", systemImage: "house", value: "home") { tabPage("home") { HomeView(workspace: true) { navigation.section = "search" } } }
            Tab("전체", systemImage: "square.grid.2x2", value: "catalog") { tabPage("catalog") { DesktopFullCatalog() } }
            Tab("내 목록", systemImage: "heart", value: "favorites") { tabPage("favorites") { DesktopSavedView() } }
            Tab("설정", systemImage: "gearshape", value: "settings") { tabPage("settings") { SettingsView() } }
            Tab("검색", systemImage: "magnifyingglass", value: "search", role: .search) { tabPage("search") { CatalogView() } }
        }
    }
    @ViewBuilder private func tabPage<Content: View>(_ key: String, @ViewBuilder content: () -> Content) -> some View {
        content()
            .id(key == "settings" ? key : key + "|" + library.preferences.source)
            .modifier(LilacAppearMotion())
            .accessibilityIdentifier(key == "settings" ? "workspace-settings" : "workspace-route-" + key)
    }
    private var header: some View {
        HStack(spacing: sizeClass == .regular ? 24 : 4) {
            Button { navigation.section = "home" } label: {
                Text("LiLac").font(.system(size: sizeClass == .regular ? 24 : 19, weight: .heavy)).foregroundStyle(LilacStyle.accent)
            }.buttonStyle(LilacPressButtonStyle()).accessibilityLabel("홈")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(destinations, id: \.0) { key, title in
                        let active = navigation.section == key
                        Button { navigation.section = key } label: {
                            Text(title).font(.system(size: 14, weight: active ? .bold : .medium))
                                .foregroundStyle(active ? LilacStyle.text : LilacStyle.muted)
                                .padding(.horizontal, sizeClass == .regular ? 12 : 5).padding(.vertical, 8).fixedSize()
                        }.buttonStyle(LilacPressButtonStyle()).accessibilityIdentifier("workspace-route-" + key)
                    }
                }
            }.padding(.leading, sizeClass == .regular ? 0 : 4)
            if sizeClass == .regular {
                HStack(spacing: 9) {
                    Image(systemName: "magnifyingglass").foregroundStyle(LilacStyle.muted)
                    TextField("보고 싶은 애니메이션을 검색해 보세요", text: $search).font(.system(size: 14))
                        .submitLabel(.search).onSubmit { navigation.search(search) }
                    if !search.isEmpty { Button { search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(LilacStyle.muted) }.accessibilityLabel("검색어 지우기") }
                }.padding(.horizontal, 14).frame(width: 270, height: 38)
                    .background(LilacStyle.card, in: Capsule()).overlay(Capsule().stroke(LilacStyle.line))
            } else {
                headerIcon("magnifyingglass", label: "검색", active: navigation.section == "search") { navigation.section = "search" }
                    .accessibilityIdentifier("workspace-route-search")
            }
            // The content source is chosen in 설정 alone, as on desktop (no menu beside the gear).
            headerIcon("gearshape", label: "설정", active: navigation.section == "settings") { navigation.section = "settings" }
                .accessibilityIdentifier("workspace-settings")
        }.padding(.horizontal, LilacStyle.gutter(sizeClass)).frame(height: 54)
            .background(LilacStyle.background)
            .overlay(alignment: .bottom) { if navigation.section != "home" { LilacStyle.line.frame(height: 1) } }
    }
    private func headerIcon(_ name: String, label: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.system(size: 18, weight: .semibold))
                .foregroundStyle(active ? LilacStyle.accent : LilacStyle.text.opacity(0.85)).frame(width: 34, height: 36)
        }.buttonStyle(LilacPressButtonStyle()).accessibilityLabel(label)
    }
    @ViewBuilder private var page: some View {
        switch navigation.section {
        case "catalog": DesktopFullCatalog()
        case "search": CatalogView()
        case "history": DesktopHistoryView()
        case "favorites": DesktopSavedView()
        case "local": LocalVideoView()
        case "settings": SettingsView()
        default: HomeView(workspace: true) { navigation.section = "search" }
        }
    }
}

/// 내 목록 (desktop libraryView): the saved series and the finished downloads, chosen with the desktop's chips.
struct DesktopSavedView: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var downloads: DownloadStore
    @EnvironmentObject private var navigation: DesktopNavigation
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var tab = 0
    /// 저장순 / 회차 업데이트순, kept across launches (desktop #22).
    @AppStorage("libraryOrder") private var order = "saved"
    @ObservedObject private var recent = DesktopRecentUpdates.shared
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 2) {
                Button { tab = 0 } label: { LilacChip(text: "내 목록 \(library.favorites.count)", selected: tab == 0) }.buttonStyle(.plain)
                Button { tab = 1 } label: { LilacChip(text: "시청기록", selected: tab == 1) }.buttonStyle(.plain)
                Button { tab = 2 } label: { LilacChip(text: "다운로드 완료 \(downloads.entries.filter { $0.localFile != nil }.count)", selected: tab == 2) }.buttonStyle(.plain)
            }.padding(3).background(LilacStyle.card2, in: RoundedRectangle(cornerRadius: 8))
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, LilacStyle.gutter(sizeClass)).padding(.vertical, 12)
            if tab == 1 { DesktopHistoryView() }
            else if tab == 2 { NavigationStack { DownloadsView().toolbar(.hidden, for: .navigationBar) } }
            else {
                NavigationStack {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 6) {
                                Button { order = "saved" } label: { LilacChip(text: "저장순", selected: order == "saved") }.buttonStyle(.plain)
                                Button { order = "updated" } label: { LilacChip(text: "회차 업데이트순", selected: order == "updated") }.buttonStyle(.plain)
                            }
                            if order == "updated" { Text(recent.libraryNote).font(.caption).foregroundStyle(LilacStyle.muted) }
                            if library.favorites.isEmpty {
                                LilacEmptyState(icon: "heart", title: "아직 담은 작품이 없어요", message: "작품의 하트 버튼을 눌러 내 목록에 추가해 보세요.")
                            } else {
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 26) {
                                    ForEach(order == "updated" ? recent.ordered(library.favorites) : library.favorites) { saved in
                                        NavigationLink { DetailView(summary: recent.shown(saved), source: saved.source) } label: { AnimePosterCard(anime: recent.shown(saved), watched: watchedCount(saved)) }
                                            .buttonStyle(.plain).contextMenu { Button("내 목록에서 삭제", role: .destructive) { library.toggle(saved.anime, source: saved.source) } }
                                    }
                                }
                            }
                        }.padding(.horizontal, LilacStyle.gutter(sizeClass)).padding(.bottom, 30)
                    }.background(LilacStyle.background).toolbar(.hidden, for: .navigationBar)
                        .task(id: order + library.favorites.map(\.id).joined(separator: "|")) { if !UIShowcase.enabled { await recent.loadLibrary(library.favorites, order: order) } }
                }
            }
        }.background(LilacStyle.background)
            .onAppear { if navigation.showDownloads { tab = 2; navigation.showDownloads = false } else if navigation.section == "history" { tab = 1 } }
            .onChange(of: navigation.showDownloads) { if $0 { tab = 2; navigation.showDownloads = false } }
            // 계속 시청하기 > and the start screen still name 시청기록: in the tab layout that is this page's chip.
            .onChange(of: navigation.section) { if $0 == "history" { tab = 1 } }
    }
}

/// 시청기록 (desktop historyView, mobile-parity .history-list): wide stills in a grid, the progress inside them, the
/// title and episode under them; 선택 picks several to remove.
extension DesktopSavedView {
    /// An episode counts as watched at 90% (the episode list's ✓ 시청함 bar).
    func watchedCount(_ saved: SavedAnime) -> Int {
        library.history.filter { $0.anime.id == saved.id && ($0.duration > 0 ? $0.position / $0.duration : ($0.progressPercent ?? 0) / 100) >= 0.9 }.count
    }
}


/// 시청 통계: what the history itself says — nothing tracked beyond it. Reached by the chart button in the history header.
struct WatchStatsView: View {
    @EnvironmentObject private var library: LibraryStore
    @Environment(\.dismiss) private var dismiss
    private var watched: [WatchEntry] {
        library.history.filter { ($0.duration > 0 ? $0.position / $0.duration : ($0.progressPercent ?? 0) / 100) >= 0.9 }
    }
    private var monthCount: Int {
        let month = Calendar.current.dateInterval(of: .month, for: Date())
        return watched.filter { month?.contains($0.updatedAt) == true }.count
    }
    private var week: [(String, Int)] {
        let calendar = Calendar.current, today = calendar.startOfDay(for: Date())
        return (0..<7).reversed().map { back -> (String, Int) in
            let day = calendar.date(byAdding: .day, value: -back, to: today) ?? today
            let next = calendar.date(byAdding: .day, value: 1, to: day) ?? day
            let count = watched.filter { $0.updatedAt >= day && $0.updatedAt < next }.count
            let formatter = DateFormatter(); formatter.dateFormat = "E"
            return (formatter.string(from: day), count)
        }
    }
    private var genres: [(String, Int)] {
        var counts: [String: Int] = [:]
        for entry in watched { for genre in entry.anime.anime.genres.prefix(2) { counts[genre, default: 0] += 1 } }
        return counts.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.prefix(5).map { ($0.key, $0.value) }
    }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 10) {
                        statCard("이번 달", "\(monthCount)화")
                        statCard("총 시청", "\(watched.count)화")
                        statCard("본 작품", "\(Set(watched.map(\.anime.id)).count)개")
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text("최근 7일").font(.system(size: 15, weight: .bold)).foregroundStyle(LilacStyle.text)
                        HStack(alignment: .bottom, spacing: 8) {
                            ForEach(week, id: \.0) { day, count in
                                VStack(spacing: 5) {
                                    Text(count > 0 ? "\(count)" : "").font(.system(size: 10, weight: .semibold)).foregroundStyle(LilacStyle.accent)
                                    RoundedRectangle(cornerRadius: 3).fill(count > 0 ? LilacStyle.accent : LilacStyle.card2)
                                        .frame(height: max(4, CGFloat(count) * 14))
                                    Text(day).font(.system(size: 10)).foregroundStyle(LilacStyle.muted)
                                }.frame(maxWidth: .infinity)
                            }
                        }.frame(height: 120, alignment: .bottom)
                    }.padding(14).background(LilacStyle.card, in: RoundedRectangle(cornerRadius: LilacStyle.radius))
                    if !genres.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("많이 본 장르").font(.system(size: 15, weight: .bold)).foregroundStyle(LilacStyle.text)
                            ForEach(genres, id: \.0) { genre, count in
                                HStack {
                                    Text(genre).font(.system(size: 13)).foregroundStyle(LilacStyle.text)
                                    Spacer()
                                    GeometryReader { geometry in
                                        ZStack(alignment: .leading) {
                                            Capsule().fill(LilacStyle.card2)
                                            Capsule().fill(LilacStyle.accent.opacity(0.8)).frame(width: geometry.size.width * CGFloat(count) / CGFloat(genres[0].1))
                                        }
                                    }.frame(width: 120, height: 6)
                                    Text("\(count)화").font(.system(size: 11, weight: .medium)).foregroundStyle(LilacStyle.muted).frame(width: 36, alignment: .trailing)
                                }
                            }
                        }.padding(14).background(LilacStyle.card, in: RoundedRectangle(cornerRadius: LilacStyle.radius))
                    }
                    Text("90% 넘게 본 회차를 시청한 것으로 셉니다.").font(.system(size: 11)).foregroundStyle(LilacStyle.muted)
                }.padding(18)
            }.background(LilacStyle.background)
            .navigationTitle("시청 통계").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("닫기") { dismiss() } } }
        }
    }
    private func statCard(_ label: String, _ value: String) -> some View {
        VStack(spacing: 5) {
            Text(value).font(.system(size: 22, weight: .heavy)).foregroundStyle(LilacStyle.accent)
            Text(label).font(.system(size: 11)).foregroundStyle(LilacStyle.muted)
        }.frame(maxWidth: .infinity).padding(.vertical, 14).background(LilacStyle.card, in: RoundedRectangle(cornerRadius: LilacStyle.radius))
    }
}

struct DesktopHistoryView: View {
    @EnvironmentObject private var library: LibraryStore
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var selecting = false
    @State private var selected: Set<String> = []
    @State private var clear = false
    @State private var query = ""
    @State private var stats = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(alignment: .bottom) {
                        Text("시청기록").font(.system(size: 28, weight: .heavy)).foregroundStyle(LilacStyle.text)
                        Spacer()
                        if selecting {
                            Button("전체 선택") { selected = Set(groups.map(\.id)) }.buttonStyle(LilacOutlineButtonStyle())
                            Button("삭제", role: .destructive) { library.deleteHistory(ids: Set(groups.filter { selected.contains($0.id) }.flatMap { $0.entries.map(\.id) })); selected = []; selecting = false }
                                .buttonStyle(LilacOutlineButtonStyle()).disabled(selected.isEmpty)
                        }
                        Button { stats = true } label: { Image(systemName: "chart.bar") .font(.system(size: 13, weight: .semibold)) }
                            .buttonStyle(LilacOutlineButtonStyle()).disabled(library.history.isEmpty).accessibilityLabel("시청 통계")
                        Button(selecting ? "취소" : "선택") { selecting.toggle(); selected = [] }.buttonStyle(LilacOutlineButtonStyle()).disabled(library.history.isEmpty)
                        if !selecting {
                            Button("전체 삭제", role: .destructive) { clear = true }.buttonStyle(LilacOutlineButtonStyle()).disabled(library.history.isEmpty)
                        }
                    }
                    if selecting { Text("\(selected.count)개 선택").font(.caption).foregroundStyle(LilacStyle.muted) }
                    if library.history.count > 4 {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass").foregroundStyle(LilacStyle.muted).font(.system(size: 13))
                            TextField("기록에서 찾기", text: $query).font(.system(size: 14)).foregroundStyle(LilacStyle.text)
                            if !query.isEmpty { Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(LilacStyle.muted) }.buttonStyle(.plain) }
                        }.padding(.horizontal, 12).padding(.vertical, 9).background(LilacStyle.card2, in: RoundedRectangle(cornerRadius: 8))
                    }
                    if library.history.isEmpty { LilacEmptyState(icon: "clock", title: "시청 기록이 없습니다", message: "재생한 작품이 여기에 표시됩니다.") }
                    else if groups.isEmpty { Text("‘\(query)’ 기록이 없습니다").font(.system(size: 13)).foregroundStyle(LilacStyle.muted).frame(maxWidth: .infinity).padding(.top, 30) }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: sizeClass == .regular ? 220 : 150), spacing: 10)], spacing: 16) {
                        ForEach(groups) { group in
                            if selecting {
                                Button { if !selected.insert(group.id).inserted { selected.remove(group.id) } } label: { card(group) }.buttonStyle(.plain)
                            } else {
                                PlaybackButton(item: PlaybackItem(entry: group.latest)) { card(group) }.buttonStyle(.plain)
                                    .contextMenu { Button("기록에서 삭제", role: .destructive) { library.deleteHistory(ids: Set(group.entries.map(\.id))) } }
                            }
                        }
                    }
                }.padding(.horizontal, LilacStyle.gutter(sizeClass)).padding(.vertical, 20)
            }.background(LilacStyle.background).toolbar(.hidden, for: .navigationBar)
                .sheet(isPresented: $stats) { WatchStatsView().environmentObject(library) }
                .confirmationDialog("시청 기록을 모두 삭제할까요?", isPresented: $clear, titleVisibility: .visible) {
                    Button("전체 삭제", role: .destructive) { library.clearHistory(); selected = [] }
                }
        }
    }
    /// A work's entries merged into one card (desktop historyView is per episode, but a finished episode's card
    /// never leaves, so a series buried the list in itself): the latest one speaks for the work, the count says how many.
    struct HistoryGroup: Identifiable {
        let id: String
        let entries: [WatchEntry]
        var latest: WatchEntry { entries.max(by: { $0.updatedAt < $1.updatedAt }) ?? entries[0] }
    }
    private var groups: [HistoryGroup] {
        let entries = query.isEmpty ? library.history : library.history.filter {
            $0.anime.title.localizedCaseInsensitiveContains(query) || $0.episodeTitle.localizedCaseInsensitiveContains(query)
        }
        // A work watched on more than one source is one card.
        let works = UnifiedSources.shared.workIDs(library.history)
        return Dictionary(grouping: entries, by: { works[$0.anime.id] ?? $0.anime.id }).values
            .map { HistoryGroup(id: works[$0[0].anime.id] ?? $0[0].anime.id, entries: $0) }
            .sorted { ($0.latest.updatedAt) > ($1.latest.updatedAt) }
    }
    private func card(_ group: HistoryGroup) -> some View {
        let entry = group.latest
        let progress = entry.duration > 0 ? min(entry.position / entry.duration, 1) : (entry.progressPercent ?? 0) / 100
        return VStack(alignment: .leading, spacing: 0) {
            GeometryReader { geometry in
                HistoryArtwork(entry: entry, width: geometry.size.width, height: geometry.size.height)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay {
                        Image(systemName: selecting ? (selected.contains(group.id) ? "checkmark.circle.fill" : "circle") : "play.fill")
                            .font(.system(size: selecting ? 24 : 18)).foregroundStyle(selecting && selected.contains(group.id) ? LilacStyle.accent : .white)
                            .frame(width: 44, height: 44).background(.black.opacity(0.6), in: Circle())
                    }
                    .overlay(alignment: .topTrailing) {
                        if group.entries.count > 1 {
                            Text("\(group.entries.count)편").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
                                .padding(.horizontal, 8).padding(.vertical, 4).background(.black.opacity(0.55), in: Capsule()).padding(8)
                        }
                    }
                    .overlay(alignment: .bottom) {
                        ZStack(alignment: .leading) {
                            Capsule().fill(.white.opacity(0.36))
                            Capsule().fill(LilacStyle.accent).frame(width: max(0, (geometry.size.width - 16) * progress))
                        }.frame(height: 4).padding(8)
                    }
            }.aspectRatio(16 / 9, contentMode: .fit)
            AnimeDisplayTitle(anime: entry.anime.anime, source: entry.anime.source).font(.system(size: 14, weight: .semibold)).foregroundStyle(LilacStyle.text).lineLimit(1).padding(.top, 8)
            Text(entry.episodeTitle).font(.system(size: 12)).foregroundStyle(LilacStyle.accent).lineLimit(1).padding(.top, 3)
            Text(entry.updatedAt, style: .relative).font(.system(size: 11)).foregroundStyle(LilacStyle.muted).padding(.top, 2)
        }
    }
}
