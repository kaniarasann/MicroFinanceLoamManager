// Sprint 11 (Task 46): interest loans, Phase 1.
// - contracts create: the `kind == 'interest'` branch and the new
//   frequencies (`semimonthly`, `custom`) on both branches;
// - contracts update: kind / initial terms immutable, payments any member;
// - `companies/{cid}/contractEvents`: owner only, immutable, one activity
//   entry (named by `activityId`) in the same batch;
// - activity: the 4 new owner-only types.
// Run: `npm test` from firebase/.
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, resolve } from 'node:path';
import { afterAll, beforeAll, beforeEach, describe, expect, it } from 'vitest';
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
  increment,
  orderBy,
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
  where,
  writeBatch,
} from 'firebase/firestore';

const here = dirname(fileURLToPath(import.meta.url));
const CID = 'S11';
const OTHER = 'S11-OTHER';

/** @type {import('@firebase/rules-unit-testing').RulesTestEnvironment} */
let env;
const as = (uid) => (uid == null
  ? env.unauthenticatedContext().firestore()
  : env.authenticatedContext(uid).firestore());
const p = (col, id, cid = CID) => `companies/${cid}/${col}/${id}`;

// ---------------------------------------------------------------- dates
const DAY = 86400000;
const istToday = () => new Date(Date.now() + 330 * 60000).toISOString().slice(0, 10);
const addDays = (civil, n) => new Date(Date.parse(`${civil}T00:00:00Z`) + n * DAY)
  .toISOString().slice(0, 10);
const T = istToday();
const D = (n) => addDays(T, n);

// `undefined` in an override removes a key (writers drop nulls).
const omitUndefined = (o) => Object.fromEntries(Object.entries(o).filter(([, v]) => v !== undefined));

// ---------------------------------------------------------------- contracts
const contract = (createdBy, over = {}) => omitUndefined({
  borrowerId: 'b1', borrowerName: 'Anita Sharma', borrowerPhoneE164: '+919845012890',
  loanNo: 8, purpose: null, status: 'active', origin: 'standard', onboardedOn: null,
  previousRef: null, onboardedPaymentCount: null, onboardedTotalPaise: null,
  sanctionedPaise: 3000000, upfrontMode: 'flat', upfrontInput: 0, upfrontPaise: 0,
  netDisbursedPaise: 3000000, frequency: 'weekly', preferredWeekday: 2, preferredMonthDay: null,
  installmentPaise: 300000, baseInstallmentCount: 10, firstDueDate: D(7),
  disbursedOn: T, guarantor: null, notes: null, totalPaidPaise: 0, totalWaivedPaise: 0,
  lastPaymentOn: null, closedAt: null, rolledOverFromContractId: null,
  rolledOverToContractId: null, rolloverSettledPaise: null,
  createdBy, createdAt: Timestamp.now(), updatedAt: Timestamp.now(), schemaVersion: 1,
  ...over,
});
// ₹1,00,000 at 2% per month, ₹1,000 processing fee, open-ended.
const interest = (createdBy, over = {}) => contract(createdBy, {
  kind: 'interest', interestRateBps: 200, repaymentStyle: 'openEnded',
  principalPerPeriodPaise: null,
  sanctionedPaise: 10000000, upfrontMode: 'flat', upfrontInput: 100000, upfrontPaise: 100000,
  netDisbursedPaise: 9900000, frequency: 'monthly', preferredWeekday: null, preferredMonthDay: 5,
  installmentPaise: 200000, baseInstallmentCount: 0, firstDueDate: D(30),
  ...over,
});
const fixed = (createdBy, over = {}) => interest(createdBy, {
  repaymentStyle: 'fixedPrincipal', principalPerPeriodPaise: 1000000,
  installmentPaise: 1200000, baseInstallmentCount: 10, ...over,
});
const addContract = (uid, id, data) => setDoc(doc(as(uid), p('contracts', id)), data);

