// Multi-loan payment (Task 9): replays the exact ChunkedBatch that
// PaymentRepository.recordCombinedPayment writes
// (lib/features/payments/data/payment_repository.dart) against the rules:
// batch 1 = per part a payment tx (with the shared groupId) + a contract
// increment (closing parts also status closed / closedAt), ONE
// `combinedPaymentRecorded` activity (borrower subject, no contractId /
// loanNo, meta.parts list) and the attachment docs; then the spill batch
// flipping contractActive on the closing loan's installments / txs.
// ActivityWriter drops null fields; LedgerTransaction omits a null groupId.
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
  doc,
  increment,
  serverTimestamp,
  setDoc,
  writeBatch,
} from 'firebase/firestore';

const here = dirname(fileURLToPath(import.meta.url));
const CID = 'COMB';
const GROUP = '7f3c2a10-5b6d-4e8f-9a01-23456789abcd';
const PAID_ON = '2026-12-15';
const T0 = Timestamp.fromDate(new Date('2026-11-01T04:30:00Z'));

/** @type {import('@firebase/rules-unit-testing').RulesTestEnvironment} */
let env;
const as = (uid) => env.authenticatedContext(uid).firestore();
const p = (col, id) => `companies/${CID}/${col}/${id}`;

const company = () => ({
  name: 'Sri Lakshmi Finance', nameLower: 'sri lakshmi finance', city: null, phoneE164: null,
  ownerUids: ['ravi'], nextLoanNo: 4, createdBy: 'ravi', createdAt: T0, schemaVersion: 1,
});
const member = (uid, role) => ({
  uid, role, displayName: uid, phoneE164: null, status: 'active', inviteCode: null,
  invitedBy: null, joinedAt: T0, schemaVersion: 1,
});
const borrower = () => ({
  name: 'Anita Sharma', nameLower: 'anita sharma', phoneE164: '+919812345678',
  altPhoneE164: null, address: null, notes: null, archived: false,
  createdBy: 'ravi', createdAt: T0, updatedAt: T0, schemaVersion: 1,
});
// Three upfront loans of ₹30,000 (3 weekly × ₹10,000), ₹10,000 paid on each.
const contract = (loanNo) => ({
  borrowerId: 'b1', borrowerName: 'Anita Sharma', borrowerPhoneE164: '+919812345678',
  loanNo, purpose: null, status: 'active', origin: 'standard', onboardedOn: null,
  previousRef: null, onboardedPaymentCount: null, onboardedTotalPaise: null,
  sanctionedPaise: 3000000, upfrontMode: 'flat', upfrontInput: 0, upfrontPaise: 0,
  netDisbursedPaise: 3000000, frequency: 'weekly', preferredWeekday: 2, preferredMonthDay: null,
  installmentPaise: 1000000, baseInstallmentCount: 3, firstDueDate: '2026-11-24',
  disbursedOn: '2026-11-17', guarantor: null, notes: null, totalPaidPaise: 1000000,
  totalWaivedPaise: 0, lastPaymentOn: '2026-11-24', closedAt: null,
  rolledOverFromContractId: null, rolledOverToContractId: null, rolloverSettledPaise: null,
  cancelledBy: null, cancelledByName: null, cancelledReason: null,
  createdBy: 'ravi', createdAt: T0, updatedAt: T0, schemaVersion: 1,
});
const installment = (contractId, loanNo, seq) => ({
  contractId, borrowerId: 'b1', borrowerName: 'Anita Sharma', loanNo, contractActive: true,
  seq, kind: 'base', dueDate: `2026-12-0${seq}`,
  amountDuePaise: 1000000, rescheduledOutPaise: 0, rescheduledToIds: [], rescheduledFromId: null,
  createdBy: 'ravi', createdAt: T0, schemaVersion: 1,
});
// LedgerTransaction.toJson of a live payment part (groupId set).
const payTx = (uid, contractId, loanNo, amountPaise, over = {}) => ({
  contractId, borrowerId: 'b1', borrowerName: 'Anita Sharma', loanNo, contractActive: true,
  type: 'payment', amountPaise, paidOn: PAID_ON, mode: 'upi', reference: 'UPI 4471',
  note: null, reversesTxId: null, relatedContractId: null, rescheduleInfo: null,
  origin: 'live', openingBalance: false, groupId: GROUP,
  recordedBy: uid, recordedByName: uid, recordedAt: serverTimestamp(),
  clientRecordedAt: Timestamp.now(), deviceId: 'dev-1', schemaVersion: 1,
  ...over,
});
const attDoc = (id, uid, txId, contractId) => ({
  parentKind: 'transaction', parentId: txId, contractId, borrowerId: 'b1', txId,
  kind: 'image', contentType: 'image/jpeg', fileName: 'Photo 2026-12-15 10:00.jpg',
  sizeBytes: 250000, storagePath: `companies/${CID}/attachments/${id}`,
  status: 'pending', removed: false, createdBy: uid, createdByName: uid,
  clientCreatedAt: Timestamp.now(), deviceId: 'dev-1', schemaVersion: 1,
  createdAt: serverTimestamp(),
});

