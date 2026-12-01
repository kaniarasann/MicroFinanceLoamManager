// Tester, Sprint 9b: independent checks on the activity rules, from the
// app's real payload shapes (ActivityWriter: nulls dropped, recordedAt =
// serverTimestamp). Cases the dev suite does not cover: an owner-invite
// accept, a late offline sync, a removed collector, cross-company writes,
// and a forged actorRole. Own emulator project id. Run: `npm test`.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, resolve } from 'node:path';
import { afterAll, beforeAll, beforeEach, describe, it } from 'vitest';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  Timestamp,
  arrayUnion,
  collection,
  doc,
  getDocs,
  query,
  runTransaction,
  serverTimestamp,
  setDoc,
  where,
  writeBatch,
} from 'firebase/firestore';

const here = dirname(fileURLToPath(import.meta.url));
const CID = 'T9B';
const OTHER = 'T9B-OTHER';
const DAY = 86400000;

/** @type {import('@firebase/rules-unit-testing').RulesTestEnvironment} */
let env;
const as = (uid) => env.authenticatedContext(uid).firestore();
const act = (id, cid = CID) => `companies/${cid}/activity/${id}`;

const entry = (uid, type, category, over = {}) => ({
  type, categories: [category], actorUid: uid, actorName: uid, actorRole: 'owner',
  occurredAt: Timestamp.now(), recordedAt: serverTimestamp(), deviceId: 'dev-1',
  subjectKind: 'member', subjectId: uid, subjectLabel: `${uid} (owner)`, schemaVersion: 1,
  ...over,
});

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-nordic-tester-s9b',
    firestore: {
      rules: readFileSync(resolve(here, '../firestore.rules'), 'utf8'),
      host: '127.0.0.1',
      port: 8080,
    },
  });
});
afterAll(async () => { await env?.cleanup(); });

const member = (uid, role, over = {}) => ({
  uid, role, displayName: uid, phoneE164: null, status: 'active', inviteCode: null,
  invitedBy: null, joinedAt: Timestamp.now(), schemaVersion: 1, ...over,
});
const company = (owners) => ({
  name: 'Tester Finance', nameLower: 'tester finance', city: null, phoneE164: null,
  ownerUids: owners, nextLoanNo: 1, createdBy: owners[0], createdAt: Timestamp.now(),
  schemaVersion: 1,
});

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const f = ctx.firestore();
    await setDoc(doc(f, `companies/${CID}`), company(['ravi']));
    await setDoc(doc(f, `companies/${CID}/members/ravi`), member('ravi', 'owner'));
    await setDoc(doc(f, `companies/${CID}/members/meena`), member('meena', 'collector'));
    await setDoc(doc(f, `companies/${OTHER}`), company(['zed']));
    await setDoc(doc(f, `companies/${OTHER}/members/zed`), member('zed', 'owner'));
    await setDoc(doc(f, 'invites/OWN234'), {
      companyId: CID, companyName: 'Tester Finance', companyCity: null, role: 'owner',
      inviteeName: 'Asha', inviteePhoneE164: '+919845012891', createdBy: 'ravi',
      createdByName: 'ravi', createdAt: Timestamp.now(),
      expiresAt: Timestamp.fromMillis(Date.now() + 6 * DAY), status: 'pending',
      acceptedBy: null, acceptedAt: null, schemaVersion: 1,
    });
  });
});

