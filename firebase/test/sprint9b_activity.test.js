// Sprint 9b (Tasks 23–25, 31): `companies/{cid}/activity`, the append-only
// audit feed. Payloads mirror ActivityWriter.toFirestore (nulls omitted,
// recordedAt = serverTimestamp). Run: `npm test` from firebase/.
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
  arrayRemove,
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  increment,
  limit,
  orderBy,
  query,
  runTransaction,
  serverTimestamp,
  setDoc,
  updateDoc,
  where,
  writeBatch,
} from 'firebase/firestore';

const here = dirname(fileURLToPath(import.meta.url));
const CID = 'S9B';
const OTHER = 'S9B-OTHER';
const NEW = '9b9b0000-0000-4000-8000-000000000001';

/** @type {import('@firebase/rules-unit-testing').RulesTestEnvironment} */
let env;
const as = (uid) => (uid == null
  ? env.unauthenticatedContext().firestore()
  : env.authenticatedContext(uid).firestore());
const p = (col, id, cid = CID) => `companies/${cid}/${col}/${id}`;
const act = (id, cid = CID) => `companies/${cid}/activity/${id}`;

// ---------------------------------------------------------------- dates
const DAY = 86400000;
const istToday = () => new Date(Date.now() + 330 * 60000).toISOString().slice(0, 10);
const addDays = (civil, n) => new Date(Date.parse(`${civil}T00:00:00Z`) + n * DAY)
  .toISOString().slice(0, 10);
const T = istToday();
const D = (n) => addDays(T, n);

// ---------------------------------------------------------------- activity
// ActivityWriter drops null fields; `undefined` in an override removes a key.
const omitUndefined = (o) => Object.fromEntries(Object.entries(o).filter(([, v]) => v !== undefined));
export const TYPES = {
  loanCreated: 'loans', loanOnboarded: 'loans', loanRolledOver: 'loans', loanCancelled: 'loans',
  paymentRecorded: 'money', paymentReversed: 'money', waiverRecorded: 'money',
  openingBalanceReversed: 'money', onboardingRepaired: 'money',
  borrowerAdded: 'borrowers', borrowerEdited: 'borrowers', borrowerArchived: 'borrowers',
  installmentRescheduled: 'borrowers',
  companyCreated: 'team', memberJoined: 'team', memberRoleChanged: 'team', memberRemoved: 'team',
  memberLeft: 'team', inviteSent: 'team', inviteRevoked: 'team', companySettingsChanged: 'team',
  // Task 9 (multi-loan payment): any member.
  combinedPaymentRecorded: 'money',
};
const ANY_MEMBER = ['paymentRecorded', 'installmentRescheduled', 'combinedPaymentRecorded'];
const SELF = ['companyCreated', 'memberJoined', 'memberLeft'];
const OWNER_ONLY = Object.keys(TYPES).filter(
  (t) => !ANY_MEMBER.includes(t) && !SELF.includes(t) && t !== 'companySettingsChanged',
);

const activity = (uid, type, over = {}) => omitUndefined({
  type, categories: [TYPES[type]], actorUid: uid, actorName: uid,
  actorRole: uid === 'meena' ? 'collector' : 'owner',
  occurredAt: Timestamp.now(), recordedAt: serverTimestamp(), deviceId: 'dev-1',
  subjectKind: 'contract', subjectId: 'c1', subjectLabel: 'Loan #04 · Anita Sharma',
  contractId: 'c1', borrowerId: 'b1', loanNo: 4, amountPaise: 250000,
  schemaVersion: 1,
  ...over,
});
const addAct = (uid, id, type, over = {}, cid = CID) =>
  setDoc(doc(as(uid), act(id, cid)), activity(uid, type, over));

