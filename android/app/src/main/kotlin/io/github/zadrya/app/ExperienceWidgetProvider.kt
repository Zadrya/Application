// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.widget.RemoteViews

/**
 * The home screen widget (docs/adr/0058-android-widget.md). It shows the app's
 * name and reads no journal data. The placeholder layout stands in until the
 * widget of the active experience (docs/SPEC.md, UC-10) and must not ship.
 */
class ExperienceWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, widgetIds: IntArray) {
        val views = RemoteViews(context.packageName, R.layout.widget_placeholder)
        manager.updateAppWidget(widgetIds, views)
    }
}
