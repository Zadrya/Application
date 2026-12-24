// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import kotlin.math.sqrt

/**
 * The strokes of a mini curve in a picture of [width] by [height]
 * (docs/adr/0053-content-of-surfaces-outside-the-app.md, How a surface draws the
 * points), as in ios/Shared/CurveLine.swift. Nothing here draws over a gap.
 * An estimate is dotted from one end to the other, so its partial stretches are
 * not told apart: its label says that it is incomplete. [inset] is kept free on every side, for the width of the strokes.
 */
class CurveLine(curve: SurfaceCurve, width: Float, height: Float, inset: Float = 0f) {
    data class Point(val x: Float, val y: Float)

    /**
     * Each a line through at least two points. Neighboring segments are one
     * line, or a pattern would begin again at every point and look solid.
     */
    val solid: List<List<Point>>

    /** The same, to be drawn as [DASHES]. */
    val dashed: List<List<Point>>

    /** The same, to be drawn as [DOTS]. */
    val dotted: List<List<Point>>

    /** Points that no line touches. */
    val dots: List<Point>

    init {
        fun point(index: Int): Point {
            val x = index.toFloat() / (curve.points.size - 1)
            val y = 1 - checkNotNull(curve.points[index]) / 100f
            return Point(inset + (width - 2 * inset) * x, inset + (height - 2 * inset) * y)
        }

        fun lines(segments: List<SurfaceCurve.Segment>): List<List<Point>> {
            val runs = mutableListOf<IntRange>()
            for ((start) in segments) {
                val last = runs.lastOrNull()
                if (last?.last == start) {
                    runs[runs.lastIndex] = last.first..start + 1
                } else {
                    runs += start..start + 1
                }
            }
            return runs.map { it.map(::point) }
        }
        val (partial, whole) = curve.segments.partition { it.isDashed }
        solid = if (curve.isApproximate) emptyList() else lines(whole)
        dashed = if (curve.isApproximate) emptyList() else lines(partial)
        dotted = if (curve.isApproximate) lines(curve.segments) else emptyList()
        dots = curve.dots.map(::point)
    }

    /**
     * A broken line, in dp. It begins with [off], so that a stretch shorter than
     * one dash does not look like more of the solid line before it.
     */
    data class Pattern(val on: Float, val off: Float)

    companion object {
        const val STROKE = 2f
        val DASHES = Pattern(on = 6f, off = 3f)

        /** As long as they are wide. */
        val DOTS = Pattern(on = STROKE, off = 3f)
    }
}

/**
 * The picture of a curve that has [room], in dp: its size in pixels, and how
 * many of them make a dp. The home screen stretches it to the room.
 */
class CurvePicture(room: WidgetSize, density: Float) {
    val scale = minOf(density, sqrt(MAX_PIXELS / (room.width * room.height)))
    val width = (room.width * scale).toInt().coerceAtLeast(1)
    val height = (room.height * scale).toInt().coerceAtLeast(1)

    companion object {
        /**
         * Two pictures, one for each orientation, take under 1 MB. Android
         * refuses a widget whose pictures take more than one and a half screens:
         * 2.3 MB on a screen of 480 by 800.
         */
        const val MAX_PIXELS = 120_000f
    }
}