// ---------------------------------------------------------------- ledger payloads
const INST = 10000;
const N_INST = 366;
const SANCTIONED = INST * N_INST;
const contract = (createdBy, over = {}) => ({
  borrowerId: 'b1', borrowerName: 'Anita Sharma', borrowerPhoneE164: '+919845012890',
  loanNo: 8, purpose: null, status: 'active', origin: 'standard', onboardedOn: null,
  previousRef: null, onboardedPaymentCount: null, onboardedTotalPaise: null,
  sanctionedPaise: SANCTIONED, upfrontMode: 'flat', upfrontInput: 0, upfrontPaise: 0,
  netDisbursedPaise: SANCTIONED, frequency: 'daily', preferredWeekday: null, preferredMonthDay: null,
  installmentPaise: INST, baseInstallmentCount: N_INST, firstDueDate: D(1),
  disbursedOn: T, guarantor: null, notes: null, totalPaidPaise: 0, totalWaivedPaise: 0,
  lastPaymentOn: null, closedAt: null, rolledOverFromContractId: null,
  rolledOverToContractId: null, rolloverSettledPaise: null,
  createdBy, createdAt: Timestamp.now(), updatedAt: Timestamp.now(), schemaVersion: 1,
  ...over,
});
const onboarded = (createdBy, over = {}) => contract(createdBy, {
  origin: 'onboarded', onboardedOn: T, previousRef: 'OLD-1', disbursedOn: D(-400),
  firstDueDate: D(-399), onboardedPaymentCount: 1100, onboardedTotalPaise: SANCTIONED - 1,
  ...over,
});
const installment = (contractId, seq, createdBy, due) => ({
  contractId, borrowerId: 'b1', borrowerName: 'Anita Sharma', loanNo: 8, contractActive: true,
  seq, kind: 'base', dueDate: due, amountDuePaise: INST, rescheduledOutPaise: 0,
  rescheduledToIds: [], rescheduledFromId: null, createdBy, createdAt: Timestamp.now(),
  schemaVersion: 1,
});
const tx = (contractId, recordedBy, over = {}) => ({
  contractId, borrowerId: 'b1', borrowerName: 'Anita Sharma', loanNo: 8, contractActive: true,
  type: 'payment', amountPaise: INST, paidOn: T, mode: 'cash', reference: null, note: null,
  reversesTxId: null, relatedContractId: null, rescheduleInfo: null,
  recordedBy, recordedByName: recordedBy, recordedAt: serverTimestamp(),
  clientRecordedAt: Timestamp.now(), deviceId: 'dev-1', schemaVersion: 1,
  ...over,
});

// ---------------------------------------------------------------- env + seed
beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-nordic-s9b',
    firestore: {
      rules: readFileSync(resolve(here, '../firestore.rules'), 'utf8'),
      host: '127.0.0.1',
      port: 8080,
    },
  });
});
afterAll(async () => { await env?.cleanup(); });

const company = (owners, name = 'Sri Lakshmi Finance') => ({
  name, nameLower: name.toLowerCase(), city: null, phoneE164: null,
  ownerUids: owners, nextLoanNo: 7, createdBy: owners[0], createdAt: Timestamp.now(),
  schemaVersion: 1,
});
const member = (uid, role, over = {}) => ({
  uid, role, displayName: uid, phoneE164: null, status: 'active', inviteCode: null,
  invitedBy: null, joinedAt: Timestamp.now(), schemaVersion: 1, ...over,
});

const seed = () => env.withSecurityRulesDisabled(async (ctx) => {
  const f = ctx.firestore();
  await setDoc(doc(f, `companies/${CID}`), company(['ravi', 'asha']));
  await setDoc(doc(f, p('members', 'ravi')), member('ravi', 'owner'));
  await setDoc(doc(f, p('members', 'asha')), member('asha', 'owner'));
  await setDoc(doc(f, p('members', 'meena')), member('meena', 'collector'));
  await setDoc(doc(f, `users/ravi/memberships/${CID}`), {
    companyId: CID, companyName: 'Sri Lakshmi Finance', role: 'owner',
    joinedAt: Timestamp.now(), schemaVersion: 1,
  });
  // zed owns another company and is not a member of CID.
  await setDoc(doc(f, `companies/${OTHER}`), company(['zed']));
  await setDoc(doc(f, p('members', 'zed', OTHER)), member('zed', 'owner'));
  // One existing entry, for reads / updates / deletes.
  await setDoc(doc(f, act('seeded')), { ...activity('asha', 'loanCreated'), recordedAt: Timestamp.now() });
  // A pending invite into CID.
  await setDoc(doc(f, 'invites/K7Q2MD'), {
    companyId: CID, companyName: 'Sri Lakshmi Finance', companyCity: null, role: 'collector',
    inviteeName: 'Kumar', inviteePhoneE164: '+919845012891', createdBy: 'ravi',
    createdByName: 'ravi', createdAt: Timestamp.now(),
    expiresAt: Timestamp.fromMillis(Date.now() + 6 * DAY), status: 'pending',
    acceptedBy: null, acceptedAt: null, schemaVersion: 1,
  });
});

