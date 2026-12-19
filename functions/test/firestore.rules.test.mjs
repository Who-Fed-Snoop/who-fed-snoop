import test, { before, after, beforeEach } from "node:test";
import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from "@firebase/rules-unit-testing";
import {
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  setDoc,
  Timestamp,
  updateDoc,
  writeBatch,
} from "firebase/firestore";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const RULES_PATH = path.resolve(__dirname, "../../firestore.rules");

const HOUSEHOLD_ID = "household_snoop_01";
const KENI_UID = "uid_keni";
const ASHLEY_UID = "uid_ashley";
const STRANGER_UID = "uid_stranger";

let testEnv;

function validHouseholdData(members) {
  return {
    joinCode: "SNOOP4",
    petName: "Snoop",
    isPro: false,
    createdAt: Timestamp.fromDate(new Date("2026-12-12T12:00:00Z")),
    schedule: {
      breakfastStartHour: 4,
      dinnerStartHour: 14,
      windows: [
        {
          id: "breakfast",
          period: "breakfast",
          label: "Breakfast",
          emoji: "🥣",
          startHour: 4,
          startMinute: 0,
          enabled: true,
        },
        {
          id: "dinner",
          period: "dinner",
          label: "Dinner",
          emoji: "🍖",
          startHour: 14,
          startMinute: 0,
          enabled: true,
        },
      ],
    },
    members: members || {
      [KENI_UID]: {
        name: "Keni",
        fcmToken: null,
        joinedAt: Timestamp.fromDate(new Date("2026-12-12T12:00:00Z")),
      },
      [ASHLEY_UID]: {
        name: "Ashley",
        fcmToken: null,
        joinedAt: Timestamp.fromDate(new Date("2026-12-12T12:05:00Z")),
      },
    },
    lastFeeding: null,
    dailyTreatLimit: 4,
    todayMeals: {},
    todayTreats: [],
  };
}

function validFeedingData(uid, name, feedingId = "2026-12-12_dinner") {
  return {
    id: feedingId,
    mealPeriod: "dinner",
    windowId: "dinner",
    windowLabel: "Dinner",
    windowEmoji: "🍖",
    windowDate: "2026-12-12",
    fedByUid: uid,
    fedByName: name,
    fedAt: Timestamp.fromDate(new Date("2026-12-12T18:00:00Z")),
    isExtraMeal: false,
  };
}

function validDeviceData(uid, token = "fcm_token_valid_123") {
  return {
    uid,
    token,
    platform: "android",
    treatAlertsEnabled: false,
    updatedAt: Timestamp.fromDate(new Date("2026-12-12T18:00:00Z")),
  };
}

before(async () => {
  testEnv = await initializeTestEnvironment({
    projectId: "demo-who-fed-snoop",
    firestore: {
      rules: fs.readFileSync(RULES_PATH, "utf8"),
    },
  });
});

after(async () => {
  await testEnv?.cleanup();
});

beforeEach(async () => {
  await testEnv.clearFirestore();
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), "households", HOUSEHOLD_ID), validHouseholdData());
  });
});