// ---------------------------------------------------------------- activity
const ACT_FOR = {
  rateChange: 'interestRateChanged',
  interestWaive: 'interestWaived',
  interestCapitalise: 'interestCapitalised',
  interestDefer: 'interestDeferred',
};
const NEW_ACT_TYPES = Object.values(ACT_FOR);
const activity = (uid, type, over = {}) => omitUndefined({
  type, categories: ['money'], actorUid: uid, actorName: uid,
  actorRole: uid === 'meena' ? 'collector' : 'owner',
  occurredAt: Timestamp.now(), recordedAt: serverTimestamp(), deviceId: 'dev-1',
  subjectKind: 'contract', subjectId: 'ci', subjectLabel: 'Loan #08 · Anita Sharma',
  contractId: 'ci', borrowerId: 'b1', loanNo: 8, schemaVersion: 1,
  ...over,
});

// ---------------------------------------------------------------- events
const EVENT_TYPES = ['rateChange', 'interestWaive', 'interestCapitalise', 'interestDefer',
  'eventReversal'];
const PER_TYPE = {
  rateChange: { effectiveFrom: D(31), rateBpsBefore: 200, rateBpsAfter: 150 },
  interestWaive: { periodDueDate: D(-1), reason: 'Hospital bills' },
  interestCapitalise: { periodDueDate: D(-1), note: 'Agreed at visit' },
  interestDefer: { periodDueDate: D(-1) },
  eventReversal: { reversesEventId: 'seed-rate', reason: 'Entered by mistake' },
};
const event = (uid, type, activityId, over = {}) => omitUndefined({
  contractId: 'ci', borrowerId: 'b1', type, ...PER_TYPE[type], activityId,
  recordedBy: uid, recordedByName: uid, recordedAt: serverTimestamp(),
  clientRecordedAt: Timestamp.now(), deviceId: 'dev-1', schemaVersion: 1,
  ...over,
});
// The activity a writer pairs with an event (a reversal of the seeded
// rateChange writes interestRateChanged with meta.reversal).
const pairedActivity = (uid, type, over = {}) => (type === 'eventReversal'
  ? activity(uid, 'interestRateChanged', { meta: { reversal: true, eventId: 'x' }, ...over })
  : activity(uid, ACT_FOR[type], over));

/**
 * One batch: the activity (unless `noActivity`) and the event naming it.
 * `ev` overrides the event, `act` overrides the activity.
 */
const writeEvent = (uid, id, type, { ev = {}, act = {}, noActivity = false, cid = CID } = {}) => {
  const f = as(uid);
  const b = writeBatch(f);
  const actId = `a-${id}`;
  if (!noActivity) b.set(doc(f, p('activity', actId, cid)), pairedActivity(uid, type, act));
  b.set(doc(f, p('contractEvents', id, cid)), event(uid, type, actId, ev));
  return b.commit();
};

// ---------------------------------------------------------------- env + seed
beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-nordic-s11',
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
  await setDoc(doc(f, `companies/${OTHER}`), company(['zed'], 'Zed Finance'));
  await setDoc(doc(f, p('members', 'zed', OTHER)), member('zed', 'owner'));
  await setDoc(doc(f, p('borrowers', 'b1')), {
    name: 'Anita Sharma', nameLower: 'anita sharma', phoneE164: '+919845012890',
    archived: false, createdBy: 'ravi', createdAt: Timestamp.now(), schemaVersion: 1,
  });
  // An interest loan, a second interest loan, and an upfront loan.
  await setDoc(doc(f, p('contracts', 'ci')), interest('ravi'));
  await setDoc(doc(f, p('contracts', 'ci2')), interest('ravi', { loanNo: 9 }));
  await setDoc(doc(f, p('contracts', 'cu')), contract('ravi', { loanNo: 7 }));
  // zed's own interest loan in OTHER.
  await setDoc(doc(f, p('contracts', 'ci', OTHER)), interest('zed'));
  // Existing events: a rate change on ci, one on ci2, and a reversal on ci.
  await setDoc(doc(f, p('contractEvents', 'seed-rate')),
    stored(event('ravi', 'rateChange', 'a-seed-rate')));
  await setDoc(doc(f, p('contractEvents', 'seed-rate-ci2')),
    stored(event('ravi', 'rateChange', 'a-seed-rate-ci2', { contractId: 'ci2' })));
  await setDoc(doc(f, p('contractEvents', 'seed-rev')),
    stored(event('ravi', 'eventReversal', 'a-seed-rev')));
  // A pre-existing activity entry (cannot be reused by a new event).
  await setDoc(doc(f, p('activity', 'old-act')),
    stored(activity('ravi', 'interestWaived')));
});

