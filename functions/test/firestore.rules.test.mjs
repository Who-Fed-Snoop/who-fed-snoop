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
  deleteField,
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
const JOIN_CODE = "SNOOP4";
const KENI_UID = "uid_keni";
const ASHLEY_UID = "uid_ashley";
const SITTER_UID = "uid_sitter";
const STRANGER_UID = "uid_stranger";
const SITTER_TOKEN = "SitterPass_Token_01";
const ALT_SITTER_TOKEN = "SitterPass_Token_02";
const TAG_TOKEN = "SNOOPTAG01";

const CREATED_TS = Timestamp.fromDate(new Date("2026-12-12T12:00:00Z"));
const FUTURE_TS = Timestamp.fromDate(new Date("2030-01-01T00:00:00Z"));
const PAST_TS = Timestamp.fromDate(new Date("2020-01-01T00:00:00Z"));

let testEnv;

function tsMinutesAgo(minutes) {
  return Timestamp.fromDate(new Date(Date.now() - minutes * 60 * 1000));
}

function memberEntry(name, extra = {}) {
  return { name, fcmToken: null, joinedAt: CREATED_TS, ...extra };
}

function validSchedule() {
  return {
    breakfastStartHour: 4,
    dinnerStartHour: 14,
    windows: [
      { id: "breakfast", period: "breakfast", label: "Breakfast", emoji: "🥣", startHour: 4, startMinute: 0, enabled: true },
      { id: "dinner", period: "dinner", label: "Dinner", emoji: "🍖", startHour: 14, startMinute: 0, enabled: true },
    ],
  };
}

function validHouseholdData(overrides = {}) {
  return {
    joinCode: JOIN_CODE,
    petName: "Snoop",
    isPro: false,
    createdAt: CREATED_TS,
    schedule: validSchedule(),
    members: {
      [KENI_UID]: memberEntry("Keni"),
      [ASHLEY_UID]: memberEntry("Ashley"),
    },
    lastFeeding: null,
    dailyTreatLimit: 4,
    todayMeals: {},
    todayTreats: [],
    ...overrides,
  };
}

function activeSitterPass(token = SITTER_TOKEN, expiresAt = FUTURE_TS, createdByUid = KENI_UID) {
  return { token, createdAt: CREATED_TS, createdByUid, expiresAt };
}

function sitterEntry(name = "Sitter Sam", token = SITTER_TOKEN) {
  return { name, token, joinedAt: tsMinutesAgo(1) };
}

function validFeedingData(uid, name, feedingId = "2026-12-12_dinner", fedAt = CREATED_TS) {
  return {
    id: feedingId,
    mealPeriod: "dinner",
    windowId: "dinner",
    windowLabel: "Dinner",
    windowEmoji: "🍖",
    windowDate: "2026-12-12",
    fedByUid: uid,
    fedByName: name,
    fedAt,
    isExtraMeal: false,
  };
}

function validTreatDoc(uid, name, treatId = "treat_1", givenAt = CREATED_TS) {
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
    givenAt,
  };
}

function validDeviceData(uid, token = "fcm_token_valid_123") {
  return {
    uid,
    token,
    platform: "android",
    treatAlertsEnabled: false,
    updatedAt: CREATED_TS,
  };
}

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

async function seedHousehold(data = validHouseholdData(), id = HOUSEHOLD_ID) {
  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), "households", id), data);
  });
}

async function assertCleanFails(promise) {
  const err = await assertFails(promise);
  assert.doesNotMatch(
    String(err?.message ?? err),
    /maximum of 1000 expressions|Function .* not found|Unknown function/i
  );
  return err;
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
  await seedHousehold();
});

// -----------------------------------------------------------------------------
// Existing Sprint 1-3 regressions (tightened for Phase 0 joinCode/read lockdown)
// -----------------------------------------------------------------------------

