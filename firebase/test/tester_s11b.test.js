// Sprint 11b (Task 47): replays the EXACT batches the Dart repositories
// write for interest loans against the deployed rules.
//
// The maps come from `test/features/contracts/s11b_rules_fixture_test.dart`
// (`flutter test` regenerates `fixtures/s11b_maps.json`): interest create
// (open-ended weekly, fixed semi-monthly with a % fee, custom every 2
// weeks), collector payments, every contractEvents type with its activity
// entry, two reversals, and the collector's closing payment with the
// contractActive flips. Each step is one atomic batch, replayed in order
// on one company; owner-only steps are first tried as the collector
// (denied, nothing lands).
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
  doc,
  getDoc,
  increment,
  serverTimestamp,
  setDoc,
  writeBatch,
} from 'firebase/firestore';

const here = dirname(fileURLToPath(import.meta.url));
const CID = 'S11B';
const fixture = JSON.parse(readFileSync(resolve(here, 'fixtures/s11b_maps.json'), 'utf8'));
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
    if (Array.isArray(v.__ts)) return new Timestamp(v.__ts[0], v.__ts[1]);
    if (typeof v.__inc === 'number') return increment(v.__inc);
    return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, dec(x)]));
  }
  return v;
};

const replay = (uid, batch) => {
  const f = as(uid);
  const b = writeBatch(f);
  for (const { op, path, data } of batch) {
    const ref = doc(f, docPath(path));
    if (op === 'set') b.set(ref, dec(data));
    else b.update(ref, dec(data));
  }
  return b.commit();
};

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-nordic-s11b',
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
      phoneE164: null, ownerUids: [OWNER], nextLoanNo: 3, createdBy: OWNER,
      createdAt: Timestamp.now(), schemaVersion: 1,
    });
    await setDoc(doc(f, `companies/${CID}/members/${OWNER}`), member(OWNER, 'owner'));
    await setDoc(doc(f, `companies/${CID}/members/${COLLECTOR}`), member(COLLECTOR, 'collector'));
  });
});
afterAll(async () => { await env?.cleanup(); });

describe('Task 47 writers × deployed rules (exact Dart maps, in order)', () => {
  it('the fixture covers every write path of the task', () => {
    const names = fixture.steps.map((s) => s.name).join('\n');
    for (const k of ['interest create', 'collector payment', 'rateChange', 'interestWaive',
      'interestCapitalise', 'interestDefer', 'eventReversal', 'closes the loan']) {
      expect(names).toContain(k);
    }
    for (const s of fixture.steps) expect(s.batches).toHaveLength(1);
  });

  for (const step of fixture.steps) {
    it(`${step.name} (${step.uid === OWNER ? 'owner' : 'collector'})`, async () => {
      const [batch] = step.batches;
      if (step.uid === OWNER) {
        // Owner-only: the collector's identical batch is denied.
        await assertFails(replay(COLLECTOR, batch));
      } else {
        // A non-member can never write it.
        await assertFails(replay('stranger', batch));
      }
      await assertSucceeds(replay(step.uid, batch));
    });
  }

  it('end state: the open-ended loan is closed, its transactions inactive', async () => {
    const f = as(OWNER);
    const c = (await getDoc(doc(f, docPath('contracts/c-0')))).data();
    expect(c.status).toBe('closed');
    expect(c.kind).toBe('interest');
    const t = (await getDoc(doc(f, docPath('transactions/p-0')))).data();
    expect(t.contractActive).toBe(false);
    const co = (await getDoc(doc(f, docPath('')))).data();
    expect(co.nextLoanNo).toBe(6);
  });

  it('events are immutable: replaying an event create again is denied', async () => {
    const step = fixture.steps.find((s) => s.name.startsWith('interestDefer'));
    await assertFails(replay(OWNER, step.batches[0]));
  });
});