describe('Tester 9b: integration shapes', () => {
  it('T1 owner-invite accept: member + membership + invite + ownerUids + memberJoined in one transaction', async () => {
    const f = as('asha');
    await assertSucceeds(runTransaction(f, async (t) => {
      await t.get(doc(f, 'invites/OWN234'));
      t.set(doc(f, `companies/${CID}/members/asha`), member('asha', 'owner', {
        displayName: 'Asha', inviteCode: 'OWN234', invitedBy: 'ravi',
      }));
      t.set(doc(f, `users/asha/memberships/${CID}`), {
        companyId: CID, companyName: 'Tester Finance', role: 'owner',
        joinedAt: Timestamp.now(), schemaVersion: 1,
      });
      t.update(doc(f, 'invites/OWN234'), {
        status: 'accepted', acceptedBy: 'asha', acceptedAt: serverTimestamp(),
      });
      t.update(doc(f, `companies/${CID}`), { ownerUids: arrayUnion('asha') });
      t.set(doc(f, act('joined-asha')), entry('asha', 'memberJoined', 'team', {
        actorName: 'Asha', subjectLabel: 'Asha (owner)', meta: { role: 'owner', inviteCode: 'OWN234' },
      }));
    }));
  });

  it('T2 a late offline sync: occurredAt days before recordedAt is allowed', async () => {
    await assertSucceeds(setDoc(doc(as('meena'), act('late')), entry('meena', 'paymentRecorded', 'money', {
      actorRole: 'collector', occurredAt: Timestamp.fromMillis(Date.now() - 3 * DAY),
      subjectKind: 'contract', subjectId: 'c1', subjectLabel: 'Loan #01 · A', amountPaise: 1000, mode: 'cash',
    })));
  });

  it('T3 a removed collector can no longer write a payment entry', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const { deleteDoc } = await import('firebase/firestore');
      await deleteDoc(doc(ctx.firestore(), `companies/${CID}/members/meena`));
    });
    await assertFails(setDoc(doc(as('meena'), act('gone')), entry('meena', 'paymentRecorded', 'money', {
      actorRole: 'collector', subjectKind: 'contract', subjectId: 'c1', subjectLabel: 'x',
    })));
  });

  it('T4 an owner of another company cannot write into this feed, even with a self type', async () => {
    await assertFails(setDoc(doc(as('zed'), act('x')), entry('zed', 'borrowerAdded', 'borrowers', {
      subjectKind: 'borrower', subjectId: 'b1', subjectLabel: 'B',
    })));
    await assertFails(setDoc(doc(as('zed'), act('y')), entry('zed', 'memberLeft', 'team')));
  });

  it('T5 a collector claiming actorRole "owner" still cannot write an owner type', async () => {
    await assertFails(setDoc(doc(as('meena'), act('forged')), entry('meena', 'loanCancelled', 'loans', {
      actorRole: 'owner', reason: 'x', subjectKind: 'contract', subjectId: 'c1', subjectLabel: 'x',
    })));
  });

  it('T6 a collector query filtered to their own entries is still denied', async () => {
    await assertFails(getDocs(query(collection(as('meena'), `companies/${CID}/activity`),
      where('actorUid', '==', 'meena'))));
  });

  it('T7 sole owner closing the company (account deletion) must not write memberLeft', async () => {
    // The app writes none for `close`; the rules would also refuse it
    // after the member doc is gone only if the batch is the close batch.
    const f = as('zed');
    const b = writeBatch(f);
    b.update(doc(f, `companies/${OTHER}`), { ownerUids: [], closedAt: serverTimestamp(), closedBy: 'zed' });
    b.delete(doc(f, `companies/${OTHER}/members/zed`));
    await assertSucceeds(b.commit());
    // Afterwards nobody can add to the closed company's feed.
    await assertFails(setDoc(doc(as('zed'), act('after', OTHER)), entry('zed', 'memberLeft', 'team')));
  });

  it('T8 companySettingsChanged riding on a nextLoanNo-only change is accepted only for an owner (documented loose check)', async () => {
    const f = as('ravi');
    const { increment } = await import('firebase/firestore');
    const b = writeBatch(f);
    b.update(doc(f, `companies/${CID}`), { nextLoanNo: increment(1) });
    b.set(doc(f, act('loose')), entry('ravi', 'companySettingsChanged', 'team', {
      subjectKind: 'company', subjectId: CID, subjectLabel: 'Tester Finance',
      changes: [{ field: 'Company name', before: 'a', after: 'b' }],
    }));
    await assertSucceeds(b.commit());
  });
});
