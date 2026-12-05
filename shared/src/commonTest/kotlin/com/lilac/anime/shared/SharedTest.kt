package com.lilac.anime.shared

import kotlin.test.*

class SharedTest {
    @Test fun subtitlesHaveExclusiveEndsAndOverlap() {
        val cues = Subtitles.parse("\uFEFFWEBVTT\r\n\r\n00:01.000 --> 00:03.000 align:center\r\n<b>안녕</b>\r\n\r\n2\r\n00:00:02,000 --> 00:00:04,000\r\n세계")
        assertEquals(2, cues.size)
        assertEquals("안녕\n세계", Subtitles.textAt(cues, 2.0))
        assertEquals("세계", Subtitles.textAt(cues, 3.0))
        assertEquals("", Subtitles.textAt(cues, 4.0))
        assertTrue(Subtitles.parse("1\n00:99:00 --> 00:00:01\ninvalid").isEmpty())
    }
}
