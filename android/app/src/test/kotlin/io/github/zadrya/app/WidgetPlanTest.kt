// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import io.github.zadrya.app.WidgetNote.END_UNKNOWN
import io.github.zadrya.app.WidgetNote.ESTIMATE
import io.github.zadrya.app.WidgetNote.ESTIMATE_INCOMPLETE
import io.github.zadrya.app.WidgetNote.UNTIL
import io.github.zadrya.app.WidgetSpoken.END
import io.github.zadrya.app.WidgetSpoken.NAME
import io.github.zadrya.app.WidgetSpoken.SINCE
import org.testng.Assert.assertEquals
import org.testng.Assert.assertFalse
import org.testng.Assert.assertNotNull
import org.testng.Assert.assertNull
import org.testng.Assert.assertTrue
import org.testng.annotations.Test

/** What a widget has room for (docs/adr/0058-android-widget.md). */
class WidgetPlanTest {
    private val hour = 3_600_000L

    private fun content(named: NamedSurface?) = SurfaceContent.Active(0, 6 * hour, named)

    private fun curve(isApproximate: Boolean = false, partial: List<Int> = emptyList()) =
        SurfaceCurve(0, List(SurfaceCurve.POINT_COUNT) { 100 }, partial, isApproximate)

    private val hidden = content(null)
    private val full = content(NamedSurface("MDMA", true, curve()))
    private val estimate = content(NamedSurface("MDMA", true, curve(isApproximate = true)))
    private val incomplete =
        content(NamedSurface("MDMA", true, curve(isApproximate = true, partial = listOf(30))))
    private val noCurve = content(NamedSurface("MDMA", true, null))
    private val endUnknown = content(NamedSurface("Datura", false, null))
    private val all = listOf(hidden, full, estimate, incomplete, noCurve, endUnknown)

    private fun plan(
        content: SurfaceContent.Active,
        width: Int,
        height: Int,
        fontScale: Float = 1f
    ) = WidgetPlan.of(content, WidgetSize(width.toFloat(), height.toFloat()), fontScale)

    @Test
    fun `hidden names leave the time and what it counts from, whatever the size`() {
        for ((width, height) in listOf(180 to 110, 400 to 100, 400 to 400)) {
            assertEquals(plan(hidden, width, height), WidgetPlan(22f, showsLabels = true))
        }
    }

    @Test
    fun `a high widget has the curve under the time, and the notes when they fit`() {
        val small = plan(full, 180, 160)
        assertFalse(small.isWide)
        assertEquals(small.notes, emptyList<WidgetNote>())
        assertEquals(small.curve?.width, 156f)
        // What is left: 160 - 2 * 8 - 8, two lines of 11 and the lines of 16, 12 and 22.
        assertEquals(small.curve!!.height, 136 - 72 * 1.35f, 0.01f)

        val high = plan(estimate, 180, 260)
        assertEquals(high.notes, listOf(ESTIMATE, UNTIL))
        assertTrue(high.curve!!.height >= 28)
    }

    @Test
    fun `a wide widget has the curve next to the time`() {
        val wide = plan(estimate, 320, 150)
        assertTrue(wide.isWide)
        assertEquals(wide.curve?.width, 140f)
        // Two lines for the label, three for the end, two for the dates.
        assertEquals(wide.curve!!.height, 134 - 77 * 1.35f, 0.01f)
        assertEquals(wide.notes, listOf(ESTIMATE, UNTIL))
        assertFalse(plan(estimate, 249, 150).isWide)
        // Not so high: the end goes before the curve, which says it to TalkBack.
        val low = plan(full, 320, 95)
        assertTrue(low.isWide && low.curve != null && low.notes.isEmpty())
    }

    @Test
    fun `an estimated curve is never without its label`() {
        assertEquals(plan(incomplete, 180, 260).notes, listOf(ESTIMATE_INCOMPLETE, UNTIL))
        assertEquals(plan(estimate, 320, 120).notes, listOf(ESTIMATE))
        // Room for the curve alone: the end is shown instead.
        assertNotNull(plan(full, 320, 95).curve)
        assertEquals(plan(estimate, 320, 95).notes, listOf(UNTIL))
        for ((content, label) in listOf(
            estimate to ESTIMATE,
            incomplete to ESTIMATE_INCOMPLETE,
            full to null
        )) {
            for (width in 110..600 step 10) {
                for (height in 40..400 step 10) {
                    for (scale in listOf(0.85f, 1f, 1.3f, 2f)) {
                        val plan = plan(content, width, height, scale)
                        val labels = plan.notes - setOf(UNTIL, END_UNKNOWN)
                        val expected = if (plan.curve == null) null else label
                        assertEquals(labels, listOfNotNull(expected))
                    }
                }
            }
        }
    }

    @Test
    fun `the end is in a note, in the curve, or left to TalkBack`() {
        assertEquals(plan(full, 320, 95).spoken(full), emptyList<WidgetSpoken>())
        assertEquals(plan(noCurve, 180, 160).spoken(noCurve), emptyList<WidgetSpoken>())
        assertEquals(plan(endUnknown, 180, 160).spoken(endUnknown), emptyList<WidgetSpoken>())
        for (content in all - hidden) {
            assertEquals(plan(content, 180, 100).spoken(content), listOf(END))
            assertEquals(plan(content, 180, 40).spoken(content), listOf(NAME, SINCE, END))
        }
        // Never a name or an end, but not a bare time either.
        assertEquals(plan(hidden, 180, 100).spoken(hidden), emptyList<WidgetSpoken>())
        assertEquals(plan(hidden, 180, 40).spoken(hidden), listOf(SINCE))
    }

