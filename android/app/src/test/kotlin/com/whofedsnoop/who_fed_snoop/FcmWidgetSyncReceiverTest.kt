package com.whofedsnoop.who_fed_snoop

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class FcmWidgetSyncReceiverTest {

    @Test
    fun `triggers sync when widgetSync is true, household matches, and widgets active`() {
        assertTrue(
            FcmWidgetSyncReceiver.shouldTriggerWidgetSync(
                widgetSyncFlag = "true",
                incomingHouseholdId = "household_snoop_01",
                cachedHouseholdId = "household_snoop_01",
                activeWidgetCount = 1
            )
        )
    }

    @Test
    fun `triggers sync when householdId extra is omitted but widgetSync is true`() {
        assertTrue(
            FcmWidgetSyncReceiver.shouldTriggerWidgetSync(
                widgetSyncFlag = "TRUE",
                incomingHouseholdId = null,
                cachedHouseholdId = "household_snoop_01",
                activeWidgetCount = 2
            )
        )
    }

    @Test
    fun `skips sync when no home widgets are pinned`() {
        assertFalse(
            FcmWidgetSyncReceiver.shouldTriggerWidgetSync(
                widgetSyncFlag = "true",
                incomingHouseholdId = "household_snoop_01",
                cachedHouseholdId = "household_snoop_01",
                activeWidgetCount = 0
            )
        )
    }

    @Test
    fun `skips sync when widgetSync flag is missing or false`() {
        assertFalse(
            FcmWidgetSyncReceiver.shouldTriggerWidgetSync(
                widgetSyncFlag = null,
                incomingHouseholdId = "household_snoop_01",
                cachedHouseholdId = "household_snoop_01",
                activeWidgetCount = 1
            )
        )
        assertFalse(
            FcmWidgetSyncReceiver.shouldTriggerWidgetSync(
                widgetSyncFlag = "false",
                incomingHouseholdId = "household_snoop_01",
                cachedHouseholdId = "household_snoop_01",
                activeWidgetCount = 1
            )
        )
    }

    @Test
    fun `skips sync when incoming householdId belongs to another pack`() {
        assertFalse(
            FcmWidgetSyncReceiver.shouldTriggerWidgetSync(
                widgetSyncFlag = "true",
                incomingHouseholdId = "household_other_99",
                cachedHouseholdId = "household_snoop_01",
                activeWidgetCount = 1
            )
        )
    }
}