test("devices subcollection enforces owner-only get/create/update/delete, no list, and schema bounds", async () => {
  const keniDb = testEnv.authenticatedContext(KENI_UID).firestore();
  const ashleyDb = testEnv.authenticatedContext(ASHLEY_UID).firestore();
  const strangerDb = testEnv.authenticatedContext(STRANGER_UID).firestore();
  const keniDevicePath = `households/${HOUSEHOLD_ID}/devices/dev_keni_phone_01`;

  await assertSucceeds(setDoc(doc(keniDb, keniDevicePath), validDeviceData(KENI_UID, "tok_keni_1")));
  await assertCleanFails(setDoc(doc(keniDb, `households/${HOUSEHOLD_ID}/devices/short`), validDeviceData(KENI_UID, "tok_keni_1")));
  await assertCleanFails(setDoc(doc(keniDb, `households/${HOUSEHOLD_ID}/devices/dev_spoof_01`), validDeviceData(ASHLEY_UID)));
  await assertCleanFails(setDoc(doc(keniDb, `households/${HOUSEHOLD_ID}/devices/dev_bad_plat_01`), { ...validDeviceData(KENI_UID), platform: "windows" }));

  await assertSucceeds(getDoc(doc(keniDb, keniDevicePath)));
  await assertSucceeds(updateDoc(doc(keniDb, keniDevicePath), { treatAlertsEnabled: true, token: "tok_keni_rotated" }));

  await assertCleanFails(getDoc(doc(ashleyDb, keniDevicePath)));
  await assertCleanFails(getDocs(collection(ashleyDb, `households/${HOUSEHOLD_ID}/devices`)));
  await assertCleanFails(updateDoc(doc(ashleyDb, keniDevicePath), { treatAlertsEnabled: false }));
  await assertCleanFails(deleteDoc(doc(ashleyDb, keniDevicePath)));
  await assertCleanFails(setDoc(doc(strangerDb, `households/${HOUSEHOLD_ID}/devices/dev_stranger_01`), validDeviceData(STRANGER_UID, "tok_stranger")));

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

  const ashleyFeeding = validFeedingData(ASHLEY_UID, "Ashley", feedingId);
  const ashleyDupBatch = writeBatch(ashleyDb);
  ashleyDupBatch.set(doc(ashleyDb, `households/${HOUSEHOLD_ID}/feedings/${feedingId}`), ashleyFeeding);
  ashleyDupBatch.update(doc(ashleyDb, `households/${HOUSEHOLD_ID}`), {
    lastFeeding: ashleyFeeding,
    [`todayMeals.${feedingId}`]: ashleyFeeding,
  });
  await assertCleanFails(ashleyDupBatch.commit());

  await assertSucceeds(deleteDoc(doc(keniDb, `households/${HOUSEHOLD_ID}/feedings/${feedingId}`)));
});

test("household creation blocks isPro escalation, validates joinCode regex, and denies pre-seeded sitters", async () => {
  const strangerDb = testEnv.authenticatedContext(STRANGER_UID).firestore();
  const baseNewPack = validHouseholdData({ members: { [STRANGER_UID]: memberEntry("Stranger") } });

  await assertCleanFails(setDoc(doc(strangerDb, "households/new_pack_pro"), { ...baseNewPack, isPro: true }));
  await assertCleanFails(setDoc(doc(strangerDb, "households/new_pack_lower"), { ...baseNewPack, joinCode: "snoop9" }));
  await assertCleanFails(setDoc(doc(strangerDb, "households/new_pack_short"), { ...baseNewPack, joinCode: "ABC12" }));
  await assertCleanFails(setDoc(doc(strangerDb, "households/new_pack_sym"), { ...baseNewPack, joinCode: "ABC-12" }));
  await assertCleanFails(
    setDoc(doc(strangerDb, "households/new_pack_sitters"), {
      ...baseNewPack,
      joinCode: "PACK99",
      sitters: { [SITTER_UID]: sitterEntry() },
    })
  );

  // Arbitrary root paths remain denied.
  await assertCleanFails(getDoc(doc(strangerDb, "admin_secrets/config")));
});

test("6-window schedule updates, treat logging, and offline batching stay under CEL limits", async () => {
  const keniDb = testEnv.authenticatedContext(KENI_UID).firestore();
  const ashleyDb = testEnv.authenticatedContext(ASHLEY_UID).firestore();

  const sixWindows = buildSixWindowSchedule();
  await assertSucceeds(updateDoc(doc(keniDb, `households/${HOUSEHOLD_ID}`), { schedule: sixWindows }));

  await assertCleanFails(
    updateDoc(doc(keniDb, `households/${HOUSEHOLD_ID}`), {
      schedule: {
        ...sixWindows,
        windows: [...sixWindows.windows, { id: "w7", period: "custom", label: "Overflow", emoji: "🐾", startHour: 23, startMinute: 0, enabled: true }],
      },
    })
  );

  const treat = validTreatDoc(KENI_UID, "Keni");
  const treatBatch = writeBatch(keniDb);
  treatBatch.set(doc(keniDb, `households/${HOUSEHOLD_ID}/treats/${treat.id}`), treat);
  treatBatch.update(doc(keniDb, `households/${HOUSEHOLD_ID}`), { todayTreats: [treat] });
  await assertSucceeds(treatBatch.commit());
  await assertCleanFails(updateDoc(doc(keniDb, `households/${HOUSEHOLD_ID}/treats/${treat.id}`), { quantity: 2 }));

  const feedingId = "2026-12-12_w5";
  const feeding = validFeedingData(KENI_UID, "Keni", feedingId);
  const feedBatch = writeBatch(keniDb);
  feedBatch.set(doc(keniDb, `households/${HOUSEHOLD_ID}/feedings/${feedingId}`), feeding);
  feedBatch.update(doc(keniDb, `households/${HOUSEHOLD_ID}`), {
    lastFeeding: feeding,
    [`todayMeals.${feedingId}`]: feeding,
  });
  await assertSucceeds(feedBatch.commit());

  const dupFeeding = validFeedingData(ASHLEY_UID, "Ashley", feedingId);
  const dupBatch = writeBatch(ashleyDb);
  dupBatch.set(doc(ashleyDb, `households/${HOUSEHOLD_ID}/feedings/${feedingId}`), dupFeeding);
  dupBatch.update(doc(ashleyDb, `households/${HOUSEHOLD_ID}`), {
    lastFeeding: dupFeeding,
    [`todayMeals.${feedingId}`]: dupFeeding,
  });
  await assertCleanFails(dupBatch.commit());
});