    /** In dp, so none of them grows with the system after the drawing. */
    @Test
    fun `every text has the size that was counted with`() {
        val plan = plan(full, 320, 300, fontScale = 1.5f)
        assertEquals(listOf(plan.nameSize, plan.labelSize, plan.noteSize), listOf(24f, 18f, 16.5f))
    }

    @Test
    fun `a curve has room for its start and its end`() {
        assertNull(plan(full, 120, 300).curve)
        assertEquals(plan(full, 120, 300).notes, listOf(UNTIL))
        // Two times "11:40 p. m." of 5 em in 11, and the padding.
        assertNull(plan(full, 133, 300).curve)
        assertNotNull(plan(full, 134, 300).curve)
        assertNull(plan(full, 134, 400, fontScale = 1.3f).curve)
    }

    @Test
    fun `a note has the lines that a large text needs`() {
        // In 96 dp with a text of 22: Los / efectos / pueden / durar / hasta: /
        // mié, 24 / sept, / 11:40 / p. m. The rest is the padding, the gap, and
        // the lines of the name, the label and a time of 20.
        val lines = 9 * 22 * 1.35f + 16 + 8 + (32 + 24 + 20) * 1.35f
        assertEquals(plan(noCurve, 120, lines.toInt() + 1, fontScale = 2f).notes, listOf(UNTIL))
        assertEquals(
            plan(noCurve, 120, lines.toInt(), fontScale = 2f).notes,
            emptyList<WidgetNote>()
        )
        assertEquals(plan(noCurve, 180, 200, fontScale = 1.5f).notes, listOf(UNTIL))
        // Three lines of 16.5, where two would fit.
        assertEquals(plan(noCurve, 180, 190, fontScale = 1.5f).notes, emptyList<WidgetNote>())
    }

    @Test
    fun `without a curve the note says what is known of the end`() {
        for (width in listOf(180, 320)) {
            assertEquals(plan(noCurve, width, 160).notes, listOf(UNTIL))
            assertEquals(plan(endUnknown, width, 160).notes, listOf(END_UNKNOWN))
            assertNull(plan(endUnknown, width, 160).curve)
        }
    }

    @Test
    fun `parts that do not fit are left out whole, the time never`() {
        assertEquals(plan(full, 180, 100), WidgetPlan(22f, showsLabels = true))
        assertEquals(plan(noCurve, 180, 100), WidgetPlan(22f, showsLabels = true))
        for (content in all) {
            assertEquals(plan(content, 180, 50), WidgetPlan(22f, showsLabels = false))
        }
        // The largest text of Android.
        assertEquals(
            plan(full, 320, 160, fontScale = 2f),
            WidgetPlan(44f, showsLabels = true, fontScale = 2f)
        )
        assertNotNull(plan(full, 320, 300, fontScale = 2f).curve)
    }

    @Test
    fun `the time is never wider nor higher than its room, and can be read`() {
        for (content in all) {
            for (width in 110..600 step 10) {
                for (height in 40..400 step 20) {
                    for (scale in listOf(0.85f, 1f, 1.3f, 2f)) {
                        val plan = plan(content, width, height, scale)
                        val column = if (plan.isWide) (width - 40) / 2f else width - 24f
                        assertTrue(plan.timeSize * 4.8f <= column + 0.01f)
                        assertTrue(plan.timeSize * 1.35f <= height - 16 + 0.01f)
                        assertTrue(plan.timeSize in 15f..22 * scale)
                    }
                }
            }
        }
    }

    @Test
    fun `a home screen tells two sizes, or none`() {
        assertEquals(WidgetSize.upright(minWidth = 160, maxHeight = 200), WidgetSize(160f, 200f))
        assertEquals(WidgetSize.lying(maxWidth = 300, minHeight = 90), WidgetSize(300f, 90f))
        assertEquals(WidgetSize.upright(0, 200), WidgetSize.DEFAULT)
        assertEquals(WidgetSize.lying(300, 0), WidgetSize.DEFAULT)
    }

    @Test
    fun `the time counts from the dose, also when the phone started after it`() {
        // Started 10 hours ago, a dose 2 hours ago: 8 hours after the start.
        assertEquals(chronometerBase(98 * hour, 100 * hour, 10 * hour), 8 * hour)
        // Started 1 hour ago.
        assertEquals(chronometerBase(98 * hour, 100 * hour, hour), -hour)
    }

    /** With SurfaceContent.visibleAt, which the vectors of the file cover. */
    @Test
    fun `the drawing changes at the dose and at the end, and then never`() {
        val content = SurfaceContent.Active(hour, 6 * hour, null)
        assertEquals(content.nextChangeAfter(0), hour)
        assertEquals(content.nextChangeAfter(hour), 6 * hour)
        assertEquals(content.nextChangeAfter(6 * hour - 1), 6 * hour)
        assertNull(content.nextChangeAfter(6 * hour))
        assertNull(SurfaceContent.NothingToShow.nextChangeAfter(0))
    }
}
