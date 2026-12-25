// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

/**
 * The room for the curve in the opened notification. Android does not tell the
 * app its size, so this is the least that can be counted on
 * (docs/adr/0064-android-live-notification.md).
 */
object LiveDisplayRoom {
    /** In res/layout/live_display.xml too. Android gives 256 to all of it. */
    const val HEIGHT = 144

    /** The margins of the panel and of the notification, with its icon. */
    private const val MARGINS = 100
    private const val MAX_WIDTH = 380

    /**
     * How to draw [content] with its curve, or null when the curve, its words and
     * the name do not all fit: the notification is then text, which Android lays
     * out at any size.
     */
    fun planFor(
        content: SurfaceContent.Active,
        smallestScreenWidth: Int,
        fontScale: Float
    ): WidgetPlan? = WidgetPlan.of(content, sizeOn(smallestScreenWidth), fontScale)
        .takeIf { it.curve != null && it.showsLabels }

    fun sizeOn(smallestScreenWidth: Int) = WidgetSize(
        (smallestScreenWidth - MARGINS).coerceIn(0, MAX_WIDTH).toFloat(),
        HEIGHT.toFloat()
    )
}
