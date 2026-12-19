import test from "node:test";
import assert from "node:assert/strict";

import {
  buildHouseholdDeepLink,
  buildMealDeletedMessage,
  buildMealLoggedMessage,
  buildTreatMessages,
  collectRecipientDevices,
  findStaleDevices,
  resolveMealLabel,
} from "../lib/payloads.js";

test("resolveMealLabel prefers windowLabel and title-cases fallback mealPeriod", () => {
  assert.equal(
    resolveMealLabel({
      mealPeriod: "lateSnack",
      windowLabel: "Bedtime Biscuit",
      windowDate: "2026-12-12",
      fedByUid: "uid_1",
      fedByName: "Keni",
      fedAt: "2026-12-12T20:00:00Z",
    }),
    "Bedtime Biscuit"
  );

  assert.equal(
    resolveMealLabel({
      mealPeriod: "late_snack",
      windowLabel: null,
      windowDate: "2026-12-12",
      fedByUid: "uid_1",
      fedByName: "Keni",
      fedAt: "2026-12-12T20:00:00Z",
    }),
    "Late Snack"
  );
});

test("collectRecipientDevices excludes actor UID, actor tokens, duplicates, and keeps legacy fallback", () => {
  const recipients = collectRecipientDevices(
    [
      {
        source: "device",
        docId: "dev_keni_phone",
        uid: "uid_keni",
        token: "tok_shared_actor",
        platform: "android",
        treatAlertsEnabled: false,
      },
      {
        source: "device",
        docId: "dev_ashley_pixel",
        uid: "uid_ashley",
        token: "tok_ashley_1",
        platform: "android",
        treatAlertsEnabled: true,
      },
      {
        source: "device",
        docId: "dev_ashley_tablet",
        uid: "uid_ashley",
        token: "tok_ashley_1",
        platform: "android",
        treatAlertsEnabled: false,
      },
      {
        source: "device",
        docId: "dev_ashley_ipad",
        uid: "uid_ashley",
        token: "tok_shared_actor",
        platform: "ios",
        treatAlertsEnabled: true,
      },
    ],
    {
      uid_keni: { name: "Keni", fcmToken: "tok_legacy_keni" },
      uid_ashley: { name: "Ashley", fcmToken: "tok_ashley_legacy" },
    },
    "uid_keni"
  );

  assert.deepEqual(
    recipients.map((r) => r.token),
    ["tok_ashley_1", "tok_ashley_legacy"]
  );
  assert.equal(recipients[0].treatAlertsEnabled, true);
  assert.equal(recipients[1].source, "legacy_member");
  assert.equal(recipients[1].treatAlertsEnabled, false);
});

test("buildMealLoggedMessage emits safe /h/{id} deepLink and matching collapse ID", () => {
  const message = buildMealLoggedMessage({
    householdId: "household_snoop_01",
    feedingId: "2026-12-12_dinner",
    petName: "Snoop",
    feeding: {
      mealPeriod: "dinner",
      windowId: "dinner",
      windowLabel: "Dinner",
      windowDate: "2026-12-12",
      fedByUid: "uid_keni",
      fedByName: "Keni",
      fedAt: "2026-12-12T18:00:00Z",
      isExtraMeal: false,
    },
    tokens: ["tok_ashley"],
  });

  assert.equal(
    message.data?.deepLink,
    buildHouseholdDeepLink("household_snoop_01")
  );
  assert.equal(
    message.data?.deepLink,
    "https://whofedsnoop.com/h/household_snoop_01"
  );
  assert.ok(!message.data?.deepLink?.includes("/tap/"));
  assert.equal(message.data?.widgetSync, "true");
  assert.equal(message.data?.kind, "meal");
  assert.equal(message.android?.priority, "high");
  assert.equal(message.android?.notification?.channelId, "snoop_feedings_high");
  assert.equal(message.android?.notification?.tag, "2026-12-12_dinner");
  assert.equal(message.apns?.headers?.["apns-collapse-id"], "2026-12-12_dinner");
});

test("buildMealDeletedMessage collapses prior feeding notification with Undo banner", () => {
  const regularUndo = buildMealDeletedMessage({
    householdId: "household_snoop_01",
    feedingId: "2026-12-12_breakfast",
    petName: "Snoop",
    feeding: {
      mealPeriod: "breakfast",
      windowId: "breakfast",
      windowLabel: "Breakfast",
      windowDate: "2026-12-12",
      fedByUid: "uid_keni",
      fedByName: "Keni",
      fedAt: "2026-12-12T08:00:00Z",
      isExtraMeal: false,
    },
    tokens: ["tok_ashley"],
  });

  assert.equal(regularUndo.notification?.title, "↩️ Snoop's Breakfast undone");
  assert.equal(
    regularUndo.notification?.body,
    "↩️ Undo: Keni reverted Breakfast — Snoop still needs to eat!"
  );
  assert.equal(regularUndo.data?.kind, "meal_undo");
  assert.equal(regularUndo.data?.widgetSync, "true");
  assert.equal(
    regularUndo.android?.notification?.tag,
    "2026-12-12_breakfast"
  );
  assert.equal(
    regularUndo.apns?.headers?.["apns-collapse-id"],
    "2026-12-12_breakfast"
  );
  assert.equal(
    regularUndo.data?.deepLink,
    "https://whofedsnoop.com/h/household_snoop_01"
  );

  const bonusUndo = buildMealDeletedMessage({
    householdId: "household_snoop_01",
    feedingId: "2026-12-12_dinner_extra_1",
    petName: "Snoop",
    feeding: {
      mealPeriod: "dinner",
      windowId: "dinner",
      windowLabel: "Dinner",
      windowDate: "2026-12-12",
      fedByUid: "uid_keni",
      fedByName: "Keni",
      fedAt: "2026-12-12T18:00:00Z",
      isExtraMeal: true,
    },
    tokens: ["tok_ashley"],
  });

  assert.equal(bonusUndo.notification?.title, "↩️ Bonus scoop undone");
  assert.match(bonusUndo.notification?.body ?? "", /bonus scoop/i);
});

