package com.whofedsnoop.who_fed_snoop

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Calendar
import java.util.TimeZone

class MealReminderPlannerTest {

    private val utc: TimeZone = TimeZone.getTimeZone("UTC")

    private fun utcMs(year: Int, month: Int, day: Int, hour: Int, minute: Int = 0): Long {
        return Calendar.getInstance(utc).apply {
            clear()
            timeZone = utc
            set(year, month - 1, day, hour, minute, 0)
            set(Calendar.MILLISECOND, 0)
        }.timeInMillis
    }

    private fun twoWindowReminderSchedule(): MealSchedule = MealSchedule(
        breakfastStartHour = 4,
        dinnerStartHour = 14,
        windows = listOf(
            MealWindowConfig(
                id = "breakfast",
                period = MealPeriod.BREAKFAST,
                label = "Breakfast",
                emoji = "🥣",
                startHour = 4,
                startMinute = 0,
                enabled = true,
                reminderEnabled = true,
                reminderHour = 9,
                reminderMinute = 30
            ),
            MealWindowConfig(
                id = "dinner",
                period = MealPeriod.DINNER,
                label = "Dinner",
                emoji = "🍖",
                startHour = 14,
                startMinute = 0,
                enabled = true,
                reminderEnabled = true,
                reminderHour = 19,
                reminderMinute = 30
            )
        )
    )

    @Test
    fun `deterministic IDs are positive, distinct, and within expected ranges`() {
        val bAlarm = MealReminderPlanner.alarmRequestCode("breakfast")
        val dAlarm = MealReminderPlanner.alarmRequestCode("dinner")
        val bNotif = MealReminderPlanner.notificationId("breakfast")
        val bAction = MealReminderPlanner.actionRequestCode("breakfast")

        assertTrue(bAlarm in 5100..15099)
        assertTrue(dAlarm in 5100..15099)
        assertTrue(bNotif in 6100..16099)
        assertTrue(bAction in 7100..17099)
        assertTrue(bAlarm != dAlarm)
    }

    @Test
    fun `planNextReminders schedules unfed cutoffs today and skips fed windows to tomorrow`() {
        val schedule = twoWindowReminderSchedule()
        val nowMs = utcMs(2026, 12, 13, 8, 0)

        val unfed = MealReminderPlanner.planNextReminders(
            schedule = schedule,
            fedWindowKeys = emptySet(),
            nowEpochMs = nowMs,
            timeZone = utc
        )
        assertEquals(2, unfed.size)
        assertEquals("2026-12-13_breakfast", unfed[0].deterministicId)
        assertEquals(utcMs(2026, 12, 13, 9, 30), unfed[0].triggerEpochMs)
        assertEquals(utcMs(2026, 12, 13, 14, 0), unfed[0].windowEndsAtEpochMs)
        assertEquals("2026-12-13_dinner", unfed[1].deterministicId)
        assertEquals(utcMs(2026, 12, 13, 19, 30), unfed[1].triggerEpochMs)
        assertEquals(utcMs(2026, 12, 14, 4, 0), unfed[1].windowEndsAtEpochMs)

        // When breakfast is already logged today, skip Dec 13 breakfast -> schedule Dec 14 9:30 AM.
        val withBreakfastFed = MealReminderPlanner.planNextReminders(
            schedule = schedule,
            fedWindowKeys = setOf("2026-12-13_breakfast"),
            nowEpochMs = nowMs,
            timeZone = utc
        )
        assertEquals(2, withBreakfastFed.size)
        assertEquals("2026-12-13_dinner", withBreakfastFed[0].deterministicId)
        assertEquals("2026-12-14_breakfast", withBreakfastFed[1].deterministicId)
        assertEquals(utcMs(2026, 12, 14, 9, 30), withBreakfastFed[1].triggerEpochMs)
    }

    @Test
    fun `handles late-night cutoff wrapping past midnight onto next calendar morning`() {
        val schedule = MealSchedule(
            breakfastStartHour = 4,
            dinnerStartHour = 14,
            windows = listOf(
                MealWindowConfig("breakfast", MealPeriod.BREAKFAST, "Breakfast", "🥣", 4, 0, true),
                MealWindowConfig(
                    id = "dinner",
                    period = MealPeriod.DINNER,
                    label = "Dinner",
                    emoji = "🍖",
                    startHour = 14,
                    startMinute = 0,
                    enabled = true,
                    reminderEnabled = true,
                    reminderHour = 0,
                    reminderMinute = 30
                )
            )
        )

        // At 12:15 AM on Dec 14 (pre-morning rollover), active Dinner belongs to Dec 13 and
        // its 12:30 AM reminder triggers at Dec 14 00:30 if Dec 13 Dinner is unfed.
        val planned = MealReminderPlanner.planNextReminders(
            schedule = schedule,
            fedWindowKeys = emptySet(),
            nowEpochMs = utcMs(2026, 12, 14, 0, 15),
            timeZone = utc
        )
        assertEquals(1, planned.size)
        assertEquals("2026-12-13_dinner", planned[0].deterministicId)
        assertEquals(utcMs(2026, 12, 14, 0, 30), planned[0].triggerEpochMs)
        assertEquals(utcMs(2026, 12, 14, 4, 0), planned[0].windowEndsAtEpochMs)
    }