beforeEach(async () => { await env.clearFirestore(); await seed(); });

// ================================================================ events
describe('contractEvents create: every type × role', () => {
  for (const type of EVENT_TYPES) {
    it(`${type}: owner allowed; collector, non-member, signed-out denied`, async () => {
      await assertSucceeds(writeEvent('ravi', `o-${type}`, type));
      await assertFails(writeEvent('meena', `c-${type}`, type));
      await assertFails(writeEvent('zed', `z-${type}`, type));
      await assertFails(writeEvent(null, `n-${type}`, type, {
        ev: { recordedBy: 'ravi' }, act: { actorUid: 'ravi' },
      }));
    });
  }

  it('a collector cannot write the event even with a pairable any-member activity', async () => {
    // paymentRecorded is any-member, so the activity alone would pass.
    const f = as('meena');
    const b = writeBatch(f);
    b.set(doc(f, p('activity', 'a-c1')), activity('meena', 'paymentRecorded', { amountPaise: 100 }));
    b.set(doc(f, p('contractEvents', 'c1')), event('meena', 'interestDefer', 'a-c1'));
    await assertFails(b.commit());
  });

  it('an owner of another company cannot write into this one; can into their own', async () => {
    await assertFails(writeEvent('zed', 'z1', 'interestDefer'));
    await assertSucceeds(writeEvent('zed', 'z2', 'interestDefer', { cid: OTHER }));
  });
});

describe('contractEvents read', () => {
  it('owner and collector can get and list by contract; non-member and signed-out cannot', async () => {
    for (const uid of ['ravi', 'meena']) {
      await assertSucceeds(getDoc(doc(as(uid), p('contractEvents', 'seed-rate'))));
      await assertSucceeds(getDocs(query(collection(as(uid), `companies/${CID}/contractEvents`),
        where('contractId', '==', 'ci'), orderBy('clientRecordedAt'))));
    }
    await assertFails(getDoc(doc(as('zed'), p('contractEvents', 'seed-rate'))));
    await assertFails(getDocs(collection(as('zed'), `companies/${CID}/contractEvents`)));
    await assertFails(getDoc(doc(as(null), p('contractEvents', 'seed-rate'))));
  });
});

describe('contractEvents immutability', () => {
  it('nobody updates or deletes an event, owners included', async () => {
    for (const uid of ['ravi', 'meena', 'zed']) {
      await assertFails(updateDoc(doc(as(uid), p('contractEvents', 'seed-rate')), { note: 'edit' }));
      await assertFails(updateDoc(doc(as(uid), p('contractEvents', 'seed-rate')), { rateBpsAfter: 100 }));
      await assertFails(deleteDoc(doc(as(uid), p('contractEvents', 'seed-rate'))));
    }
  });

  it('an existing id cannot be overwritten by a new create', async () => {
    await assertFails(writeEvent('ravi', 'seed-rate', 'rateChange'));
  });
});

