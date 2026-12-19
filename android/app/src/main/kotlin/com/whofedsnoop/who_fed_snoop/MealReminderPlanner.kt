package com.whofedsnoop.who_fed_snoop

import java.util.Calendar
import java.util.TimeZone

enum class FcmReminderDecision {
    MARK_FED,
    UNMARK_FED,
    IGNORE
}

data class PlannedMealReminder(
    val windowId: String,
    val windowDate: String,
    val mealPeriodWireName: String,
    val windowLabel: String,
    val windowEmoji: String,
    val triggerEpochMs: Long,
    val windowEndsAtEpochMs: Long
) {
    val deterministicId: String
        get() = "${windowDate}_$windowId"
}

data class ReminderNotificationCopy(
    val title: String,
    val body: String,
    val actionLabel: String
)

/**
 * Pure Kotlin reminder planner, deterministic ID generator, and FCM event
 * classifier mirroring Dart's `MealReminderPlanner`.
 *
 * Kept free of Android/Firebase SDK dependencies so every boundary condition,
 * midnight rollover, and FCM auto-cancel rule runs in fast JVM unit tests.
 */
object MealReminderPlanner {
    private val DATE_REGEX = Regex("""^(\d{4})-(\d{2})-(\d{2})$""")

    fun alarmRequestCode(windowId: String): Int =
        5100 + ((windowId.hashCode() and 0x7fffffff) % 10000)

    fun notificationId(windowId: String): Int =
        6100 + ((windowId.hashCode() and 0x7fffffff) % 10000)

    fun actionRequestCode(windowId: String): Int =
        7100 + ((windowId.hashCode() and 0x7fffffff) % 10000)

    fun spanMinutesForIndex(enabledSorted: List<MealWindowConfig>, index: Int): Int {
        if (enabledSorted.size <= 1) return 1440
        val current = enabledSorted[index]
        val next = enabledSorted[(index + 1) % enabledSorted.size]
        return (next.startMinutesOfDay - current.startMinutesOfDay + 1440) % 1440
    }

    fun planNextReminders(
        schedule: MealSchedule,
        fedWindowKeys: Set<String>,
        nowEpochMs: Long,
        timeZone: TimeZone = TimeZone.getDefault(),
        minScheduleAfterMsByWindow: Map<String, Long> = emptyMap()
    ): List<PlannedMealReminder> {
        val enabled = schedule.enabledWindows
        val active = ActiveMealWindow.forTime(nowEpochMs, schedule, timeZone)
        val baseCal = parseDateCalendar(active.windowDate, timeZone)
            ?: Calendar.getInstance(timeZone).apply {
                timeInMillis = nowEpochMs
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }

        val occurrences = mutableListOf<PlannedMealReminder>()
        for (i in enabled.indices) {
            val w = enabled[i]
            if (!w.hasActiveReminder) continue

            val remHour = (w.reminderHour ?: continue).coerceIn(0, 23)
            val remMinute = (w.reminderMinute ?: 0).coerceIn(0, 59)
            val remMinutes = remHour * 60 + remMinute
            val spanMinutes = spanMinutesForIndex(enabled, i)
            val wrapsPastMidnight = remMinutes < w.startMinutesOfDay
            val minMs = maxOf(nowEpochMs, minScheduleAfterMsByWindow[w.id] ?: 0L)

            for (dayOffset in 0..2) {
                val logicalCal = (baseCal.clone() as Calendar).apply {
                    add(Calendar.DAY_OF_YEAR, dayOffset)
                }
                val windowDateStr = ActiveMealWindow.formatDate(logicalCal)
                val cutoffCal = if (wrapsPastMidnight) {
                    (logicalCal.clone() as Calendar).apply { add(Calendar.DAY_OF_YEAR, 1) }
                } else {
                    logicalCal
                }
                val triggerEpochMs = (cutoffCal.clone() as Calendar).apply {
                    set(Calendar.HOUR_OF_DAY, remHour)
                    set(Calendar.MINUTE, remMinute)
                    set(Calendar.SECOND, 0)
                    set(Calendar.MILLISECOND, 0)
                }.timeInMillis

                if (triggerEpochMs <= minMs) {
                    continue
                }
                if (fedWindowKeys.contains("${windowDateStr}_${w.id}")) {
                    continue
                }

                val windowStartMs = (logicalCal.clone() as Calendar).apply {
                    set(Calendar.HOUR_OF_DAY, w.startHour)
                    set(Calendar.MINUTE, w.startMinute)
                    set(Calendar.SECOND, 0)
                    set(Calendar.MILLISECOND, 0)
                }.timeInMillis
                val windowEndsAtEpochMs = windowStartMs + spanMinutes * 60_000L

                occurrences.add(
                    PlannedMealReminder(
                        windowId = w.id,
                        windowDate = windowDateStr,
                        mealPeriodWireName = w.period.wireName,
                        windowLabel = w.label,
                        windowEmoji = w.emoji,
                        triggerEpochMs = triggerEpochMs,
                        windowEndsAtEpochMs = windowEndsAtEpochMs
                    )
                )
                break
            }
        }

        occurrences.sortBy { it.triggerEpochMs }
        return occurrences
    }