test("devices subcollection enforces owner-only get/create/update/delete, no list, and schema bounds", async () => {
  const keniDb = testEnv.authenticatedContext(KENI_UID).firestore();
  const ashleyDb = testEnv.authenticatedContext(ASHLEY_UID).firestore();
  const strangerDb = testEnv.authenticatedContext(STRANGER_UID).firestore();

  const keniDevicePath = `households/${HOUSEHOLD_ID}/devices/dev_keni_phone_01`;

  // Member can create own device registration.
  await assertSucceeds(
    setDoc(doc(keniDb, keniDevicePath), validDeviceData(KENI_UID, "tok_keni_1"))
  );

  // Short (<8 char) installation ID is denied on create.
  await assertFails(
    setDoc(
      doc(keniDb, `households/${HOUSEHOLD_ID}/devices/short`),
      validDeviceData(KENI_UID, "tok_keni_1")
    )
  );

  // Invalid platform or spoofing another UID is denied.
  await assertFails(
    setDoc(
      doc(keniDb, `households/${HOUSEHOLD_ID}/devices/dev_spoof_01`),
      { ...validDeviceData(ASHLEY_UID), uid: ASHLEY_UID }
    )
  );
  await assertFails(
    setDoc(
      doc(keniDb, `households/${HOUSEHOLD_ID}/devices/dev_bad_plat_01`),
      { ...validDeviceData(KENI_UID), platform: "windows" }
    )
  );

  // Owner can get & update own doc.
  await assertSucceeds(getDoc(doc(keniDb, keniDevicePath)));
  await assertSucceeds(
    updateDoc(doc(keniDb, keniDevicePath), {
      treatAlertsEnabled: true,
      token: "tok_keni_rotated",
    })
  );

  // Cross-member read/list/update/delete are ALL denied (prevents token scraping).
  await assertFails(getDoc(doc(ashleyDb, keniDevicePath)));
  await assertFails(
    getDocs(collection(ashleyDb, `households/${HOUSEHOLD_ID}/devices`))
  );
  await assertFails(
    updateDoc(doc(ashleyDb, keniDevicePath), { treatAlertsEnabled: false })
  );
  await assertFails(deleteDoc(doc(ashleyDb, keniDevicePath)));

  // Non-member cannot write devices.
  await assertFails(
    setDoc(
      doc(strangerDb, `households/${HOUSEHOLD_ID}/devices/dev_stranger_01`),
      validDeviceData(STRANGER_UID, "tok_stranger")
    )
  );

  // Owner can delete own device doc.
  await assertSucceeds(deleteDoc(doc(keniDb, keniDevicePath)));
});

test("feedings WriteBatch supports atomic offline deterministic creation and rejects duplicate overwrites", async () => {
  const keniDb = testEnv.authenticatedContext(KENI_UID).firestore();
  const ashleyDb = testEnv.authenticatedContext(ASHLEY_UID).firestore();
  const feedingId = "2026-12-12_dinner";

  const keniFeeding = validFeedingData(KENI_UID, "Keni", feedingId);
  const keniBatch = writeBatch(keniDb);
  keniBatch.set(doc(keniDb, `households/${HOUSEHOLD_ID}/feedings/${feedingId}`), keniFeeding);
  keniBatch.update(doc(keniDb, `households/${HOUSEHOLD_ID}`), {
    lastFeeding: keniFeeding,
    [`todayMeals.${feedingId}`]: keniFeeding,
  });
  await assertSucceeds(keniBatch.commit());

  // Duplicate offline batch for the same deterministic window ID fails `allow update: if false`
  // on `feedings/{feedingId}`, rolling back Ashley's batch cleanly.
  const ashleyFeeding = validFeedingData(ASHLEY_UID, "Ashley", feedingId);
  const ashleyDupBatch = writeBatch(ashleyDb);
  ashleyDupBatch.set(
    doc(ashleyDb, `households/${HOUSEHOLD_ID}/feedings/${feedingId}`),
    ashleyFeeding
  );
  ashleyDupBatch.update(doc(ashleyDb, `households/${HOUSEHOLD_ID}`), {
    lastFeeding: ashleyFeeding,
    [`todayMeals.${feedingId}`]: ashleyFeeding,
  });
  await assertFails(ashleyDupBatch.commit());

  // Member can Undo/delete the feeding doc cleanly.
  await assertSucceeds(
    deleteDoc(doc(keniDb, `households/${HOUSEHOLD_ID}/feedings/${feedingId}`))
  );
});

test("household creation blocks isPro escalation, permits join updates, and denies non-member writes", async () => {
  const strangerDb = testEnv.authenticatedContext(STRANGER_UID).firestore();
  const unauthDb = testEnv.unauthenticatedContext().firestore();

  await assertFails(getDoc(doc(unauthDb, `households/${HOUSEHOLD_ID}`)));
  await assertFails(
    setDoc(doc(strangerDb, "households/new_pack_pro"), {
      ...validHouseholdData({
        [STRANGER_UID]: {
          name: "Stranger",
          fcmToken: null,
          joinedAt: Timestamp.fromDate(new Date("2026-12-12T12:00:00Z")),
        },
      }),
      isPro: true,
    })
  );

  await assertSucceeds(
    updateDoc(doc(strangerDb, `households/${HOUSEHOLD_ID}`), {
      [`members.${STRANGER_UID}`]: {
        name: "Sitter Sam",
        fcmToken: null,
        joinedAt: Timestamp.fromDate(new Date("2026-12-12T12:10:00Z")),
      },
    })
  );

  // Arbitrary root paths remain denied.
  await assertFails(getDoc(doc(strangerDb, "admin_secrets/config")));
});