describe('contractEvents bad shapes (owner)', () => {
  const bad = {
    'unknown type': ['interestDefer', { type: 'interestForgive' }],
    'unexpected key': ['interestDefer', { amountPaise: 100 }],
    'missing activityId': ['interestDefer', { activityId: undefined }],
    'recordedBy someone else': ['interestDefer', { recordedBy: 'meena' }],
    'recordedAt from the client clock': ['interestDefer', { recordedAt: Timestamp.now() }],
    'clientRecordedAt not a timestamp': ['interestDefer', { clientRecordedAt: T }],
    'missing deviceId': ['interestDefer', { deviceId: undefined }],
    'empty deviceId': ['interestDefer', { deviceId: '' }],
    'schemaVersion not an int': ['interestDefer', { schemaVersion: '1' }],
    'recordedByName too long': ['interestDefer', { recordedByName: 'x'.repeat(81) }],
    'contract missing': ['interestDefer', { contractId: 'nope' }],
    'borrower mismatch': ['interestDefer', { borrowerId: 'b2' }],
    'note too long': ['interestDefer', { note: 'x'.repeat(201) }],
    'note blank': ['interestDefer', { note: '   ' }],
    // rateChange
    'rateChange: same rate': ['rateChange', { rateBpsAfter: 200 }],
    'rateChange: rate 0': ['rateChange', { rateBpsAfter: 0 }],
    'rateChange: rate 5001': ['rateChange', { rateBpsAfter: 5001 }],
    'rateChange: before 0': ['rateChange', { rateBpsBefore: 0 }],
    'rateChange: float rate': ['rateChange', { rateBpsAfter: 150.5 }],
    'rateChange: missing effectiveFrom': ['rateChange', { effectiveFrom: undefined }],
    'rateChange: bad effectiveFrom': ['rateChange', { effectiveFrom: '05/01/2027' }],
    'rateChange: missing rateBpsBefore': ['rateChange', { rateBpsBefore: undefined }],
    'rateChange: with periodDueDate': ['rateChange', { periodDueDate: D(-1) }],
    'rateChange: with reversesEventId': ['rateChange', { reversesEventId: 'seed-rate' }],
    // waive / capitalise / defer
    'interestWaive: no reason': ['interestWaive', { reason: undefined }],
    'interestWaive: blank reason': ['interestWaive', { reason: '  ' }],
    'interestWaive: reason too long': ['interestWaive', { reason: 'x'.repeat(201) }],
    'interestWaive: no periodDueDate': ['interestWaive', { periodDueDate: undefined }],
    'interestCapitalise: no periodDueDate': ['interestCapitalise', { periodDueDate: undefined }],
    'interestCapitalise: bad periodDueDate': ['interestCapitalise', { periodDueDate: '2027-1-5' }],
    'interestDefer: no periodDueDate': ['interestDefer', { periodDueDate: undefined }],
    'interestDefer: with rate fields': ['interestDefer', { rateBpsBefore: 200, rateBpsAfter: 150 }],
    'interestDefer: with effectiveFrom': ['interestDefer', { effectiveFrom: D(31) }],
    // reversal
    'eventReversal: no reason': ['eventReversal', { reason: undefined }],
    'eventReversal: no reversesEventId': ['eventReversal', { reversesEventId: undefined }],
    'eventReversal: unknown target': ['eventReversal', { reversesEventId: 'nope' }],
    'eventReversal: target on another contract': ['eventReversal', { reversesEventId: 'seed-rate-ci2' }],
    'eventReversal: target is a reversal': ['eventReversal', { reversesEventId: 'seed-rev' }],
    'eventReversal: with periodDueDate': ['eventReversal', { periodDueDate: D(-1) }],
  };
  for (const [name, [type, ev]] of Object.entries(bad)) {
    it(`${name}: denied`, async () => {
      await assertFails(writeEvent('ravi', 'bad', type, { ev }));
    });
  }

  it('optional reason / note on the other types: allowed', async () => {
    await assertSucceeds(writeEvent('ravi', 'r1', 'rateChange', { ev: { reason: 'Festival offer', note: 'Told him' } }));
    await assertSucceeds(writeEvent('ravi', 'r2', 'interestDefer', { ev: { reason: 'Harvest', note: 'Next month' } }));
    await assertSucceeds(writeEvent('ravi', 'r3', 'interestCapitalise', { ev: { note: undefined } }));
    await assertSucceeds(writeEvent('ravi', 'r4', 'rateChange', { ev: { rateBpsBefore: 5000, rateBpsAfter: 1 } }));
  });
});

