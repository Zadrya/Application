// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import org.testng.Assert.assertEquals
import org.testng.Assert.assertThrows
import org.testng.annotations.Test

/** The vectors of `SurfaceContentTest` are read with this reader too. */
class StrictJsonTest {
    private fun parse(text: String) = StrictJson.parse(text.toByteArray())

    private fun refuses(text: String) =
        assertThrows(SurfaceFormatException::class.java) { parse(text) }

    @Test
    fun `reads each kind of value`() {
        assertEquals(
            parse(""" { "a" : [ 0 , -12 , true , false , null , "x" , [ ] ] , "b" : { } } """),
            mapOf(
                "a" to listOf(0L, -12L, true, false, null, "x", emptyList<Any>()),
                "b" to emptyMap<String, Any>()
            )
        )
    }

    @Test
    fun `reads each escape`() {
        assertEquals(
            parse(""""\"\\\/\b\f\n\r\t\u0041\u00e9\uD83C\uDF3F🌿""""),
            "\"\\/\b\u000C\n\r\tA\u00E9\uD83C\uDF3F\uD83C\uDF3F"
        )
    }

    @Test
    fun `refuses what is not one strict value`() {
        for (text in listOf(
            "", " ", "1 2", "[1,]", "[1", "[1 2]", "{\"a\":1,}", "{\"a\" 1}", "{\"a\":1", "{a:1}",
            "{\"a\":1,\"a\":1}", "{\"a\":1,\"\\u0061\":1}", "tru", "True", "nullx", "/**/1", "'a'",
            "\u00A01", "\uFEFF1"
        )) {
            refuses(text)
        }
    }

    @Test
    fun `refuses any number but a plain integer`() {
        for (text in listOf(
            "01", "-01", "+1", "-", "1.0", "1e0", ".5", "9223372036854775808", "٣"
        )) {
            refuses(text)
        }
        assertEquals(parse("-9223372036854775808"), Long.MIN_VALUE)
    }

    @Test
    fun `refuses what is not text`() {
        for (text in listOf(
            "\"", "\"a", "\"\\", "\"\\\"", "\"\\x\"", "\"\\u12\"", "\"\\u+123\"", "\"\\u00g0\"",
            "\"\\u٣٣٣٣\"", "\"\\ud83c\"",
            "\"\\ud83c--df3f\"", "\"\\ud83cx\"", "\"\\ud83c\\n\"", "\"\\ud83c\\u0041\"",
            "\"\\udf3f\"", "\"a\nb\"", "\"\u001F\""
        )) {
            refuses(text)
        }
    }

    @Test
    fun `refuses bytes that are not UTF-8`() {
        for (bytes in listOf(
            // Alone, too long, half a surrogate pair, and cut short.
            intArrayOf(0xFF),
            intArrayOf(0xC0, 0xAF),
            intArrayOf(0xED, 0xA0, 0x80),
            intArrayOf(0xE2, 0x82)
        )) {
            val quoted = intArrayOf(0x22) + bytes + 0x22
            assertThrows(SurfaceFormatException::class.java) {
                StrictJson.parse(ByteArray(quoted.size) { quoted[it].toByte() })
            }
        }
    }

    /** So that no file can exhaust the stack. */
    @Test
    fun `refuses more than three levels`() {
        assertEquals(parse("[[[1]]]"), listOf(listOf(listOf(1L))))
        refuses("[[[[1]]]]")
        refuses("{\"a\":{\"a\":{\"a\":{\"a\":1}}}}")
    }
}
