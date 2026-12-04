package com.lilac.anime.shared

import com.lilac.anime.shared.ported.SubtitleDocument
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/** render() must consume cues for exactly the blocks parse() accepts, or one bad block misaligns the rest. */
class SubtitleDocumentRenderTest {
    private fun translated(content: String, ext: String, translation: (String) -> String): String {
        val cues = SubtitleDocument.parse(content, ext)
        val translated = Array<String?>(cues.size) { translation(cues[it].text) }
        return SubtitleDocument.render(content, ext, cues, translated)
    }

    @Test
    fun vttMalformedBlockDoesNotShiftLaterCues() {
        val vtt = """
            WEBVTT

            00:00:01.000 --> 00:00:02.000
            first

            00:00:03.000 --> 00:00:04.00
            broken timing, dropped by parse

            00:00:05.000 --> 00:00:06.000
            third
        """.trimIndent().replace("\n", "\n")
        val out = translated(vtt, "vtt") { "T:" + it }
        assertTrue(out.contains("T:first"), "first cue translated")
        assertTrue(out.contains("broken timing, dropped by parse"), "malformed block kept as is")
        assertTrue(out.contains("T:third"), "third cue translated in its own block")
    }

    @Test
    fun srtMalformedBlockDoesNotShiftLaterCues() {
        val srt = """
            1
            00:00:01,000 --> 00:00:02,000
            first

            2
            00:00:AA,000 --> 00:00:04,000
            broken

            3
            00:00:05,000 --> 00:00:06,000
            third
        """.trimIndent()
        val out = translated(srt, "srt") { "T:" + it }
        assertTrue(out.contains("T:first"))
        assertTrue(out.contains("broken"), "malformed block untouched")
        assertTrue(out.contains("T:third"))
    }

    @Test
    fun ttmlEmptyParagraphDoesNotShiftLaterCues() {
        val ttml = """
            <tt><body><div>
            <p begin="00:00:01.000" end="00:00:02.000">first</p>
            <p begin="00:00:03.000" end="00:00:04.000">   </p>
            <p begin="00:00:05.000" end="00:00:06.000">third</p>
            </div></body></tt>
        """.trimIndent()
        val out = translated(ttml, "ttml") { "T:" + it }
        assertTrue(out.contains("<p begin=\"00:00:01.000\" end=\"00:00:02.000\">T:first</p>"))
        assertTrue(out.contains("<p begin=\"00:00:05.000\" end=\"00:00:06.000\">T:third</p>"), "third cue translated, not shifted into the empty paragraph")
    }

    @Test
    fun vttMillisecondsRoundInsteadOfTruncating() {
        // 1.999 as a Double is 1.998999…: truncation parsed it as 1998 ms.
        val vtt = "WEBVTT\n\n00:00:01.999 --> 00:00:03.001\nline\n"
        val cues = SubtitleDocument.parse(vtt, "vtt")
        assertEquals(1, cues.size)
        assertEquals(1999L, cues[0].startMs)
        assertEquals(3001L, cues[0].endMs)
    }

    @Test
    fun vttWellFormedRoundTripStillAligns() {
        val vtt = """
            WEBVTT

            00:00:01.000 --> 00:00:02.000
            alpha

            00:00:03.000 --> 00:00:04.000
            beta
        """.trimIndent()
        val out = translated(vtt, "vtt") { "T:" + it }
        assertTrue(out.contains("T:alpha"))
        assertTrue(out.contains("T:beta"))
    }
}