test("nfcTags/{tagToken} enforces token format, private other-pack isolation, unclaimed claim flow, and immutable ownership", async () => {
  const keniDb = testEnv.authenticatedContext(KENI_UID).firestore();
  const ashleyDb = testEnv.authenticatedContext(ASHLEY_UID).firestore();
  const strangerDb = testEnv.authenticatedContext(STRANGER_UID).firestore();
  const anonDb = testEnv.unauthenticatedContext().firestore();

  await assertCleanFails(getDocs(collection(keniDb, "nfcTags")));
  await assertCleanFails(getDoc(doc(anonDb, `nfcTags/${TAG_TOKEN}`)));
  await assertCleanFails(getDoc(doc(keniDb, "nfcTags/SHORT1")));
  await assertCleanFails(
    setDoc(doc(keniDb, "nfcTags/SHORT1"), { householdId: HOUSEHOLD_ID, claimedByUid: KENI_UID, label: "Bad Token", createdAt: CREATED_TS, claimedAt: CREATED_TS })
  );

  await assertSucceeds(getDoc(doc(keniDb, `nfcTags/${TAG_TOKEN}`)));
  await assertCleanFails(
    setDoc(doc(keniDb, `nfcTags/${TAG_TOKEN}`), { householdId: HOUSEHOLD_ID, claimedByUid: ASHLEY_UID, label: "Spoof", createdAt: CREATED_TS, claimedAt: CREATED_TS })
  );
  await assertCleanFails(
    setDoc(doc(strangerDb, `nfcTags/${TAG_TOKEN}`), { householdId: HOUSEHOLD_ID, claimedByUid: STRANGER_UID, label: "Rogue", createdAt: CREATED_TS, claimedAt: CREATED_TS })
  );

  await assertSucceeds(
    setDoc(doc(keniDb, `nfcTags/${TAG_TOKEN}`), { householdId: HOUSEHOLD_ID, claimedByUid: KENI_UID, label: "Kibble Bin", createdAt: CREATED_TS, claimedAt: CREATED_TS })
  );

  await assertSucceeds(getDoc(doc(ashleyDb, `nfcTags/${TAG_TOKEN}`)));
  await assertCleanFails(getDoc(doc(strangerDb, `nfcTags/${TAG_TOKEN}`)));
  await assertSucceeds(updateDoc(doc(ashleyDb, `nfcTags/${TAG_TOKEN}`), { label: "Pantry Bin" }));
  await assertSucceeds(updateDoc(doc(ashleyDb, `nfcTags/${TAG_TOKEN}`), { label: null }));
  await assertCleanFails(updateDoc(doc(ashleyDb, `nfcTags/${TAG_TOKEN}`), { claimedByUid: ASHLEY_UID }));
  await assertCleanFails(updateDoc(doc(keniDb, `nfcTags/${TAG_TOKEN}`), { householdId: "other_pack" }));
  await assertCleanFails(updateDoc(doc(keniDb, `nfcTags/${TAG_TOKEN}`), { createdAt: Timestamp.fromDate(new Date("2026-12-13T00:00:00Z")) }));

  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), "nfcTags/UNCLAIM001"), { householdId: null, claimedByUid: null, label: null, createdAt: CREATED_TS, claimedAt: null });
  });
  await assertSucceeds(getDoc(doc(keniDb, "nfcTags/UNCLAIM001")));
  await assertCleanFails(updateDoc(doc(strangerDb, "nfcTags/UNCLAIM001"), { householdId: HOUSEHOLD_ID, claimedByUid: STRANGER_UID, claimedAt: CREATED_TS }));
  await assertSucceeds(updateDoc(doc(keniDb, "nfcTags/UNCLAIM001"), { householdId: HOUSEHOLD_ID, claimedByUid: KENI_UID, label: "Garage Bin", claimedAt: CREATED_TS }));
  await assertCleanFails(getDoc(doc(strangerDb, "nfcTags/UNCLAIM001")));

  await assertCleanFails(deleteDoc(doc(strangerDb, `nfcTags/${TAG_TOKEN}`)));
  await assertSucceeds(deleteDoc(doc(keniDb, `nfcTags/${TAG_TOKEN}`)));
});

