import SwiftUI
import LilacShared

/// A score shown on a card or the home banner: the source's own, else AniList's for the work (애니24 and 링크애니 list
/// none). AniList is asked for many works at once by their AniList ids; a work without one is looked up in the Korean
/// title index first, which finds it. Kept a week across launches.
@MainActor
final class ScoreStore: ObservableObject {
    static let shared = ScoreStore()
    /// AniList id → score out of 10 (0 for a work AniList has no score for).
    @Published private(set) var scores: [Int: Double] = [:]
    private var updated: [Int: Date] = [:]
    private var waiting: Set<Int> = []
    private var asked: Set<String> = []
    private var batch: Task<Void, Never>?
    /// Works with no AniList id of their own: the same work on another source (UnifiedSources, kept a week) gives its
    /// score or its id. source:id → score out of 10.
    @Published private(set) var borrowed: [String: Double] = [:]
    private var lookups: [(Anime, String)] = []
    private var lookingUp = 0
    private struct Kept: Codable { var score: Double; var time: Date }
    private let file = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("anilist-scores.json")

    init() {
        if let data = try? Data(contentsOf: file), let kept = try? JSONDecoder().decode([Int: Kept].self, from: data) {
            for (id, value) in kept where Date().timeIntervalSince(value.time) < 7 * 86400 { scores[id] = value.score; updated[id] = value.time }
        }
    }

    private static func anilist(_ anime: Anime, source: String) -> Int? {
        if let id = anime.anilistId?.intValue, id > 0 { return id }
        if let id = DesktopCatalog.shared.record(anime, source: source)?.anilist, id > 0 { return id }
        return nil
    }

    /// The score to show (out of 10), or nil when none is known (yet).
    func score(_ anime: Anime, source: String) -> Double? {
        if anime.score > 0 { return anime.score }
        if let value = borrowed[source + ":" + anime.id], value > 0 { return value }
        guard let id = Self.anilist(anime, source: source), let value = scores[id], value > 0 else { return nil }
        return value
    }

    /// Asks for the work's score when the source gave none: by its AniList id, found first in the title index.
    func want(_ anime: Anime, source: String) {
        guard !UIShowcase.enabled, anime.score <= 0, source != "local", asked.insert(source + ":" + anime.id).inserted else { return }
        if let id = Self.anilist(anime, source: source) { queue(id); return }
        Task {
            await DesktopCatalog.shared.enrich(anime, source: source)
            if let id = Self.anilist(anime, source: source) { queue(id) } else { lookups.append((anime, source)); lookUpNext() }
        }
    }

    /// The work found on the other sources, two at a time (a rail of 30 must not send 120 searches at once).
    private func lookUpNext() {
        while lookingUp < 2, !lookups.isEmpty {
            let (anime, source) = lookups.removeFirst()
            lookingUp += 1
            Task {
                let matches = await UnifiedSources.shared.matches(for: anime, source: source)
                if let scored = matches.first(where: { $0.anime.score > 0 }) { borrowed[source + ":" + anime.id] = scored.anime.score }
                else if let id = matches.compactMap({ Self.anilist($0.anime, source: $0.source) }).first {
                    queue(id)
                    if let value = await scoreWhenLoaded(id) { borrowed[source + ":" + anime.id] = value }
                }
                lookingUp -= 1
                lookUpNext()
            }
        }
    }
    private func scoreWhenLoaded(_ id: Int) async -> Double? {
        for _ in 0..<40 {
            if let value = scores[id] { return value > 0 ? value : nil }
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
        return nil
    }

    private func queue(_ id: Int) {
        guard scores[id] == nil else { return }
        waiting.insert(id)
        guard batch == nil else { return }
        // The cards asking together (a rail coming on screen) go out as one request.
        batch = Task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            while !waiting.isEmpty {
                let ids = Array(waiting.prefix(50)); waiting.subtract(ids)
                if let found = await Self.fetch(ids) {
                    let now = Date()
                    for id in ids { scores[id] = found[id] ?? 0; updated[id] = now }
                    save()
                }
            }
            batch = nil
        }
    }

    private static func fetch(_ ids: [Int]) async -> [Int: Double]? {
        var request = URLRequest(url: URL(string: "https://graphql.anilist.co")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let query = "query($ids:[Int]){Page(perPage:50){media(id_in:$ids,type:ANIME){id averageScore}}}"
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["query": query, "variables": ["ids": ids]])
        request.timeoutInterval = 15
        guard let (data, response) = try? await URLSession.shared.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200,
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let media = ((root["data"] as? [String: Any])?["Page"] as? [String: Any])?["media"] as? [[String: Any]] else { return nil }
        var found: [Int: Double] = [:]
        for row in media { if let id = row["id"] as? Int, let score = row["averageScore"] as? Int { found[id] = Double(score) / 10 } }
        return found
    }

