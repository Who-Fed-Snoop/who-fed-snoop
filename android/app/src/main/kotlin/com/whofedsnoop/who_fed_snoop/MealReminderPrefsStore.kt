package com.whofedsnoop.who_fed_snoop

import android.content.Context

/**
 * Typed snapshot of local missed-meal reminder scheduling state stored in
 * `who_fed_snoop_reminder_prefs`.
 */
data class MealReminderState(
    val householdId: String = DEFAULT_HOUSEHOLD_ID,
    val petName: String = "Snoop",
    val memberName: String = "Someone",
    val scheduleJson: String = "",
    val fedWindowKeys: Set<String> = emptySet(),
    val scheduledWindowIds: Set<String> = emptySet(),
    val remindersEnabledOnDevice: Boolean = true,
    val useEmulator: Boolean = false
) {
    companion object {
        const val DEFAULT_HOUSEHOLD_ID = "household_snoop_01"
    }
}

/**
 * Single source of truth for reading and writing local missed-meal reminder
 * preferences across [MainActivity], [MealReminderScheduler],
 * [MealReminderAlarmReceiver], and [MealReminderActionReceiver].
 */
object MealReminderPrefsStore {
    const val PREFS_NAME = "who_fed_snoop_reminder_prefs"

    const val KEY_HOUSEHOLD_ID = "householdId"
    const val KEY_PET_NAME = "petName"
    const val KEY_MEMBER_NAME = "memberName"
    const val KEY_SCHEDULE_JSON = "scheduleJson"
    const val KEY_FED_WINDOW_KEYS = "fedWindowKeys"
    const val KEY_SCHEDULED_WINDOW_IDS = "scheduledWindowIds"
    const val KEY_REMINDERS_ENABLED = "remindersEnabledOnDevice"
    const val KEY_USE_EMULATOR = "useEmulator"

    private const val MAX_FED_KEYS = 20

    fun read(context: Context): MealReminderState {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val householdId = (prefs.getString(KEY_HOUSEHOLD_ID, MealReminderState.DEFAULT_HOUSEHOLD_ID)
            ?: MealReminderState.DEFAULT_HOUSEHOLD_ID).trim()
            .ifEmpty { MealReminderState.DEFAULT_HOUSEHOLD_ID }
        val petName = (prefs.getString(KEY_PET_NAME, "Snoop") ?: "Snoop")
            .trim()
            .ifEmpty { "Snoop" }
        val memberName = (prefs.getString(KEY_MEMBER_NAME, "Someone") ?: "Someone")
            .trim()
            .ifEmpty { "Someone" }
        val scheduleJson = prefs.getString(KEY_SCHEDULE_JSON, "") ?: ""
        val fedKeys = prefs.getStringSet(KEY_FED_WINDOW_KEYS, emptySet()).orEmpty().toSet()
        val scheduledIds = prefs.getStringSet(KEY_SCHEDULED_WINDOW_IDS, emptySet()).orEmpty().toSet()

        return MealReminderState(
            householdId = householdId,
            petName = petName,
            memberName = memberName,
            scheduleJson = scheduleJson,
            fedWindowKeys = fedKeys,
            scheduledWindowIds = scheduledIds,
            remindersEnabledOnDevice = prefs.getBoolean(KEY_REMINDERS_ENABLED, true),
            useEmulator = prefs.getBoolean(KEY_USE_EMULATOR, false)
        )
    }

    fun write(context: Context, state: MealReminderState) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit()
            .putString(
                KEY_HOUSEHOLD_ID,
                state.householdId.trim().ifEmpty { MealReminderState.DEFAULT_HOUSEHOLD_ID }
            )
            .putString(KEY_PET_NAME, state.petName.trim().ifEmpty { "Snoop" })
            .putString(KEY_MEMBER_NAME, state.memberName.trim().ifEmpty { "Someone" })
            .putString(KEY_SCHEDULE_JSON, state.scheduleJson)
            .putStringSet(KEY_FED_WINDOW_KEYS, pruneFedWindowKeys(state.fedWindowKeys))
            .putStringSet(KEY_SCHEDULED_WINDOW_IDS, state.scheduledWindowIds.toSet())
            .putBoolean(KEY_REMINDERS_ENABLED, state.remindersEnabledOnDevice)
            .putBoolean(KEY_USE_EMULATOR, state.useEmulator)
            .apply()
    }

    /**
     * Retains at most [maxEntries] non-empty `YYYY-MM-DD_windowId` keys sorted
     * descending so chronological entries never exceed compact prefs storage.
     */
    fun pruneFedWindowKeys(keys: Set<String>, maxEntries: Int = MAX_FED_KEYS): Set<String> {
        return keys.asSequence()
            .map { it.trim() }
            .filter { it.isNotEmpty() }
            .distinct()
            .sortedDescending()
            .take(maxEntries)
            .toSet()
    }
}