    fun classifyFcmEvent(
        kind: String?,
        incomingHouseholdId: String?,
        cachedHouseholdId: String,
        isExtraMeal: String?,
        windowId: String?,
        windowDate: String?
    ): FcmReminderDecision {
        if ("true".equals(isExtraMeal?.trim(), ignoreCase = true)) {
            return FcmReminderDecision.IGNORE
        }
        val cleanWindowId = windowId?.trim().orEmpty()
        val cleanWindowDate = windowDate?.trim().orEmpty()
        if (cleanWindowId.isEmpty() || cleanWindowDate.isEmpty()) {
            return FcmReminderDecision.IGNORE
        }
        val incomingId = incomingHouseholdId?.trim().orEmpty()
        if (incomingId.isNotEmpty() && incomingId != cachedHouseholdId) {
            return FcmReminderDecision.IGNORE
        }
        return when (kind?.trim()) {
            "meal" -> FcmReminderDecision.MARK_FED
            "meal_undo" -> FcmReminderDecision.UNMARK_FED
            else -> FcmReminderDecision.IGNORE
        }
    }

    fun buildReminderCopy(
        petName: String,
        windowLabel: String,
        windowEmoji: String
    ): ReminderNotificationCopy {
        val safePetName = petName.trim().ifEmpty { "Snoop" }
        val safeLabel = windowLabel.trim().ifEmpty { "Meal" }
        val safeEmoji = windowEmoji.trim().ifEmpty { "🐾" }
        return ReminderNotificationCopy(
            title = "⏰ Did someone feed $safePetName $safeLabel?",
            body = "$safeLabel hasn't been logged yet — $safePetName is giving dramatic puppy eyes.",
            actionLabel = "$safeEmoji I Fed $safePetName"
        )
    }

    internal fun isWindowActiveAndFedNow(
        window: MealWindowConfig,
        allEnabled: List<MealWindowConfig>,
        fedWindowKeys: Set<String>,
        nowEpochMs: Long,
        timeZone: TimeZone = TimeZone.getDefault()
    ): Boolean {
        val idx = allEnabled.indexOfFirst { it.id == window.id }
        if (idx == -1) return false
        val spanMinutes = spanMinutesForIndex(allEnabled, idx)
        val todayCal = Calendar.getInstance(timeZone).apply {
            timeInMillis = nowEpochMs
            set(Calendar.HOUR_OF_DAY, 0)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        for (dayOffset in 0 downTo -1) {
            val logicalCal = (todayCal.clone() as Calendar).apply {
                add(Calendar.DAY_OF_YEAR, dayOffset)
            }
            val startMs = (logicalCal.clone() as Calendar).apply {
                set(Calendar.HOUR_OF_DAY, window.startHour)
                set(Calendar.MINUTE, window.startMinute)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }.timeInMillis
            val endMs = startMs + spanMinutes * 60_000L
            if (nowEpochMs in startMs until endMs) {
                val windowDate = ActiveMealWindow.formatDate(logicalCal)
                return fedWindowKeys.contains("${windowDate}_${window.id}")
            }
        }
        return false
    }

    internal fun parseDateCalendar(yyyyMmDd: String, timeZone: TimeZone): Calendar? {
        val match = DATE_REGEX.matchEntire(yyyyMmDd.trim()) ?: return null
        val year = match.groupValues[1].toIntOrNull() ?: return null
        val month = match.groupValues[2].toIntOrNull() ?: return null
        val day = match.groupValues[3].toIntOrNull() ?: return null
        if (month !in 1..12 || day !in 1..31) return null
        return Calendar.getInstance(timeZone).apply {
            clear()
            this.timeZone = timeZone
            set(year, month - 1, day, 0, 0, 0)
            set(Calendar.MILLISECOND, 0)
        }
    }
}
