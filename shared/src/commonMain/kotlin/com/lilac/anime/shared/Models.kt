package com.lilac.anime.shared
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull

@Serializable
data class Anime(
    val id: String = "",
    /** AniList media ID supplied by the source, when available. */
    val anilistId: Int? = null,
    /** MyAnimeList ID supplied directly by a source, when available. */
    val malId: Int? = null,
    val title: String = "",
    val score: Double = 0.0,
    val popularity: Int = 0,
    val poster: String = "",
    val backdrop: String = "",
    val genres: List<String> = emptyList(),
    val description: String = "",
        val airedDate: String = "",
    val year: String = "",
    val season: String = "",
    val updatedAt: String = "",
    val availableEpisodes: Int? = null,
    val totalEpisodes: Int? = null,
    val format: String = "",
    val status: String = "",
    val studios: List<String> = emptyList(),
    val source: String = "",
    val romaji: String = "",
    val english: String = "",
    val native: String = "",
    val synonyms: String = "",
    val note: String = "",
    val detailUrl: String = "",
    val episodes: List<Episode> = emptyList(),
    val dubEpisodes: List<Episode> = emptyList(),
    /** Re:Anime detail-page relations (prequel/sequel/side story/etc.). */
    val reAnimeRelated: List<ReAnimeRelated> = emptyList()
)

@Serializable
data class ReAnimeRelated(
    val id: String,
    val title: String,
    val nativeTitle: String = "",
    val romaji: String = "",
    val poster: String = "",
    val format: String = "",
    val relationType: String = "",
    val season: String = "",
    val seasonYear: Int? = null
)

@Serializable
/** A server tab of a show's episode list (애니24's tabs, Miruro's single list). */
data class EpisodeServer(val id: Int, val name: String, val episodes: List<Episode>)

internal fun JsonObject.text(vararg keys: String): String =
    keys.firstNotNullOfOrNull { (this[it] as? JsonPrimitive)?.contentOrNull?.trim()?.takeIf(String::isNotEmpty) }.orEmpty()

@Serializable
data class Episode(
    val id: String,
    val number: Int,
    val title: String,
    val description: String = "",
    val videoUrl: String? = null,
    val vttUrl: String? = null,
    // Re:Anime 회차명이 4a, 5a처럼 숫자+문자로 제공되는 경우를 보존한다.
    // number는 기존 진행률/자막 API 호환을 위해 숫자 부분만 유지한다.
    val displayNumber: String = number.toString(),
    // Re:Anime 상세회차에서 제공하는 추가 메타데이터.
    val nativeTitle: String = "",
    val airedDate: String = "",
    val isFiller: Boolean = false,
    val isRecap: Boolean = false,
    val playable: Boolean = true,
    val subbed: Boolean = false,
    val dubbed: Boolean = false,
    val thumbnailUrl: String = ""
)

@Serializable
data class WatchProgress(
    val animeId: String,
    val episodeNumber: Int,
    val progress: Float,
    // 숫자만으로는 4화와 4a화를 구분할 수 없으므로 실제 회차 키를 함께 저장한다.
    val episodeKey: String = episodeNumber.toString()
)
