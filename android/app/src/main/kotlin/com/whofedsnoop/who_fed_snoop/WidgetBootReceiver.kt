package com.whofedsnoop.who_fed_snoop

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Re-arms local missed-meal cutoff reminders, Home Widget window-cutoff alarms,
 * and widget rendering after reboot, app upgrade, timezone shift, or clock change.
 */
class WidgetBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        if (action != Intent.ACTION_BOOT_COMPLETED &&
            action != Intent.ACTION_MY_PACKAGE_REPLACED &&
            action != Intent.ACTION_TIMEZONE_CHANGED &&
            action != Intent.ACTION_TIME_CHANGED
        ) {
            return
        }

        // Re-arm missed-meal reminders unconditionally (works even without a Home Widget).
        MealReminderScheduler.rescheduleFromPrefs(context)

        if (!WidgetAlarmScheduler.hasActiveWidgets(context)) {
            return
        }
        WhoFedSnoopWidgetProvider.renderAllWidgetsFromPrefs(context)
        WidgetAlarmScheduler.rescheduleFromPrefs(context)
    }
}
