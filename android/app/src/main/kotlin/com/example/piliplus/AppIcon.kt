package com.example.piliplus

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager

/**
 * Switches the launcher icon by enabling exactly one of the activity-alias
 * entries declared in AndroidManifest.xml.
 *
 * Each entry is a (variant, opacity) pair: the glass variants are baked at
 * several opacity levels because a launcher icon is a static resource, so the
 * only way to let the user tune how much wallpaper shows through is to ship
 * one adaptive icon per stop and switch between them.
 *
 * A component cannot be disabled while it is the one hosting the running task:
 * the system answers that by destroying the activity. Since `MainActivity` is
 * `singleTask`, every later launch also reuses that same task, so an alias
 * left enabled that way would stay enabled forever and the launcher would keep
 * showing two entries. Both [apply] and [settle] therefore start the chosen
 * alias as the root of a cleared task before hiding the old alias, which
 * leaves the launcher with exactly one entry.
 *
 * The enabled state of a component is persisted by the system across app
 * updates, so the choice survives an `adb install -r` without any storage of
 * our own; [current] simply reads it back from the package manager.
 */
object AppIcon {
    const val DEFAULT_VARIANT = "smoked"
    const val DEFAULT_LEVEL = 90

    /** Variant ids, in the order the picker shows them. */
    val VARIANTS = listOf("smoked", "emerald", "classic", "clear", "glyph")

    /** Opacity stops, in percent, that the picker's slider snaps to. */
    val LEVELS = listOf(60, 75, 90, 100)

    /** Variants whose sheet alpha follows [LEVELS]; the rest are fixed. */
    private val GLASS = setOf("smoked", "emerald")

    private const val NAMESPACE = "com.example.piliplus"
    private const val PREFS = "app_icon"
    private const val PREF_VARIANT = "variant"
    private const val PREF_LEVEL = "level"

    fun isGlass(variant: String): Boolean = variant in GLASS

    fun current(context: Context): Map<String, Any> {
        val chosen = chosen(context)
        if (chosen != null) {
            val (variant, level) = chosen
            if (isEnabled(context, component(context, variant, level))) {
                return mapOf("variant" to variant, "level" to level)
            }
        }
        val pm = context.packageManager
        for ((variant, level) in entries()) {
            val state = pm.getComponentEnabledSetting(component(context, variant, level))
            val enabled = state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED ||
                (state == PackageManager.COMPONENT_ENABLED_STATE_DEFAULT &&
                    variant == DEFAULT_VARIANT && level == DEFAULT_LEVEL)
            if (enabled) {
                return mapOf("variant" to variant, "level" to level)
            }
        }
        return mapOf("variant" to DEFAULT_VARIANT, "level" to lastLevel(context))
    }

    /**
     * Switches to [variant] at [level].
     *
     * [running] is the class name of the component hosting the current task.
     * It cannot be disabled in place, so when it is not the chosen alias the
     * app is started again on the chosen one first; only then is the old alias
     * hidden, which keeps a single entry in the launcher.
     */
    fun apply(context: Context, variant: String, level: Int, running: String?) {
        val pm = context.packageManager
        val chosen = if (isGlass(variant)) level else DEFAULT_LEVEL
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putString(PREF_VARIANT, variant)
            .putInt(PREF_LEVEL, if (isGlass(variant)) level else lastLevel(context))
            .apply()

        // Enable the chosen alias first so the launcher never sees a moment
        // with no entry at all, then move the task onto it before hiding the
        // alias the old task was using.
        val keep = component(context, variant, chosen)
        pm.setComponentEnabledSetting(
            keep,
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
            PackageManager.DONT_KILL_APP,
        )
        val stale = aliasOf(context, running)
        if (stale != null && stale != keep && isEnabled(context, stale)) {
            relaunch(context, keep)
        }
        for ((other, otherLevel) in entries()) {
            val otherComponent = component(context, other, otherLevel)
            if (otherComponent == keep) continue
            pm.setComponentEnabledSetting(
                otherComponent,
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                PackageManager.DONT_KILL_APP,
            )
        }
    }

