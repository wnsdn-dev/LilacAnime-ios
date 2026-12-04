package com.lilac.anime.shared.ported

import com.lilac.anime.shared.*
import com.lilac.anime.shared.compat.*
import com.fleeksoft.ksoup.nodes.Document
import com.fleeksoft.ksoup.nodes.Element
import kotlin.math.min



data class KairanPost(val title: String, val url: String)
data class KairanMatch(val post: KairanPost, val similarity: Double)

object KairanPostMatcher {
    private const val MIN_SIMILARITY = 0.52

    // Compiled once: the episode-independent patterns ran per candidate post otherwise.
    private val subtitleKo1 = Regex("\\b(?:한글\\s*)?자막\\b", RegexOption.IGNORE_CASE)
    private val subtitleKo2 = Regex("\\b(?:한국어\\s*)?자막\\b", RegexOption.IGNORE_CASE)
    private val subtitleEn = Regex("\\b(?:subtitle|sub)\\b", RegexOption.IGNORE_CASE)
    private val titlePunctuation = Regex("[\\[\\]【】()（）{}<>〈〉:：|]")
    private val whitespaceRuns = Regex("\\s+")
    private val seasonPatterns = listOf(
        Regex("""(?<!\d)(\d{1,2})\s*(?:기|期|시즌|season)(?![a-z])"""),
        Regex("""(?<![a-z])(\d{1,2})(?:st|nd|rd|th)\s+season(?![a-z])""", RegexOption.IGNORE_CASE),
        Regex("""(?:season|s)\s*(\d{1,2})(?!\d)""", RegexOption.IGNORE_CASE)
    )

    /**
     * The episode-dependent patterns. One scan of a post list matches a single episode, so compile
     * them once per scan instead of inside every per-candidate predicate.
     */
    private class EpisodePatterns(episode: Int, episodeKey: String) {
        private val key = episodeKey.lowercase()
        private val ep = episode.toString()
        val keyed = key != ep
        val keyLabel = listOf(
            Regex("(?:^|\\s|[\\[\\]()._-])0*${Regex.escape(key)}\\s*(?:화|회|편|話)?(?=$|\\s|[\\[\\]()._-])", RegexOption.IGNORE_CASE),
            Regex("(?:^|\\s|[\\[\\]()._-])(?:ep|e|episode|#)\\s*0*${Regex.escape(key)}(?=$|\\s|[\\[\\]()._-])", RegexOption.IGNORE_CASE)
        )
        val keyUrl = Regex("(?:-|_)0*${episode}a\\.html(?:$|[?#])", RegexOption.IGNORE_CASE)
        val explicit = listOf(
            Regex("(?:^|\\s|[\\[\\]()._-])0*$ep(?:\\s*(?:화|회|편|話))(?=$|\\s|[\\[\\]()._-])", RegexOption.IGNORE_CASE),
            Regex("(?:^|\\s|[\\[\\]()._-])(?:ep|e|episode|#)\\s*0*$ep(?=$|\\s|[\\[\\]()._-])", RegexOption.IGNORE_CASE),
            Regex("(?:^|\\s|[\\[\\]()._-])0*$ep(?=$|\\s|[\\[\\]()._-])", RegexOption.IGNORE_CASE)
        )
        val numericUrl = Regex("(?:-|_)0*$ep\\.html(?:$|[?#])", RegexOption.IGNORE_CASE)
        val stripEpLabel = Regex("(?:ep|episode|e)\\s*0*$ep", RegexOption.IGNORE_CASE)
        val stripEpSuffix = Regex("0*$ep\\s*(?:화|회|편|話)", RegexOption.IGNORE_CASE)
        val stripEpBare = Regex("(?<!\\d)0*$ep(?!\\d)")

