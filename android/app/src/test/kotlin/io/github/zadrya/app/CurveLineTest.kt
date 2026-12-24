// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import io.github.zadrya.app.CurveLine.Point
import org.testng.Assert.assertEquals
import org.testng.Assert.assertTrue
import org.testng.annotations.Test

/** The cases of ios/RunnerTests/SurfaceTimelineTests.swift, The strokes. */
class CurveLineTest {
    private fun curve(
        vararg heights: Pair<Int, Int?>,
        partial: List<Int> = emptyList(),
        isApproximate: Boolean = false
    ) = SurfaceCurve(
        startAt = 0,
        points = List(SurfaceCurve.POINT_COUNT) { index ->
            if (heights.any { it.first == index }) heights.toMap()[index] else 100
        },
        partial = partial,
        isApproximate = isApproximate
    )

    /** 32 wide, so that each point of a curve is one apart. */
    private fun line(curve: SurfaceCurve) = CurveLine(curve, 32f, 100f)

    private fun xs(lines: List<List<Point>>) = lines.map { line -> line.map { it.x.toInt() } }

    @Test
    fun `a whole curve is one line inside the picture`() {
        val line = line(curve(0 to 0, 32 to 0, 5 to 25))
        assertEquals(xs(line.solid), listOf((0..32).toList()))
        assertEquals(line.solid[0][0], Point(0f, 100f))
        assertEquals(line.solid[0][1], Point(1f, 0f))
        assertEquals(line.solid[0][5], Point(5f, 75f))
        assertEquals(line.solid[0][32], Point(32f, 100f))
        assertTrue(line.dashed.isEmpty() && line.dots.isEmpty())
        val inset = CurveLine(curve(0 to 0), 32f, 100f, inset = 2f).solid[0]
        assertEquals(inset[0], Point(2f, 98f))
        assertEquals(inset[32], Point(30f, 2f))
    }

    @Test
    fun `a gap is left open, and a lone point is a dot`() {
        val line = line(curve(3 to null, 5 to null, 20 to null))
        assertEquals(
            xs(line.solid),
            listOf(listOf(0, 1, 2), (6..19).toList(), (21..32).toList())
        )
        assertEquals(line.dots, listOf(Point(4f, 0f)))
    }

    @Test
    fun `a partial stretch is one dashed line`() {
        val line = line(curve(partial = listOf(10, 11, 12)))
        assertEquals(xs(line.dashed), listOf(listOf(9, 10, 11, 12, 13)))
        assertEquals(xs(line.solid), listOf((0..9).toList(), (13..32).toList()))
    }

    @Test
    fun `an estimate is dotted from one end to the other, partial or not`() {
        val line = line(curve(3 to null, partial = listOf(10, 11), isApproximate = true))
        assertEquals(xs(line.dotted), listOf(listOf(0, 1, 2), (4..32).toList()))
        assertTrue(line.solid.isEmpty() && line.dashed.isEmpty())
        assertTrue(line(curve(partial = listOf(10))).dotted.isEmpty())
    }

    @Test
    fun `dashes and dots differ clearly in length`() {
        assertTrue(CurveLine.DASHES.on >= 3 * CurveLine.DOTS.on)
        // The shortest partial stretch, two segments of the narrowest curve, is
        // longer than the break it begins with.
        assertTrue(2 * (110f - 24) / 32 > CurveLine.DASHES.off)
    }

    @Test
    fun `a picture is as sharp as the screen until it would be too large`() {
        val small = CurvePicture(WidgetSize(150f, 40f), density = 2f)
        assertEquals(listOf(small.width, small.height), listOf(300, 80))
        assertEquals(small.scale, 2f)
        for (room in listOf(WidgetSize(200f, 80f), WidgetSize(1200f, 700f), WidgetSize(9f, 9e3f))) {
            for (density in listOf(1f, 3f, 4f)) {
                val picture = CurvePicture(room, density)
                assertTrue(picture.width * picture.height <= CurvePicture.MAX_PIXELS)
                assertTrue(picture.scale <= density && picture.width > 0)
            }
        }
        // Two pictures of four bytes a pixel, against 1.5 of the smallest screen.
        assertTrue(2 * 4 * CurvePicture.MAX_PIXELS < 1.5 * 480 * 800 * 4 / 2)
        assertEquals(CurvePicture(WidgetSize(1f, 0.1f), 1f).height, 1)
    }
}