describe('contractEvents need their activity in the same batch', () => {
  it('an event without its activity: denied', async () => {
    for (const type of EVENT_TYPES) {
      await assertFails(writeEvent('ravi', `na-${type}`, type, { noActivity: true }));
    }
  });

  it('an event naming a pre-existing activity: denied', async () => {
    await assertFails(writeEvent('ravi', 'old', 'interestWaive', {
      noActivity: true, ev: { activityId: 'old-act' },
    }));
  });

  it('an activity of the wrong type: denied', async () => {
    await assertFails(writeEvent('ravi', 'w1', 'interestWaive', { act: { type: 'interestDeferred' } }));
    await assertFails(writeEvent('ravi', 'w2', 'rateChange', { act: { type: 'interestWaived' } }));
    await assertFails(writeEvent('ravi', 'w3', 'interestDefer', { act: { type: 'loanCreated', categories: ['loans'] } }));
  });

  it('an activity for another contract: denied', async () => {
    await assertFails(writeEvent('ravi', 'w4', 'interestDefer', { act: { contractId: 'ci2' } }));
    await assertFails(writeEvent('ravi', 'w5', 'interestDefer', { act: { contractId: undefined } }));
  });

  it('meta.reversal: required on a reversal, refused on anything else', async () => {
    await assertFails(writeEvent('ravi', 'w6', 'eventReversal', { act: { meta: undefined } }));
    await assertFails(writeEvent('ravi', 'w7', 'eventReversal', { act: { meta: { reversal: false } } }));
    await assertFails(writeEvent('ravi', 'w8', 'interestDefer', { act: { meta: { reversal: true } } }));
    await assertSucceeds(writeEvent('ravi', 'w9', 'interestDefer', { act: { meta: { reversal: false } } }));
  });

  it('a reversal activity must carry the reversed event\'s type', async () => {
    await assertFails(writeEvent('ravi', 'w10', 'eventReversal', { act: { type: 'interestWaived' } }));
    // Reversing a waive needs interestWaived.
    await assertSucceeds(writeEvent('ravi', 'wv', 'interestWaive'));
    await assertFails(writeEvent('ravi', 'w11', 'eventReversal', {
      ev: { reversesEventId: 'wv' }, act: { type: 'interestRateChanged' },
    }));
    await assertSucceeds(writeEvent('ravi', 'w12', 'eventReversal', {
      ev: { reversesEventId: 'wv' }, act: { type: 'interestWaived' },
    }));
  });

  it('the event and activity written in either batch order: allowed', async () => {
    const f = as('ravi');
    const b = writeBatch(f);
    b.set(doc(f, p('contractEvents', 'ord')), event('ravi', 'interestDefer', 'a-ord'));
    b.set(doc(f, p('activity', 'a-ord')), pairedActivity('ravi', 'interestDefer'));
    await assertSucceeds(b.commit());
  });
});

describe('contractEvents on a non-interest contract', () => {
  it('every type on an upfront contract: denied', async () => {
    for (const type of EVENT_TYPES) {
      await assertFails(writeEvent('ravi', `u-${type}`, type, {
        ev: { contractId: 'cu' }, act: { contractId: 'cu' },
      }));
    }
  });
});

// ================================================================ activity
describe('activity: the 4 new interest types', () => {
  for (const type of NEW_ACT_TYPES) {
    it(`${type}: owner allowed, collector / non-member denied, wrong category denied`, async () => {
      await assertSucceeds(setDoc(doc(as('ravi'), p('activity', `o-${type}`)), activity('ravi', type)));
      await assertSucceeds(setDoc(doc(as('ravi'), p('activity', `ol-${type}`)),
        activity('ravi', type, { categories: ['money', 'loans'], meta: { reversal: true } })));
      await assertFails(setDoc(doc(as('meena'), p('activity', `c-${type}`)), activity('meena', type)));
      await assertFails(setDoc(doc(as('zed'), p('activity', `z-${type}`)), activity('zed', type)));
      await assertFails(setDoc(doc(as('ravi'), p('activity', `b-${type}`)),
        activity('ravi', type, { categories: ['loans'] })));
    });
  }
});