test("schedule.reminders accepts optional missed-meal reminder entries across 6 windows and rejects invalid bounds or extra keys", async () => {
  const keniDb = testEnv.authenticatedContext(KENI_UID).firestore();
  const baseSchedule = { ...validSchedule(), reminders: { breakfast: { enabled: true, hour: 9, minute: 30 } } };
  await assertSucceeds(updateDoc(doc(keniDb, `households/${HOUSEHOLD_ID}`), { schedule: baseSchedule }));

  const sixBase = buildSixWindowSchedule();
  const sixReminders = {};
  sixBase.windows.forEach((w, idx) => {
    sixReminders[w.id] = { enabled: true, hour: (w.startHour + 1) % 24, minute: idx * 5 };
  });
  const sixReminderSchedule = { ...sixBase, reminders: sixReminders };
  await assertSucceeds(updateDoc(doc(keniDb, `households/${HOUSEHOLD_ID}`), { schedule: sixReminderSchedule }));

  await assertCleanFails(
    updateDoc(doc(keniDb, `households/${HOUSEHOLD_ID}`), {
      schedule: { ...baseSchedule, windows: [{ ...baseSchedule.windows[0], reminderSound: "bark" }, baseSchedule.windows[1]] },
    })
  );

  for (const invalidEntry of [
    { enabled: true, hour: 24, minute: 0 },
    { enabled: true, hour: -1, minute: 0 },
    { enabled: true, hour: 9, minute: 60 },
    { enabled: "yes", hour: 9, minute: 30 },
    { enabled: true, hour: 9, minute: 30, sound: "bark" },
  ]) {
    await assertCleanFails(
      updateDoc(doc(keniDb, `households/${HOUSEHOLD_ID}`), { schedule: { ...baseSchedule, reminders: { breakfast: invalidEntry } } })
    );
  }

  await assertCleanFails(
    updateDoc(doc(keniDb, `households/${HOUSEHOLD_ID}`), {
      schedule: { ...sixReminderSchedule, reminders: { ...sixReminders, w7: { enabled: true, hour: 23, minute: 0 } } },
    })
  );
});

// -----------------------------------------------------------------------------
// Phase 0 multi-tenant security matrix
// -----------------------------------------------------------------------------

test("multi-tenant isolation blocks list across all collections and denies non-member household access", async () => {
  const anonDb = testEnv.unauthenticatedContext().firestore();
  const keniDb = testEnv.authenticatedContext(KENI_UID).firestore();
  const strangerDb = testEnv.authenticatedContext(STRANGER_UID).firestore();

  for (const colName of ["households", "joinCodes", "sitterPasses", "users", "nfcTags"]) {
    await assertCleanFails(getDocs(collection(anonDb, colName)));
    await assertCleanFails(getDocs(collection(keniDb, colName)));
  }

  await assertCleanFails(getDoc(doc(anonDb, `households/${HOUSEHOLD_ID}`)));
  await assertCleanFails(getDoc(doc(strangerDb, `households/${HOUSEHOLD_ID}`)));
  await assertCleanFails(updateDoc(doc(strangerDb, `households/${HOUSEHOLD_ID}`), { petName: "Hijacked" }));
  await assertCleanFails(deleteDoc(doc(strangerDb, `households/${HOUSEHOLD_ID}`)));

  // Existing members can read their own household.
  await assertSucceeds(getDoc(doc(keniDb, `households/${HOUSEHOLD_ID}`)));
});

test("member self-join requires matching joinedWithCode proof and cannot mutate other fields", async () => {
  const strangerDb = testEnv.authenticatedContext(STRANGER_UID).firestore();

  // Without joinedWithCode -> denied
  await assertCleanFails(
    updateDoc(doc(strangerDb, `households/${HOUSEHOLD_ID}`), {
      [`members.${STRANGER_UID}`]: memberEntry("Sam"),
    })
  );

  // With wrong joinedWithCode -> denied
  await assertCleanFails(
    updateDoc(doc(strangerDb, `households/${HOUSEHOLD_ID}`), {
      [`members.${STRANGER_UID}`]: memberEntry("Sam", { joinedWithCode: "WRONG1" }),
    })
  );

  // With matching joinedWithCode + extra household field mutation -> denied
  await assertCleanFails(
    updateDoc(doc(strangerDb, `households/${HOUSEHOLD_ID}`), {
      [`members.${STRANGER_UID}`]: memberEntry("Sam", { joinedWithCode: JOIN_CODE }),
      petName: "Renamed",
    })
  );

  // With matching joinedWithCode only -> allowed
  await assertSucceeds(
    updateDoc(doc(strangerDb, `households/${HOUSEHOLD_ID}`), {
      [`members.${STRANGER_UID}`]: memberEntry("Sam", { joinedWithCode: JOIN_CODE }),
    })
  );
});

