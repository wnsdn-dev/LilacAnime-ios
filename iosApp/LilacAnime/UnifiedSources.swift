import SwiftUI
import LilacShared

/// One work as a source lists it.
struct SourceMatch: Identifiable {
    let source: String
    let anime: Anime
    var id: String { source + ":" + anime.id }
}

/// The sources used as one: a search goes to every source at once and the same work found on several is one card, and a
/// work's page finds it on the other sources so it can be played from whichever one has it.
@MainActor
final class UnifiedSources {
    static let shared = UnifiedSources()
    private let service = IosServices()
    private var found: [String: Task<[SourceMatch], Never>] = [:]
    /// What the look-ups found, kept for a week across launches (opening a work then asks no other source).
    private struct Kept: Codable { var time: Date; var matches: [SavedAnime] }
    private let keptFile = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("unified-sources.json")
    private lazy var kept: [String: Kept] = (try? JSONDecoder().decode([String: Kept].self, from: Data(contentsOf: keptFile))) ?? [:]
    private func keep(_ key: String, _ matches: [SourceMatch]) {
        kept[key] = Kept(time: Date(), matches: matches.map { SavedAnime($0.anime, source: $0.source) })
        if kept.count > 3000 { for old in kept.sorted(by: { $0.value.time < $1.value.time }).prefix(500) { kept[old.key] = nil } }
        let value = kept, file = keptFile
        Task.detached(priority: .utility) { if let data = try? JSONEncoder().encode(value) { try? data.write(to: file, options: .atomic) } }
    }

    /// The preferred source first, then the rest in the settings' order.
    static func order(preferred: String) -> [String] {
        ContentSources.keys.contains(preferred) ? [preferred] + ContentSources.keys.filter { $0 != preferred } : ContentSources.keys
    }

    /// Animenosub's and Miruro's searches are English only, and the Korean sites list Korean titles only.
    static func accepts(_ source: String, query: String) -> Bool {
        let korean = TitleCandidates.shared.isKorean(title: query)
        if ["animenosub", "miruro"].contains(source) { return !korean }
        if ["ohli24", "linkani"].contains(source) { return korean }
        return true
    }

    /// One source's answer to a query; a source slower than [timeout] seconds counts as having none, so one slow site
    /// does not hold the others' results back.
    func browse(_ source: String, _ query: String, timeout: Double = 12) async -> [Anime] {
        await withCheckedContinuation { done in
            var finished = false
            let finish: ([Anime]) -> Void = { values in if !finished { finished = true; done.resume(returning: values) } }
            service.browse(sourceKey: source, query: query, page: 1,
                           filter: AnimeSnapshot.shared.fullFilter(genre: "", year: "", season: "", format: "", status: "", studio: "")) { values, _ in
                finish(values ?? [])
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) { finish([]) }
        }
    }

    /// What says two listings are one work: their AniList id, or one of their names in any language, read whole
    /// (numbers kept: "2기" and "3기", "Part 3" are other works) and with no season mark saying otherwise.
    /// Aliases and TMDB's names are not used: they name the series, every season alike.
    struct Identity {
        var anilist: Int?
        var keys: Set<String>
        var seasons: Set<Int>
        func same(_ other: Identity) -> Bool {
            if let a = anilist, let b = other.anilist { return a == b }
            if !seasons.isEmpty, !other.seasons.isEmpty, seasons.isDisjoint(with: other.seasons) { return false }
            return !keys.isDisjoint(with: other.keys)
        }
    }
    static func key(_ title: String) -> String {
        // "시즌3", "시즌 3" and "3기" are one season in Korean titles.
        let korean = title.replacingOccurrences(of: "시즌\\s*(\\d+)", with: "$1기", options: .regularExpression)
        return DesktopTitleRules.shared.compareKey(title: korean).filter { !$0.isWhitespace }
    }
    static func identity(_ anime: Anime, source: String) -> Identity {
        let name = DesktopCatalog.shared.record(anime, source: source)
        let titles = [anime.title, anime.english, anime.romaji, anime.native, name?.korean ?? "", name?.english ?? ""].filter { !$0.isEmpty }
        let anilist = anime.anilistId?.intValue ?? name.flatMap { $0.anilist > 0 ? $0.anilist : nil }
        let seasons = Set(titles.compactMap { DesktopTitleRules.shared.explicitSeason(title: $0)?.intValue })
        return Identity(anilist: anilist, keys: Set(titles.map(key).filter { $0.count >= 2 }), seasons: seasons)
    }

    // MARK: search

    struct Hit: Identifiable {
        let source: String
        let anime: Anime
        var others: [SourceMatch] = []
        var id: String { source + ":" + anime.id }
        var sources: [String] { [source] + others.map(\.source) }
    }