// ================================================================ contracts create
describe('contracts create: interest branch', () => {
  it('open-ended and fixed-principal: owner allowed', async () => {
    await assertSucceeds(addContract('ravi', 'n1', interest('ravi')));
    await assertSucceeds(addContract('ravi', 'n2', fixed('ravi')));
    // No processing fee; daily; weekly; zero-count fixed style is informational.
    await assertSucceeds(addContract('ravi', 'n3', interest('ravi', {
      upfrontInput: 0, upfrontPaise: 0, netDisbursedPaise: 10000000, frequency: 'daily',
    })));
    await assertSucceeds(addContract('ravi', 'n4', interest('ravi', {
      frequency: 'weekly', preferredWeekday: 1, preferredMonthDay: null,
    })));
    await assertSucceeds(addContract('ravi', 'n5', fixed('ravi', { baseInstallmentCount: 366 })));
    await assertSucceeds(addContract('ravi', 'n6', interest('ravi', { interestRateBps: 1 })));
    await assertSucceeds(addContract('ravi', 'n7', interest('ravi', { interestRateBps: 5000 })));
    // Writers may omit null fields.
    await assertSucceeds(addContract('ravi', 'n8', interest('ravi', {
      principalPerPeriodPaise: undefined, rolledOverFromContractId: undefined,
      onboardedOn: undefined, onboardedPaymentCount: undefined, onboardedTotalPaise: undefined,
      origin: undefined, totalWaivedPaise: undefined,
    })));
  });

  it('semi-monthly and custom interest loans: allowed', async () => {
    await assertSucceeds(addContract('ravi', 'sm', interest('ravi', {
      frequency: 'semimonthly', scheduleMonthDays: [1, 16], preferredMonthDay: null,
    })));
    await assertSucceeds(addContract('ravi', 'cu2', interest('ravi', {
      frequency: 'custom', everyNWeeks: 2, preferredWeekday: 1, preferredMonthDay: null,
    })));
  });

  it('collector, non-member and signed-out: denied', async () => {
    await assertFails(addContract('meena', 'x1', interest('meena')));
    await assertFails(addContract('zed', 'x2', interest('zed')));
    await assertFails(addContract(null, 'x3', interest('ravi')));
  });

  const bad = {
    'rate 0': { interestRateBps: 0 },
    'rate 5001': { interestRateBps: 5001 },
    'rate missing': { interestRateBps: undefined },
    'rate as a float': { interestRateBps: 2.5 },
    'rate as a string': { interestRateBps: '200' },
    'unknown repayment style': { repaymentStyle: 'bullet' },
    'repayment style missing': { repaymentStyle: undefined },
    'open-ended with a principal per period': { principalPerPeriodPaise: 1000000 },
    'fee equal to sanctioned': { upfrontPaise: 10000000, netDisbursedPaise: 0 },
    'negative fee': { upfrontPaise: -1, netDisbursedPaise: 10000001 },
    'net disbursed not sanctioned − fee': { netDisbursedPaise: 9800000 },
    'first due 0': { installmentPaise: 0 },
    'base count −1': { baseInstallmentCount: -1 },
    'base count 367': { baseInstallmentCount: 367 },
    'already paid': { totalPaidPaise: 100 },
    'already waived': { totalWaivedPaise: 100 },
    'onboarded origin': { origin: 'onboarded', onboardedOn: T, onboardedPaymentCount: 1, onboardedTotalPaise: 100 },
    'rolled over from another loan': { rolledOverFromContractId: 'old' },
    'status closed': { status: 'closed' },
    'createdBy someone else': { createdBy: 'asha' },
    'bad disbursedOn': { disbursedOn: '2026/12/06' },
    'frequency missing': { frequency: undefined },
    'unknown frequency': { frequency: 'yearly' },
    'semi-monthly without days': { frequency: 'semimonthly' },
    'custom without everyNWeeks': { frequency: 'custom', preferredWeekday: 1 },
    'custom without weekday': { frequency: 'custom', everyNWeeks: 2, preferredWeekday: null },
    'unknown kind': { kind: 'flat' },
  };
  for (const [name, over] of Object.entries(bad)) {
    it(`${name}: denied`, async () => {
      await assertFails(addContract('ravi', 'bad', interest('ravi', over)));
    });
  }

  it('fixed principal without (or with a zero / float) principal per period: denied', async () => {
    await assertFails(addContract('ravi', 'f1', fixed('ravi', { principalPerPeriodPaise: undefined })));
    await assertFails(addContract('ravi', 'f2', fixed('ravi', { principalPerPeriodPaise: null })));
    await assertFails(addContract('ravi', 'f3', fixed('ravi', { principalPerPeriodPaise: 0 })));
    await assertFails(addContract('ravi', 'f4', fixed('ravi', { principalPerPeriodPaise: 100.5 })));
  });
});