test("atomic batch creates household + joinCode + user index and blocks orphan/hijacked joinCodes", async () => {
  const strangerDb = testEnv.authenticatedContext(STRANGER_UID).firestore();
  const newHouseholdId = "household_new_01";
  const newCode = "BARK42";

  // Orphan joinCode without matching household -> denied
  await assertCleanFails(
    setDoc(doc(strangerDb, `joinCodes/${newCode}`), {
      householdId: newHouseholdId,
      createdAt: CREATED_TS,
      createdByUid: STRANGER_UID,
    })
  );

  // Mismatched joinCode vs household.joinCode -> denied
  const mismatchBatch = writeBatch(strangerDb);
  mismatchBatch.set(doc(strangerDb, `households/${newHouseholdId}`), validHouseholdData({
    joinCode: "OTHER9",
    members: { [STRANGER_UID]: memberEntry("Sam") },
  }));
  mismatchBatch.set(doc(strangerDb, `joinCodes/${newCode}`), {
    householdId: newHouseholdId,
    createdAt: CREATED_TS,
    createdByUid: STRANGER_UID,
  });
  await assertCleanFails(mismatchBatch.commit());

  // Valid atomic create batch: household + joinCode + users/{uid}
  const createBatch = writeBatch(strangerDb);
  createBatch.set(doc(strangerDb, `households/${newHouseholdId}`), validHouseholdData({
    joinCode: newCode,
    petAvatar: "corgi",
    petSubtitle: "Pembroke Welsh Corgi",
    weightLbs: 28,
    careNotes: "Warm water splash on dinner.",
    members: { [STRANGER_UID]: memberEntry("Sam") },
  }));
  createBatch.set(doc(strangerDb, `joinCodes/${newCode}`), {
    householdId: newHouseholdId,
    createdAt: CREATED_TS,
    createdByUid: STRANGER_UID,
  });
  createBatch.set(doc(strangerDb, `users/${STRANGER_UID}`), {
    householdIds: [newHouseholdId],
    activeHouseholdId: newHouseholdId,
    displayName: "Sam",
    updatedAt: CREATED_TS,
  });
  await assertSucceeds(createBatch.commit());

  // Authenticated get of valid joinCode succeeds; invalid format denied; update denied.
  await assertSucceeds(getDoc(doc(testEnv.authenticatedContext(KENI_UID).firestore(), `joinCodes/${newCode}`)));
  await assertCleanFails(getDoc(doc(strangerDb, "joinCodes/bark42")));
  await assertCleanFails(updateDoc(doc(strangerDb, `joinCodes/${newCode}`), { householdId: HOUSEHOLD_ID }));

  // Hijacking an already-existing joinCode for another household fails.
  const keniDb = testEnv.authenticatedContext(KENI_UID).firestore();
  const hijackBatch = writeBatch(keniDb);
  hijackBatch.set(doc(keniDb, "households/household_hijack"), validHouseholdData({
    joinCode: newCode,
    members: { [KENI_UID]: memberEntry("Keni") },
  }));
  hijackBatch.set(doc(keniDb, `joinCodes/${newCode}`), {
    householdId: "household_hijack",
    createdAt: CREATED_TS,
    createdByUid: KENI_UID,
  });
  await assertCleanFails(hijackBatch.commit());

  // Non-member cannot delete joinCode.
  await assertCleanFails(deleteDoc(doc(keniDb, `joinCodes/${newCode}`)));
});

test("sitterPass create, partner revoke/expiry update, and sitterPasses lookup CRUD rules", async () => {
  const keniDb = testEnv.authenticatedContext(KENI_UID).firestore();
  const ashleyDb = testEnv.authenticatedContext(ASHLEY_UID).firestore();
  const strangerDb = testEnv.authenticatedContext(STRANGER_UID).firestore();

  // Spoofed createdByUid on create denied.
  await assertCleanFails(
    updateDoc(doc(keniDb, `households/${HOUSEHOLD_ID}`), {
      sitterPass: activeSitterPass(SITTER_TOKEN, FUTURE_TS, ASHLEY_UID),
    })
  );

  // Member creates sitterPass on household + lookup doc.
  await assertSucceeds(
    updateDoc(doc(keniDb, `households/${HOUSEHOLD_ID}`), {
      sitterPass: activeSitterPass(SITTER_TOKEN, FUTURE_TS, KENI_UID),
    })
  );
  await assertCleanFails(
    setDoc(doc(strangerDb, `sitterPasses/${SITTER_TOKEN}`), {
      householdId: HOUSEHOLD_ID,
      createdAt: CREATED_TS,
      createdByUid: STRANGER_UID,
      expiresAt: FUTURE_TS,
    })
  );
  await assertSucceeds(
    setDoc(doc(keniDb, `sitterPasses/${SITTER_TOKEN}`), {
      householdId: HOUSEHOLD_ID,
      createdAt: CREATED_TS,
      createdByUid: KENI_UID,
      expiresAt: FUTURE_TS,
    })
  );

  // Authenticated get of valid token succeeds; short token denied; update denied.
  await assertSucceeds(getDoc(doc(strangerDb, `sitterPasses/${SITTER_TOKEN}`)));
  await assertCleanFails(getDoc(doc(strangerDb, "sitterPasses/short")));
  await assertCleanFails(updateDoc(doc(keniDb, `sitterPasses/${SITTER_TOKEN}`), { expiresAt: null }));

  // Another member (Ashley) can adjust expiresAt while keeping token/createdByUid/createdAt unchanged.
  await assertSucceeds(
    updateDoc(doc(ashleyDb, `households/${HOUSEHOLD_ID}`), {
      sitterPass: activeSitterPass(SITTER_TOKEN, null, KENI_UID),
    })
  );

  // Another member CANNOT rotate token while spoofing Keni's createdByUid.
  await assertCleanFails(
    updateDoc(doc(ashleyDb, `households/${HOUSEHOLD_ID}`), {
      sitterPass: activeSitterPass(ALT_SITTER_TOKEN, FUTURE_TS, KENI_UID),
    })
  );

  // Another member CAN rotate with their own createdByUid, and revoke to null.
  await assertSucceeds(
    updateDoc(doc(ashleyDb, `households/${HOUSEHOLD_ID}`), {
      sitterPass: activeSitterPass(ALT_SITTER_TOKEN, FUTURE_TS, ASHLEY_UID),
    })
  );
  await assertSucceeds(updateDoc(doc(keniDb, `households/${HOUSEHOLD_ID}`), { sitterPass: null }));

  // Non-member cannot delete sitterPasses doc; member can.
  await assertCleanFails(deleteDoc(doc(strangerDb, `sitterPasses/${SITTER_TOKEN}`)));
  await assertSucceeds(deleteDoc(doc(ashleyDb, `sitterPasses/${SITTER_TOKEN}`)));
});

