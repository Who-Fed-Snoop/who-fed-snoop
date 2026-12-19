package com.whofedsnoop.who_fed_snoop

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.os.Build

/**
 * Ensures the app's Android notification channels exist idempotently on API 26+:
 * - [CHANNEL_FEEDINGS_HIGH]: Instant partner meal & 10s Undo alerts (high importance).
 * - [CHANNEL_TREATS_QUIET]: Optional calm treat updates & quick-feed confirmations (low importance).
 * - [CHANNEL_MEAL_REMINDERS]: Local cutoff reminders with lock-screen quick feed (high importance).
 */
object NotificationChannelHelper {
    const val CHANNEL_FEEDINGS_HIGH = "snoop_feedings_high"
    const val CHANNEL_TREATS_QUIET = "snoop_treats_quiet"
    const val CHANNEL_MEAL_REMINDERS = "snoop_meal_reminders"

    fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return
        }
        val manager = context.getSystemService(NotificationManager::class.java) ?: return

        val feedingChannel = NotificationChannel(
            CHANNEL_FEEDINGS_HIGH,
            "Partner Meal Alerts",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "Instant alerts when your partner feeds Snoop or taps 10s Undo."
        }

        val treatChannel = NotificationChannel(
            CHANNEL_TREATS_QUIET,
            "Treat Jar & Quiet Updates",
            NotificationManager.IMPORTANCE_LOW
        ).apply {
            description = "Calm updates for treats and lock-screen quick-feed confirmations."
        }

        val reminderChannel = NotificationChannel(
            CHANNEL_MEAL_REMINDERS,
            "Missed-Meal Reminders",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "Local cutoff alerts if a meal hasn't been logged yet, with 1-tap quick feed."
        }

        manager.createNotificationChannels(
            listOf(feedingChannel, treatChannel, reminderChannel)
        )
    }
}
