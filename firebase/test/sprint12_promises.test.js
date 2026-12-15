// Sprint 12 (Task 5): promise to pay.
// - `companies/{cid}/promises`: any member creates (owner or collector), with
//   a per-type shape (promise | withdrawal), one activity entry named by
//   `activityId` in the same batch, withdrawal only by the recorder or an
//   owner; read by members; never updated or deleted;
// - activity: `promiseRecorded` / `promiseWithdrawn` (money, any member).
// The 7-day window and "one open promise" are client-side only (not here).
// Run: `npm test` from firebase/.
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
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  orderBy,
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
  where,
  writeBatch,
} from 'firebase/firestore';

const here = dirname(fileURLToPath(import.meta.url));
const CID = 'S12';
const OTHER = 'S12-OTHER';

/** @type {import('@firebase/rules-unit-testing').RulesTestEnvironment} */
let env;
const as = (uid) => (uid == null
  ? env.unauthenticatedContext().firestore()
  : env.authenticatedContext(uid).firestore());
const p = (col, id, cid = CID) => `companies/${cid}/${col}/${id}`;

// `undefined` in an override removes a key (writers drop nulls).
const omitUndefined = (o) => Object.fromEntries(Object.entries(o).filter(([, v]) => v !== undefined));

// Roles: ravi owner; meena and suresh collectors; zed owns OTHER only.
const ROLE = { ravi: 'owner', meena: 'collector', suresh: 'collector', zed: 'owner' };

// ---------------------------------------------------------------- docs
const contract = (over = {}) => ({
  borrowerId: 'b1', borrowerName: 'Anita Sharma', borrowerPhoneE164: '+919845012890',
  loanNo: 4, purpose: null, status: 'active', origin: 'standard',
  sanctionedPaise: 3000000, upfrontMode: 'flat', upfrontInput: 0, upfrontPaise: 0,
  netDisbursedPaise: 3000000, frequency: 'weekly', preferredWeekday: 2, preferredMonthDay: null,
  installmentPaise: 300000, baseInstallmentCount: 10, firstDueDate: '2026-12-08',
  disbursedOn: '2026-12-01', totalPaidPaise: 0, totalWaivedPaise: 0,
  createdBy: 'ravi', createdAt: Timestamp.now(), schemaVersion: 1,
  ...over,
});

const PROMISE = {
  type: 'promise', contractId: 'c1', borrowerId: 'b1', loanNo: 4,
  promisedOn: '2026-12-16', amountPaise: 350000, reasonCode: 'notHome',
  recordedOnDate: '2026-12-14',
};
const promise = (uid, activityId, over = {}) => omitUndefined({
  ...PROMISE, activityId,
  recordedBy: uid, recordedByName: uid, recordedAt: serverTimestamp(),
  clientRecordedAt: Timestamp.now(), schemaVersion: 1,
  ...over,
});
const withdrawal = (uid, activityId, over = {}) => omitUndefined({
  type: 'withdrawal', contractId: 'c1', borrowerId: 'b1', loanNo: 4,
  recordedOnDate: '2026-12-14', withdrawsId: 'seed-meena', activityId,
  recordedBy: uid, recordedByName: uid, recordedAt: serverTimestamp(),
  clientRecordedAt: Timestamp.now(), schemaVersion: 1,
  ...over,
});
const activity = (uid, type, over = {}) => omitUndefined({
  type, categories: ['money'], actorUid: uid, actorName: uid,
  actorRole: ROLE[uid] ?? 'owner',
  occurredAt: Timestamp.now(), recordedAt: serverTimestamp(), deviceId: 'dev-1',
  subjectKind: 'contract', subjectId: 'c1', subjectLabel: 'Loan #04 · Anita Sharma',
  contractId: 'c1', borrowerId: 'b1', loanNo: 4, amountPaise: 350000,
  meta: { promiseId: 'x', promisedOn: '2026-12-16', reasonCode: 'notHome' },
  schemaVersion: 1,
  ...over,
});

/**
 * One batch: the activity (unless `noActivity`) and the promise doc naming
 * it. `kind` is 'promise' or 'withdrawal'; `pr` overrides the promise doc,
 * `act` the activity.
 */