test("sitter self-join handles absent, null, and empty sitters and rejects wrong/expired/revoked tokens", async () => {
  const sitterDb = testEnv.authenticatedContext(SITTER_UID).firestore();

  // Absent sitters + valid pass -> allowed
  await seedHousehold(validHouseholdData({ sitterPass: activeSitterPass() }));
  await assertSucceeds(
    updateDoc(doc(sitterDb, `households/${HOUSEHOLD_ID}`), {
      [`sitters.${SITTER_UID}`]: sitterEntry(),
    })
  );

  // sitters: null + valid pass -> allowed
  await seedHousehold(validHouseholdData({ sitterPass: activeSitterPass(), sitters: null }));
  await assertSucceeds(
    updateDoc(doc(sitterDb, `households/${HOUSEHOLD_ID}`), {
      [`sitters.${SITTER_UID}`]: sitterEntry(),
    })
  );

  // sitters: {} + valid pass -> allowed
  await seedHousehold(validHouseholdData({ sitterPass: activeSitterPass(), sitters: {} }));
  await assertSucceeds(
    updateDoc(doc(sitterDb, `households/${HOUSEHOLD_ID}`), {
      [`sitters.${SITTER_UID}`]: sitterEntry(),
    })
  );

  // Wrong token -> denied
  await seedHousehold(validHouseholdData({ sitterPass: activeSitterPass(), sitters: {} }));
  await assertCleanFails(
    updateDoc(doc(sitterDb, `households/${HOUSEHOLD_ID}`), {
      [`sitters.${SITTER_UID}`]: sitterEntry("Sitter Sam", ALT_SITTER_TOKEN),
    })
  );

  // Expired sitterPass -> denied
  await seedHousehold(validHouseholdData({ sitterPass: activeSitterPass(SITTER_TOKEN, PAST_TS), sitters: {} }));
  await assertCleanFails(
    updateDoc(doc(sitterDb, `households/${HOUSEHOLD_ID}`), {
      [`sitters.${SITTER_UID}`]: sitterEntry(),
    })
  );

  // Revoked (null) sitterPass -> denied
  await seedHousehold(validHouseholdData({ sitterPass: null, sitters: {} }));
  await assertCleanFails(
    updateDoc(doc(sitterDb, `households/${HOUSEHOLD_ID}`), {
      [`sitters.${SITTER_UID}`]: sitterEntry(),
    })
  );
});