beforeEach(async () => { await env.clearFirestore(); await seed(); });

// ---------------------------------------------------------------- create matrix
describe('create: every owner-only type × role', () => {
  for (const type of OWNER_ONLY) {
    it(`${type}: owner allowed; collector, non-member, other-company owner, signed-out denied`, async () => {
      await assertSucceeds(addAct('ravi', `o-${type}`, type));
      await assertFails(addAct('meena', `c-${type}`, type));
      await assertFails(addAct('zed', `z-${type}`, type));
      await assertFails(addAct(null, `n-${type}`, type, { actorUid: 'ravi' }));
      // zed may write into their own company only.
      await assertSucceeds(addAct('zed', `zz-${type}`, type, {}, OTHER));
    });
  }
});

describe('create: any-member types (payment, reschedule)', () => {
  for (const type of ANY_MEMBER) {
    it(`${type}: owner and collector allowed; non-member denied`, async () => {
      await assertSucceeds(addAct('ravi', `o-${type}`, type));
      await assertSucceeds(addAct('meena', `c-${type}`, type));
      await assertFails(addAct('zed', `z-${type}`, type));
      await assertFails(addAct(null, `n-${type}`, type, { actorUid: 'meena' }));
    });
  }
  it('a closing payment (categories money + loans) by a collector: allowed', async () => {
    await assertSucceeds(addAct('meena', 'close', 'paymentRecorded', {
      categories: ['money', 'loans'], mode: 'upi', meta: { closesLoan: true, txId: 't1' },
    }));
  });
});

describe('create: self-service team types only inside their flow', () => {
  it('companyCreated / memberJoined / memberLeft on their own are denied, even for an owner', async () => {
    for (const type of SELF) {
      await assertFails(addAct('ravi', `o-${type}`, type, { subjectKind: 'member', subjectId: 'ravi' }));
      await assertFails(addAct('meena', `c-${type}`, type, { subjectKind: 'member', subjectId: 'meena' }));
    }
  });

  it('companyCreated inside the register batch: allowed; into an existing company: denied', async () => {
    const f = as('neha');
    const cid = 'S9B-NEW';
    const b = writeBatch(f);
    b.set(doc(f, `companies/${cid}`), { ...company(['neha'], 'Neha Finance'), nextLoanNo: 0 });
    b.set(doc(f, p('members', 'neha', cid)), member('neha', 'owner'));
    b.set(doc(f, `users/neha/memberships/${cid}`), {
      companyId: cid, companyName: 'Neha Finance', role: 'owner', joinedAt: Timestamp.now(),
      schemaVersion: 1,
    });
    b.set(doc(f, 'user_settings/neha'), { activeCompanyId: cid, updatedAt: serverTimestamp(), schemaVersion: 1 },
      { merge: true });
    b.set(doc(f, act('reg', cid)), activity('neha', 'companyCreated', {
      subjectKind: 'company', subjectId: cid, subjectLabel: 'Neha Finance',
      contractId: undefined, borrowerId: undefined, loanNo: undefined, amountPaise: undefined,
    }));
    await assertSucceeds(b.commit());
    // A stranger cannot add a companyCreated entry to it afterwards.
    await assertFails(addAct('zed', 'reg2', 'companyCreated', { subjectKind: 'company' }, cid));
  });

  it('memberJoined inside the invite-accept transaction: allowed; by an existing member: denied', async () => {
    const f = as('kumar');
    await assertSucceeds(runTransaction(f, async (t) => {
      const inv = await t.get(doc(f, 'invites/K7Q2MD'));
      if (!inv.exists()) throw new Error('no invite');
      t.set(doc(f, p('members', 'kumar')), member('kumar', 'collector', {
        displayName: 'Kumar', inviteCode: 'K7Q2MD', invitedBy: 'ravi',
      }));
      t.set(doc(f, `users/kumar/memberships/${CID}`), {
        companyId: CID, companyName: 'Sri Lakshmi Finance', role: 'collector',
        joinedAt: Timestamp.now(), schemaVersion: 1,
      });
      t.update(doc(f, 'invites/K7Q2MD'), {
        status: 'accepted', acceptedBy: 'kumar', acceptedAt: serverTimestamp(),
      });
      t.set(doc(f, act('joined')), activity('kumar', 'memberJoined', {
        actorRole: 'collector', subjectKind: 'member', subjectId: 'kumar',
        subjectLabel: 'Kumar (collector)', meta: { role: 'collector', inviteCode: 'K7Q2MD' },
      }));
    }));
    await assertFails(addAct('meena', 'joined2', 'memberJoined', { subjectKind: 'member' }));
  });

  it('memberLeft inside the account-exit batch: allowed (collector and co-owner)', async () => {
    for (const [uid, owner] of [['meena', false], ['asha', true]]) {
      const f = as(uid);
      const b = writeBatch(f);
      if (owner) b.update(doc(f, `companies/${CID}`), { ownerUids: arrayRemove(uid) });
      b.delete(doc(f, p('members', uid)));
      b.set(doc(f, act(`left-${uid}`)), activity(uid, 'memberLeft', {
        subjectKind: 'member', subjectId: uid, actorRole: owner ? 'owner' : 'collector',
      }));
      await assertSucceeds(b.commit());
    }
  });
});

