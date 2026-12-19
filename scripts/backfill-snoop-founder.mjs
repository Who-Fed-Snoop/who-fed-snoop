#!/usr/bin/env node
/**
 * One-off founder household backfill script (dry-run by default).
 *
 * Inspects `households/{householdId}`, optionally backfills `joinCodes/{joinCode}`,
 * sets `isPro: true`, and optionally prunes stray member UIDs.
 *
 * Usage:
 *   node scripts/backfill-snoop-founder.mjs [options]
 *
 * Options:
 *   --project=<id>        Firebase project ID (default: who-fed-snoop)
 *   --household=<id>      Household document ID (default: household_snoop_01)
 *   --prune-stray-uids    Delete member keys not listed in --keep-uids
 *   --keep-uids=<a,b>     Comma-separated UIDs to preserve when pruning
 *   --apply               Commit changes (without this flag, dry-run only)
 *   --help, -h            Show usage and exit
 */

import { createRequire } from 'node:module';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const __dirname = dirname(fileURLToPath(import.meta.url));
const functionsPackageJson = resolve(__dirname, '../functions/package.json');

function printUsage() {
  console.log(`Usage: node scripts/backfill-snoop-founder.mjs [options]

Options:
  --project=<id>        Firebase project ID (default: who-fed-snoop)
  --household=<id>      Household document ID (default: household_snoop_01)
  --prune-stray-uids    Delete member entries whose UID is not in --keep-uids
  --keep-uids=<a,b>     Comma-separated member UIDs to keep (required with --prune-stray-uids)
  --apply               Apply planned writes (default: dry-run only)
  --help, -h            Show this help message`);
}

function parseArgs(argv) {
  const opts = {
    project: 'who-fed-snoop',
    household: 'household_snoop_01',
    apply: false,
    pruneStrayUids: false,
    keepUids: [],
    help: false,
  };

  for (const arg of argv) {
    if (arg === '--help' || arg === '-h') {
      opts.help = true;
    } else if (arg === '--apply') {
      opts.apply = true;
    } else if (arg === '--prune-stray-uids') {
      opts.pruneStrayUids = true;
    } else if (arg.startsWith('--project=')) {
      opts.project = arg.slice('--project='.length).trim();
    } else if (arg.startsWith('--household=')) {
      opts.household = arg.slice('--household='.length).trim();
    } else if (arg.startsWith('--keep-uids=')) {
      const raw = arg.slice('--keep-uids='.length);
      opts.keepUids = [...new Set(raw.split(',').map((s) => s.trim()).filter(Boolean))];
    } else {
      throw new Error(`Unknown option: ${arg}`);
    }
  }

  if (!opts.help) {
    if (!opts.project) {
      throw new Error('--project cannot be empty.');
    }
    if (!opts.household) {
      throw new Error('--household cannot be empty.');
    }
    if (opts.pruneStrayUids && opts.keepUids.length === 0) {
      throw new Error('--prune-stray-uids requires a non-empty --keep-uids=uid1,uid2 list.');
    }
    if (!opts.pruneStrayUids && opts.keepUids.length > 0) {
      throw new Error('--keep-uids can only be used together with --prune-stray-uids.');
    }
  }

  return opts;
}

function loadFirebaseAdmin() {
  const require = createRequire(functionsPackageJson);
  try {
    return require('firebase-admin');
  } catch (err) {
    throw new Error(
      `Failed to load firebase-admin from ${functionsPackageJson}. Run "cd functions && npm ci" first. (${err.message})`,
    );
  }
}

function toTimestampMs(value) {
  if (!value) return null;
  if (typeof value.toMillis === 'function') return value.toMillis();
  if (value instanceof Date) return value.getTime();
  if (typeof value === 'string') {
    const parsed = Date.parse(value);
    return Number.isNaN(parsed) ? null : parsed;
  }
  return null;
}

function formatJoinedAt(value) {
  if (!value) return '(missing)';
  if (typeof value.toDate === 'function') return value.toDate().toISOString();
  if (value instanceof Date) return value.toISOString();
  return String(value);
}

function pickCreatedByUid(members, candidateUids) {
  if (candidateUids.length === 0) return 'founder_backfill';
  const sorted = [...candidateUids].sort((a, b) => {
    const aMs = toTimestampMs(members[a]?.joinedAt);
    const bMs = toTimestampMs(members[b]?.joinedAt);
    if (aMs !== null && bMs !== null && aMs !== bMs) return aMs - bMs;
    if (aMs !== null && bMs === null) return -1;
    if (aMs === null && bMs !== null) return 1;
    return a.localeCompare(b);
  });
  return sorted[0];
}