test("buildTreatMessages separates quiet opted-in alerts from silent widget-sync data pushes", () => {
  const result = buildTreatMessages({
    householdId: "household_snoop_01",
    treatId: "treat_1",
    petName: "Snoop",
    treat: {
      preset: "training_bite",
      label: "Training Bite",
      quantity: 3,
      logicalDate: "2026-12-12",
      givenByUid: "uid_keni",
      givenByName: "Keni",
      givenAt: "2026-12-12T15:00:00Z",
    },
    recipients: [
      {
        source: "device",
        docId: "dev_opt_in",
        uid: "uid_ashley",
        token: "tok_opt_in",
        platform: "android",
        treatAlertsEnabled: true,
      },
      {
        source: "device",
        docId: "dev_quiet",
        uid: "uid_ashley",
        token: "tok_quiet",
        platform: "android",
        treatAlertsEnabled: false,
      },
    ],
  });

  assert.equal(result.alertRecipients.length, 1);
  assert.equal(result.silentRecipients.length, 1);
  assert.equal(
    result.alertMessage?.android?.notification?.channelId,
    "snoop_treats_quiet"
  );
  assert.equal(result.alertMessage?.android?.priority, "normal");
  assert.match(
    result.alertMessage?.notification?.body ?? "",
    /3x Training Bite/
  );
  assert.equal(result.silentMessage?.notification, undefined);
  assert.equal(result.silentMessage?.data?.widgetSync, "true");
  assert.equal(
    result.silentMessage?.data?.deepLink,
    "https://whofedsnoop.com/h/household_snoop_01"
  );
});

test("findStaleDevices returns only devices with invalid or unregistered token error codes", () => {
  const sent = [
    {
      source: "device",
      docId: "dev_1",
      uid: "u1",
      token: "t1",
      platform: "android",
      treatAlertsEnabled: false,
    },
    {
      source: "device",
      docId: "dev_2",
      uid: "u2",
      token: "t2",
      platform: "android",
      treatAlertsEnabled: false,
    },
    {
      source: "legacy_member",
      docId: "u3",
      uid: "u3",
      token: "t3",
      platform: "android",
      treatAlertsEnabled: false,
    },
  ];

  const stale = findStaleDevices(sent, [
    { success: true },
    {
      success: false,
      error: { code: "messaging/registration-token-not-registered" },
    },
    { success: false, error: { code: "messaging/internal-error" } },
  ]);

  assert.deepEqual(
    stale.map((d) => d.docId),
    ["dev_2"]
  );
});

test("sitter-logged meal notifies all household members' devices and excludes sitter UID/tokens", () => {
  const recipients = collectRecipientDevices(
    [
      {
        source: "device",
        docId: "dev_keni_phone",
        uid: "uid_keni",
        token: "tok_keni_1",
        platform: "android",
        treatAlertsEnabled: true,
      },
      {
        source: "device",
        docId: "dev_ashley_phone",
        uid: "uid_ashley",
        token: "tok_ashley_1",
        platform: "ios",
        treatAlertsEnabled: false,
      },
      {
        source: "device",
        docId: "dev_sitter_phone",
        uid: "uid_sitter",
        token: "tok_sitter_1",
        platform: "android",
        treatAlertsEnabled: false,
      },
      {
        source: "device",
        docId: "dev_keni_shared_sitter_tok",
        uid: "uid_keni",
        token: "tok_sitter_1",
        platform: "android",
        treatAlertsEnabled: false,
      },
    ],
    {
      uid_keni: { name: "Keni", fcmToken: "tok_keni_legacy" },
      uid_ashley: { name: "Ashley", fcmToken: "tok_ashley_1" },
      uid_sitter: { name: "Sitter Sam", fcmToken: "tok_sitter_legacy" },
    },
    "uid_sitter"
  );

  assert.deepEqual(
    recipients.map((r) => r.token),
    ["tok_keni_1", "tok_ashley_1", "tok_keni_legacy"]
  );
  assert.ok(recipients.every((r) => r.uid !== "uid_sitter"));

  const message = buildMealLoggedMessage({
    householdId: "household_snoop_01",
    feedingId: "2026-12-12_dinner",
    petName: "Snoop",
    feeding: {
      mealPeriod: "dinner",
      windowId: "dinner",
      windowLabel: "Dinner",
      windowDate: "2026-12-12",
      fedByUid: "uid_sitter",
      fedByName: "Sitter Sam",
      fedAt: "2026-12-12T18:00:00Z",
      isExtraMeal: false,
    },
    tokens: recipients.map((r) => r.token),
  });

  assert.deepEqual(message.tokens, [
    "tok_keni_1",
    "tok_ashley_1",
    "tok_keni_legacy",
  ]);
  assert.equal(message.notification?.title, "🐾 Snoop is fed!");
  assert.equal(message.notification?.body, "Sitter Sam fed Snoop Dinner.");
  assert.equal(message.data?.fedByName, "Sitter Sam");
  assert.equal(
    message.data?.deepLink,
    "https://whofedsnoop.com/h/household_snoop_01"
  );
});