describe('contracts create: upfront branch with the new frequencies', () => {
  it('semi-monthly and custom upfront loans: allowed', async () => {
    await assertSucceeds(addContract('ravi', 'u1', contract('ravi', {
      frequency: 'semimonthly', scheduleMonthDays: [1, 16], preferredWeekday: null,
    })));
    await assertSucceeds(addContract('ravi', 'u2', contract('ravi', {
      frequency: 'semimonthly', scheduleMonthDays: [31, 15], preferredWeekday: null,
    })));
    await assertSucceeds(addContract('ravi', 'u3', contract('ravi', {
      frequency: 'custom', everyNWeeks: 2, preferredWeekday: 1,
    })));
    await assertSucceeds(addContract('ravi', 'u4', contract('ravi', {
      frequency: 'custom', everyNWeeks: 8, preferredWeekday: 7,
    })));
    // kind may be written explicitly; the old frequencies are unchanged.
    await assertSucceeds(addContract('ravi', 'u5', contract('ravi', { kind: 'upfront' })));
    await assertSucceeds(addContract('ravi', 'u6', contract('ravi', {
      frequency: 'daily', preferredWeekday: null, scheduleMonthDays: null, everyNWeeks: null,
    })));
  });

  it('a collector still cannot create one', async () => {
    await assertFails(addContract('meena', 'u7', contract('meena', {
      frequency: 'semimonthly', scheduleMonthDays: [1, 16],
    })));
  });

  const bad = {
    'semi-monthly without days': { frequency: 'semimonthly' },
    'semi-monthly with one day': { frequency: 'semimonthly', scheduleMonthDays: [1] },
    'semi-monthly with three days': { frequency: 'semimonthly', scheduleMonthDays: [1, 10, 20] },
    'semi-monthly with the same day twice': { frequency: 'semimonthly', scheduleMonthDays: [5, 5] },
    'semi-monthly with day 0': { frequency: 'semimonthly', scheduleMonthDays: [0, 16] },
    'semi-monthly with day 32': { frequency: 'semimonthly', scheduleMonthDays: [1, 32] },
    'semi-monthly with string days': { frequency: 'semimonthly', scheduleMonthDays: ['1', '16'] },
    'custom without everyNWeeks': { frequency: 'custom', preferredWeekday: 1 },
    'custom every 0 weeks': { frequency: 'custom', everyNWeeks: 0, preferredWeekday: 1 },
    'custom every 9 weeks': { frequency: 'custom', everyNWeeks: 9, preferredWeekday: 1 },
    'custom without weekday': { frequency: 'custom', everyNWeeks: 2, preferredWeekday: null },
    'custom with weekday 0': { frequency: 'custom', everyNWeeks: 2, preferredWeekday: 0 },
    'custom with weekday 8': { frequency: 'custom', everyNWeeks: 2, preferredWeekday: 8 },
    'unknown frequency': { frequency: 'yearly' },
    'stray bad scheduleMonthDays': { scheduleMonthDays: [3, 3] },
    'stray bad everyNWeeks': { everyNWeeks: 12 },
    'upfront with an interest rate': { interestRateBps: 200 },
    'upfront with a repayment style': { repaymentStyle: 'openEnded' },
    'upfront with a principal per period': { principalPerPeriodPaise: 100 },
    'unknown kind': { kind: 'flat' },
  };
  for (const [name, over] of Object.entries(bad)) {
    it(`${name}: denied`, async () => {
      await assertFails(addContract('ravi', 'bad', contract('ravi', over)));
    });
  }
});

