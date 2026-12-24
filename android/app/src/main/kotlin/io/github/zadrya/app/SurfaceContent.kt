// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import java.io.File
import java.io.IOException

/**
 * What a surface outside the app shows, as the app wrote it
 * (docs/adr/0053-content-of-surfaces-outside-the-app.md). It mirrors
 * lib/features/surfaces/domain/surface_content.dart and its codec: change both
 * together, with test/fixtures/surfaces/surface_content_file.json.
 *
 * Instants are milliseconds since the Unix epoch.
 */
sealed interface SurfaceContent {
    /** Nothing to show. It never means that nothing is active. */
    data object NothingToShow : SurfaceContent

    /**
     * Something is active. The elapsed time counts from [lastTakenAt], and from
     * [showUntil] on nothing is shown. [named] is null while names are hidden.
     */
    data class Active(val lastTakenAt: Long, val showUntil: Long, val named: NamedSurface?) :
        SurfaceContent

    /**
     * The content to draw at [now]: nothing once it is over, or before the last
     * dose, when the clock was set back.
     */
    fun visibleAt(now: Long): SurfaceContent = when (this) {
        is Active if now in lastTakenAt..<showUntil -> this
        else -> NothingToShow
    }

    /**
     * The next instant after [now] at which [visibleAt] gives something else, or
     * null for never.
     */
    fun nextChangeAfter(now: Long): Long? =
        if (this is Active) listOf(lastTakenAt, showUntil).firstOrNull { it > now } else null

    companion object {
        /** The largest file a reader accepts. */
        const val MAX_BYTES = 4096

        /**
         * The content of a file's [bytes]. Another version, or anything the app
         * would not write, is nothing to show, never a part of the content.
         */
        fun of(bytes: ByteArray): SurfaceContent = try {
            if (bytes.size > MAX_BYTES) NothingToShow else content(StrictJson.parse(bytes))
        } catch (_: SurfaceFormatException) {
            NothingToShow
        }
    }
}

/** What may be shown while names are visible. */
data class NamedSurface(
    val substance: String,
    /** When false, [SurfaceContent.Active.showUntil] must not be shown as an end. */
    val isEndKnown: Boolean,
    val curve: SurfaceCurve?
)

/** The mini curve: how far the effects are along, never how strong. */
data class SurfaceCurve(
    /**
     * The instant of the first point; the last is at
     * [SurfaceContent.Active.showUntil], the others evenly between.
     */
    val startAt: Long,
    /** Heights in percent of the highest, null where none is known. */
    val points: List<Int?>,
    /** The indices of the points that are not the whole. */
    val partial: List<Int>,
    /** Whether to draw the whole curve as an estimate. */
    val isApproximate: Boolean
) {
    /**
     * A stretch between the points [start] and [start] + 1, which both have a
     * height. Dashed: another dose may last here, the height is not the whole.
     */
    data class Segment(val start: Int, val isDashed: Boolean)

    /** The line, and nothing else: a gap is never drawn over, nor at zero. */
    val segments: List<Segment>
        get() = points.indices.filter { hasHeight(it) && hasHeight(it + 1) }
            .map { Segment(it, isDashed = it in partial || it + 1 in partial) }

    /** The points with a height that no segment touches, by index. */
    val dots: List<Int>
        get() = points.indices.filter {
            hasHeight(it) && !hasHeight(it - 1) && !hasHeight(it + 1)
        }

    private fun hasHeight(index: Int) = points.getOrNull(index) != null

    companion object {
        const val POINT_COUNT = 33
    }
}

/**
 * Where the app writes the content and its surfaces read it: a directory of its
 * own in the private storage at [base], outside backups
 * (docs/adr/0058-android-widget.md).
 */
class SurfaceFile(base: File) {
    /** Holds the file and nothing else, so deleting it leaves nothing behind. */
    val directory = File(base, "surfaces")
    val file = File(directory, "content.json")

