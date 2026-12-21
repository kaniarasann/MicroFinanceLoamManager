// Vault run (Tasks 4–5): replays the EXACT batches the Dart VaultRepository
// (Task 5: real models, ActivityBuilder and ActivityWriter output, edits as
// allow-listed update()s) and a LedgerTransaction carrying `accountId`
// write, against the rules.
//
// The maps come from `test/core/firebase/vault_rules_fixture_test.dart`
// (`flutter test` regenerates `fixtures/vault_maps.json`). Each step is one
// batch, replayed in order on one company: first as a non-member (denied),
// then (for owner steps) the identical batch re-stamped as a collector
// (denied), then as the step's own uid (allowed).
// Run: `npm test` from firebase/.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, resolve } from 'node:path';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  Timestamp,
  deleteField,
  doc,
  serverTimestamp,
  setDoc,
  writeBatch,
} from 'firebase/firestore';

const here = dirname(fileURLToPath(import.meta.url));
const CID = 'VAULTF';
const fixture = JSON.parse(readFileSync(resolve(here, 'fixtures/vault_maps.json'), 'utf8'));
const OWNER = fixture.ownerUid;
const COLLECTOR = fixture.collectorUid;

/** @type {import('@firebase/rules-unit-testing').RulesTestEnvironment} */
let env;
const as = (uid) => env.authenticatedContext(uid).firestore();
const docPath = (path) => (path === '' ? `companies/${CID}` : `companies/${CID}/${path}`);

/** Decodes the fixture's tagged values. */
const dec = (v) => {
  if (Array.isArray(v)) return v.map(dec);
  if (v && typeof v === 'object') {
    if (v.__server === true) return serverTimestamp();
    if (v.__delete === true) return deleteField();
    if (Array.isArray(v.__ts)) return new Timestamp(v.__ts[0], v.__ts[1]);
    return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, dec(x)]));
  }
  return v;
};

const replay = (uid, batch) => {
  const f = as(uid);
  const b = writeBatch(f);
  for (const { op, path, data } of batch) {
    if (op === 'set') b.set(doc(f, docPath(path)), dec(data));
    else if (op === 'update') b.update(doc(f, docPath(path)), dec(data));
    else throw new Error(`unknown op ${op}`);
  }
  return b.commit();
};

/** The same batch, stamped as `uid` acting as a collector. */
const restamp = (batch, uid) => batch.map((o) => {
  if (o.op !== 'set') return o;
  const d = { ...o.data };
  if ('recordedBy' in d) d.recordedBy = uid;
  if ('actorUid' in d) { d.actorUid = uid; d.actorRole = 'collector'; }
  return { ...o, data: d };
});

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-nordic-vaultf',
    firestore: {
      rules: readFileSync(resolve(here, '../firestore.rules'), 'utf8'),
      host: '127.0.0.1',
      port: 8080,
    },
  });
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const f = ctx.firestore();
    const member = (uid, role) => ({
      uid, role, displayName: uid, phoneE164: null, status: 'active', inviteCode: null,
      invitedBy: null, joinedAt: Timestamp.now(), schemaVersion: 1,
    });
    await setDoc(doc(f, `companies/${CID}`), {
      name: 'Sri Lakshmi Finance', nameLower: 'sri lakshmi finance', city: null,
      phoneE164: null, ownerUids: [OWNER], nextLoanNo: 2, createdBy: OWNER,
      createdAt: Timestamp.now(), schemaVersion: 1,
    });
    await setDoc(doc(f, docPath(`members/${OWNER}`)), member(OWNER, 'owner'));
    await setDoc(doc(f, docPath(`members/${COLLECTOR}`)), member(COLLECTOR, 'collector'));
    await setDoc(doc(f, docPath('contracts/c1')), {
      borrowerId: 'b1', borrowerName: 'Anita Sharma', loanNo: 1, status: 'active',
      origin: 'standard', sanctionedPaise: 1000000, upfrontPaise: 0,
      netDisbursedPaise: 1000000, installmentPaise: 100000, baseInstallmentCount: 10,
      frequency: 'weekly', firstDueDate: '2026-12-07', disbursedOn: '2026-11-30',
      totalPaidPaise: 0, totalWaivedPaise: 0, createdBy: OWNER,
      createdAt: Timestamp.now(), schemaVersion: 1,
    });
  });
});
afterAll(async () => { await env?.cleanup(); });

describe('Task 4: Dart Vault maps × rules (exact maps, in order)', () => {
  it('the fixture covers every collection, entry type and the tx accountId stamps', () => {
    const paths = fixture.steps.flatMap((s) => s.batch.map((o) => o.path));
    for (const col of ['vaultSettings/', 'vaultAccounts/', 'vaultEntries/', 'vaultLenders/',
      'vaultCategories/', 'transactions/', 'activity/']) {
      expect(paths.some((p) => p.startsWith(col))).toBe(true);
    }
    const types = new Set(fixture.steps.flatMap((s) => s.batch)
      .filter((o) => o.path.startsWith('vaultEntries/')).map((o) => o.data.type));
    for (const t of ['openingCapital', 'capitalAdded', 'lenderReceived', 'lenderPrincipalRepaid',
      'lenderInterestPaid', 'withdrawal', 'expense', 'transfer', 'reversal']) {
      expect(types.has(t)).toBe(true);
    }
    expect(fixture.steps.some((s) => s.uid === COLLECTOR)).toBe(true);
    for (const o of fixture.steps.flatMap((s) => s.batch)) {
      if (o.op === 'set') expect(o.data).not.toHaveProperty('id');
    }
  });

  for (const step of fixture.steps) {
    it(`${step.name} (${step.uid === OWNER ? 'owner' : 'collector'})`, async () => {
      await assertFails(replay('stranger', step.batch));
      // Owner-only steps (every Vault step, and a disbursement) re-stamped
      // as a collector are denied. An owner's payment is a legitimate
      // collector write too, so it is not re-checked here.
      const ownerOnly = step.batch.some((o) => !o.path.startsWith('transactions/')
        || o.data.type === 'disbursement');
      if (step.uid === OWNER && ownerOnly) {
        await assertFails(replay(COLLECTOR, restamp(step.batch, COLLECTOR)));
      }
      await assertSucceeds(replay(step.uid, step.batch));
    });
  }

  it('Vault docs are immutable: replaying a create (set on an existing doc) is denied', async () => {
    const entryStep = fixture.steps.find((s) => s.name === 'entry capitalAdded');
    const onlyEntry = entryStep.batch.filter((o) => o.path.startsWith('vaultEntries/'));
    await assertFails(replay(OWNER, onlyEntry));
  });

  it('a second reversal of the same entry (same rev- id) is denied', async () => {
    const rev = fixture.steps.find((s) => s.name === 'reverse the fuel expense');
    const again = rev.batch.map((o) => (o.path.startsWith('activity/')
      ? { ...o, path: 'activity/act-rev-again' }
      : { ...o, data: { ...o.data, activityId: 'act-rev-again' } }));
    await assertFails(replay(OWNER, again));
  });
});