// c1 ₹5,000, c2 ₹3,000 (partial), c3 ₹20,000 (closes it): ₹28,000 total.
const LOANS = [
  { id: 'c1', loanNo: 1, share: 500000, closes: false },
  { id: 'c2', loanNo: 2, share: 300000, closes: false },
  { id: 'c3', loanNo: 3, share: 2000000, closes: true },
];
const TOTAL = LOANS.reduce((s, l) => s + l.share, 0);
const OLD_INST = (cid) => [1, 2, 3].map((seq) => `${cid}-i${seq}`);
const OLD_TX = (cid) => [`${cid}-d`, `${cid}-p1`];

// ActivityBuilder.combinedPaymentRecorded through ActivityWriter.
const combinedActivity = (uid, role, over = {}) => ({
  type: 'combinedPaymentRecorded',
  categories: LOANS.some((l) => l.closes) ? ['money', 'loans'] : ['money'],
  actorUid: uid, actorName: uid, actorRole: role,
  occurredAt: Timestamp.now(), recordedAt: serverTimestamp(), deviceId: 'dev-1',
  subjectKind: 'borrower', subjectId: 'b1', subjectLabel: 'Anita Sharma', borrowerId: 'b1',
  amountPaise: TOTAL, mode: 'upi', schemaVersion: 1,
  meta: {
    parts: LOANS.map((l) => ({
      contractId: l.id, loanNo: l.loanNo, amountPaise: l.share, closes: l.closes,
    })),
    groupId: GROUP, paidOn: PAID_ON, attachments: 1,
  },
  ...over,
});

/** Batch 1 of recordCombinedPayment. */
const batch1 = (uid, role, { act = {}, tx = {}, actId = 'act-1' } = {}) => {
  const f = as(uid);
  const b = writeBatch(f);
  for (const l of LOANS) {
    b.set(doc(f, p('transactions', `tx-${l.id}`)),
      payTx(uid, l.id, l.loanNo, l.share, { contractActive: !l.closes, ...tx }));
    b.update(doc(f, p('contracts', l.id)), {
      totalPaidPaise: increment(l.share), lastPaymentOn: PAID_ON, updatedAt: Timestamp.now(),
      ...(l.closes ? { status: 'closed', closedAt: Timestamp.now() } : {}),
    });
  }
  b.set(doc(f, p('activity', actId)), combinedActivity(uid, role, act));
  // Attachments go on the largest share's payment (c3).
  b.set(doc(f, p('attachments', `att-${actId}`)), attDoc(`att-${actId}`, uid, 'tx-c3', 'c3'));
  return b.commit();
};

/** Spill batch: contractActive false on the closing loan's docs. */
const spill = (uid) => {
  const f = as(uid);
  const b = writeBatch(f);
  for (const id of OLD_INST('c3')) b.update(doc(f, p('installments', id)), { contractActive: false });
  for (const id of OLD_TX('c3')) b.update(doc(f, p('transactions', id)), { contractActive: false });
  return b.commit();
};

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-nordic',
    firestore: {
      rules: readFileSync(resolve(here, '../firestore.rules'), 'utf8'),
      host: '127.0.0.1',
      port: 8080,
    },
  });
});
afterAll(async () => { await env?.cleanup(); });

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const f = ctx.firestore();
    await setDoc(doc(f, `companies/${CID}`), company());
    await setDoc(doc(f, p('members', 'ravi')), member('ravi', 'owner'));
    await setDoc(doc(f, p('members', 'meena')), member('meena', 'collector'));
    await setDoc(doc(f, p('borrowers', 'b1')), borrower());
    for (const l of LOANS) {
      await setDoc(doc(f, p('contracts', l.id)), contract(l.loanNo));
      for (const [i, id] of OLD_INST(l.id).entries()) {
        await setDoc(doc(f, p('installments', id)), installment(l.id, l.loanNo, i + 1));
      }
      const [d, p1] = OLD_TX(l.id);
      const { groupId: _g, ...single } = payTx('ravi', l.id, l.loanNo, 3000000,
        { type: 'disbursement', mode: null, reference: null, paidOn: '2026-11-17', recordedAt: T0 });
      await setDoc(doc(f, p('transactions', d)), single);
      const { groupId: _h, ...paid } = payTx('meena', l.id, l.loanNo, 1000000,
        { paidOn: '2026-11-24', recordedAt: T0 });
      await setDoc(doc(f, p('transactions', p1)), paid);
    }
  });
});

