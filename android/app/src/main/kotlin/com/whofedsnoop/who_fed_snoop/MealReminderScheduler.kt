package com.whofedsnoop.who_fed_snoop

import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent

/**
 * Coordinates local Android `AlarmManager` cutoffs, active reminder notification
 * dismissal, and zero-read background FCM auto-cancellation / Undo re-arming.
 */
object MealReminderScheduler {
    const val ACTION_FIRE_MEAL_REMINDER =
        "com.whofedsnoop.who_fed_snoop.ACTION_FIRE_MEAL_REMINDER"

    const val EXTRA_HOUSEHOLD_ID = "householdId"
    const val EXTRA_WINDOW_ID = "windowId"
    const val EXTRA_WINDOW_DATE = "windowDate"
    const val EXTRA_MEAL_PERIOD = "mealPeriod"
    const val EXTRA_WINDOW_LABEL = "windowLabel"
    const val EXTRA_WINDOW_EMOJI = "windowEmoji"
    const val EXTRA_TRIGGER_EPOCH_MS = "triggerEpochMs"
    const val EXTRA_WINDOW_ENDS_AT_EPOCH_MS = "windowEndsAtEpochMs"

    fun syncFromFlutter(context: Context, incomingState: MealReminderState) {
        val appContext = context.applicationContext
        val previous = MealReminderPrefsStore.read(appContext)
        val merged = incomingState.copy(
            fedWindowKeys = MealReminderPrefsStore.pruneFedWindowKeys(incomingState.fedWindowKeys),
            scheduledWindowIds = previous.scheduledWindowIds
        )
        syncAndSchedule(
            context = appContext,
            state = merged,
            previousScheduledIds = previous.scheduledWindowIds
        )
    }

    fun rescheduleFromPrefs(
        context: Context,
        minScheduleAfterMsByWindow: Map<String, Long> = emptyMap()
    ) {
        val appContext = context.applicationContext
        val state = MealReminderPrefsStore.read(appContext)
        if (state.scheduleJson.isBlank()) {
            cancelAllAlarmsAndNotifications(appContext, state)
            MealReminderPrefsStore.write(appContext, state.copy(scheduledWindowIds = emptySet()))
            return
        }
        syncAndSchedule(
            context = appContext,
            state = state,
            previousScheduledIds = state.scheduledWindowIds,
            minScheduleAfterMsByWindow = minScheduleAfterMsByWindow
        )
    }

    /**
     * Zero-Firestore-read handler invoked by [FcmWidgetSyncReceiver] on partner
     * `meal` or 10s `meal_undo` pushes:
     * - `meal`: marks window fed locally, dismisses any active reminder banner,
     *   and pushes the alarm to tomorrow's occurrence.
     * - `meal_undo`: clears today's fed mark and re-arms today's cutoff alarm
     *   if the cutoff hasn't passed yet.
     */
    fun handleFcmMealEvent(
        context: Context,
        kind: String?,
        incomingHouseholdId: String?,
        windowId: String?,
        windowDate: String?,
        isExtraMeal: String?
    ) {
        val appContext = context.applicationContext
        val state = MealReminderPrefsStore.read(appContext)
        val decision = MealReminderPlanner.classifyFcmEvent(
            kind = kind,
            incomingHouseholdId = incomingHouseholdId,
            cachedHouseholdId = state.householdId,
            isExtraMeal = isExtraMeal,
            windowId = windowId,
            windowDate = windowDate
        )
        if (decision == FcmReminderDecision.IGNORE) {
            return
        }

        val cleanWindowId = windowId!!.trim()
        val cleanWindowDate = windowDate!!.trim()
        val key = "${cleanWindowDate}_$cleanWindowId"

        when (decision) {
            FcmReminderDecision.MARK_FED -> {
                val updatedKeys = MealReminderPrefsStore.pruneFedWindowKeys(
                    state.fedWindowKeys + key
                )
                cancelWindowNotification(appContext, cleanWindowId)
                syncAndSchedule(
                    context = appContext,
                    state = state.copy(fedWindowKeys = updatedKeys),
                    previousScheduledIds = state.scheduledWindowIds
                )
            }
            FcmReminderDecision.UNMARK_FED -> {
                val updatedKeys = state.fedWindowKeys - key
                syncAndSchedule(
                    context = appContext,
                    state = state.copy(fedWindowKeys = updatedKeys),
                    previousScheduledIds = state.scheduledWindowIds
                )
            }
            FcmReminderDecision.IGNORE -> Unit
        }
    }

    /**
     * Keeps reminder alarms aligned whenever [WidgetFirestoreSync] fetches fresh
     * household data in the background while the Flutter UI is closed.
     */
    fun syncFromHouseholdData(
        context: Context,
        householdId: String,
        petName: String,
        scheduleJson: String,
        fedWindowKeys: Set<String>
    ) {
        val appContext = context.applicationContext
        val existing = MealReminderPrefsStore.read(appContext)
        if (existing.householdId != householdId) {
            return
        }
        val updated = existing.copy(
            petName = petName.trim().ifEmpty { existing.petName },
            scheduleJson = scheduleJson,
            fedWindowKeys = MealReminderPrefsStore.pruneFedWindowKeys(fedWindowKeys)
        )
        syncAndSchedule(
            context = appContext,
            state = updated,
            previousScheduledIds = existing.scheduledWindowIds
        )
    }

