// Sprint 12 (Task 5): replays the EXACT promise / withdrawal maps the Dart
// model writes against the rules.
//
// The maps come from `test/features/promises/s12_promise_rules_fixture_test.dart`
// (`flutter test` regenerates `fixtures/s12_promise_maps.json`). Each step is
// one batch (activity entry + promises doc), replayed in order on one
// company: first as a non-member (denied), for a withdrawal also as a
// collector who is neither the recorder nor an owner (denied), then as the
// recorder (allowed).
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
  serverTimestamp,
  setDoc,
  writeBatch,
} from 'firebase/firestore';

const here = dirname(fileURLToPath(import.meta.url));
const CID = 'S12F';
const fixture = JSON.parse(readFileSync(resolve(here, 'fixtures/s12_promise_maps.json'), 'utf8'));
const OWNER = fixture.ownerUid;
const COLLECTORS = fixture.collectorUids;

/** @type {import('@firebase/rules-unit-testing').RulesTestEnvironment} */
let env;
const as = (uid) => env.authenticatedContext(uid).firestore();
const docPath = (path) => `companies/${CID}/${path}`;

/** Decodes the fixture's tagged values. */
const dec = (v) => {
  if (Array.isArray(v)) return v.map(dec);
  if (v && typeof v === 'object') {
    if (v.__server === true) return serverTimestamp();
    if (Array.isArray(v.__ts)) return new Timestamp(v.__ts[0], v.__ts[1]);
    return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, dec(x)]));
  }
  return v;
};

const replay = (uid, batch) => {
  const f = as(uid);
  const b = writeBatch(f);
  for (const { op, path, data } of batch) {
    expect(op).toBe('set');
    b.set(doc(f, docPath(path)), dec(data));
  }
  return b.commit();
};

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-nordic-s12f',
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
      phoneE164: null, ownerUids: [OWNER], nextLoanNo: 6, createdBy: OWNER,
      createdAt: Timestamp.now(), schemaVersion: 1,
    });
    await setDoc(doc(f, docPath(`members/${OWNER}`)), member(OWNER, 'owner'));
    for (const c of COLLECTORS) await setDoc(doc(f, docPath(`members/${c}`)), member(c, 'collector'));
    for (const c of fixture.contracts) {
      await setDoc(doc(f, docPath(`contracts/${c.id}`)), {
        borrowerId: c.borrowerId, borrowerName: c.borrowerName, loanNo: c.loanNo,
        kind: c.kind, status: 'active', origin: 'standard', sanctionedPaise: 1000000,
        upfrontPaise: 0, netDisbursedPaise: 1000000, installmentPaise: 100000,
        baseInstallmentCount: 10, frequency: 'weekly', firstDueDate: '2026-12-07',
        disbursedOn: '2026-11-30', totalPaidPaise: 0, totalWaivedPaise: 0,
        createdBy: OWNER, createdAt: Timestamp.now(), schemaVersion: 1,
      });
    }
  });
});
afterAll(async () => { await env?.cleanup(); });

describe('Task 5: Dart promise maps × rules (exact maps, in order)', () => {
  it('the fixture covers both types, both roles, and both withdrawal authorities', () => {
    const names = fixture.steps.map((s) => s.name).join('\n');
    for (const k of ['collector records', 'owner records', 'collector withdraws own',
      'owner withdraws the collector', 'other + text', 'with note']) {
      expect(names).toContain(k);
    }
    for (const s of fixture.steps) {
      expect(s.batch).toHaveLength(2);
      const pr = s.batch.find((o) => o.path.startsWith('promises/')).data;
      expect(pr).not.toHaveProperty('id');
      expect(pr).not.toHaveProperty('deviceId');
      expect(pr.recordedAt).toEqual({ __server: true });
    }
  });

  for (const step of fixture.steps) {
    it(`${step.name} (${step.uid === OWNER ? 'owner' : 'collector'})`, async () => {
      const { batch } = step;
      await assertFails(replay('stranger', batch));
      const pr = batch.find((o) => o.path.startsWith('promises/')).data;
      if (pr.type === 'withdrawal') {
        // Neither the recorder nor an owner: the identical batch (re-stamped
        // as theirs) is denied.
        const other = COLLECTORS.find((c) => c !== step.uid);
        const theirs = batch.map((o) => ({
          ...o,
          data: o.path.startsWith('promises/')
            ? { ...o.data, recordedBy: other }
            : { ...o.data, actorUid: other },
        }));
        let target;
        await env.withSecurityRulesDisabled(async (ctx) => {
          target = (await getDoc(doc(ctx.firestore(), docPath(`promises/${pr.withdrawsId}`))))
            .data();
        });
        if (target.recordedBy !== other) await assertFails(replay(other, theirs));
      }
      await assertSucceeds(replay(step.uid, batch));
    });
  }

  it('promises are immutable: replaying a create again is denied', async () => {
    await assertFails(replay(fixture.steps[0].uid, fixture.steps[0].batch));
  });
});