function buildSixWindowSchedule() {
  return {
    breakfastStartHour: 5,
    dinnerStartHour: 17,
    windows: [
      { id: "w1", period: "breakfast", label: "Early Bowl", emoji: "🥣", startHour: 5, startMinute: 0, enabled: true },
      { id: "w2", period: "custom", label: "Mid Morning", emoji: "🐾", startHour: 9, startMinute: 30, enabled: true },
      { id: "w3", period: "lunch", label: "Lunch", emoji: "🍲", startHour: 12, startMinute: 0, enabled: true },
      { id: "w4", period: "custom", label: "Snack", emoji: "🦴", startHour: 15, startMinute: 0, enabled: true },
      { id: "w5", period: "dinner", label: "Dinner", emoji: "🍖", startHour: 17, startMinute: 30, enabled: true },
      { id: "w6", period: "lateSnack", label: "Bedtime", emoji: "🌙", startHour: 21, startMinute: 0, enabled: true },
    ],
  };
}

function validTreatDoc(uid, name, treatId = "treat_1") {
  return {
    id: treatId,
    preset: "training_bite",
    label: "Training Bite",
    emoji: "🦴",
    quantity: 1,
    caloriesPerUnit: 15,
    logicalDate: "2026-12-12",
    givenByUid: uid,
    givenByName: name,
    givenAt: Timestamp.fromDate(new Date("2026-12-12T16:00:00Z")),
  };
}

test("6-window schedule updates, treat logging, and offline batching stay under CEL limits", async () => {
  const keniDb = testEnv.authenticatedContext(KENI_UID).firestore();
  const ashleyDb = testEnv.authenticatedContext(ASHLEY_UID).firestore();

  const sixWindows = buildSixWindowSchedule();
  await assertSucceeds(
    updateDoc(doc(keniDb, `households/${HOUSEHOLD_ID}`), {
      schedule: sixWindows,
    })
  );

  // Invalid 7th window must still be rejected.
  await assertFails(
    updateDoc(doc(keniDb, `households/${HOUSEHOLD_ID}`), {
      schedule: {
        ...sixWindows,
        windows: [
          ...sixWindows.windows,
          { id: "w7", period: "custom", label: "Overflow", emoji: "🐾", startHour: 23, startMinute: 0, enabled: true },
        ],
      },
    })
  );

  // Treat subcollection create + household todayTreats update succeeds; update on existing treat fails.
  const treat = validTreatDoc(KENI_UID, "Keni");
  const treatBatch = writeBatch(keniDb);
  treatBatch.set(doc(keniDb, `households/${HOUSEHOLD_ID}/treats/${treat.id}`), treat);
  treatBatch.update(doc(keniDb, `households/${HOUSEHOLD_ID}`), {
    todayTreats: [treat],
  });
  await assertSucceeds(treatBatch.commit());
  await assertFails(
    updateDoc(doc(keniDb, `households/${HOUSEHOLD_ID}/treats/${treat.id}`), {
      quantity: 2,
    })
  );

  // Offline deterministic feeding WriteBatch on a 6-window household with populated todayTreats succeeds.
  const feedingId = "2026-12-12_w5";
  const feeding = validFeedingData(KENI_UID, "Keni", feedingId);
  const feedBatch = writeBatch(keniDb);
  feedBatch.set(doc(keniDb, `households/${HOUSEHOLD_ID}/feedings/${feedingId}`), feeding);
  feedBatch.update(doc(keniDb, `households/${HOUSEHOLD_ID}`), {
    lastFeeding: feeding,
    [`todayMeals.${feedingId}`]: feeding,
  });
  await assertSucceeds(feedBatch.commit());

  // Duplicate deterministic feeding WriteBatch fails atomically even with 6 windows.
  const dupFeeding = validFeedingData(ASHLEY_UID, "Ashley", feedingId);
  const dupBatch = writeBatch(ashleyDb);
  dupBatch.set(doc(ashleyDb, `households/${HOUSEHOLD_ID}/feedings/${feedingId}`), dupFeeding);
  dupBatch.update(doc(ashleyDb, `households/${HOUSEHOLD_ID}`), {
    lastFeeding: dupFeeding,
    [`todayMeals.${feedingId}`]: dupFeeding,
  });
  await assertFails(dupBatch.commit());
});