async function main() {
  const opts = parseArgs(process.argv.slice(2));
  if (opts.help) {
    printUsage();
    return;
  }

  const admin = loadFirebaseAdmin();
  admin.initializeApp({ projectId: opts.project });
  const db = admin.firestore();

  const householdRef = db.collection('households').doc(opts.household);
  const householdSnap = await householdRef.get();
  if (!householdSnap.exists) {
    console.error(`ERROR: households/${opts.household} does not exist in project "${opts.project}".`);
    process.exitCode = 1;
    return;
  }

  const data = householdSnap.data() ?? {};
  const rawJoinCode = typeof data.joinCode === 'string' ? data.joinCode.trim().toUpperCase() : '';
  const members = data.members && typeof data.members === 'object' ? data.members : {};
  const memberEntries = Object.entries(members).sort(([a], [b]) => a.localeCompare(b));

  console.log(`Project:   ${opts.project}`);
  console.log(`Mode:      ${opts.apply ? 'APPLY (live writes enabled)' : 'DRY RUN (no writes)'}`);
  console.log(`Household: households/${opts.household}`);
  console.log(`joinCode:  ${rawJoinCode || '(missing)'}`);
  console.log(`isPro:     ${JSON.stringify(data.isPro)}`);
  console.log(`Members (${memberEntries.length}):`);
  for (const [uid, entry] of memberEntries) {
    const name = entry?.name ?? '(no name)';
    const joinedAt = formatJoinedAt(entry?.joinedAt);
    console.log(`  - uid=${uid} | name=${name} | joinedAt=${joinedAt}`);
  }

  let hasError = false;
  const householdUpdateArgs = [];
  let joinCodeCreate = null;

  // 1. Check joinCodes/{joinCode}
  if (!rawJoinCode) {
    console.error('ERROR: household document is missing a valid joinCode.');
    hasError = true;
  } else {
    if (rawJoinCode.length !== 6) {
      console.warn(`WARN: joinCode "${rawJoinCode}" is ${rawJoinCode.length} chars (expected 6).`);
    }
    const joinCodeRef = db.collection('joinCodes').doc(rawJoinCode);
    const joinCodeSnap = await joinCodeRef.get();
    if (joinCodeSnap.exists) {
      const existing = joinCodeSnap.data() ?? {};
      if (existing.householdId === opts.household) {
        console.log(`[OK]   joinCodes/${rawJoinCode} already points to ${opts.household}.`);
      } else {
        console.error(
          `[CONFLICT] joinCodes/${rawJoinCode} already points to "${existing.householdId}" ` +
            `(expected "${opts.household}"). Refusing to overwrite.`,
        );
        hasError = true;
      }
    } else {
      const keepSetForCreator = new Set(opts.keepUids);
      const remainingUids = opts.pruneStrayUids
        ? memberEntries.map(([uid]) => uid).filter((uid) => keepSetForCreator.has(uid))
        : memberEntries.map(([uid]) => uid);
      const createdByUid = pickCreatedByUid(members, remainingUids);
      joinCodeCreate = {
        ref: joinCodeRef,
        path: `joinCodes/${rawJoinCode}`,
        data: {
          householdId: opts.household,
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
          createdByUid,
        },
      };
      console.log(
        `[PLAN] Create ${joinCodeCreate.path} -> { householdId: "${opts.household}", createdAt: <serverTimestamp>, createdByUid: "${createdByUid}" }`,
      );
    }
  }

  // 2. Check isPro
  if (data.isPro === true) {
    console.log(`[OK]   households/${opts.household}.isPro is already true.`);
  } else {
    householdUpdateArgs.push(new admin.firestore.FieldPath('isPro'), true);
    console.log(
      `[PLAN] Set households/${opts.household}.isPro = true (currently ${JSON.stringify(data.isPro)}).`,
    );
  }

  // 3. Optional member pruning
  if (opts.pruneStrayUids) {
    const keepSet = new Set(opts.keepUids);
    const memberUids = memberEntries.map(([uid]) => uid);
    const strayUids = memberUids.filter((uid) => !keepSet.has(uid));
    const missingKeepUids = opts.keepUids.filter((uid) => !Object.hasOwn(members, uid));
    const remainingCount = memberUids.length - strayUids.length;

    if (missingKeepUids.length > 0) {
      console.warn(
        `WARN: --keep-uids contains UID(s) not currently in members: ${missingKeepUids.join(', ')}`,
      );
    }

    if (remainingCount === 0) {
      console.error(
        `ERROR: Refusing to prune all ${memberUids.length} member(s). ` +
          'Ensure --keep-uids matches at least one existing member UID.',
      );
      hasError = true;
    } else if (strayUids.length === 0) {
      console.log('[OK]   No stray member UIDs to prune.');
    } else {
      for (const uid of strayUids) {
        const name = members[uid]?.name ?? '(no name)';
        householdUpdateArgs.push(
          new admin.firestore.FieldPath('members', uid),
          admin.firestore.FieldValue.delete(),
        );
        console.log(`[PLAN] Delete members.${uid} (name=${name}).`);
      }
    }
  }

  if (hasError) {
    console.error('Aborted due to error(s) above. No writes were performed.');
    process.exitCode = 1;
    return;
  }

  const hasChanges = householdUpdateArgs.length > 0 || joinCodeCreate !== null;
  if (!hasChanges) {
    console.log('No changes needed.');
    return;
  }

  if (!opts.apply) {
    console.log('DRY RUN — no writes performed. Re-run with --apply to commit the planned changes.');
    return;
  }

  const batch = db.batch();
  if (householdUpdateArgs.length > 0) {
    batch.update(householdRef, ...householdUpdateArgs);
  }
  if (joinCodeCreate !== null) {
    batch.create(joinCodeCreate.ref, joinCodeCreate.data);
  }
  await batch.commit();
  console.log('APPLIED — backfill committed successfully.');
}

main().catch((err) => {
  console.error(`ERROR: ${err.message}`);
  process.exitCode = 1;
});
