package com.lilac.anime.shared

import kotlin.random.Random
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

class AudioFingerprintScanTest {
    private val bins = 32

    private fun noiseFrames(rnd: Random, frames: Int): FloatArray {
        val out = FloatArray(frames * bins)
        for (f in 0 until frames) {
            var mean = 0.0
            for (k in 0 until bins) { val v = rnd.nextFloat() * 2 - 1; out[f * bins + k] = v; mean += v }
            mean /= bins
            for (k in 0 until bins) out[f * bins + k] = (out[f * bins + k] - mean).toFloat()
        }
        return out
    }

    @Test
    fun scanFindsPlantedRepeatAtAlignedOffset() {
        // The discovery grid steps both fingerprints by 20 frames, so a repeat whose offset
        // difference is a multiple of 2 s is exactly representable: plant at d = 160 frames.
        val rnd = Random(7)
        val a = noiseFrames(rnd, 900)
        val b = noiseFrames(rnd, 900)
        a.copyInto(b, 260 * bins, 100 * bins, 700 * bins) // 60 s of a@100 into b@260

        val matches = AudioFingerprint.repeated(a, b)
        assertTrue(matches.isNotEmpty(), "60 s planted repeat must pass the 45..85 s filter")
        val m = matches.first()
        assertEquals(10.0, m.startSeconds, 2.5, "match must start near a-frame 100 (10 s)")
        assertTrue(m.endSeconds - m.startSeconds >= 45.0)
        assertTrue(m.score >= 0.85, "identical audio must score near 0.9, got ${m.score}")
    }

    @Test
    fun shortRepeatIsFilteredOut() {
        val rnd = Random(11)
        val a = noiseFrames(rnd, 900)
        val b = noiseFrames(rnd, 900)
        a.copyInto(b, 260 * bins, 100 * bins, 350 * bins) // only 25 s: below the 45 s minimum

        assertTrue(AudioFingerprint.repeated(a, b).isEmpty())
    }

    @Test
    fun unrelatedAudioYieldsNoMatch() {
        val rnd = Random(23)
        val a = noiseFrames(rnd, 900)
        val b = noiseFrames(rnd, 900)
        assertTrue(AudioFingerprint.repeated(a, b).isEmpty())
    }
}