test("nfcTags/{tagToken} enforces token format, private other-pack isolation, unclaimed claim flow, and immutable ownership", async () => {
  const keniDb = testEnv.authenticatedContext(KENI_UID).firestore();
  const ashleyDb = testEnv.authenticatedContext(ASHLEY_UID).firestore();
  const strangerDb = testEnv.authenticatedContext(STRANGER_UID).firestore();
  const anonDb = testEnv.unauthenticatedContext().firestore();
  const nowTs = Timestamp.fromDate(new Date("2026-12-12T18:30:00Z"));

  // List queries are strictly blocked to prevent tag enumeration.
  await assertFails(getDocs(collection(keniDb, "nfcTags")));

  // Unauthenticated callers and malformed short tokens (<8 chars) are denied.
  await assertFails(getDoc(doc(anonDb, "nfcTags/SNOOPTAG01")));
  await assertFails(getDoc(doc(keniDb, "nfcTags/SHORT1")));
  await assertFails(
    setDoc(doc(keniDb, "nfcTags/SHORT1"), {
      householdId: HOUSEHOLD_ID,
      claimedByUid: KENI_UID,
      label: "Bad Token",
      createdAt: nowTs,
      claimedAt: nowTs,
    })
  );

  // Reading a non-existent valid token is allowed so a member can inspect/claim blank tags.
  await assertSucceeds(getDoc(doc(keniDb, "nfcTags/SNOOPTAG01")));

  // Spoofed claimedByUid or outsider attempting to claim HOUSEHOLD_ID is denied.
  await assertFails(
    setDoc(doc(keniDb, "nfcTags/SNOOPTAG01"), {
      householdId: HOUSEHOLD_ID,
      claimedByUid: ASHLEY_UID,
      label: "Spoof",
      createdAt: nowTs,
      claimedAt: nowTs,
    })
  );
  await assertFails(
    setDoc(doc(strangerDb, "nfcTags/SNOOPTAG01"), {
      householdId: HOUSEHOLD_ID,
      claimedByUid: STRANGER_UID,
      label: "Rogue",
      createdAt: nowTs,
      claimedAt: nowTs,
    })
  );

  // Household member Keni can register & claim a valid token for HOUSEHOLD_ID.
  await assertSucceeds(
    setDoc(doc(keniDb, "nfcTags/SNOOPTAG01"), {
      householdId: HOUSEHOLD_ID,
      claimedByUid: KENI_UID,
      label: "Kibble Bin",
      createdAt: nowTs,
      claimedAt: nowTs,
    })
  );

  // Partner Ashley can read and update label only; stranger cannot read/update/delete.
  await assertSucceeds(getDoc(doc(ashleyDb, "nfcTags/SNOOPTAG01")));
  await assertFails(getDoc(doc(strangerDb, "nfcTags/SNOOPTAG01")));
  await assertSucceeds(
    updateDoc(doc(ashleyDb, "nfcTags/SNOOPTAG01"), { label: "Pantry Bin" })
  );
  await assertSucceeds(
    updateDoc(doc(ashleyDb, "nfcTags/SNOOPTAG01"), { label: null })
  );

  // Claimed ownership/timestamp fields remain immutable even for members.
  await assertFails(
    updateDoc(doc(ashleyDb, "nfcTags/SNOOPTAG01"), {
      claimedByUid: ASHLEY_UID,
    })
  );
  await assertFails(
    updateDoc(doc(keniDb, "nfcTags/SNOOPTAG01"), {
      householdId: "other_pack",
    })
  );
  await assertFails(
    updateDoc(doc(keniDb, "nfcTags/SNOOPTAG01"), {
      createdAt: Timestamp.fromDate(new Date("2026-12-13T00:00:00Z")),
    })
  );

  // Pre-minted unclaimed tag can be read by authenticated users and claimed once by a pack member.
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), "nfcTags/UNCLAIM001"), {
      householdId: null,
      claimedByUid: null,
      label: null,
      createdAt: nowTs,
      claimedAt: null,
    });
  });

  await assertSucceeds(getDoc(doc(keniDb, "nfcTags/UNCLAIM001")));
  await assertFails(
    updateDoc(doc(strangerDb, "nfcTags/UNCLAIM001"), {
      householdId: HOUSEHOLD_ID,
      claimedByUid: STRANGER_UID,
      claimedAt: Timestamp.fromDate(new Date("2026-12-12T19:00:00Z")),
    })
  );
  await assertSucceeds(
    updateDoc(doc(keniDb, "nfcTags/UNCLAIM001"), {
      householdId: HOUSEHOLD_ID,
      claimedByUid: KENI_UID,
      label: "Garage Bin",
      claimedAt: Timestamp.fromDate(new Date("2026-12-12T19:05:00Z")),
    })
  );
  await assertFails(getDoc(doc(strangerDb, "nfcTags/UNCLAIM001")));

  // Household member can unlink/delete a claimed tag; non-member is denied.
  await assertFails(deleteDoc(doc(strangerDb, "nfcTags/SNOOPTAG01")));
  await assertSucceeds(deleteDoc(doc(keniDb, "nfcTags/SNOOPTAG01")));
});

