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

    func browse(_ source: String, _ query: String) async -> [Anime] {
        await withCheckedContinuation { done in
            service.browse(sourceKey: source, query: query, page: 1,
                           filter: AnimeSnapshot.shared.fullFilter(genre: "", year: "", season: "", format: "", status: "", studio: "")) { values, _ in
                done.resume(returning: values ?? [])
            }
        }
    }

    /// What says two listings are one work: their AniList id, or any of their names in any language.
    struct Identity {
        var anilist: Int?
        var keys: Set<String>
        func same(_ other: Identity) -> Bool {
            if let a = anilist, let b = other.anilist { return a == b }
            return !keys.isDisjoint(with: other.keys)
        }
    }
    static func identity(_ anime: Anime, source: String, extra: [String] = []) -> Identity {
        let name = DesktopCatalog.shared.record(anime, source: source)
        let titles = [anime.title, anime.english, anime.romaji, anime.native, name?.korean ?? "", name?.english ?? ""] + (name?.aliases ?? []) + extra
        let anilist = anime.anilistId?.intValue ?? name.flatMap { $0.anilist > 0 ? $0.anilist : nil }
        return Identity(anilist: anilist, keys: Set(titles.map(TitleKeys.key).filter { $0.count >= 2 }))
    }

    // MARK: search

    struct Hit: Identifiable {
        let source: String
        let anime: Anime
        var others: [SourceMatch] = []
        var id: String { source + ":" + anime.id }
        var sources: [String] { [source] + others.map(\.source) }
    }

    /// Each source's answers in turn (every source's first, then every second ...) so the best of each come first; a work
    /// a source already gave is joined to its card instead of shown again.
    static func merge(_ lists: [String: [Anime]], order: [String]) -> [Hit] {
        var hits: [Hit] = [], identities: [Identity] = []
        let longest = lists.values.map(\.count).max() ?? 0
        for index in 0..<longest {
            for source in order {
                guard let list = lists[source], index < list.count else { continue }
                let anime = list[index], identity = identity(anime, source: source)
                if let at = identities.firstIndex(where: { $0.same(identity) }) {
                    guard !hits[at].sources.contains(source) else { continue }
                    hits[at].others.append(SourceMatch(source: source, anime: anime))
                    identities[at].keys.formUnion(identity.keys)
                    if identities[at].anilist == nil { identities[at].anilist = identity.anilist }
                } else {
                    hits.append(Hit(source: source, anime: anime)); identities.append(identity)
                }
            }
        }
        return hits
    }

    /// Every source searched for the query and its other-language titles at once.
    func search(_ queries: [String], preferred: String) async -> [Hit] {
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
            }
        }
        return Self.merge(lists, order: order)
    }

    // MARK: one work on the other sources

    /// The work on every other source that has it (asked once per work and kept).
    func matches(for anime: Anime, source: String) async -> [SourceMatch] {
        let key = source + ":" + anime.id
        if let task = found[key] { return await task.value }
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
        let wanted = Self.identity(anime, source: source, extra: titles)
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
        if found.isEmpty { self.found[source + ":" + anime.id] = nil }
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