const write = (uid, id, kind, { pr = {}, act = {}, noActivity = false, cid = CID } = {}) => {
  const f = as(uid);
  const b = writeBatch(f);
  const actId = `a-${id}`;
  const actType = kind === 'promise' ? 'promiseRecorded' : 'promiseWithdrawn';
  if (!noActivity) b.set(doc(f, p('activity', actId, cid)), activity(uid, actType, act));
  const data = kind === 'promise' ? promise(uid, actId, pr) : withdrawal(uid, actId, pr);
  b.set(doc(f, p('promises', id, cid)), data);
  return b.commit();
};

// ---------------------------------------------------------------- env + seed
beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-nordic-s12',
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
  ownerUids: owners, nextLoanNo: 9, createdBy: owners[0], createdAt: Timestamp.now(),
  schemaVersion: 1,
});
const member = (uid, role) => ({
  uid, role, displayName: uid, phoneE164: null, status: 'active', inviteCode: null,
  invitedBy: null, joinedAt: Timestamp.now(), schemaVersion: 1,
});
const stored = (o) => ({ ...o, recordedAt: Timestamp.now() });

const seed = () => env.withSecurityRulesDisabled(async (ctx) => {
  const f = ctx.firestore();
  await setDoc(doc(f, `companies/${CID}`), company(['ravi']));
  await setDoc(doc(f, p('members', 'ravi')), member('ravi', 'owner'));
  await setDoc(doc(f, p('members', 'meena')), member('meena', 'collector'));
  await setDoc(doc(f, p('members', 'suresh')), member('suresh', 'collector'));
  await setDoc(doc(f, `companies/${OTHER}`), company(['zed'], 'Zed Finance'));
  await setDoc(doc(f, p('members', 'zed', OTHER)), member('zed', 'owner'));
  // c1 active upfront (b1, #4); ci active interest (b2, #5); closed /
  // rolled-over / cancelled loans of b1.
  await setDoc(doc(f, p('contracts', 'c1')), contract());
  await setDoc(doc(f, p('contracts', 'ci')), contract({
    borrowerId: 'b2', loanNo: 5, kind: 'interest', interestRateBps: 200,
    repaymentStyle: 'openEnded', baseInstallmentCount: 0,
  }));
  for (const [id, status, loanNo] of [['cc', 'closed', 1], ['cr', 'rolledOver', 2],
    ['cx', 'cancelled', 3]]) {
    await setDoc(doc(f, p('contracts', id)), contract({ status, loanNo }));
  }
  await setDoc(doc(f, p('contracts', 'c1', OTHER)), contract({ createdBy: 'zed' }));
  // Existing promises on c1: by meena, by ravi; one on ci by meena; and a
  // withdrawal (cannot itself be withdrawn).
  await setDoc(doc(f, p('promises', 'seed-meena')), stored(promise('meena', 'a-s1')));
  await setDoc(doc(f, p('promises', 'seed-ravi')), stored(promise('ravi', 'a-s2')));
  await setDoc(doc(f, p('promises', 'seed-ci')), stored(promise('meena', 'a-s3', {
    contractId: 'ci', borrowerId: 'b2', loanNo: 5,
  })));
  await setDoc(doc(f, p('promises', 'seed-wd')), stored(withdrawal('meena', 'a-s4', {
    withdrawsId: 'seed-ravi',
  })));
  await setDoc(doc(f, p('promises', 'seed-meena', OTHER)), stored(promise('zed', 'a-s5')));
  // A pre-existing activity entry (cannot be reused by a new promise).
  await setDoc(doc(f, p('activity', 'old-act')), stored(activity('ravi', 'promiseRecorded')));
});

beforeEach(async () => { await env.clearFirestore(); await seed(); });