describe('create: companySettingsChanged (Task 31, rename)', () => {
  const rename = (uid, { name = 'Sri Lakshmi Capital', changes, companyChange = true } = {}) => {
    const f = as(uid);
    const b = writeBatch(f);
    if (companyChange) {
      b.update(doc(f, `companies/${CID}`), { name, nameLower: name.toLowerCase() });
    }
    b.set(doc(f, act(`ren-${uid}`)), activity(uid, 'companySettingsChanged', {
      subjectKind: 'company', subjectId: CID, subjectLabel: name,
      contractId: undefined, borrowerId: undefined, loanNo: undefined, amountPaise: undefined,
      changes: changes ?? [{ field: 'Company name', before: 'Sri Lakshmi Finance', after: name }],
      meta: { setting: 'name' },
    }));
    return b.commit();
  };
  it('owner: rename + entry in one batch (with own membership refresh): allowed', async () => {
    const f = as('ravi');
    const b = writeBatch(f);
    b.update(doc(f, `companies/${CID}`), { name: 'Sri Lakshmi Capital', nameLower: 'sri lakshmi capital' });
    b.update(doc(f, `users/ravi/memberships/${CID}`), { companyName: 'Sri Lakshmi Capital' });
    b.set(doc(f, act('ren')), activity('ravi', 'companySettingsChanged', {
      subjectKind: 'company', subjectId: CID, subjectLabel: 'Sri Lakshmi Capital',
      changes: [{ field: 'Company name', before: 'Sri Lakshmi Finance', after: 'Sri Lakshmi Capital' }],
    }));
    await assertSucceeds(b.commit());
  });
  it('collector: denied (both the company update and the entry)', async () => {
    await assertFails(rename('meena'));
    await assertFails(updateDoc(doc(as('meena'), `companies/${CID}`), { name: 'Hijacked' }));
  });
  it('entry without the company change in the same batch: denied', async () => {
    await assertFails(rename('ravi', { companyChange: false }));
  });
  it('empty or missing changes: denied', async () => {
    await assertFails(rename('ravi', { changes: [] }));
  });
  it('a 1-character or 81-character name: denied by the company rule', async () => {
    await assertFails(rename('ravi', { name: 'A' }));
    await assertFails(rename('ravi', { name: 'x'.repeat(81) }));
  });
});

