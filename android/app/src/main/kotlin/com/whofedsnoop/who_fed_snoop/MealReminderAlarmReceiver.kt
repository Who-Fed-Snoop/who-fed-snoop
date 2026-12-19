package com.whofedsnoop.who_fed_snoop

import android.Manifest
import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build

/**
 * Receives local `AlarmManager` missed-meal cutoff broadcasts, verifies with
 * zero Firestore reads that the meal is still unfed and enabled, displays a
 * lock-screen reminder with `[I Fed {petName}]`, and re-arms tomorrow's cutoff.
 */
class MealReminderAlarmReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != MealReminderScheduler.ACTION_FIRE_MEAL_REMINDER) {
            return
        }

        val appContext = context.applicationContext
        val windowId = intent.getStringExtra(MealReminderScheduler.EXTRA_WINDOW_ID)?.trim().orEmpty()
        val windowDate =
            intent.getStringExtra(MealReminderScheduler.EXTRA_WINDOW_DATE)?.trim().orEmpty()
        if (windowId.isEmpty() || windowDate.isEmpty()) {
            return
        }

        val incomingHouseholdId =
            intent.getStringExtra(MealReminderScheduler.EXTRA_HOUSEHOLD_ID)?.trim().orEmpty()
        val periodWireName =
            intent.getStringExtra(MealReminderScheduler.EXTRA_MEAL_PERIOD)?.trim().orEmpty()
        val windowLabel =
            intent.getStringExtra(MealReminderScheduler.EXTRA_WINDOW_LABEL)?.trim().orEmpty()
                .ifEmpty { "Meal" }
        val windowEmoji =
            intent.getStringExtra(MealReminderScheduler.EXTRA_WINDOW_EMOJI)?.trim().orEmpty()
                .ifEmpty { "🐾" }
        val triggerEpochMs = intent.getLongExtra(MealReminderScheduler.EXTRA_TRIGGER_EPOCH_MS, 0L)
        val windowEndsAtEpochMs =
            intent.getLongExtra(MealReminderScheduler.EXTRA_WINDOW_ENDS_AT_EPOCH_MS, 0L)

        val nowMs = System.currentTimeMillis()
        val guardFloor = maxOf(nowMs, if (triggerEpochMs > 0L) triggerEpochMs + 60_000L else nowMs)
        MealReminderScheduler.rescheduleFromPrefs(
            appContext,
            minScheduleAfterMsByWindow = mapOf(windowId to guardFloor)
        )

        val state = MealReminderPrefsStore.read(appContext)
        if (!state.remindersEnabledOnDevice) {
            return
        }
        if (incomingHouseholdId.isNotEmpty() && incomingHouseholdId != state.householdId) {
            return
        }

        val deterministicId = "${windowDate}_$windowId"
        if (state.fedWindowKeys.contains(deterministicId)) {
            return
        }

        val schedule = MealSchedule.fromJsonString(state.scheduleJson)
        val matchingWindow = schedule.enabledWindows.firstOrNull { it.id == windowId }
        if (matchingWindow == null || !matchingWindow.hasActiveReminder) {
            return
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            appContext.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return
        }

        NotificationChannelHelper.ensureChannels(appContext)
        val manager = appContext.getSystemService(NotificationManager::class.java) ?: return

        val copy = MealReminderPlanner.buildReminderCopy(
            petName = state.petName,
            windowLabel = matchingWindow.label.ifEmpty { windowLabel },
            windowEmoji = matchingWindow.emoji.ifEmpty { windowEmoji }
        )

        val contentIntent = Intent(appContext, MainActivity::class.java).apply {
            action = Intent.ACTION_VIEW
            data = Uri.parse("https://whofedsnoop.com/h/${state.householdId}")
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val contentPendingIntent = PendingIntent.getActivity(
            appContext,
            MealReminderPlanner.notificationId(windowId),
            contentIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val quickFeedIntent = Intent(appContext, MealReminderActionReceiver::class.java).apply {
            action = MealReminderActionReceiver.ACTION_QUICK_FEED_FROM_REMINDER
            putExtra(MealReminderScheduler.EXTRA_HOUSEHOLD_ID, state.householdId)
            putExtra(MealReminderScheduler.EXTRA_WINDOW_ID, windowId)
            putExtra(MealReminderScheduler.EXTRA_WINDOW_DATE, windowDate)
            putExtra(
                MealReminderScheduler.EXTRA_MEAL_PERIOD,
                periodWireName.ifEmpty { matchingWindow.period.wireName }
            )
            putExtra(MealReminderScheduler.EXTRA_WINDOW_LABEL, matchingWindow.label)
            putExtra(MealReminderScheduler.EXTRA_WINDOW_EMOJI, matchingWindow.emoji)
        }
        val quickFeedPendingIntent = PendingIntent.getBroadcast(
            appContext,
            MealReminderPlanner.actionRequestCode(windowId),
            quickFeedIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(appContext, NotificationChannelHelper.CHANNEL_MEAL_REMINDERS)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(appContext)
        }

        builder
            .setSmallIcon(R.drawable.ic_stat_snoop)
            .setContentTitle(copy.title)
            .setContentText(copy.body)
            .setStyle(Notification.BigTextStyle().bigText(copy.body))
            .setContentIntent(contentPendingIntent)
            .setAutoCancel(true)
            .setCategory(Notification.CATEGORY_REMINDER)
            .setVisibility(Notification.VISIBILITY_PUBLIC)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val icon = Icon.createWithResource(appContext, R.drawable.ic_stat_snoop)
            builder.addAction(
                Notification.Action.Builder(icon, copy.actionLabel, quickFeedPendingIntent).build()
            )
        } else {
            @Suppress("DEPRECATION")
            builder.addAction(R.drawable.ic_stat_snoop, copy.actionLabel, quickFeedPendingIntent)
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            windowEndsAtEpochMs > nowMs + 60_000L
        ) {
            builder.setTimeoutAfter(windowEndsAtEpochMs - nowMs)
        }

        manager.notify(MealReminderPlanner.notificationId(windowId), builder.build())
    }
}