// ================================================================ contracts update
describe('contracts update on an interest loan', () => {
  it('a collector payment increment, then a close: allowed', async () => {
    await assertSucceeds(updateDoc(doc(as('meena'), p('contracts', 'ci')), {
      totalPaidPaise: increment(200000), lastPaymentOn: T, updatedAt: serverTimestamp(),
    }));
    await assertSucceeds(updateDoc(doc(as('meena'), p('contracts', 'ci')), {
      totalPaidPaise: increment(10200000), lastPaymentOn: T, updatedAt: serverTimestamp(),
      status: 'closed', closedAt: serverTimestamp(),
    }));
    const snap = await getDoc(doc(as('ravi'), p('contracts', 'ci')));
    // Interest loans legitimately collect more than sanctioned.
    expect(snap.data().totalPaidPaise).toBe(10400000);
    expect(snap.data().status).toBe('closed');
  });

  it('a collector cannot touch the terms', async () => {
    await assertFails(updateDoc(doc(as('meena'), p('contracts', 'ci')), { interestRateBps: 100 }));
  });

  it('owner: kind, rate, style and principal per period are immutable', async () => {
    const ref = doc(as('ravi'), p('contracts', 'ci'));
    await assertFails(updateDoc(ref, { kind: 'upfront' }));
    await assertFails(updateDoc(ref, { interestRateBps: 150 }));
    await assertFails(updateDoc(ref, { repaymentStyle: 'fixedPrincipal', principalPerPeriodPaise: 100 }));
    await assertFails(updateDoc(ref, { principalPerPeriodPaise: 100 }));
    // Adding kind to an upfront loan is also a change.
    await assertFails(updateDoc(doc(as('ravi'), p('contracts', 'cu')), { kind: 'interest' }));
    // Other owner edits still work.
    await assertSucceeds(updateDoc(ref, { notes: 'Shop moved', updatedAt: serverTimestamp() }));
  });
});

// ================================================================ tester-added (Sprint 11)
describe('tester: interest create boundaries', () => {
  it('custom N = 1 and N = 8 allowed on an interest loan; N = 9 and weekday 8 denied', async () => {
    await assertSucceeds(addContract('ravi', 't1', interest('ravi', {
      frequency: 'custom', everyNWeeks: 1, preferredWeekday: 3, preferredMonthDay: null,
    })));
    await assertSucceeds(addContract('ravi', 't2', interest('ravi', {
      frequency: 'custom', everyNWeeks: 8, preferredWeekday: 7, preferredMonthDay: null,
    })));
    await assertFails(addContract('ravi', 't3', interest('ravi', {
      frequency: 'custom', everyNWeeks: 9, preferredWeekday: 1, preferredMonthDay: null,
    })));
    await assertFails(addContract('ravi', 't4', interest('ravi', {
      frequency: 'custom', everyNWeeks: 2, preferredWeekday: 8, preferredMonthDay: null,
    })));
  });

  it('fixed principal with a principal per period and a rate of 5000: allowed; open-ended + part denied', async () => {
    await assertSucceeds(addContract('ravi', 't5', fixed('ravi', { interestRateBps: 5000 })));
    await assertFails(addContract('ravi', 't6', interest('ravi', {
      repaymentStyle: 'openEnded', principalPerPeriodPaise: 500000,
    })));
  });

  it('owner cannot change kind or rate through a full set() either', async () => {
    const ref = doc(as('ravi'), p('contracts', 'ci'));
    const snap = await getDoc(ref);
    await assertFails(setDoc(ref, { ...snap.data(), interestRateBps: 150 }));
    await assertFails(setDoc(ref, { ...snap.data(), kind: 'upfront' }));
  });

  it('a collector cannot reverse an event or write a rate change with a valid activity', async () => {
    await assertFails(writeEvent('meena', 'tc1', 'eventReversal'));
    await assertFails(writeEvent('meena', 'tc2', 'rateChange'));
  });
});
