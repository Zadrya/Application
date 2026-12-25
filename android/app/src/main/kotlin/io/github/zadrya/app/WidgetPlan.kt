// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import kotlin.math.ceil

/** A size in dp. */
data class WidgetSize(val width: Float, val height: Float) {
    companion object {
        /** That of experience_widget.xml, for a home screen that says none. */
        val DEFAULT = WidgetSize(180f, 110f)

        /**
         * What a home screen tells of a widget, in dp: upright it is as narrow
         * and as high as it gets, and lying down the other way round.
         */
        fun upright(minWidth: Int, maxHeight: Int) = known(minWidth, maxHeight)

        /** See [upright]. */
        fun lying(maxWidth: Int, minHeight: Int) = known(maxWidth, minHeight)

        private fun known(width: Int, height: Int) =
            if (width > 0 && height > 0) WidgetSize(width.toFloat(), height.toFloat()) else DEFAULT
    }
}

/** A line of small text under the curve. */
enum class WidgetNote {
    /** The curve is an estimate: always with such a curve. */
    ESTIMATE,

    /** The same, for one with a stretch where another dose may still last. */
    ESTIMATE_INCOMPLETE,

    /** Until when the effects may last. */
    UNTIL,

    /** That it is not known when they end. */
    END_UNKNOWN
}

/** What TalkBack hears where it is not to be seen. */
enum class WidgetSpoken { NAME, SINCE, END }

/**
 * Which parts of the content a widget has room for
 * (docs/adr/0058-android-widget.md). With a small widget or a large text the
 * parts that do not fit are left out whole, the time since the last dose never.
 */