    /// Each source's answers in turn (every source's first, then every second ...) so the best of each come first. Two
    /// listings that are one work are joined, and so is everything joined to either (a Korean site's listing reaches
    /// Miruro's through RE:Anime's, which has both the Korean name and the AniList id), never two of one source.
    static func merge(_ lists: [String: [Anime]], order: [String]) -> [Hit] {
        var items: [(source: String, anime: Anime, identity: Identity)] = []
        let longest = lists.values.map(\.count).max() ?? 0
        for index in 0..<longest {
            for source in order {
                guard let list = lists[source], index < list.count else { continue }
                items.append((source, list[index], identity(list[index], source: source)))
            }
        }
        var parent = Array(items.indices), sources = items.map { Set([$0.source]) }
        func root(_ i: Int) -> Int { var i = i; while parent[i] != i { parent[i] = parent[parent[i]]; i = parent[i] }; return i }
        for i in items.indices {
            for j in items.indices where j > i && items[i].identity.same(items[j].identity) {
                let a = root(i), b = root(j)
                guard a != b, sources[a].isDisjoint(with: sources[b]) else { continue }
                let (keep, gone) = a < b ? (a, b) : (b, a)
                parent[gone] = keep; sources[keep].formUnion(sources[gone])
            }
        }
        var hits: [Hit] = [], at: [Int: Int] = [:]
        for i in items.indices {
            let group = root(i)
            if let index = at[group] { hits[index].others.append(SourceMatch(source: items[i].source, anime: items[i].anime)) }
            else { at[group] = hits.count; hits.append(Hit(source: items[i].source, anime: items[i].anime)) }
        }
        return hits
    }

    /// Every source searched for the query and its other-language titles at once; [progress] is given the cards so far
    /// each time a source answers.
    func search(_ queries: [String], preferred: String, progress: (([Hit]) -> Void)? = nil) async -> [Hit] {
        await DesktopCatalog.shared.load()
        let order = Self.order(preferred: preferred)
        var lists: [String: [Anime]] = [:]
        await withTaskGroup(of: (String, [Anime]).self) { group in
            for source in order {
                let usable = Array(queries.filter { Self.accepts(source, query: $0) }.prefix(3))
                for query in usable { group.addTask { (source, await self.browse(source, query)) } }
            }
            for await (source, values) in group {
                var list = lists[source] ?? []
                let known = Set(list.map(\.id))
                list += values.filter { !known.contains($0.id) }
                lists[source] = list
                if !values.isEmpty { progress?(Self.merge(lists, order: order)) }
            }
        }
        return Self.merge(lists, order: order)
    }

    // MARK: one work's watch history across sources

    private var identities: [String: Identity] = [:]
    private var identitiesRevision = -1
    private var works: (signature: Int, map: [String: String])?
    private func identity(of saved: SavedAnime) -> Identity {
        if identitiesRevision != DesktopCatalog.shared.namesRevision { identities = [:]; works = nil; identitiesRevision = DesktopCatalog.shared.namesRevision }
        if let known = identities[saved.id] { return known }
        let value = Self.identity(saved.anime, source: saved.source)
        identities[saved.id] = value
        return value
    }
    /// Each history work's id (source:id) mapped to the id standing for its work: the same show watched on two sources
    /// is one work. Kept until the history's works or the known names change.
    func workIDs(_ history: [WatchEntry]) -> [String: String] {
        var hasher = Hasher()
        for entry in history { hasher.combine(entry.anime.id) }
        hasher.combine(DesktopCatalog.shared.namesRevision)
        let signature = hasher.finalize()
        if let works, works.signature == signature { return works.map }
        var canonical: [(String, Identity)] = [], map: [String: String] = [:]
        for entry in history where map[entry.anime.id] == nil {
            let identity = identity(of: entry.anime)
            if let same = canonical.first(where: { $0.1.same(identity) }) { map[entry.anime.id] = same.0 }
            else { canonical.append((entry.anime.id, identity)); map[entry.anime.id] = entry.anime.id }
        }
        works = (signature, map)
        return map
    }
    /// The history ids (source:id) that are this work: its own and its other sources', and any watched elsewhere
    /// under a name it goes by.
    func historyIDs(of anime: Anime, source: String, also: [String], history: [WatchEntry]) -> Set<String> {
        let map = workIDs(history)
        var own = Set([source + ":" + anime.id] + also)
        let wanted = Self.identity(anime, source: source)
        let saved = Dictionary(history.map { ($0.anime.id, $0.anime) }, uniquingKeysWith: { first, _ in first })
        for (id, _) in map where !own.contains(id) {
            if let work = saved[id], identity(of: work).same(wanted) { own.insert(id) }
        }
        let works = Set(own.compactMap { map[$0] })
        return own.union(map.filter { works.contains($0.value) }.keys)
    }

