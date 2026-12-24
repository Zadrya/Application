// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.os.Bundle

/**
 * The home screen widget of the active experience (docs/SPEC.md, UC-10;
 * docs/adr/0058-android-widget.md). It draws what the app wrote and decides
 * nothing about it. It runs without Flutter, also while the app is closed, and
 * never opens the database nor reads its key.
 */
class ExperienceWidgetProvider : AppWidgetProvider() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            ACTION_DRAW_AGAIN, Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_LOCALE_CHANGED -> inTurn(context) { it.draw() }

            else -> super.onReceive(context, intent)
        }
    }

    /** One was placed, the phone was restarted or the app was updated. */
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) =
        inTurn(context) { it.draw() }

    /** One has another size. */
    override fun onAppWidgetOptionsChanged(
        context: Context,
        manager: AppWidgetManager,
        id: Int,
        options: Bundle
    ) = inTurn(context) { it.draw() }

    /** The last one is gone, and with it the reason to keep the file. */
    override fun onDisabled(context: Context) = inTurn(context) { it.delete() }

    /** Runs [action] after the calls of the app, whose thread this is too. */
    private fun inTurn(context: Context, action: (SurfaceStore) -> Unit) {
        val app = context.applicationContext
        val pending = goAsync()
        SurfaceStoreHandler.QUEUE.execute {
            // Nobody to tell: the app looks at the file when it is next shown.
            runCatching { action(SurfaceStore(app.filesDir, SurfaceWidgets.ofApp(app))) }
            pending.finish()
        }
    }

    companion object {
        /** From the app itself: something in the drawing has begun or ended. */
        const val ACTION_DRAW_AGAIN = "io.github.zadrya.app.DRAW_WIDGETS_AGAIN"
    }
}