        fun matches(postTitle: String, url: String): Boolean {
            if (keyed) {
                val title = postTitle.lowercase()
                if (keyLabel.any { it.containsMatchIn(title) }) return true
                return keyUrl.containsMatchIn(url.lowercase()) && key == "${ep}a"
            }
            val title = postTitle.lowercase()
            if (explicit.any { it.containsMatchIn(title) }) return true
            return numericUrl.containsMatchIn(url.lowercase())
        }

        fun removeTokens(title: String): String = title
            .replace(stripEpLabel, " ")
            .replace(stripEpSuffix, " ")
            .replace(stripEpBare, " ")
            .replace(whitespaceRuns, " ")
            .trim()
    }

    fun findBestMatch(animeTitle: String, episodeNumber: Int, posts: List<KairanPost>, episodeKey: String = episodeNumber.toString()): KairanMatch? {
        if (animeTitle.isBlank() || episodeNumber <= 0) return null
        val normalizedAnimeTitle = KairanTitleNormalizer.normalize(animeTitle)
        Log.d("KairanMatcher", "QUERY_NORMALIZED original=[$animeTitle] normalized=[$normalizedAnimeTitle] posts=${posts.size}")
        val episode = EpisodePatterns(episodeNumber, episodeKey)

        val candidates = posts.asSequence()
            .filter {
                episode.matches(it.title, it.url) &&
                    seasonCompatible(animeTitle, it.title, it.url)
            }
            .map { post ->
                val candidateTitle = episode.removeTokens(post.title)
                val normalizedCandidate = KairanTitleNormalizer.normalize(candidateTitle)
                val score = weightedSimilarity(normalizedAnimeTitle, normalizedCandidate)
                Log.d("KairanMatcher", "COMPARE query=[$normalizedAnimeTitle] candidate=[${post.title}] normalized=[$normalizedCandidate] score=$score")
                KairanMatch(post, score)
            }
            .toList()

        val strictMatch = candidates.maxByOrNull { it.similarity }
            ?.takeIf { it.similarity >= MIN_SIMILARITY }
        if (strictMatch != null) return strictMatch

        // 일부 작품(특히 극장판/단편)은 Blogger 제목에 회차 번호가 없다.
        // 앱에서는 이런 작품도 Episode 1로 표현될 수 있으므로,
        // 회차 토큰을 요구하지 않는 '정확한 제목 근접 매칭'을 두 번째 단계로 사용한다.
        if (episodeNumber == 1) {
            val titleOnly = posts.asSequence()
                .map { post ->
                    val candidateTitle = episode.removeTokens(post.title)
                    val normalizedCandidate = normalizePostTitleForTitleOnly(candidateTitle)
                    val score = weightedSimilarity(normalizedAnimeTitle, normalizedCandidate)
                    Log.d(
                        "KairanMatcher",
                        "TITLE_ONLY_COMPARE query=[$normalizedAnimeTitle] candidate=[${post.title}] normalized=[$normalizedCandidate] score=$score"
                    )
                    KairanMatch(post, score)
                }
                .filter { match ->
                    seasonCompatible(animeTitle, match.post.title, match.post.url)
                }
                .filter { match ->
                    val normalizedCandidate = normalizePostTitleForTitleOnly(match.post.title)
                    val exactLike = normalizedCandidate == normalizedAnimeTitle ||
                        normalizedCandidate.contains(normalizedAnimeTitle) ||
                        normalizedAnimeTitle.contains(normalizedCandidate)
                    exactLike || match.similarity >= 0.78
                }
                .maxByOrNull { it.similarity }

            if (titleOnly != null) {
                Log.d(
                    "KairanMatcher",
                    "TITLE_ONLY_MATCH title=[${titleOnly.post.title}] similarity=${titleOnly.similarity}"
                )
                return titleOnly
            }
        }

        return null
    }

    private fun normalizePostTitleForTitleOnly(title: String): String {
        var value = title
            .replace(subtitleKo1, " ")
            .replace(subtitleKo2, " ")
            .replace(subtitleEn, " ")
            .replace(titlePunctuation, " ")
            .replace(whitespaceRuns, " ")
            .trim()

        // Blogger/커뮤니티에서 '카구야'와 '가구야'가 혼용되는 경우가 있어
        // 제목 매칭 단계에서만 두 표기를 같은 후보군으로 취급한다.
        value = value.replace("카구야", "가구야")
        return KairanTitleNormalizer.normalize(value)
    }

