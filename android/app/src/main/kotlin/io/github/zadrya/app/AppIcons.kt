// SPDX-License-Identifier: GPL-3.0-or-later

package io.github.zadrya.app

import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.PackageManager.ComponentEnabledSetting
import android.os.Build
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * An icon of the app: an activity-alias of MainActivity with the only launcher
 * entry of its own (docs/adr/0059-app-icons.md, "Choosing an icon").
 *
 * Never remove or rename one that has shipped: for a user who chose it, the
 * update would leave the app without a launcher entry until
 * [AppIconUpdateReceiver] runs.
 */
enum class AppIcon(val id: String, val alias: String) {
    MAIN("main", "io.github.zadrya.app.IconMain"),
    LIGHT("light", "io.github.zadrya.app.IconLight"),
    BLUE("blue", "io.github.zadrya.app.IconBlue"),
    GOLD("gold", "io.github.zadrya.app.IconGold")
}

/** The launcher entries as the system keeps them. */
interface LauncherEntries {
    fun isEnabled(icon: AppIcon): Boolean

    /** Enables [icon] alone in one step, or answers false when this Android cannot. */
    fun enableOnly(icon: AppIcon): Boolean

    fun set(icon: AppIcon, enabled: Boolean)
}

/** Chooses among the entries so that there is never none. */
class AppIcons(private val entries: LauncherEntries) {
    /** The one icon enabled, or null when there is not exactly one. */
    fun current(): AppIcon? = AppIcon.entries.filter(entries::isEnabled).singleOrNull()

    /**
     * Before Android 13 this takes one call for each entry. The new one comes
     * first: a process killed in between leaves two icons, which [repair]
     * ends, and never none.
     */
    fun choose(icon: AppIcon) {
        if (current() == icon || entries.enableOnly(icon)) return
        entries.set(icon, true)
        AppIcon.entries
            .filter { it != icon && entries.isEnabled(it) }
            .forEach { entries.set(it, false) }
    }

    /**
     * Back to exactly one entry, the main one: which of two was wanted is not
     * known. Changes nothing when there is one.
     */
    fun repair() {
        if (current() == null) choose(AppIcon.MAIN)
    }

    companion object {
        fun of(context: Context) = AppIcons(PackageLauncherEntries(context))

        /** [repair]s the entries of the app. An icon is no reason not to start. */
        @Suppress("TooGenericExceptionCaught")
        fun repairOf(context: Context) {
            try {
                of(context).repair()
            } catch (_: RuntimeException) {
                // The next start tries again.
            }
        }
    }
}

/** The entries of this package. The app is never killed for a change. */
private class PackageLauncherEntries(private val context: Context) : LauncherEntries {
    private val packages get() = context.packageManager

    private fun component(icon: AppIcon) = ComponentName(context.packageName, icon.alias)

    private fun state(enabled: Boolean) = if (enabled) {
        PackageManager.COMPONENT_ENABLED_STATE_ENABLED
    } else {
        PackageManager.COMPONENT_ENABLED_STATE_DISABLED
    }

    override fun isEnabled(icon: AppIcon) =
        when (packages.getComponentEnabledSetting(component(icon))) {
            // As in the manifest, where only the main one is enabled.
            PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> icon == AppIcon.MAIN

            PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> true

            else -> false
        }

    override fun enableOnly(icon: AppIcon): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return false
        packages.setComponentEnabledSettings(
            AppIcon.entries.map {
                ComponentEnabledSetting(
                    component(it),
                    state(it == icon),
                    PackageManager.DONT_KILL_APP
                )
            }
        )
        return true
    }

    override fun set(icon: AppIcon, enabled: Boolean) = packages.setComponentEnabledSetting(
        component(icon),
        state(enabled),
        PackageManager.DONT_KILL_APP
    )
}

/** Answers `AppIconSwitcher` of Dart. The system can refuse with any RuntimeException. */
class AppIconHandler(private val icons: AppIcons) : MethodChannel.MethodCallHandler {
    @Suppress("TooGenericExceptionCaught")
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val wanted = AppIcon.entries.find { it.id == call.arguments }
        try {
            when {
                call.method == "current" -> Unit

                call.method == "choose" && wanted != null -> icons.choose(wanted)

                else -> {
                    result.notImplemented()
                    return
                }
            }
            // What the system says now, also after a change.
            result.success(icons.current()?.id)
        } catch (_: RuntimeException) {
            result.error("refused", null, null)
        }
    }

    companion object {
        const val CHANNEL = "io.github.zadrya.app/app_icon"
    }
}

/**
 * After an update of the app: the system keeps its choice of entries, and one
 * that no longer exists would leave none. Only the system calls it.
 */
class AppIconUpdateReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) AppIcons.repairOf(context)
    }
}