data class WidgetPlan(
    /**
     * The size of the elapsed time. Every size is in dp, so that a system text
     * that grows after the drawing does not push the time out.
     */
    val timeSize: Float,
    /** Whether the name and what the time counts from are shown with it. */
    val showsLabels: Boolean,
    /** Whether the curve and the notes are next to the time and not under it. */
    val isWide: Boolean = false,
    /** The room of the curve; null without one. */
    val curve: WidgetSize? = null,
    val notes: List<WidgetNote> = emptyList(),
    /** The text size of the system when this was decided. */
    private val fontScale: Float = 1f
) {
    val nameSize get() = NAME_TEXT * fontScale
    val labelSize get() = LABEL_TEXT * fontScale
    val noteSize get() = NOTE_TEXT * fontScale

    /**
     * What is left out of the drawing of [content] and only TalkBack says, so
     * that it never hears a bare time.
     */
    fun spoken(content: SurfaceContent.Active): List<WidgetSpoken> = buildList {
        val isNamed = content.named != null
        if (!showsLabels) {
            if (isNamed) add(WidgetSpoken.NAME)
            add(WidgetSpoken.SINCE)
        }
        if (isNamed && !showsEnd) add(WidgetSpoken.END)
    }

    /**
     * Whether the end, or that it is not known, can be read somewhere: in a note
     * or in the description of the curve.
     */
    private val showsEnd: Boolean
        get() = curve != null || WidgetNote.UNTIL in notes || WidgetNote.END_UNKNOWN in notes

    companion object {
        /** The padding, the gaps and the sizes of the texts in the layouts. */
        private const val PADDING_X = 12f
        private const val PADDING_Y = 8f
        private const val GAP = 8f
        private const val COLUMN_GAP = 16f
        private const val TIME_TEXT = 22f
        private const val NAME_TEXT = 16f
        private const val LABEL_TEXT = 12f
        private const val NOTE_TEXT = 11f

        /** The height of a line of text, and the width of "00:00:00", in its size. */
        private const val LINE = 1.35f
        private const val TIME_WIDTH = 4.8f

        /**
         * The widths of the words of the longest end, in its size and with some
         * room for a wider font: "Los efectos pueden durar hasta: mié, 24 sept,
         * 11:40 p. m.". The time is one word, whose space does not break.
         */
        private val END_WORDS = listOf(1.7f, 3.5f, 3.5f, 2.5f, 2.9f, 2f, 1.2f, 2.3f, 5.2f)
        private const val SPACE = 0.25f

        /** The same for the longest label: "Estimated curve, incomplete". */
        private val LABEL_WORDS = listOf(4.7f, 3f, 5.3f)

        /** That of "11:40 p. m." under the curve, the widest date or time. */
        private const val MOMENT_WIDTH = 5f

        private const val WIDE = 250f
        private const val MIN_CURVE = 28f

        fun of(content: SurfaceContent.Active, size: WidgetSize, fontScale: Float): WidgetPlan {
            val named = content.named
            val width = size.width - 2 * PADDING_X
            val height = size.height - 2 * PADDING_Y

            fun line(text: Float) = text * fontScale * LINE

            // A time that is cut is a wrong one, so it shrinks to its room.
            fun timeSize(width: Float) =
                minOf(TIME_TEXT * fontScale, width / TIME_WIDTH, height / LINE)

            fun plan(
                width: Float,
                showsLabels: Boolean = true,
                isWide: Boolean = false,
                rest: Pair<WidgetSize?, List<WidgetNote>>? = null
            ) = WidgetPlan(
                timeSize(width),
                showsLabels,
                isWide,
                rest?.first,
                rest?.second.orEmpty(),
                fontScale
            )

            fun elapsed(width: Float) = timeSize(width) * LINE + line(LABEL_TEXT) +
                if (named == null) 0f else line(NAME_TEXT)

            fun rest(width: Float, height: Float) = named?.let { rest(it, width, height, ::line) }

            val column = (width - COLUMN_GAP) / 2
            if (size.width >= WIDE * maxOf(1f, fontScale) && elapsed(column) <= height) {
                rest(column, height)?.let { return plan(column, isWide = true, rest = it) }
            }
            if (elapsed(width) > height) return plan(width, showsLabels = false)
            return plan(width, rest = rest(width, height - elapsed(width) - GAP))
        }

        /** The curve and the notes that fit, or null when nothing does. */
        private fun rest(
            named: NamedSurface,
            width: Float,
            height: Float,
            line: (Float) -> Float
        ): Pair<WidgetSize?, List<WidgetNote>>? {
            val end = if (named.isEndKnown) WidgetNote.UNTIL else WidgetNote.END_UNKNOWN

            fun high(words: List<Float>) =
                maxOf(2, lines(words, width * LINE / line(NOTE_TEXT))) * line(NOTE_TEXT)
            val endHeight = high(END_WORDS)
            val curve = named.curve
            val label = when {
                curve?.isApproximate != true -> emptyList()
                curve.partial.isEmpty() -> listOf(WidgetNote.ESTIMATE)
                else -> listOf(WidgetNote.ESTIMATE_INCOMPLETE)
            }
            if (curve != null && width >= 2 * MOMENT_WIDTH * line(NOTE_TEXT) / LINE) {
                val labelHeight = if (label.isEmpty()) 0f else high(LABEL_WORDS)
                for ((notes, high) in listOf(
                    label + end to labelHeight + endHeight,
                    label to labelHeight
                )) {
                    // The start and the end under it: a date over a time.
                    val left = height - high - 2 * line(NOTE_TEXT)
                    if (left >= MIN_CURVE) return WidgetSize(width, left) to notes
                }
            }
            if (endHeight <= height) return null to listOf(end)
            return null
        }

        /**
         * The lines of [words] in a [width], both in the size of the text. Words
         * do not fill a narrow line, and one that is wider than it is broken.
         */
        private fun lines(words: List<Float>, width: Float): Int {
            var lines = 0
            var left = 0f
            for (word in words) {
                if (SPACE + word <= left) {
                    left -= SPACE + word
                } else {
                    val needed = ceil(word / width).toInt()
                    lines += needed
                    left = needed * width - word
                }
            }
            return lines
        }
    }
}

/**
 * What a clock that began to run when the phone started showed at [instant],
 * given that it shows [sinceStart] at [now]. Before the start it is negative.
 */
fun chronometerBase(instant: Long, now: Long, sinceStart: Long) = sinceStart - (now - instant)