// ================================================================ create × role
describe('promises create: role × type', () => {
  it('promise: owner and collectors allowed; non-member and signed-out denied', async () => {
    await assertSucceeds(write('ravi', 'o1', 'promise'));
    await assertSucceeds(write('meena', 'm1', 'promise'));
    await assertSucceeds(write('suresh', 's1', 'promise', {
      pr: { contractId: 'ci', borrowerId: 'b2', loanNo: 5 },
      act: { contractId: 'ci', borrowerId: 'b2', loanNo: 5, subjectId: 'ci' },
    }));
    await assertFails(write('zed', 'z1', 'promise'));
    await assertFails(write(null, 'n1', 'promise', {
      pr: { recordedBy: 'ravi' }, act: { actorUid: 'ravi' },
    }));
  });

  it('every reason code is accepted', async () => {
    for (const code of ['notHome', 'paymentDelayed', 'sickEmergency', 'travelling']) {
      await assertSucceeds(write('meena', `r-${code}`, 'promise', { pr: { reasonCode: code } }));
    }
    await assertSucceeds(write('meena', 'r-other', 'promise', {
      pr: { reasonCode: 'other', reasonText: 'Shop closed' },
    }));
  });

  it('withdrawal: recorder (collector) allowed; another collector denied; owner allowed', async () => {
    await assertFails(write('suresh', 'w-s', 'withdrawal'));
    await assertSucceeds(write('meena', 'w-m', 'withdrawal'));
    // The owner may withdraw a collector's promise (and a second withdrawal
    // of the same promise is not blocked by the rules).
    await assertSucceeds(write('ravi', 'w-r', 'withdrawal'));
  });

  it('withdrawal: a collector cannot withdraw the owner\'s promise', async () => {
    await assertFails(write('meena', 'w-m2', 'withdrawal', { pr: { withdrawsId: 'seed-ravi' } }));
    await assertSucceeds(write('ravi', 'w-r2', 'withdrawal', { pr: { withdrawsId: 'seed-ravi' } }));
  });

  it('withdrawal: non-member and signed-out denied', async () => {
    await assertFails(write('zed', 'w-z', 'withdrawal'));
    await assertFails(write(null, 'w-n', 'withdrawal', {
      pr: { recordedBy: 'meena' }, act: { actorUid: 'meena' },
    }));
  });

  it('an owner of another company writes into their own, not this one', async () => {
    await assertFails(write('zed', 'z2', 'promise'));
    await assertSucceeds(write('zed', 'z3', 'promise', { cid: OTHER }));
    await assertSucceeds(write('zed', 'z4', 'withdrawal', { cid: OTHER }));
  });

  it('a closed company is inert', async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await updateDoc(doc(ctx.firestore(), `companies/${CID}`), { closedAt: Timestamp.now() });
    });
    await assertFails(write('ravi', 'cl1', 'promise'));
    await assertFails(write('meena', 'cl2', 'withdrawal'));
  });
});

// ================================================================ promise shape
describe('promises create: promise shape', () => {
  const bad = {
    'promisedOn missing': { promisedOn: undefined },
    'promisedOn not a date': { promisedOn: '16-12-2026' },
    'promisedOn a timestamp': { promisedOn: Timestamp.now() },
    'amountPaise missing': { amountPaise: undefined },
    'amountPaise 0': { amountPaise: 0 },
    'amountPaise negative': { amountPaise: -100 },
    'amountPaise a float': { amountPaise: 3500.5 },
    'amountPaise a string': { amountPaise: '350000' },
    'reasonCode missing': { reasonCode: undefined },
    'reasonCode unknown': { reasonCode: 'NOT_HOME' },
    'reasonCode other without text': { reasonCode: 'other' },
    'reasonCode other with blank text': { reasonCode: 'other', reasonText: '   ' },
    'reasonText over 200': { reasonText: 'x'.repeat(201) },
    'reasonText blank': { reasonText: '  ' },
    'reasonText not a string': { reasonText: 42 },
    'recordedOnDate missing': { recordedOnDate: undefined },
    'recordedOnDate not a date': { recordedOnDate: '2026/12/14' },
    'contractId missing': { contractId: undefined },
    'contractId unknown': { contractId: 'nope' },
    'contractId not a string': { contractId: 7 },
    'borrowerId not the loan\'s': { borrowerId: 'b2' },
    'borrowerId missing': { borrowerId: undefined },
    'loanNo not the loan\'s': { loanNo: 5 },
    'loanNo a string': { loanNo: '4' },
    'loanNo missing': { loanNo: undefined },
    'withdrawsId on a promise': { withdrawsId: 'seed-meena' },
    'note on a promise': { note: 'hi' },
    'type unknown': { type: 'promised' },
    'type missing': { type: undefined },
    'extra key': { deviceId: 'dev-1' },
    'id key': { id: 'x' },
    'recordedBy someone else': { recordedBy: 'ravi' },
    'recordedBy missing': { recordedBy: undefined },
    'recordedAt client time': { recordedAt: Timestamp.now() },
    'recordedAt missing': { recordedAt: undefined },
    'recordedByName over 80': { recordedByName: 'x'.repeat(81) },
    'recordedByName missing': { recordedByName: undefined },
    'clientRecordedAt a string': { clientRecordedAt: '2026-12-14T05:30:00Z' },
    'clientRecordedAt missing': { clientRecordedAt: undefined },
    'schemaVersion 2': { schemaVersion: 2 },
    'schemaVersion missing': { schemaVersion: undefined },
    'activityId empty': { activityId: '' },
  };
  for (const [name, pr] of Object.entries(bad)) {
    it(`denied: ${name}`, async () => {
      await assertFails(write('meena', 'bad', 'promise', { pr }));
    });
  }

  it('reasonText: exactly 200 allowed; optional for a quick pick; explicit null allowed', async () => {
    await assertSucceeds(write('meena', 't1', 'promise', { pr: { reasonText: 'x'.repeat(200) } }));
    await assertSucceeds(write('meena', 't2', 'promise', {
      pr: { reasonCode: 'other', reasonText: 'y'.repeat(200) },
    }));
    await assertSucceeds(write('meena', 't3', 'promise', { pr: { reasonText: null } }));
  });

  it('the loan must be active (closed, rolled over, cancelled denied)', async () => {
    for (const [id, loanNo] of [['cc', 1], ['cr', 2], ['cx', 3]]) {
      await assertFails(write('ravi', `in-${id}`, 'promise', {
        pr: { contractId: id, loanNo }, act: { contractId: id },
      }));
    }
  });

  it('the 7-day window is not a rule: a date months away is accepted', async () => {
    await assertSucceeds(write('meena', 'far', 'promise', { pr: { promisedOn: '2027-06-30' } }));
  });

  it('a contract of another company is not found here', async () => {
    // c1 exists in OTHER and here; a loan only in OTHER does not exist here.
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), p('contracts', 'only-other', OTHER)), contract());
    });
    await assertFails(write('ravi', 'oo', 'promise', {
      pr: { contractId: 'only-other' }, act: { contractId: 'only-other' },
    }));
  });
});