    @Test
    fun `minScheduleAfterMsByWindow prevents same-minute double firing when alarm fires`() {
        val schedule = twoWindowReminderSchedule()
        val fireNowMs = utcMs(2026, 12, 13, 9, 30)
        val guardFloor = fireNowMs + 60_000L

        val planned = MealReminderPlanner.planNextReminders(
            schedule = schedule,
            fedWindowKeys = emptySet(),
            nowEpochMs = fireNowMs,
            timeZone = utc,
            minScheduleAfterMsByWindow = mapOf("breakfast" to guardFloor)
        )

        val breakfast = planned.first { it.windowId == "breakfast" }
        assertEquals("2026-12-14_breakfast", breakfast.deterministicId)
        assertEquals(utcMs(2026, 12, 14, 9, 30), breakfast.triggerEpochMs)
    }

    @Test
    fun `classifyFcmEvent handles meal, meal_undo, extra meals, and foreign households`() {
        assertEquals(
            FcmReminderDecision.MARK_FED,
            MealReminderPlanner.classifyFcmEvent(
                kind = "meal",
                incomingHouseholdId = "household_snoop_01",
                cachedHouseholdId = "household_snoop_01",
                isExtraMeal = "false",
                windowId = "breakfast",
                windowDate = "2026-12-13"
            )
        )
        assertEquals(
            FcmReminderDecision.UNMARK_FED,
            MealReminderPlanner.classifyFcmEvent(
                kind = "meal_undo",
                incomingHouseholdId = "household_snoop_01",
                cachedHouseholdId = "household_snoop_01",
                isExtraMeal = "false",
                windowId = "breakfast",
                windowDate = "2026-12-13"
            )
        )
        assertEquals(
            FcmReminderDecision.IGNORE,
            MealReminderPlanner.classifyFcmEvent(
                kind = "meal",
                incomingHouseholdId = "household_snoop_01",
                cachedHouseholdId = "household_snoop_01",
                isExtraMeal = "true",
                windowId = "breakfast",
                windowDate = "2026-12-13"
            )
        )
        assertEquals(
            FcmReminderDecision.IGNORE,
            MealReminderPlanner.classifyFcmEvent(
                kind = "meal",
                incomingHouseholdId = "other_household",
                cachedHouseholdId = "household_snoop_01",
                isExtraMeal = "false",
                windowId = "breakfast",
                windowDate = "2026-12-13"
            )
        )
        assertEquals(
            FcmReminderDecision.IGNORE,
            MealReminderPlanner.classifyFcmEvent(
                kind = "treat",
                incomingHouseholdId = "household_snoop_01",
                cachedHouseholdId = "household_snoop_01",
                isExtraMeal = null,
                windowId = null,
                windowDate = null
            )
        )
    }

    @Test
    fun `MealSchedule preserves optional reminder fields in sibling reminders map across JSON and Map serialization`() {
        val original = twoWindowReminderSchedule()
        val serializedJson = JSONObject(original.toJsonString())
        val firstWindowObj = serializedJson.getJSONArray("windows").getJSONObject(0)
        assertFalse(firstWindowObj.has("reminderEnabled"))
        assertTrue(serializedJson.has("reminders"))
        assertEquals(9, serializedJson.getJSONObject("reminders").getJSONObject("breakfast").getInt("hour"))

        val parsedFromJson = MealSchedule.fromJsonString(original.toJsonString())
        assertEquals(true, parsedFromJson.allWindows[0].reminderEnabled)
        assertEquals(9, parsedFromJson.allWindows[0].reminderHour)
        assertEquals(30, parsedFromJson.allWindows[0].reminderMinute)

        val mapInput = mapOf(
            "breakfastStartHour" to 4,
            "dinnerStartHour" to 14,
            "windows" to listOf(
                mapOf(
                    "id" to "breakfast",
                    "period" to "breakfast",
                    "label" to "Breakfast",
                    "emoji" to "🥣",
                    "startHour" to 4,
                    "startMinute" to 0,
                    "enabled" to true
                ),
                mapOf(
                    "id" to "dinner",
                    "period" to "dinner",
                    "label" to "Dinner",
                    "emoji" to "🍖",
                    "startHour" to 14,
                    "startMinute" to 0,
                    "enabled" to true
                )
            ),
            "reminders" to mapOf(
                "breakfast" to mapOf(
                    "enabled" to true,
                    "hour" to 9,
                    "minute" to 45
                )
            )
        )
        val parsedFromMap = MealSchedule.fromMap(mapInput)
        assertTrue(parsedFromMap.allWindows[0].hasActiveReminder)
        assertEquals(9 * 60 + 45, parsedFromMap.allWindows[0].reminderMinutesOfDay)
        assertFalse(parsedFromMap.allWindows[1].hasActiveReminder)
        assertNull(parsedFromMap.allWindows[1].reminderHour)

        // Window without reminder keys should omit reminder keys and exclude unset windows from `reminders`
        val reserialized = JSONObject(parsedFromMap.toJsonString())
        assertFalse(reserialized.getJSONArray("windows").getJSONObject(1).has("reminderEnabled"))
        assertFalse(reserialized.getJSONObject("reminders").has("dinner"))
    }

    @Test
    fun `pruneFedWindowKeys retains newest keys up to cap`() {
        val raw = (1..25).map { idx ->
            val day = idx.toString().padStart(2, '0')
            "2026-12-${day}_breakfast"
        }.toSet()
        val pruned = MealReminderPrefsStore.pruneFedWindowKeys(raw, maxEntries = 20)
        assertEquals(20, pruned.size)
        assertTrue(pruned.contains("2026-12-25_breakfast"))
        assertFalse(pruned.contains("2026-12-01_breakfast"))
    }
}