    /** What the app last wrote. No file, or an unreadable one, is nothing. */
    fun read(): SurfaceContent = try {
        file.inputStream().use { stream ->
            // One byte more than allowed tells that a file is too large.
            val bytes = ByteArray(SurfaceContent.MAX_BYTES + 1)
            var size = 0
            while (size < bytes.size) {
                val count = stream.read(bytes, size, bytes.size - size)
                if (count < 0) break
                size += count
            }
            SurfaceContent.of(bytes.copyOf(size))
        }
    } catch (_: IOException) {
        SurfaceContent.NothingToShow
    }
}

private const val MAX_NAME_LENGTH = 60

/** The range of a Dart `DateTime`. */
private const val MAX_INSTANT = 8_640_000_000_000_000

/** The white space of Dart's `trim`, which `Char.isWhitespace` differs from. */
private const val BLANKS =
    "\u0009\u000A\u000B\u000C\u000D\u0020\u0085\u00A0\u1680\u2000\u2001\u2002\u2003\u2004" +
        "\u2005\u2006\u2007\u2008\u2009\u200A\u2028\u2029\u202F\u205F\u3000\uFEFF"

private fun content(json: Any?): SurfaceContent {
    val fields = json as? Map<*, *> ?: throw SurfaceFormatException()
    if (fields["version"] != 1L) throw SurfaceFormatException()
    val state = fields["state"]
    val size = when (state) {
        "none" -> 2
        "active" -> 4
        "activeNamed" -> if ("curve" in fields) 7 else 6
        else -> throw SurfaceFormatException()
    }
    if (fields.size != size) throw SurfaceFormatException()
    if (state == "none") return SurfaceContent.NothingToShow
    val lastTakenAt = instant(fields["lastTakenAt"])
    val showUntil = instant(fields["showUntil"])
    if (lastTakenAt >= showUntil) throw SurfaceFormatException()
    val named = if (state == "activeNamed") named(fields, lastTakenAt) else null
    return SurfaceContent.Active(lastTakenAt, showUntil, named)
}

private fun named(fields: Map<*, *>, lastTakenAt: Long): NamedSurface {
    val substance = fields["substance"] as? String ?: throw SurfaceFormatException()
    if (substance.all { it in BLANKS } ||
        substance.codePointCount(0, substance.length) > MAX_NAME_LENGTH
    ) {
        throw SurfaceFormatException()
    }
    val isEndKnown = flag(fields["isEndKnown"])
    val curve = if ("curve" in fields) curve(fields["curve"]) else null
    if (curve != null && (!isEndKnown || curve.startAt > lastTakenAt)) {
        throw SurfaceFormatException()
    }
    return NamedSurface(substance, isEndKnown, curve)
}

private fun curve(json: Any?): SurfaceCurve {
    val fields = json as? Map<*, *> ?: throw SurfaceFormatException()
    if (fields.size != 4) throw SurfaceFormatException()
    val points = list(fields["points"]).map { if (it == null) null else integer(it, 0L..100L) }
    if (points.size != SurfaceCurve.POINT_COUNT || 100 !in points) throw SurfaceFormatException()
    val partial = list(fields["partial"]).map { integer(it, 0L..<points.size.toLong()) }
    if (partial.zipWithNext().any { (a, b) -> a >= b } || partial.any { (points[it] ?: 0) == 0 }) {
        throw SurfaceFormatException()
    }
    return SurfaceCurve(
        instant(fields["startAt"]),
        points,
        partial,
        flag(fields["isApproximate"])
    )
}

private fun list(json: Any?) = json as? List<*> ?: throw SurfaceFormatException()

private fun flag(json: Any?) = json as? Boolean ?: throw SurfaceFormatException()

private fun integer(json: Any?, range: LongRange): Int {
    if (json !is Long || json !in range) throw SurfaceFormatException()
    return json.toInt()
}

private fun instant(json: Any?): Long {
    if (json !is Long || json !in -MAX_INSTANT..MAX_INSTANT) throw SurfaceFormatException()
    return json
}