test("active sitter permissions, 10m undo window, NFC read-only, devices denied, and immediate revoke/rotate lockout", async () => {
  const keniDb = testEnv.authenticatedContext(KENI_UID).firestore();
  const sitterDb = testEnv.authenticatedContext(SITTER_UID).firestore();

  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, "households", HOUSEHOLD_ID), validHouseholdData({
      careNotes: "Give half scoop at 6pm.",
      sitterPass: activeSitterPass(),
      sitters: { [SITTER_UID]: sitterEntry() },
    }));
    await setDoc(doc(db, `nfcTags/${TAG_TOKEN}`), {
      householdId: HOUSEHOLD_ID,
      claimedByUid: KENI_UID,
      label: "Kibble Bin",
      createdAt: CREATED_TS,
      claimedAt: CREATED_TS,
    });
    await setDoc(doc(db, `households/${HOUSEHOLD_ID}/feedings/keni_recent`), validFeedingData(KENI_UID, "Keni", "keni_recent", tsMinutesAgo(1)));
    await setDoc(doc(db, `households/${HOUSEHOLD_ID}/feedings/sitter_old`), validFeedingData(SITTER_UID, "Sitter Sam", "sitter_old", tsMinutesAgo(15)));
    await setDoc(doc(db, `households/${HOUSEHOLD_ID}/treats/keni_treat`), validTreatDoc(KENI_UID, "Keni", "keni_treat", tsMinutesAgo(1)));
    await setDoc(doc(db, `households/${HOUSEHOLD_ID}/treats/sitter_treat_old`), validTreatDoc(SITTER_UID, "Sitter Sam", "sitter_treat_old", tsMinutesAgo(15)));
  });

  // Allowed reads: household (incl. careNotes) and claimed NFC tag.
  const householdSnap = await assertSucceeds(getDoc(doc(sitterDb, `households/${HOUSEHOLD_ID}`)));
  assert.equal(householdSnap.data()?.careNotes, "Give half scoop at 6pm.");
  await assertSucceeds(getDoc(doc(sitterDb, `nfcTags/${TAG_TOKEN}`)));

  // Allowed writes: create feeding + treat + household log cache, undo own <10m.
  const recentFeed = validFeedingData(SITTER_UID, "Sitter Sam", "sitter_recent", tsMinutesAgo(1));
  const feedBatch = writeBatch(sitterDb);
  feedBatch.set(doc(sitterDb, `households/${HOUSEHOLD_ID}/feedings/sitter_recent`), recentFeed);
  feedBatch.update(doc(sitterDb, `households/${HOUSEHOLD_ID}`), { lastFeeding: recentFeed, "todayMeals.sitter_recent": recentFeed });
  await assertSucceeds(feedBatch.commit());

  const recentTreat = validTreatDoc(SITTER_UID, "Sitter Sam", "sitter_treat_recent", tsMinutesAgo(1));
  const treatBatch = writeBatch(sitterDb);
  treatBatch.set(doc(sitterDb, `households/${HOUSEHOLD_ID}/treats/sitter_treat_recent`), recentTreat);
  treatBatch.update(doc(sitterDb, `households/${HOUSEHOLD_ID}`), { todayTreats: [recentTreat] });
  await assertSucceeds(treatBatch.commit());

  // Denied deletes: partner's feeding/treat and own >10m old feeding/treat.
  await assertCleanFails(deleteDoc(doc(sitterDb, `households/${HOUSEHOLD_ID}/feedings/keni_recent`)));
  await assertCleanFails(deleteDoc(doc(sitterDb, `households/${HOUSEHOLD_ID}/feedings/sitter_old`)));
  await assertCleanFails(deleteDoc(doc(sitterDb, `households/${HOUSEHOLD_ID}/treats/keni_treat`)));
  await assertCleanFails(deleteDoc(doc(sitterDb, `households/${HOUSEHOLD_ID}/treats/sitter_treat_old`)));

  // Denied household settings/membership/pass/careNotes mutations.
  for (const patch of [
    { schedule: validSchedule() },
    { petName: "Not Snoop" },
    { [`members.${SITTER_UID}`]: memberEntry("Sitter Sam") },
    { [`members.${ASHLEY_UID}`]: memberEntry("Renamed Ashley") },
    { sitterPass: null },
    { careNotes: "Changed" },
  ]) {
    await assertCleanFails(updateDoc(doc(sitterDb, `households/${HOUSEHOLD_ID}`), patch));
  }

  // Denied NFC claim/update/unlink and devices access.
  await assertCleanFails(setDoc(doc(sitterDb, "nfcTags/NEWSTAG001"), { householdId: HOUSEHOLD_ID, claimedByUid: SITTER_UID, label: "No", createdAt: CREATED_TS, claimedAt: CREATED_TS }));
  await assertCleanFails(updateDoc(doc(sitterDb, `nfcTags/${TAG_TOKEN}`), { label: "Renamed" }));
  await assertCleanFails(deleteDoc(doc(sitterDb, `nfcTags/${TAG_TOKEN}`)));
  await assertCleanFails(setDoc(doc(sitterDb, `households/${HOUSEHOLD_ID}/devices/dev_sitter_01`), validDeviceData(SITTER_UID)));

  // Rotating sitterPass immediately locks out previously joined sitter (including own <10m undo).
  await assertSucceeds(
    updateDoc(doc(keniDb, `households/${HOUSEHOLD_ID}`), {
      sitterPass: activeSitterPass(ALT_SITTER_TOKEN, FUTURE_TS, KENI_UID),
    })
  );
  await assertCleanFails(getDoc(doc(sitterDb, `households/${HOUSEHOLD_ID}`)));
  await assertCleanFails(getDoc(doc(sitterDb, `nfcTags/${TAG_TOKEN}`)));
  await assertCleanFails(deleteDoc(doc(sitterDb, `households/${HOUSEHOLD_ID}/feedings/sitter_recent`)));
  await assertCleanFails(deleteDoc(doc(sitterDb, `households/${HOUSEHOLD_ID}/treats/sitter_treat_recent`)));

  // Restore pass to confirm own <10m undo works while active, then revoke to null to verify lockout again.
  await assertSucceeds(
    updateDoc(doc(keniDb, `households/${HOUSEHOLD_ID}`), {
      sitterPass: activeSitterPass(SITTER_TOKEN, FUTURE_TS, KENI_UID),
    })
  );
  await assertSucceeds(deleteDoc(doc(sitterDb, `households/${HOUSEHOLD_ID}/feedings/sitter_recent`)));
  await assertSucceeds(updateDoc(doc(keniDb, `households/${HOUSEHOLD_ID}`), { sitterPass: null }));
  await assertCleanFails(getDoc(doc(sitterDb, `households/${HOUSEHOLD_ID}`)));
  await assertCleanFails(deleteDoc(doc(sitterDb, `households/${HOUSEHOLD_ID}/treats/sitter_treat_recent`)));
});

