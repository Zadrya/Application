// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.DashPathEffect
import android.graphics.Paint
import android.graphics.Path
import android.os.SystemClock
import android.text.format.DateUtils
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews

/**
 * The thin layer over Android, which no unit test covers: what is drawn is
 * decided in [WidgetPlan], [CurveLine] and [SurfaceWidgets].
 */
class AndroidHomeScreen(private val context: Context) : HomeScreen {
    /** Null on a device without widgets. */
    private val widgets: AppWidgetManager?
        get() = context.getSystemService(AppWidgetManager::class.java)

    override fun placed(provider: Class<out AppWidgetProvider>): IntArray =
        widgets?.getAppWidgetIds(ComponentName(context, provider)) ?: intArrayOf()

    override fun draw(id: Int, content: SurfaceContent) {
        val manager = checkNotNull(widgets)
        val views = when (content) {
            is SurfaceContent.NothingToShow -> views(R.layout.widget_nothing)

            is SurfaceContent.Active -> {
                val options = manager.getAppWidgetOptions(id)
                val lying = WidgetSize.lying(
                    options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH),
                    options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT)
                )
                val upright = WidgetSize.upright(
                    options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH),
                    options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)
                )
                RemoteViews(active(content, lying), active(content, upright))
            }
        }
        manager.updateAppWidget(id, views)
    }

    /**
     * Neither alarm is exact, needs a permission or wakes the phone: nobody
     * sees a widget while the screen is off. The first comes within ten minutes
     * once the phone is awake, but not while it saves battery; the second then
     * does, and can be later.
     */
    override fun drawAgainAt(instant: Long?) {
        val alarms = checkNotNull(context.getSystemService(AlarmManager::class.java))
        val intent = Intent(context, ExperienceWidgetProvider::class.java)
            .setAction(ExperienceWidgetProvider.ACTION_DRAW_AGAIN)
        val (soon, savingBattery) = List(2) { request ->
            PendingIntent.getBroadcast(
                context,
                request,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        }
        if (instant == null) {
            alarms.cancel(soon)
            alarms.cancel(savingBattery)
        } else {
            alarms.setWindow(AlarmManager.RTC, instant, 10 * DateUtils.MINUTE_IN_MILLIS, soon)
            alarms.setAndAllowWhileIdle(AlarmManager.RTC, instant, savingBattery)
        }
    }

    /** Opens the app as its icon does, and nothing in it. */
    internal fun openApp(): PendingIntent {
        val launch = Intent(context, MainActivity::class.java)
            .setAction(Intent.ACTION_MAIN)
            .addCategory(Intent.CATEGORY_LAUNCHER)
            .addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED
            )
        return PendingIntent.getActivity(context, 0, launch, PendingIntent.FLAG_IMMUTABLE)
    }

    /** The views of [layout], where a tap only opens the app. */
    private fun views(layout: Int) = RemoteViews(context.packageName, layout).apply {
        setOnClickPendingIntent(android.R.id.background, openApp())
    }

    /** The active views for a widget of [size], and for the live display. */
    internal fun active(content: SurfaceContent.Active, size: WidgetSize): RemoteViews {
        val plan = WidgetPlan.of(content, size, context.resources.configuration.fontScale)
        // Without names another layout, which has no place for one: a home
        // screen may reuse the views of the drawing before.
        val layout = when {
            content.named == null -> R.layout.widget_active_unnamed
            plan.isWide -> R.layout.widget_active_wide
            else -> R.layout.widget_active
        }
        return views(layout).apply {
            val base = chronometerBase(
                content.lastTakenAt,
                System.currentTimeMillis(),
                SystemClock.elapsedRealtime()
            )
            setChronometer(R.id.widget_time, base, null, true)
            setSize(R.id.widget_time, plan.timeSize)
            setSize(R.id.widget_since, plan.labelSize)
            show(R.id.widget_since, plan.showsLabels)
            content.named?.let { setNamed(it, content.showUntil, plan) }
            val spoken = plan.spoken(content)
            show(R.id.widget_spoken, spoken.isNotEmpty())
            setContentDescription(
                R.id.widget_spoken,
                spoken.joinToString(". ") { spoken(it, content) }
            )
        }
    }

    /** [part] of [content] in words. */
    internal fun spoken(part: WidgetSpoken, content: SurfaceContent.Active): String {
        val named = content.named
        return when (part) {
            WidgetSpoken.NAME -> named?.substance.orEmpty()

            WidgetSpoken.SINCE -> context.getString(
                if (named == null) R.string.widget_since_entry else R.string.widget_since
            )

            WidgetSpoken.END -> if (named?.isEndKnown == true) {
                context.getString(R.string.widget_until, moment(content.showUntil))
            } else {
                context.getString(R.string.widget_end_unknown)
            }
        }
    }

    private fun RemoteViews.show(id: Int, isShown: Boolean) =
        setViewVisibility(id, if (isShown) View.VISIBLE else View.GONE)

    private fun RemoteViews.setSize(id: Int, size: Float) =
        setTextViewTextSize(id, TypedValue.COMPLEX_UNIT_DIP, size)

    private fun RemoteViews.setNamed(named: NamedSurface, showUntil: Long, plan: WidgetPlan) {
        val until = moment(showUntil)
        setSize(R.id.widget_name, plan.nameSize)
        setSize(R.id.widget_note, plan.noteSize)
        show(R.id.widget_name, plan.showsLabels)
        setTextViewText(R.id.widget_name, if (plan.showsLabels) named.substance else "")
        show(R.id.widget_note, plan.notes.isNotEmpty())
        setTextViewText(
            R.id.widget_note,
            plan.notes.joinToString("\n") {
                when (it) {
                    WidgetNote.ESTIMATE -> context.getString(R.string.widget_estimate)

                    WidgetNote.ESTIMATE_INCOMPLETE ->
                        context.getString(R.string.widget_estimate_incomplete)

                    WidgetNote.UNTIL -> context.getString(R.string.widget_until, until)

                    WidgetNote.END_UNKNOWN -> context.getString(R.string.widget_end_unknown)
                }
            }
        )
        val curve = named.curve
        val room = plan.curve
        show(R.id.widget_curve_block, curve != null && room != null)
        if (curve == null || room == null) return
        val description = if (curve.isApproximate) {
            R.string.widget_curve_estimate_description
        } else {
            R.string.widget_curve_description
        }
        setImageViewBitmap(R.id.widget_curve, picture(curve, room))
        setContentDescription(
            R.id.widget_curve,
            context.getString(description, moment(curve.startAt), until)
        )
        setSize(R.id.widget_start, plan.noteSize)
        setSize(R.id.widget_end, plan.noteSize)
        setTextViewText(R.id.widget_start, shortMoment(curve.startAt))
        setTextViewText(R.id.widget_end, shortMoment(showUntil))
    }

    /**
     * With its date: a drawing can stay for days, and then a time or a day of
     * the week alone would read as one that is still to come.
     */
    private fun moment(instant: Long): String = DateUtils.formatDateTime(
        context,
        instant,
        DateUtils.FORMAT_SHOW_TIME or DateUtils.FORMAT_SHOW_DATE or
            DateUtils.FORMAT_SHOW_WEEKDAY or DateUtils.FORMAT_ABBREV_WEEKDAY or
            DateUtils.FORMAT_ABBREV_MONTH
    )

    /** The date over the time, for the little room under the curve. */
    private fun shortMoment(instant: Long): String = listOf(
        DateUtils.FORMAT_SHOW_DATE or DateUtils.FORMAT_ABBREV_MONTH or DateUtils.FORMAT_NO_YEAR,
        DateUtils.FORMAT_SHOW_TIME
    ).joinToString("\n") { DateUtils.formatDateTime(context, instant, it) }

    /**
     * In white: the layout gives it its color, so that it changes with the
     * light and dark mode of the home screen as the texts do.
     */
    private fun picture(curve: SurfaceCurve, room: WidgetSize): Bitmap {
        val size = CurvePicture(room, context.resources.displayMetrics.density)
        val stroke = CurveLine.STROKE * size.scale
        val line = CurveLine(curve, size.width.toFloat(), size.height.toFloat(), inset = stroke)
        val bitmap = Bitmap.createBitmap(size.width, size.height, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = Color.WHITE
            style = Paint.Style.STROKE
            strokeWidth = stroke
            strokeJoin = Paint.Join.ROUND
        }

        fun broken(pattern: CurveLine.Pattern) = DashPathEffect(
            floatArrayOf(pattern.on * size.scale, pattern.off * size.scale),
            pattern.on * size.scale
        )

        fun draw(lines: List<List<CurveLine.Point>>) = lines.forEach { points ->
            val path = Path()
            path.moveTo(points[0].x, points[0].y)
            points.drop(1).forEach { path.lineTo(it.x, it.y) }
            canvas.drawPath(path, paint)
        }
        draw(line.solid)
        paint.pathEffect = broken(CurveLine.DASHES)
        draw(line.dashed)
        paint.pathEffect = broken(CurveLine.DOTS)
        draw(line.dotted)
        paint.pathEffect = null
        paint.style = Paint.Style.FILL
        line.dots.forEach { canvas.drawCircle(it.x, it.y, stroke, paint) }
        return bitmap
    }
}