    fun markWindowFedLocally(
        context: Context,
        deterministicId: String,
        windowId: String
    ) {
        val appContext = context.applicationContext
        val state = MealReminderPrefsStore.read(appContext)
        val updatedKeys = MealReminderPrefsStore.pruneFedWindowKeys(
            state.fedWindowKeys + deterministicId
        )
        cancelWindowNotification(appContext, windowId)
        syncAndSchedule(
            context = appContext,
            state = state.copy(fedWindowKeys = updatedKeys),
            previousScheduledIds = state.scheduledWindowIds
        )
    }

    private fun syncAndSchedule(
        context: Context,
        state: MealReminderState,
        previousScheduledIds: Set<String>,
        minScheduleAfterMsByWindow: Map<String, Long> = emptyMap()
    ) {
        val schedule = MealSchedule.fromJsonString(state.scheduleJson)
        val enabled = schedule.enabledWindows
        val nowMs = System.currentTimeMillis()
        val allKnownIds = (previousScheduledIds + schedule.allWindows.map { it.id }).toSet()

        if (!state.remindersEnabledOnDevice) {
            for (wid in allKnownIds) {
                cancelWindowAlarm(context, wid)
                cancelWindowNotification(context, wid)
            }
            MealReminderPrefsStore.write(context, state.copy(scheduledWindowIds = emptySet()))
            return
        }

        for (wid in allKnownIds) {
            val matching = enabled.firstOrNull { it.id == wid }
            if (matching == null || !matching.hasActiveReminder) {
                cancelWindowAlarm(context, wid)
                cancelWindowNotification(context, wid)
            } else if (MealReminderPlanner.isWindowActiveAndFedNow(
                    window = matching,
                    allEnabled = enabled,
                    fedWindowKeys = state.fedWindowKeys,
                    nowEpochMs = nowMs
                )
            ) {
                cancelWindowNotification(context, wid)
            }
        }

        val planned = MealReminderPlanner.planNextReminders(
            schedule = schedule,
            fedWindowKeys = state.fedWindowKeys,
            nowEpochMs = nowMs,
            minScheduleAfterMsByWindow = minScheduleAfterMsByWindow
        )
        val nextIds = planned.map { it.windowId }.toSet()

        for (staleId in previousScheduledIds) {
            if (!nextIds.contains(staleId)) {
                cancelWindowAlarm(context, staleId)
            }
        }

        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
        if (alarmManager != null) {
            for (occurrence in planned) {
                val pi = buildAlarmPendingIntent(context, occurrence, state.householdId) ?: continue
                alarmManager.setAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP,
                    occurrence.triggerEpochMs,
                    pi
                )
            }
        }

        MealReminderPrefsStore.write(context, state.copy(scheduledWindowIds = nextIds))
    }

    private fun cancelAllAlarmsAndNotifications(context: Context, state: MealReminderState) {
        for (wid in state.scheduledWindowIds) {
            cancelWindowAlarm(context, wid)
            cancelWindowNotification(context, wid)
        }
    }

    fun cancelWindowAlarm(context: Context, windowId: String) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val existing = PendingIntent.getBroadcast(
            context,
            MealReminderPlanner.alarmRequestCode(windowId),
            Intent(context, MealReminderAlarmReceiver::class.java).apply {
                action = ACTION_FIRE_MEAL_REMINDER
            },
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
        ) ?: return
        alarmManager.cancel(existing)
        existing.cancel()
    }

    fun cancelWindowNotification(context: Context, windowId: String) {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        manager.cancel(MealReminderPlanner.notificationId(windowId))
    }

    private fun buildAlarmPendingIntent(
        context: Context,
        occurrence: PlannedMealReminder,
        householdId: String
    ): PendingIntent? {
        val intent = Intent(context, MealReminderAlarmReceiver::class.java).apply {
            action = ACTION_FIRE_MEAL_REMINDER
            putExtra(EXTRA_HOUSEHOLD_ID, householdId)
            putExtra(EXTRA_WINDOW_ID, occurrence.windowId)
            putExtra(EXTRA_WINDOW_DATE, occurrence.windowDate)
            putExtra(EXTRA_MEAL_PERIOD, occurrence.mealPeriodWireName)
            putExtra(EXTRA_WINDOW_LABEL, occurrence.windowLabel)
            putExtra(EXTRA_WINDOW_EMOJI, occurrence.windowEmoji)
            putExtra(EXTRA_TRIGGER_EPOCH_MS, occurrence.triggerEpochMs)
            putExtra(EXTRA_WINDOW_ENDS_AT_EPOCH_MS, occurrence.windowEndsAtEpochMs)
        }
        return PendingIntent.getBroadcast(
            context,
            MealReminderPlanner.alarmRequestCode(occurrence.windowId),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }
}