    /**
     * Re:Zero and similar titles reuse the same base title across seasons.
     * The old normalizer discarded digits, so a 4th-season query could match a
     * 1st-season post. When the query or candidate explicitly declares a season,
     * require the same season number.
     */
    private fun seasonCompatible(queryTitle: String, candidateTitle: String, candidateUrl: String): Boolean {
        val querySeason = extractSeasonNumber(queryTitle)
        if (querySeason == null) return true

        val candidateSeason = extractSeasonNumber(candidateTitle)
            ?: extractSeasonNumber(candidateUrl)

        // If the candidate explicitly declares another season, it is never a match.
        if (candidateSeason != null && candidateSeason != querySeason) return false

        // Prefer an explicitly season-tagged candidate. Candidates without a season
        // marker are allowed because some Blogger posts omit it from the title.
        return true
    }

    private fun extractSeasonNumber(value: String): Int? {
        val text = value.lowercase()
        return seasonPatterns.asSequence()
            .mapNotNull { it.find(text)?.groupValues?.getOrNull(1)?.toIntOrNull() }
            .firstOrNull()
    }

    fun filterNoise(input: String): String = HangulSimilarityMatcher.filterNoise(input)

    fun weightedEditDistance(first: String, second: String): Double =
        HangulSimilarityMatcher.weightedEditDistance(first, second)

    fun weightedSimilarity(first: String, second: String): Double =
        HangulSimilarityMatcher.similarity(first, second)

    /**
     * Csora-specific title score. In mixed-language titles, comparing the whole
     * string can unfairly lower the score even when one script contains the
     * actual canonical title (for example, Korean + English vs English + Korean).
     * Compare meaningful runs within the same script and keep the strongest
     * language-level match.
     */
    fun languageAwareSimilarity(first: String, second: String): Double {
        val base = HangulSimilarityMatcher.similarity(first, second)
        val firstParts = splitByScript(first)
        val secondParts = splitByScript(second)

        var best = base
        for ((script, leftParts) in firstParts) {
            val rightParts = secondParts[script].orEmpty()
            if (rightParts.isEmpty()) continue

            for (left in leftParts) {
                for (right in rightParts) {
                    val score = HangulSimilarityMatcher.similarity(left, right)
                    if (score > best) best = score
                }
            }
        }
        return best
    }

    private enum class Script { HANGUL, LATIN, CJK }

    private fun splitByScript(value: String): Map<Script, List<String>> {
        val result = linkedMapOf<Script, MutableList<String>>()
        var currentScript: Script? = null
        val current = StringBuilder()

        fun flush() {
            val script = currentScript ?: return
            val text = current.toString().trim()
            if (text.length >= 2) {
                result.getOrPut(script) { mutableListOf() }.add(text)
            }
            current.setLength(0)
        }

        for (char in value) {
            val script = when {
                char in '\uAC00'..'\uD7A3' -> Script.HANGUL
                char in 'A'..'Z' || char in 'a'..'z' || char.isDigit() -> Script.LATIN
                char in '\u3040'..'\u30FF' || char in '\u3400'..'\u9FFF' -> Script.CJK
                else -> null
            }

            if (script == currentScript && script != null) {
                current.append(char)
            } else {
                flush()
                currentScript = script
                if (script != null) current.append(char)
            }
        }
        flush()
        return result
    }

    // 기존 서비스의 엄격한 회차 판정을 유지한다. 제목에서 회차를 제거한 뒤 유사도를 계산한다.
    fun episodeMatch(postTitle: String, url: String, episode: Int, episodeKey: String = episode.toString()): Boolean =
        EpisodePatterns(episode, episodeKey).matches(postTitle, url)
}