describe('Task 9: combined payment (3 loans, one closing)', () => {
  it('owner: batch 1 allowed, then the spill flips allowed', async () => {
    await assertSucceeds(batch1('ravi', 'owner'));
    await assertSucceeds(spill('ravi'));
  });

  it('collector: batch 1 allowed, then the spill flips allowed', async () => {
    await assertSucceeds(batch1('meena', 'collector'));
    await assertSucceeds(spill('meena'));
  });

  it('no part closes: categories [money] only, allowed', async () => {
    const f = as('meena');
    const b = writeBatch(f);
    for (const l of LOANS.slice(0, 2)) {
      b.set(doc(f, p('transactions', `tx-${l.id}`)), payTx('meena', l.id, l.loanNo, l.share));
      b.update(doc(f, p('contracts', l.id)), {
        totalPaidPaise: increment(l.share), lastPaymentOn: PAID_ON, updatedAt: Timestamp.now(),
      });
    }
    const { attachments: _a, ...meta } = combinedActivity('meena', 'collector').meta;
    b.set(doc(f, p('activity', 'act-open')), combinedActivity('meena', 'collector', {
      categories: ['money'], amountPaise: 800000,
      meta: { ...meta, parts: meta.parts.slice(0, 2) },
    }));
    await assertSucceeds(b.commit());
  });

  it('interest-loan part snapshot fields in meta.parts: allowed', async () => {
    const base = combinedActivity('meena', 'collector');
    const parts = base.meta.parts.map((x, i) => (i === 0
      ? { ...x, interestPaise: 200000, principalPaise: 250000, deferredPaise: 50000 }
      : x));
    await assertSucceeds(batch1('meena', 'collector', { act: { meta: { ...base.meta, parts } } }));
  });

  it('a non-member: denied', async () => {
    await assertFails(batch1('zed', 'collector'));
  });

  it("wrong primary category ('loans' first): denied", async () => {
    await assertFails(batch1('meena', 'collector', { act: { categories: ['loans', 'money'] } }));
  });

  it("wrong category ('team'): denied", async () => {
    await assertFails(batch1('ravi', 'owner', { act: { categories: ['team'] } }));
  });

  it('an unknown activity type: still denied', async () => {
    await assertFails(batch1('ravi', 'owner', { act: { type: 'combinedPaymentRecordedX' } }));
  });

  it('activity actorUid different from the caller: denied', async () => {
    await assertFails(batch1('meena', 'collector', { act: { actorUid: 'ravi', actorName: 'ravi' } }));
  });

  it('groupId as a number: denied', async () => {
    await assertFails(batch1('meena', 'collector', { tx: { groupId: 12345 } }));
  });

  it('groupId longer than 64 characters: denied', async () => {
    await assertFails(batch1('meena', 'collector', { tx: { groupId: 'g'.repeat(65) } }));
  });

  it('a single payment without groupId still allowed (older shape)', async () => {
    const f = as('meena');
    const b = writeBatch(f);
    const { groupId: _g, ...single } = payTx('meena', 'c1', 1, 500000);
    b.set(doc(f, p('transactions', 'tx-single')), single);
    b.update(doc(f, p('contracts', 'c1')), {
      totalPaidPaise: increment(500000), lastPaymentOn: PAID_ON, updatedAt: Timestamp.now(),
    });
    await assertSucceeds(b.commit());
  });

  it('activity meta with more than 12 keys: denied', async () => {
    const base = combinedActivity('meena', 'collector');
    const extra = Object.fromEntries(Array.from({ length: 10 }, (_, i) => [`k${i}`, i]));
    await assertFails(batch1('meena', 'collector', { act: { meta: { ...base.meta, ...extra } } }));
  });
});