// ================================================================ withdrawal shape
describe('promises create: withdrawal shape and target', () => {
  const bad = {
    'withdrawsId missing': { withdrawsId: undefined },
    'withdrawsId unknown': { withdrawsId: 'nope' },
    'withdrawsId not a string': { withdrawsId: 7 },
    'target is a withdrawal': { withdrawsId: 'seed-wd' },
    'target on another loan': {
      withdrawsId: 'seed-ci', contractId: 'c1', borrowerId: 'b1', loanNo: 4,
    },
    'contractId differs from the target': { contractId: 'ci' },
    'borrowerId differs from the target': { borrowerId: 'b2' },
    'loanNo differs from the target': { loanNo: 5 },
    'note over 200': { note: 'x'.repeat(201) },
    'note blank': { note: '   ' },
    'note not a string': { note: 3 },
    'promisedOn on a withdrawal': { promisedOn: '2026-12-16' },
    'amountPaise on a withdrawal': { amountPaise: 100 },
    'reasonCode on a withdrawal': { reasonCode: 'notHome' },
    'reasonText on a withdrawal': { reasonText: 'x' },
    'recordedOnDate missing': { recordedOnDate: undefined },
    'extra key': { deviceId: 'dev-1' },
    'recordedBy someone else': { recordedBy: 'ravi' },
    'recordedAt client time': { recordedAt: Timestamp.now() },
    'schemaVersion 0': { schemaVersion: 0 },
  };
  for (const [name, pr] of Object.entries(bad)) {
    it(`denied: ${name}`, async () => {
      await assertFails(write('meena', 'bad', 'withdrawal', { pr }));
    });
  }

  it('the matching withdrawal of the ci promise is allowed; note of 200 and null allowed', async () => {
    await assertSucceeds(write('meena', 'w-ci', 'withdrawal', {
      pr: { withdrawsId: 'seed-ci', contractId: 'ci', borrowerId: 'b2', loanNo: 5,
        note: 'x'.repeat(200) },
      act: { contractId: 'ci' },
    }));
    await assertSucceeds(write('meena', 'w-null', 'withdrawal', { pr: { note: null } }));
  });

  it('a target in another company is not found here', async () => {
    // seed-meena exists in OTHER (by zed); here it is meena's. zed cannot
    // reach this company's promise through his own.
    await assertFails(write('zed', 'w-x', 'withdrawal'));
  });
});