test("leaving multi-member pack allowed, multi-member delete denied, and sole-member atomic delete batch allowed", async () => {
  const keniDb = testEnv.authenticatedContext(KENI_UID).firestore();
  const ashleyDb = testEnv.authenticatedContext(ASHLEY_UID).firestore();

  await testEnv.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, "households", HOUSEHOLD_ID), validHouseholdData({ sitterPass: activeSitterPass() }));
    await setDoc(doc(db, `joinCodes/${JOIN_CODE}`), { householdId: HOUSEHOLD_ID, createdAt: CREATED_TS, createdByUid: KENI_UID });
    await setDoc(doc(db, `sitterPasses/${SITTER_TOKEN}`), { householdId: HOUSEHOLD_ID, createdAt: CREATED_TS, createdByUid: KENI_UID, expiresAt: FUTURE_TS });
    await setDoc(doc(db, `users/${KENI_UID}`), { householdIds: [HOUSEHOLD_ID], activeHouseholdId: HOUSEHOLD_ID, displayName: "Keni", updatedAt: CREATED_TS });
  });

  // Cannot delete multi-member household or remove another member.
  await assertCleanFails(deleteDoc(doc(keniDb, `households/${HOUSEHOLD_ID}`)));
  await assertCleanFails(updateDoc(doc(keniDb, `households/${HOUSEHOLD_ID}`), { [`members.${ASHLEY_UID}`]: deleteField() }));

  // Ashley removes only her own UID -> allowed.
  await assertSucceeds(updateDoc(doc(ashleyDb, `households/${HOUSEHOLD_ID}`), { [`members.${ASHLEY_UID}`]: deleteField() }));

  // Keni is now sole remaining member -> atomic delete batch across household + joinCode + sitterPass + users/{uid}.
  const deleteBatch = writeBatch(keniDb);
  deleteBatch.delete(doc(keniDb, `joinCodes/${JOIN_CODE}`));
  deleteBatch.delete(doc(keniDb, `sitterPasses/${SITTER_TOKEN}`));
  deleteBatch.delete(doc(keniDb, `households/${HOUSEHOLD_ID}`));
  deleteBatch.delete(doc(keniDb, `users/${KENI_UID}`));
  await assertSucceeds(deleteBatch.commit());
});

test("users/{uid} enforces strict owner-only CRUD, householdIds <=20 cap, and valid doc IDs", async () => {
  const keniDb = testEnv.authenticatedContext(KENI_UID).firestore();
  const ashleyDb = testEnv.authenticatedContext(ASHLEY_UID).firestore();
  const twentyIds = Array.from({ length: 20 }, (_, i) => `pack_${i + 1}`);

  await assertSucceeds(
    setDoc(doc(keniDb, `users/${KENI_UID}`), {
      householdIds: twentyIds,
      activeHouseholdId: "pack_1",
      displayName: "Keni",
      updatedAt: CREATED_TS,
    })
  );
  await assertSucceeds(getDoc(doc(keniDb, `users/${KENI_UID}`)));
  await assertSucceeds(updateDoc(doc(keniDb, `users/${KENI_UID}`), { displayName: "Keni K." }));

  // Non-owner cannot get/create/update/delete.
  await assertCleanFails(getDoc(doc(ashleyDb, `users/${KENI_UID}`)));
  await assertCleanFails(setDoc(doc(ashleyDb, `users/${KENI_UID}`), { householdIds: [], updatedAt: CREATED_TS }));
  await assertCleanFails(updateDoc(doc(ashleyDb, `users/${KENI_UID}`), { displayName: "Nope" }));
  await assertCleanFails(deleteDoc(doc(ashleyDb, `users/${KENI_UID}`)));

  // >20 householdIds, invalid doc IDs, and extra fields rejected.
  await assertCleanFails(updateDoc(doc(keniDb, `users/${KENI_UID}`), { householdIds: [...twentyIds, "pack_21"] }));
  for (const badId of ["", ".", "..", "pack/sub"]) {
    await assertCleanFails(updateDoc(doc(keniDb, `users/${KENI_UID}`), { householdIds: [badId] }));
  }
  await assertCleanFails(setDoc(doc(keniDb, `users/${KENI_UID}`), { householdIds: [], updatedAt: CREATED_TS, isAdmin: true }));

  await assertSucceeds(deleteDoc(doc(keniDb, `users/${KENI_UID}`)));
});