    /**
     * Makes the stored choice the only visible entry.
     *
     * A switch made under an older build could leave the alias hosting this
     * task enabled next to the stored choice. A `singleTask` launch keeps
     * reusing that task, so the extra entry would never disappear on its own;
     * starting the chosen alias in a cleared task lets it be hidden here.
     *
     * The stored choice is never overwritten here. An earlier version adopted
     * whichever alias the launcher happened to start, which silently reverted
     * the pick whenever the app was opened from the icon the user had just
     * replaced.
     */
    fun settle(context: Context, running: String?) {
        val stored = chosen(context)
        val (variant, level) = stored
            ?: running?.let { entryOf(context, it) }
            ?: (DEFAULT_VARIANT to DEFAULT_LEVEL)
        if (stored == null) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .edit()
                .putString(PREF_VARIANT, variant)
                .putInt(PREF_LEVEL, if (isGlass(variant)) level else DEFAULT_LEVEL)
                .apply()
        }
        val pm = context.packageManager
        val keep = component(context, variant, level)
        val stale = aliasOf(context, running)
        if (stale != null && stale != keep && isEnabled(context, stale)) {
            relaunch(context, keep)
        }
        for ((other, otherLevel) in entries()) {
            if (other == variant && otherLevel == level) continue
            val otherComponent = component(context, other, otherLevel)
            if (!isEnabled(context, otherComponent)) continue
            pm.setComponentEnabledSetting(
                otherComponent,
                PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                PackageManager.DONT_KILL_APP,
            )
        }
        if (!isEnabled(context, keep)) {
            pm.setComponentEnabledSetting(
                keep,
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                PackageManager.DONT_KILL_APP,
            )
        }
    }

    /** The alias among ours whose class name is [className], if it is one. */
    private fun aliasOf(context: Context, className: String?): ComponentName? {
        if (className == null) return null
        for ((variant, level) in entries()) {
            val alias = component(context, variant, level)
            if (alias.className == className) return alias
        }
        return null
    }

    /**
     * Starts [keep] as the root of a fresh task.
     *
     * Clearing the task first means the activity behind the old alias is
     * already gone, so hiding that alias cannot take the new launch with it.
     */
    private fun relaunch(context: Context, keep: ComponentName) {
        context.startActivity(
            Intent(Intent.ACTION_MAIN)
                .addCategory(Intent.CATEGORY_LAUNCHER)
                .setComponent(keep)
                .addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK,
                ),
        )
    }

    /** The entry whose alias class name is [className], if it is one of ours. */
    private fun entryOf(context: Context, className: String): Pair<String, Int>? {
        for ((variant, level) in entries()) {
            if (component(context, variant, level).className == className) {
                return variant to level
            }
        }
        return null
    }

    /** The stored (variant, level) pair, or null before the first switch. */
    private fun chosen(context: Context): Pair<String, Int>? {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val variant = prefs.getString(PREF_VARIANT, null) ?: return null
        if (variant !in VARIANTS) return null
        val level = if (isGlass(variant)) {
            prefs.getInt(PREF_LEVEL, DEFAULT_LEVEL).takeIf { it in LEVELS }
                ?: DEFAULT_LEVEL
        } else {
            DEFAULT_LEVEL
        }
        return variant to level
    }

    private fun isEnabled(context: Context, component: ComponentName): Boolean {
        val state = context.packageManager.getComponentEnabledSetting(component)
        return state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED ||
            (state == PackageManager.COMPONENT_ENABLED_STATE_DEFAULT &&
                component.className.endsWith(
                    ".icon." + alias(DEFAULT_VARIANT, DEFAULT_LEVEL),
                ))
    }

    /** Every alias the manifest declares, as (variant, level) pairs. */
    private fun entries(): Sequence<Pair<String, Int>> = sequence {
        for (variant in VARIANTS) {
            if (isGlass(variant)) {
                for (level in LEVELS) yield(variant to level)
            } else {
                yield(variant to DEFAULT_LEVEL)
            }
        }
    }

    private fun lastLevel(context: Context): Int =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getInt(PREF_LEVEL, DEFAULT_LEVEL)
            .takeIf { it in LEVELS } ?: DEFAULT_LEVEL

    /** Alias names are `Smoked90`, `Emerald60`, `Classic`, and so on. */
    private fun alias(variant: String, level: Int): String {
        val name = variant.replaceFirstChar { it.uppercase() }
        return if (isGlass(variant)) name + level else name
    }

    /**
     * Alias components are fully qualified against the manifest namespace, so
     * they keep the `com.example.piliplus` prefix even in a debug build whose
     * application id carries the `.debug` suffix. Fall back to the application
     * id in case that ever stops being true.
     */
    private fun component(
        context: Context,
        variant: String,
        level: Int,
    ): ComponentName {
        val simple = "icon." + alias(variant, level)
        val qualified = ComponentName(context.packageName, "$NAMESPACE.$simple")
        return try {
            context.packageManager.getActivityInfo(qualified, 0)
            qualified
        } catch (_: PackageManager.NameNotFoundException) {
            ComponentName(context.packageName, "${context.packageName}.$simple")
        }
    }
}