// ================================================================ activity pairing
describe('promises create: the paired activity entry', () => {
  for (const kind of ['promise', 'withdrawal']) {
    it(`${kind}: no activity in the batch → denied`, async () => {
      await assertFails(write('meena', `na-${kind}`, kind, { noActivity: true }));
    });

    it(`${kind}: activity of the wrong type → denied`, async () => {
      const wrong = kind === 'promise' ? 'promiseWithdrawn' : 'promiseRecorded';
      await assertFails(write('meena', `wt-${kind}`, kind, { act: { type: wrong } }));
      await assertFails(write('meena', `wp-${kind}`, kind, { act: { type: 'paymentRecorded' } }));
    });

    it(`${kind}: activity on another contract → denied`, async () => {
      await assertFails(write('meena', `wc-${kind}`, kind, { act: { contractId: 'ci' } }));
    });

    it(`${kind}: an existing activity entry cannot be reused`, async () => {
      const f = as('meena');
      const data = kind === 'promise'
        ? promise('meena', 'old-act')
        : withdrawal('meena', 'old-act');
      await assertFails(setDoc(doc(f, p('promises', `reuse-${kind}`)), data));
    });

    it(`${kind}: an invalid activity entry fails the whole batch`, async () => {
      await assertFails(write('meena', `ia-${kind}`, kind, { act: { categories: ['loans'] } }));
      await assertFails(write('meena', `ib-${kind}`, kind, { act: { actorUid: 'ravi' } }));
    });
  }
});

// ================================================================ activity types
describe('activity: promiseRecorded / promiseWithdrawn', () => {
  for (const type of ['promiseRecorded', 'promiseWithdrawn']) {
    it(`${type}: owner and collector create; non-member and signed-out denied`, async () => {
      for (const uid of ['ravi', 'meena']) {
        await assertSucceeds(setDoc(doc(as(uid), p('activity', `${type}-${uid}`)),
          activity(uid, type)));
      }
      await assertFails(setDoc(doc(as('zed'), p('activity', `${type}-zed`)), activity('zed', type)));
      await assertFails(setDoc(doc(as(null), p('activity', `${type}-n`)), activity('ravi', type)));
    });

    it(`${type}: primary category must be money`, async () => {
      await assertFails(setDoc(doc(as('meena'), p('activity', `${type}-cat`)),
        activity('meena', type, { categories: ['loans'] })));
      await assertSucceeds(setDoc(doc(as('meena'), p('activity', `${type}-cat2`)),
        activity('meena', type, { categories: ['money', 'loans'] })));
    });

    it(`${type}: collectors still cannot read the feed; owners can`, async () => {
      await assertFails(getDoc(doc(as('meena'), p('activity', 'old-act'))));
      await assertSucceeds(getDoc(doc(as('ravi'), p('activity', 'old-act'))));
    });

    it(`${type}: immutable`, async () => {
      for (const uid of ['ravi', 'meena']) {
        await assertFails(updateDoc(doc(as(uid), p('activity', 'old-act')), { actorName: 'x' }));
        await assertFails(deleteDoc(doc(as(uid), p('activity', 'old-act'))));
      }
    });
  }
});

// ================================================================ read
describe('promises read', () => {
  it('owner and collectors get and list (by contract, by recordedOnDate)', async () => {
    for (const uid of ['ravi', 'meena', 'suresh']) {
      await assertSucceeds(getDoc(doc(as(uid), p('promises', 'seed-meena'))));
      await assertSucceeds(getDocs(query(collection(as(uid), `companies/${CID}/promises`),
        where('contractId', '==', 'c1'))));
      await assertSucceeds(getDocs(query(collection(as(uid), `companies/${CID}/promises`),
        where('recordedOnDate', '>=', '2026-01-01'), orderBy('recordedOnDate'))));
    }
  });

  it('non-member and signed-out denied', async () => {
    for (const uid of ['zed', null]) {
      await assertFails(getDoc(doc(as(uid), p('promises', 'seed-meena'))));
      await assertFails(getDocs(collection(as(uid), `companies/${CID}/promises`)));
    }
  });
});

// ================================================================ immutable
describe('promises update / delete', () => {
  for (const uid of ['ravi', 'meena', 'suresh', 'zed', null]) {
    it(`${uid ?? 'signed-out'}: update and delete denied`, async () => {
      for (const id of ['seed-meena', 'seed-wd']) {
        await assertFails(updateDoc(doc(as(uid), p('promises', id)), { amountPaise: 1 }));
        await assertFails(updateDoc(doc(as(uid), p('promises', id)), { note: 'x' }));
        await assertFails(deleteDoc(doc(as(uid), p('promises', id))));
      }
    });
  }

  it('re-creating over an existing promise id (set) is an update → denied', async () => {
    await assertFails(setDoc(doc(as('meena'), p('promises', 'seed-meena')),
      promise('meena', 'a-again')));
  });
});