test("schedule.reminders accepts optional missed-meal reminder entries across 6 windows and rejects invalid bounds or extra keys", async () => {
  const keniDb = testEnv.authenticatedContext(KENI_UID).firestore();
  const baseSchedule = {
    breakfastStartHour: 4,
    dinnerStartHour: 14,
    windows: [
      {
        id: "breakfast",
        period: "breakfast",
        label: "Breakfast",
        emoji: "🥣",
        startHour: 4,
        startMinute: 0,
        enabled: true,
      },
      {
        id: "dinner",
        period: "dinner",
        label: "Dinner",
        emoji: "🍖",
        startHour: 14,
        startMinute: 0,
        enabled: true,
      },
    ],
    reminders: {
      breakfast: { enabled: true, hour: 9, minute: 30 },
    },
  };

  await assertSucceeds(
    updateDoc(doc(keniDb, `households/${HOUSEHOLD_ID}`), { schedule: baseSchedule })
  );

  // All 6 windows populated with all 6 sibling reminder entries simultaneously must stay under CEL limits.
  const sixBase = buildSixWindowSchedule();
  const sixReminders = {};
  sixBase.windows.forEach((w, idx) => {
    sixReminders[w.id] = {
      enabled: true,
      hour: (w.startHour + 1) % 24,
      minute: idx * 5,
    };
  });
  const sixReminderSchedule = {
    ...sixBase,
    reminders: sixReminders,
  };
  await assertSucceeds(
    updateDoc(doc(keniDb, `households/${HOUSEHOLD_ID}`), { schedule: sixReminderSchedule })
  );

  // Unknown key inside schedule.windows remains rejected.
  await assertFails(
    updateDoc(doc(keniDb, `households/${HOUSEHOLD_ID}`), {
      schedule: {
        ...baseSchedule,
        windows: [
          { ...baseSchedule.windows[0], reminderSound: "bark" },
          baseSchedule.windows[1],
        ],
      },
    })
  );

  // Out-of-range hour (24), negative hour, out-of-range minute (60), wrong type, unknown key, and >6 entries must fail.
  for (const invalidEntry of [
    { enabled: true, hour: 24, minute: 0 },
    { enabled: true, hour: -1, minute: 0 },
    { enabled: true, hour: 9, minute: 60 },
    { enabled: "yes", hour: 9, minute: 30 },
    { enabled: true, hour: 9, minute: 30, sound: "bark" },
  ]) {
    await assertFails(
      updateDoc(doc(keniDb, `households/${HOUSEHOLD_ID}`), {
        schedule: {
          ...baseSchedule,
          reminders: {
            breakfast: invalidEntry,
          },
        },
      })
    );
  }

  await assertFails(
    updateDoc(doc(keniDb, `households/${HOUSEHOLD_ID}`), {
      schedule: {
        ...sixReminderSchedule,
        reminders: {
          ...sixReminders,
          w7: { enabled: true, hour: 23, minute: 0 },
        },
      },
    })
  );
});