// ---------------------------------------------------------------- shape
describe('create: shape checks', () => {
  const bad = (over) => addAct('ravi', 'bad', 'loanCreated', over);
  it('a valid entry passes (control)', async () => {
    await assertSucceeds(bad({}));
  });
  it('forged actorUid: denied', async () => {
    await assertFails(bad({ actorUid: 'asha' }));
  });
  it('forged recordedAt (client time): denied', async () => {
    await assertFails(bad({ recordedAt: Timestamp.now() }));
  });
  it('categories[0] mismatch, unknown category, empty or 3 categories: denied', async () => {
    await assertFails(bad({ categories: ['money'] }));
    await assertFails(bad({ categories: ['loans', 'other'] }));
    await assertFails(bad({ categories: [] }));
    await assertFails(bad({ categories: ['loans', 'money', 'team'] }));
  });
  it('unknown type, unknown key, bad actorRole or subjectKind: denied', async () => {
    await assertFails(bad({ type: 'loanDeleted' }));
    await assertFails(bad({ extra: true }));
    await assertFails(bad({ actorRole: 'admin' }));
    await assertFails(bad({ subjectKind: 'payment' }));
  });
  it('reason: 200 chars allowed; 201, blank or non-string denied', async () => {
    await assertSucceeds(addAct('ravi', 'r200', 'loanCancelled', { reason: 'r'.repeat(200) }));
    await assertFails(bad({ reason: 'r'.repeat(201) }));
    await assertFails(bad({ reason: '   ' }));
    await assertFails(bad({ reason: 5 }));
  });
  it('changes: 12 allowed, 13 denied', async () => {
    const ch = (n) => Array.from({ length: n }, (_, i) => ({ field: `f${i}`, before: 'a', after: 'b' }));
    await assertSucceeds(addAct('ravi', 'c12', 'borrowerEdited', { changes: ch(12) }));
    await assertFails(bad({ changes: ch(13) }));
  });
  it('meta over 12 keys, labels over 80 chars, negative or non-int amount: denied', async () => {
    const meta = Object.fromEntries(Array.from({ length: 13 }, (_, i) => [`k${i}`, i]));
    await assertFails(bad({ meta }));
    await assertFails(bad({ subjectLabel: 'x'.repeat(81) }));
    await assertFails(bad({ actorName: 'x'.repeat(81) }));
    await assertFails(bad({ amountPaise: -1 }));
    await assertFails(bad({ amountPaise: 1.5 }));
  });
  it('occurredAt must be a timestamp', async () => {
    await assertFails(bad({ occurredAt: '2026-11-30' }));
  });
});

// ---------------------------------------------------------------- read
describe('read: owners only', () => {
  const feed = (f, cid = CID) => query(collection(f, `companies/${cid}/activity`),
    orderBy('occurredAt', 'desc'), limit(30));
  it('owner get and list: allowed', async () => {
    await assertSucceeds(getDoc(doc(as('ravi'), act('seeded'))));
    await assertSucceeds(getDocs(feed(as('ravi'))));
    await assertSucceeds(getDocs(query(collection(as('asha'), `companies/${CID}/activity`),
      where('recordedAt', '>', Timestamp.fromMillis(0)), orderBy('recordedAt'), limit(100))));
  });
  it('collector get and list: denied (create-but-not-read)', async () => {
    await assertSucceeds(addAct('meena', 'mine', 'paymentRecorded'));
    await assertFails(getDoc(doc(as('meena'), act('mine'))));
    await assertFails(getDoc(doc(as('meena'), act('seeded'))));
    await assertFails(getDocs(feed(as('meena'))));
  });
  it('non-member, other-company owner and signed-out: denied', async () => {
    await assertFails(getDoc(doc(as('zed'), act('seeded'))));
    await assertFails(getDocs(feed(as('zed'))));
    await assertFails(getDoc(doc(as(null), act('seeded'))));
  });
});

// ---------------------------------------------------------------- immutability
describe('immutable: no update or delete by anyone', () => {
  it('owner (even the actor) cannot update or delete', async () => {
    await assertFails(updateDoc(doc(as('asha'), act('seeded')), { reason: 'edited' }));
    await assertFails(updateDoc(doc(as('ravi'), act('seeded')), { subjectLabel: 'x' }));
    await assertFails(deleteDoc(doc(as('asha'), act('seeded'))));
    await assertFails(deleteDoc(doc(as('ravi'), act('seeded'))));
  });
  it('collector cannot update or delete their own entry', async () => {
    await assertSucceeds(addAct('meena', 'mine', 'paymentRecorded'));
    await assertFails(updateDoc(doc(as('meena'), act('mine')), { amountPaise: 1 }));
    await assertFails(deleteDoc(doc(as('meena'), act('mine'))));
  });
  it('a re-set of an existing id (overwrite) is denied', async () => {
    await assertFails(addAct('asha', 'seeded', 'loanCreated'));
  });
});

