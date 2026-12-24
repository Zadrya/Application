// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import io.github.zadrya.app.SurfaceContent.NothingToShow
import java.io.File
import java.nio.file.Files
import java.time.Instant
import org.testng.Assert.assertEquals
import org.testng.Assert.assertTrue
import org.testng.annotations.Test

private typealias Fields = Map<*, *>

/**
 * Reads the vectors that the Dart and Swift tests read too, so that the app and
 * its surfaces agree on every byte
 * (docs/adr/0053-content-of-surfaces-outside-the-app.md).
 */
class SurfaceContentTest {
    private fun vectors(key: String): List<Fields> {
        val file = File("../../test/fixtures/surfaces/surface_content_file.json")
        val fixture = StrictJson.parse(file.readBytes(), maxDepth = 10) as Fields
        return (fixture[key] as List<*>).map { it as Fields }
    }

    private fun content(vector: Fields): SurfaceContent {
        val leading = (vector["leadingBytes"] as List<*>?).orEmpty().map { (it as Long).toByte() }
        return SurfaceContent.of(leading.toByteArray() + (vector["file"] as String).toByteArray())
    }

    private fun instant(value: Any?) = Instant.parse(value as String).toEpochMilli()

    private fun integers(value: Any?) = (value as List<*>).map { (it as Long?)?.toInt() }

    /** The content that a vector expects. */
    private fun expected(fields: Fields): SurfaceContent {
        if (fields["state"] == "none") return NothingToShow
        val named = NamedSurface(
            substance = fields["substance"] as String? ?: "",
            isEndKnown = fields["isEndKnown"] == true,
            curve = (fields["curve"] as Fields?)?.let {
                SurfaceCurve(
                    startAt = instant(it["startAt"]),
                    points = integers(it["points"]),
                    partial = integers(it["partial"]).filterNotNull(),
                    isApproximate = it["isApproximate"] as Boolean
                )
            }
        )
        return SurfaceContent.Active(
            instant(fields["lastTakenAt"]),
            instant(fields["showUntil"]),
            named.takeIf { fields["state"] == "activeNamed" }
        )
    }

    @Test
    fun `reads what the app writes`() {
        val valid = vectors("valid")
        assertTrue(valid.size >= 8)
        for (vector in valid) {
            assertEquals(content(vector), expected(vector["expect"] as Fields), "${vector["name"]}")
        }
    }

    @Test
    fun `draws the line of every curve`() {
        var curves = 0
        for (vector in vectors("valid")) {
            val curve = (content(vector) as? SurfaceContent.Active)?.named?.curve ?: continue
            curves++
            val (dashed, solid) = curve.segments.partition { it.isDashed }
            val line = mapOf(
                "solid" to solid.map { it.start },
                "dashed" to dashed.map { it.start },
                "dots" to curve.dots
            )
            val expected = (vector["line"] as Fields).mapValues { integers(it.value) }
            assertEquals(line, expected, "${vector["name"]}")
        }
        assertTrue(curves >= 4)
    }

    @Test
    fun `shows it only from the last dose to its end`() {
        for (vector in vectors("valid")) {
            val content = content(vector)
            for (draw in vector["draw"] as List<*>) {
                draw as Fields
                assertEquals(
                    content.visibleAt(instant(draw["now"])),
                    if (draw["shows"] as Boolean) content else NothingToShow,
                    "${vector["name"]} at ${draw["now"]}"
                )
            }
        }
    }

    @Test
    fun `anything else is nothing to show`() {
        val refused = vectors("refused")
        assertTrue(refused.size >= 59)
        for (vector in refused) {
            assertEquals(content(vector), NothingToShow, "${vector["name"]}")
        }
    }

    private fun named(name: String) = SurfaceContent.of(
        (
            """{"version":1,"state":"activeNamed","lastTakenAt":1,"showUntil":2,""" +
                """"substance":"$name","isEndKnown":false}"""
            ).toByteArray()
    )

    @Test
    fun `a name has at most 60 characters, however long each one is`() {
        assertTrue(named("🌿".repeat(60)) is SurfaceContent.Active)
        assertEquals(named("🌿".repeat(61)), NothingToShow)
    }

    /** As `trim` in Dart, which knows it from the Unicode property. */
    @Test
    fun `a name is blank as it is in Dart`() {
        val blank = (0..0xFFFF).filter {
            named("\\u%04x".format(it)) == NothingToShow && !it.toChar().isSurrogate()
        }
        val expected = (0x09..0x0D) + 0x20 + 0x85 + 0xA0 + 0x1680 + (0x2000..0x200A) + 0x2028 +
            0x2029 + 0x202F + 0x205F + 0x3000 + 0xFEFF
        assertEquals(blank, expected)
    }

    @Test
    fun `reads the file, and shows nothing without a readable one`() {
        val base = Files.createTempDirectory("zadrya_surfaces_").toFile()
        try {
            val target = SurfaceFile(base)
            assertEquals(target.read(), NothingToShow)

            target.directory.mkdir()
            val vector = vectors("valid").first { "curve" in it["expect"] as Fields }
            val bytes = (vector["file"] as String).toByteArray()
            target.file.writeBytes(bytes)
            assertEquals(target.read(), expected(vector["expect"] as Fields))

            // White space after it is valid up to the largest size.
            target.file.writeBytes(bytes + ByteArray(4096 - bytes.size) { ' '.code.toByte() })
            assertEquals(target.read(), expected(vector["expect"] as Fields))
            target.file.appendText(" ")
            assertEquals(target.read(), NothingToShow)

            target.file.delete()
            target.file.mkdir()
            assertEquals(target.read(), NothingToShow)
        } finally {
            base.deleteRecursively()
        }
    }
}