    // MARK: one episode on another source

    /// The episode of the same number on another source that has the work (sources tried in their order), to play
    /// there when this source's servers all fail.
    func elsewhere(_ item: PlaybackItem) async -> PlaybackItem? {
        let matches = await matches(for: item.anime.anime, source: item.anime.source)
        for match in matches {
            let detail: SourceDetail? = await withCheckedContinuation { done in
                service.detail(summary: match.anime, sourceKey: match.source) { value, _ in done.resume(returning: value) }
            }
            guard let detail else { continue }
            let episodes = detail.servers.flatMap(\.episodes)
            let same = episodes.filter { $0.playable && !$0.dubbed && Int($0.number) == item.number }
            guard let episode = same.first(where: { $0.displayNumber == item.displayNumber }) ?? same.first else { continue }
            let list = detail.servers.first { $0.episodes.contains { $0.id == episode.id } }?.episodes ?? episodes
            return PlaybackItem(anime: SavedAnime(AnimeSnapshot.shared.withEpisodes(anime: detail.anime, episodes: list), source: match.source), episode: episode)
        }
        return nil
    }

    // MARK: one work on the other sources

    /// The work on every other source that has it (asked once per work and kept).
    func matches(for anime: Anime, source: String) async -> [SourceMatch] {
        let key = source + ":" + anime.id
        if let task = found[key] { return await task.value }
        if let saved = kept[key], Date().timeIntervalSince(saved.time) < 7 * 86400 {
            return saved.matches.map { SourceMatch(source: $0.source, anime: $0.anime) }
        }
        let task = Task { await self.lookUp(anime, source: source) }
        found[key] = task
        return await task.value
    }

    private func lookUp(_ anime: Anime, source: String) async -> [SourceMatch] {
        await DesktopCatalog.shared.load()
        let name = DesktopCatalog.shared.record(anime, source: source)
        var titles: [String] = []
        for title in [name?.korean ?? "", anime.title, anime.english, anime.romaji, name?.english ?? ""] + (name?.aliases ?? [])
            where !title.isEmpty && !titles.contains(title) { titles.append(title) }
        // A work with only Korean or only other names is looked up under its other-language title too.
        let korean = titles.contains { TitleCandidates.shared.isKorean(title: $0) }, other = titles.contains { !TitleCandidates.shared.isKorean(title: $0) }
        let credential = SecureKeys.load("tmdb")
        if !(korean && other), let first = titles.first, !credential.isEmpty {
            let remote: [String] = await withCheckedContinuation { done in
                service.titleVariants(query: first, credential: credential) { values, _ in done.resume(returning: values ?? []) }
            }
            for value in remote.prefix(4) where !titles.contains(value) { titles.append(value) }
        }
        // The other-language names found are searched for; the match is still judged on the work's own names.
        let wanted = Self.identity(anime, source: source)
        var matches: [String: SourceMatch] = [:]
        await withTaskGroup(of: SourceMatch?.self) { group in
            for site in ContentSources.keys where site != source {
                let queries = Array(titles.filter { Self.accepts(site, query: $0) }.prefix(2))
                group.addTask { @MainActor in
                    for query in queries {
                        let values = await self.browse(site, query)
                        if let hit = values.first(where: { wanted.same(Self.identity($0, source: site)) }) { return SourceMatch(source: site, anime: hit) }
                    }
                    return nil
                }
            }
            for await match in group { if let match { matches[match.source] = match } }
        }
        let found = ContentSources.keys.compactMap { matches[$0] }
        if found.isEmpty { self.found[source + ":" + anime.id] = nil } else { keep(source + ":" + anime.id, found) }
        return found
    }
}

/// The sources a work is on, the one shown marked; another picked plays the work from there.
struct SourceSwitcher: View {
    let current: String
    let matches: [SourceMatch]
    let searching: Bool
    let pick: (SourceMatch) -> Void
    var body: some View {
        if searching || !matches.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Text("소스").font(.system(size: 12, weight: .bold)).foregroundStyle(LilacStyle.muted)
                    LilacChip(text: ContentSources.name(current), selected: true)
                    ForEach(matches) { match in
                        Button { pick(match) } label: { LilacChip(text: ContentSources.name(match.source), selected: false) }
                            .buttonStyle(LilacPressButtonStyle()).accessibilityLabel(ContentSources.name(match.source) + "에서 보기")
                    }
                    if searching { ProgressView().controlSize(.small).tint(LilacStyle.accent).padding(.leading, 4) }
                }
            }
        }
    }
}