// ---------------------------------------------------------------- full-size batches
describe('full-size batches carry the activity doc', () => {
  it('daily-loan create: contract + 366 inst + disbursement + nextLoanNo + activity = 370 ops', async () => {
    const f = as('ravi');
    const b = writeBatch(f);
    b.set(doc(f, p('contracts', NEW)), contract('ravi'));
    for (let seq = 1; seq <= N_INST; seq++) {
      b.set(doc(f, p('installments', `${NEW}-i${seq}`)), installment(NEW, seq, 'ravi', D(seq)));
    }
    b.set(doc(f, p('transactions', `${NEW}-d`)), tx(NEW, 'ravi', { type: 'disbursement', amountPaise: SANCTIONED, mode: null }));
    b.update(doc(f, `companies/${CID}`), { nextLoanNo: increment(1) });
    b.set(doc(f, act('create-370')), activity('ravi', 'loanCreated', { contractId: NEW, subjectId: NEW, loanNo: 8 }));
    await assertSucceeds(b.commit());
  });

  it('onboarding batch 1 at the 450-op cap: 366 inst + 3 + 80 payments + activity', async () => {
    const f = as('ravi');
    const b = writeBatch(f);
    const k = 80;
    b.set(doc(f, p('contracts', NEW)), {
      ...onboarded('ravi', { lastPaymentOn: addDays(D(-399), k - 1) }),
      totalPaidPaise: increment(k * INST),
    });
    for (let seq = 1; seq <= N_INST; seq++) {
      b.set(doc(f, p('installments', `${NEW}-i${seq}`)), installment(NEW, seq, 'ravi', addDays(D(-399), seq - 1)));
    }
    const onb = { origin: 'onboarding', openingBalance: false };
    b.set(doc(f, p('transactions', `${NEW}-d`)), tx(NEW, 'ravi', {
      ...onb, type: 'disbursement', amountPaise: SANCTIONED, paidOn: D(-400), mode: null,
    }));
    b.update(doc(f, `companies/${CID}`), { nextLoanNo: increment(1) });
    for (let i = 1; i <= k; i++) {
      b.set(doc(f, p('transactions', `${NEW}-p${i}`)), tx(NEW, 'ravi', { ...onb, paidOn: addDays(D(-399), i - 1) }));
    }
    b.set(doc(f, act('onb-450')), activity('ravi', 'loanOnboarded', {
      contractId: NEW, subjectId: NEW, meta: { paymentCount: k, onboardedTotalPaise: k * INST },
    }));
    // 1 + 366 + 1 + 1 + 80 + 1 = 450
    await assertSucceeds(b.commit());
  });

  it('a collector payment batch with its activity doc: allowed; a collector cancel entry with it: denied', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), p('contracts', 'c1')), contract('ravi', { baseInstallmentCount: 3 }));
    });
    const f = as('meena');
    const pay = writeBatch(f);
    pay.set(doc(f, p('transactions', 'pay-1')), tx('c1', 'meena'));
    pay.set(doc(f, act('pay-1')), activity('meena', 'paymentRecorded', { mode: 'cash' }));
    pay.update(doc(f, p('contracts', 'c1')), {
      totalPaidPaise: increment(INST), lastPaymentOn: T, updatedAt: Timestamp.now(),
    });
    await assertSucceeds(pay.commit());
    // The whole batch fails when its activity doc is denied (atomic).
    const bad = writeBatch(f);
    bad.set(doc(f, p('transactions', 'pay-2')), tx('c1', 'meena'));
    bad.set(doc(f, act('pay-2')), activity('meena', 'loanCancelled', { reason: 'x' }));
    await assertFails(bad.commit());
    const after = await env.withSecurityRulesDisabled(async (ctx) =>
      (await getDoc(doc(ctx.firestore(), p('transactions', 'pay-2')))).exists());
    if (after) throw new Error('pay-2 must not exist');
  });
});