    private func save() {
        let kept = scores.reduce(into: [Int: Kept]()) { result, entry in result[entry.key] = Kept(score: entry.value, time: updated[entry.key] ?? Date()) }
        let file = file
        Task.detached(priority: .utility) { if let data = try? JSONEncoder().encode(kept) { try? data.write(to: file, options: .atomic) } }
    }
}

/// ★ 8.6 as the cards write a score.
enum ScoreText {
    static func format(_ score: Double) -> String { "★ " + String(format: "%g", (score * 10).rounded() / 10) }
}

/// Each episode's score from MyAnimeList's episode votes (1–5, shown doubled to read out of 10 like the work's).
/// MAL's episode list page is read (100 episodes a page); Jikan, which serves the same as JSON, is often unreachable.
/// Kept a day across launches; an episode nobody voted on has none.
@MainActor
final class EpisodeRatingStore: ObservableObject {
    static let shared = EpisodeRatingStore()
    @Published private(set) var ratings: [Int: [Int: Double]] = [:]
    private var tasks: [Int: Task<Void, Never>] = [:]
    private struct Kept: Codable { var ratings: [Int: Double]; var time: Date }
    private let directory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("EpisodeRatings")

    /// Episode number → score out of 10, for the MAL entry (empty until loaded).
    func ratings(mal: Int) -> [Int: Double] { ratings[mal] ?? [:] }

    func load(mal: Int) {
        guard mal > 0, !UIShowcase.enabled, ratings[mal] == nil, tasks[mal] == nil else { return }
        let file = directory.appendingPathComponent("\(mal).json")
        if let data = try? Data(contentsOf: file), let kept = try? JSONDecoder().decode(Kept.self, from: data), Date().timeIntervalSince(kept.time) < 86400 {
            ratings[mal] = kept.ratings; return
        }
        tasks[mal] = Task {
            var found: [Int: Double] = [:]
            var offset = 0
            while offset < 3000 {
                guard let page = await Self.page(mal: mal, offset: offset) else { break }
                found.merge(page.ratings) { first, _ in first }
                if page.rows < 100 { break }
                offset += 100
            }
            ratings[mal] = found; tasks[mal] = nil
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            if let data = try? JSONEncoder().encode(Kept(ratings: found, time: Date())) { try? data.write(to: file, options: .atomic) }
        }
    }

    /// One page of the list: its rows, and the votes of those that have any.
    private static func page(mal: Int, offset: Int) async -> (rows: Int, ratings: [Int: Double])? {
        guard let url = URL(string: "https://myanimelist.net/anime/\(mal)/_/episode" + (offset > 0 ? "?offset=\(offset)" : "")) else { return nil }
        var request = URLRequest(url: url)
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 20
        guard let (data, response) = try? await URLSession.shared.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200,
              let html = String(data: data, encoding: .utf8) else { return nil }
        return parse(html)
    }

    /// The rows of MAL's episode table (`<tr class="episode-list-data">`): the episode number's cell and the poll's
    /// average both carry their value in data-raw.
    nonisolated static func parse(_ html: String) -> (rows: Int, ratings: [Int: Double]) {
        let rows = html.components(separatedBy: "<tr class=\"episode-list-data\">").dropFirst()
        var ratings: [Int: Double] = [:]
        let number = try! NSRegularExpression(pattern: "episode-number[^>]*data-raw=\"(\\d+)\"")
        let poll = try! NSRegularExpression(pattern: "episode-poll[^>]*data-raw=\"([0-9.]+)\"")
        for row in rows {
            let body = row.components(separatedBy: "</tr>").first ?? ""
            let range = NSRange(body.startIndex..., in: body)
            guard let n = number.firstMatch(in: body, range: range).flatMap({ Range($0.range(at: 1), in: body) }).flatMap({ Int(body[$0]) }),
                  let p = poll.firstMatch(in: body, range: range).flatMap({ Range($0.range(at: 1), in: body) }).flatMap({ Double(body[$0]) }), p > 0 else { continue }
            ratings[n] = min(p * 2, 10)
        }
        return (rows.count, ratings)
    }
}
