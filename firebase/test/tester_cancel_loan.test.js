// Tester, Sprint 9 Task 17b "Cancel a loan entered by mistake": an
// independent replay of the cancel batch and a regression sweep of every
// earlier ledger write path against the changed contract rules. Payloads
// mirror the app (Contract.toJson incl. origin + the three cancel fields,
// LedgerTransaction.toJson). Own emulator project id, so it never shares
// data with the other suites. Run: `npm test` from firebase/.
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
  arrayUnion,
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  increment,
  serverTimestamp,
  setDoc,
  updateDoc,
  writeBatch,
} from 'firebase/firestore';

const here = dirname(fileURLToPath(import.meta.url));
const CID = 'TCX';
const NEW = '9b1c2d3e-4f5a-4b6c-8d7e-9f0a1b2c3d4e';
const ONB = '9b100000-0000-4000-8000-0000000000c1';

/** @type {import('@firebase/rules-unit-testing').RulesTestEnvironment} */
let env;
const as = (uid) => env.authenticatedContext(uid).firestore();
const p = (col, id) => `companies/${CID}/${col}/${id}`;
const now = () => Timestamp.now();

// ---------------------------------------------------------------- payloads
const contract = (createdBy, over = {}) => ({
  borrowerId: 'b1', borrowerName: 'Anita Sharma', borrowerPhoneE164: '+919845012890',
  loanNo: 4, purpose: null, status: 'active', origin: 'standard', onboardedOn: null,
  previousRef: null, onboardedPaymentCount: null, onboardedTotalPaise: null,
  sanctionedPaise: 3000000, upfrontMode: 'flat', upfrontInput: 0, upfrontPaise: 0,
  netDisbursedPaise: 3000000, frequency: 'weekly', preferredWeekday: 2, preferredMonthDay: null,
  installmentPaise: 1000000, baseInstallmentCount: 3, firstDueDate: '2023-10-31',
  disbursedOn: '2023-10-24', guarantor: null, notes: null, totalPaidPaise: 0,
  totalWaivedPaise: 0, lastPaymentOn: null, closedAt: null, rolledOverFromContractId: null,
  rolledOverToContractId: null, rolloverSettledPaise: null,
  cancelledBy: null, cancelledByName: null, cancelledReason: null,
  createdBy, createdAt: now(), updatedAt: now(), schemaVersion: 1,
  ...over,
});
const installment = (contractId, seq, over = {}) => ({
  contractId, borrowerId: 'b1', borrowerName: 'Anita Sharma', loanNo: 4, contractActive: true,
  seq, kind: 'base', dueDate: `2023-11-${String(seq * 7).padStart(2, '0')}`,
  amountDuePaise: 1000000, rescheduledOutPaise: 0, rescheduledToIds: [], rescheduledFromId: null,
  createdBy: 'ravi', createdAt: now(), schemaVersion: 1,
  ...over,
});
const tx = (contractId, recordedBy, over = {}) => ({
  contractId, borrowerId: 'b1', borrowerName: 'Anita Sharma', loanNo: 4, contractActive: true,
  type: 'payment', amountPaise: 1000000, paidOn: '2023-11-07', mode: 'cash', reference: null,
  note: null, reversesTxId: null, relatedContractId: null, rescheduleInfo: null,
  recordedBy, recordedByName: recordedBy, recordedAt: serverTimestamp(),
  clientRecordedAt: now(), deviceId: 'dev-1', schemaVersion: 1,
  ...over,
});
const INST = ['c1-i1', 'c1-i2', 'c1-i3'];
const flip = (b, f, active, txIds) => {
  for (const id of INST) b.update(doc(f, p('installments', id)), { contractActive: active });
  for (const id of txIds) b.update(doc(f, p('transactions', id)), { contractActive: active });
};

// PaymentRepository.cancelLoan: ONE batch.
const cancelBatch = (uid, { over = {}, txIds = ['c1-d'] } = {}) => {
  const f = as(uid);
  const b = writeBatch(f);
  b.update(doc(f, p('contracts', 'c1')), {
    status: 'cancelled', closedAt: now(), updatedAt: now(),
    cancelledBy: uid, cancelledByName: 'Ravi', cancelledReason: 'Entered by mistake',
    ...over,
  });
  flip(b, f, false, txIds);
  return b.commit();
};

// recordPayment (closes = the closing payment with contractActive flips).
const paymentBatch = (uid, { id = 'pay-n', amount = 500000, closes = false, txIds = ['c1-d'] } = {}) => {
  const f = as(uid);
  const b = writeBatch(f);
  b.set(doc(f, p('transactions', id)), tx('c1', uid, { amountPaise: amount, contractActive: !closes }));
  b.update(doc(f, p('contracts', 'c1')), {
    totalPaidPaise: increment(amount), lastPaymentOn: '2023-11-07', updatedAt: now(),
    ...(closes ? { status: 'closed', closedAt: now() } : {}),
  });
  if (closes) flip(b, f, false, txIds);
  return b.commit();
};

// reversePayment (reopen = the original closed the loan).
const reversalBatch = (uid, { of = 'c1-p1', amount = 1000000, reopen = false, txIds = [] } = {}) => {
  const f = as(uid);
  const b = writeBatch(f);
  b.set(doc(f, p('transactions', `rev-${of}`)), tx('c1', uid, {
    type: 'reversal', amountPaise: amount, paidOn: '2023-11-08', note: 'Wrong loan',
    reversesTxId: of, contractActive: true,
  }));
  b.update(doc(f, p('contracts', 'c1')), {
    totalPaidPaise: increment(-amount), updatedAt: now(),
    ...(reopen ? { status: 'active', closedAt: null } : {}),
  });
  if (reopen) flip(b, f, true, txIds);
  return b.commit();
};

// ------------------------------------------------------- onboarded (7b/7c)
const DAY = 86400000;
const T = new Date(Date.now() + 330 * 60000).toISOString().slice(0, 10);
const addDays = (civil, n) => new Date(Date.parse(`${civil}T00:00:00Z`) + n * DAY)
  .toISOString().slice(0, 10);
const OI = 30000;
const ODISB = addDays(T, -100);
const dueOn = (seq) => addDays(ODISB, seq);
const onbContract = (over = {}) => contract('ravi', {
  loanNo: 8, origin: 'onboarded', onboardedOn: T, onboardedPaymentCount: 20,
  onboardedTotalPaise: 20 * OI, sanctionedPaise: 3000000, netDisbursedPaise: 3000000,
  frequency: 'daily', preferredWeekday: null, installmentPaise: OI, baseInstallmentCount: 100,
  disbursedOn: ODISB, firstDueDate: dueOn(1), lastPaymentOn: dueOn(20),
  ...over,
});
const onbTx = (contractId, over = {}) => tx(contractId, 'ravi', {
  amountPaise: OI, loanNo: 8, origin: 'onboarding', openingBalance: false, paidOn: dueOn(1),
  ...over,
});
const queueEntries = Array.from({ length: 10 }, (_, k) => ({
  i: `${NEW}-q${11 + k}`, d: dueOn(11 + k), a: OI, m: 'cash', o: false,
}));
// Onboarding batch 1: contract + disbursement + loan no + sync list + 10 payments.
const onboardBatch1 = () => {
  const f = as('ravi');
  const b = writeBatch(f);
  b.set(doc(f, p('contracts', NEW)), { ...onbContract(), totalPaidPaise: increment(10 * OI) });
  b.set(doc(f, p('transactions', `${NEW}-d`)), onbTx(NEW, {
    type: 'disbursement', amountPaise: 3000000, paidOn: ODISB, mode: null,
  }));
  b.update(doc(f, `companies/${CID}`), { nextLoanNo: increment(1) });
  b.set(doc(f, p('onboardingQueues', NEW)), {
    contractId: NEW, status: 'pending', entries: queueEntries, count: 10, totalPaise: 10 * OI,
    createdBy: 'ravi', createdAt: serverTimestamp(), updatedAt: serverTimestamp(), schemaVersion: 1,
  });
  for (let k = 1; k <= 10; k++) {
    b.set(doc(f, p('transactions', `${NEW}-p${k}`)), onbTx(NEW, { paidOn: dueOn(k) }));
  }
  return b.commit();
};
// Resumer: contract increment + n queued payments.
const resumed = (contractId, from, n) => {
  const f = as('ravi');
  const b = writeBatch(f);
  b.update(doc(f, p('contracts', contractId)), { totalPaidPaise: increment(n * OI), updatedAt: now() });
  for (let k = from; k < from + n; k++) {
    b.set(doc(f, p('transactions', `${contractId}-q${k}`)), onbTx(contractId, { paidOn: dueOn(k) }));
  }
  return b.commit();
};
// 7c onboarding reversals (one batch).
const onbReversals = (ids) => {
  const f = as('ravi');
  const b = writeBatch(f);
  b.update(doc(f, p('contracts', ONB)), { totalPaidPaise: increment(-ids.length * OI), updatedAt: now() });
  ids.forEach((orig, k) => b.set(doc(f, p('transactions', `onb-rev-${orig}`)), onbTx(ONB, {
    type: 'reversal', reversesTxId: orig, paidOn: dueOn(k + 1), note: 'Onboarded by mistake',
    contractActive: false,
  })));
  return b.commit();
};

// -------------------------------------------------------------------- seed
beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-nordic-tester-cancel',
    firestore: {
      rules: readFileSync(resolve(here, '../firestore.rules'), 'utf8'),
      host: '127.0.0.1',
      port: 8080,
    },
  });
});
afterAll(async () => { await env?.cleanup(); });

const seed = ({ c1 = {}, txs = [], onb = null } = {}) => env.withSecurityRulesDisabled(async (ctx) => {
  const f = ctx.firestore();
  await setDoc(doc(f, `companies/${CID}`), {
    name: 'Sri Lakshmi Finance', nameLower: 'sri lakshmi finance', city: null, phoneE164: null,
    ownerUids: ['ravi'], nextLoanNo: 9, createdBy: 'ravi', createdAt: now(), schemaVersion: 1,
  });
  for (const [uid, role] of [['ravi', 'owner'], ['meena', 'collector']]) {
    await setDoc(doc(f, `companies/${CID}/members/${uid}`), {
      uid, role, displayName: uid, phoneE164: null, status: 'active', inviteCode: null,
      invitedBy: null, joinedAt: now(), schemaVersion: 1,
    });
  }
  await setDoc(doc(f, p('contracts', 'c1')), contract('ravi', c1));
  await Promise.all(INST.map((id, i) => setDoc(doc(f, p('installments', id)),
    installment('c1', i + 1, { contractActive: c1.status == null || c1.status === 'active' }))));
  await setDoc(doc(f, p('transactions', 'c1-d')), tx('c1', 'ravi', {
    type: 'disbursement', amountPaise: 3000000, mode: null, paidOn: '2023-10-24', recordedAt: now(),
  }));
  for (const [id, over] of txs) {
    await setDoc(doc(f, p('transactions', id)), tx('c1', 'meena', { recordedAt: now(), ...over }));
  }
  if (onb) {
    await setDoc(doc(f, p('contracts', ONB)), onbContract({ totalPaidPaise: 2 * OI, ...onb }));
    for (const k of [1, 2]) {
      await setDoc(doc(f, p('transactions', `${ONB}-p${k}`)), onbTx(ONB, {
        paidOn: dueOn(k), recordedAt: now(),
      }));
    }
  }
});
const read = async (path) => {
  let out;
  await env.withSecurityRulesDisabled(async (ctx) => {
    out = (await getDoc(doc(ctx.firestore(), path))).data();
  });
  return out;
};
const all = async (col) => {
  let out;
  await env.withSecurityRulesDisabled(async (ctx) => {
    out = (await getDocs(collection(ctx.firestore(), `companies/${CID}/${col}`))).docs.map((d) => d.data());
  });
  return out;
};

beforeEach(async () => { await env.clearFirestore(); });

// ------------------------------------------------------------------ 1. happy
describe('T17b-1 owner cancels a standard loan with no payments', () => {
  it('status cancelled, audit fields set, every doc inactive, nothing deleted', async () => {
    await seed();
    await assertSucceeds(cancelBatch('ravi'));
    const c = await read(p('contracts', 'c1'));
    expect(c.status).toBe('cancelled');
    expect(c.cancelledBy).toBe('ravi');
    expect(c.cancelledByName).toBe('Ravi');
    expect(c.cancelledReason).toBe('Entered by mistake');
    expect(c.totalPaidPaise).toBe(0);
    const inst = await all('installments');
    const txs = await all('transactions');
    expect(inst).toHaveLength(3);
    expect(txs).toHaveLength(1);
    expect([...inst, ...txs].every((d) => d.contractActive === false)).toBe(true);
  });
  it('no hard delete of the contract, an installment or the disbursement (owner)', async () => {
    await seed();
    await assertSucceeds(cancelBatch('ravi'));
    await assertFails(deleteDoc(doc(as('ravi'), p('contracts', 'c1'))));
    await assertFails(deleteDoc(doc(as('ravi'), p('installments', 'c1-i1'))));
    await assertFails(deleteDoc(doc(as('ravi'), p('transactions', 'c1-d'))));
  });
  it('a retried identical cancel batch (offline replay) is accepted (idempotent)', async () => {
    await seed();
    await assertSucceeds(cancelBatch('ravi'));
    await assertSucceeds(cancelBatch('ravi'));
  });
  it('reason of exactly 200 characters: allowed (boundary)', async () => {
    await seed();
    await assertSucceeds(cancelBatch('ravi', { over: { cancelledReason: 'x'.repeat(200) } }));
  });
});

// ---------------------------------------------------------------- 2. blocked
describe('T17b-2 blocked cases', () => {
  it('a live payment exists (totalPaidPaise > 0): denied', async () => {
    await seed({ c1: { totalPaidPaise: 1000000 }, txs: [['c1-p1', {}]] });
    await assertFails(cancelBatch('ravi', { txIds: ['c1-d', 'c1-p1'] }));
    expect((await read(p('contracts', 'c1'))).status).toBe('active');
  });
  it('a waiver exists (totalWaivedPaise > 0): denied', async () => {
    await seed({
      c1: { totalWaivedPaise: 200000 },
      txs: [['c1-w1', { type: 'waiver', mode: null, note: 'Discount', amountPaise: 200000, recordedBy: 'ravi' }]],
    });
    await assertFails(cancelBatch('ravi', { txIds: ['c1-d', 'c1-w1'] }));
  });
  it('a rolledOver (old) loan: denied', async () => {
    await seed({ c1: { status: 'rolledOver', rolledOverToContractId: NEW, closedAt: now() } });
    await assertFails(cancelBatch('ravi'));
  });
  it('a rolled-into (new) loan: denied', async () => {
    await seed({ c1: { rolledOverFromContractId: 'c0' } });
    await assertFails(cancelBatch('ravi'));
  });
  it('a closed loan: denied', async () => {
    await seed({ c1: { status: 'closed', closedAt: now() } });
    await assertFails(cancelBatch('ravi'));
  });
  it('already cancelled, re-cancel with a new reason / canceller: denied', async () => {
    await seed();
    await assertSucceeds(cancelBatch('ravi'));
    await assertFails(cancelBatch('ravi', { over: { cancelledReason: 'Duplicate' } }));
    await assertFails(cancelBatch('ravi', { over: { cancelledByName: 'Someone' } }));
  });
  it('a collector: denied (batch and status-only)', async () => {
    await seed();
    await assertFails(cancelBatch('meena'));
    await assertFails(updateDoc(doc(as('meena'), p('contracts', 'c1')), {
      status: 'cancelled', cancelledBy: 'meena', cancelledReason: 'x', updatedAt: now(),
    }));
  });
  it('empty, whitespace-only (spaces, tabs, newlines) and missing reason: denied', async () => {
    await seed();
    for (const r of ['', ' ', '   ', '\t', '\n \t ', null]) {
      await assertFails(cancelBatch('ravi', { over: { cancelledReason: r } }));
    }
  });
  it('a reason over 200 characters (201, 500): denied', async () => {
    await seed();
    await assertFails(cancelBatch('ravi', { over: { cancelledReason: 'x'.repeat(201) } }));
    await assertFails(cancelBatch('ravi', { over: { cancelledReason: 'y'.repeat(500) } }));
  });
  it('probe: the rule counts Unicode code points, not graphemes (Tamil "கி" = 2 code points)', async () => {
    await seed();
    // 101 graphemes, 202 code points: denied although the dialog's
    // maxLength: 200 (grapheme count) would let 200 such graphemes through.
    await assertFails(cancelBatch('ravi', { over: { cancelledReason: 'கி'.repeat(101) } }));
    // 100 emoji = 100 code points (200 UTF-16 units): allowed.
    await assertSucceeds(cancelBatch('ravi', { over: { cancelledReason: '😀'.repeat(100) } }));
  });
  it('cancelledBy not the caller: denied', async () => {
    await seed();
    await assertFails(cancelBatch('ravi', { over: { cancelledBy: 'meena' } }));
  });
});

// ------------------------------------------------------- 3. reverse, then OK
describe('T17b-3 after reversing the only payment, cancel is allowed', () => {
  it('payment → owner reversal → cancel: allowed, all three tx stay', async () => {
    await seed({ c1: { totalPaidPaise: 1000000 }, txs: [['c1-p1', {}]] });
    await assertFails(cancelBatch('ravi', { txIds: ['c1-d', 'c1-p1'] }));
    await assertSucceeds(reversalBatch('ravi'));
    await assertSucceeds(cancelBatch('ravi', { txIds: ['c1-d', 'c1-p1', 'rev-c1-p1'] }));
    const txs = await all('transactions');
    expect(txs.map((t) => t.type).sort()).toEqual(['disbursement', 'payment', 'reversal']);
    expect(txs.every((t) => t.contractActive === false)).toBe(true);
  });
  it('waiver → its reversal → cancel: allowed', async () => {
    await seed({
      c1: { totalWaivedPaise: 200000 },
      txs: [['c1-w1', { type: 'waiver', mode: null, note: 'Discount', amountPaise: 200000 }]],
    });
    const f = as('ravi');
    const b = writeBatch(f);
    b.set(doc(f, p('transactions', 'rev-w1')), tx('c1', 'ravi', {
      type: 'reversal', amountPaise: 200000, reversesTxId: 'c1-w1', note: 'Wrong', mode: null,
    }));
    b.update(doc(f, p('contracts', 'c1')), { totalWaivedPaise: increment(-200000), updatedAt: now() });
    await assertSucceeds(b.commit());
    await assertSucceeds(cancelBatch('ravi', { txIds: ['c1-d', 'c1-w1', 'rev-w1'] }));
  });
});

// ------------------------------------------------------------ 5. regression
describe('T17b-5 regression: earlier write paths under the new rules', () => {
  it('collector partial payment, then the closing payment with flips: allowed', async () => {
    await seed({ c1: { totalPaidPaise: 2000000 }, txs: [['c1-p1', { amountPaise: 2000000 }]] });
    await assertSucceeds(paymentBatch('meena', { id: 'pay-a', amount: 500000 }));
    await assertSucceeds(paymentBatch('meena', {
      id: 'pay-b', amount: 500000, closes: true, txIds: ['c1-d', 'c1-p1', 'pay-a'],
    }));
    const c = await read(p('contracts', 'c1'));
    expect(c.status).toBe('closed');
    expect(c.totalPaidPaise).toBe(3000000);
  });
  it('owner reversal that reopens a closed loan: allowed', async () => {
    await seed({
      c1: { status: 'closed', closedAt: now(), totalPaidPaise: 3000000 },
      txs: [['c1-p1', { amountPaise: 3000000, contractActive: false }]],
    });
    await assertSucceeds(reversalBatch('ravi', {
      amount: 3000000, reopen: true, txIds: ['c1-d', 'c1-p1'],
    }));
    const c = await read(p('contracts', 'c1'));
    expect(c.status).toBe('active');
    expect(c.totalPaidPaise).toBe(0);
  });
  it('owner close-with-waiver: allowed', async () => {
    await seed({ c1: { totalPaidPaise: 2000000 }, txs: [['c1-p1', { amountPaise: 2000000 }]] });
    const f = as('ravi');
    const b = writeBatch(f);
    b.set(doc(f, p('transactions', 'pay-w')), tx('c1', 'ravi', { amountPaise: 800000, contractActive: false }));
    b.set(doc(f, p('transactions', 'waive-1')), tx('c1', 'ravi', {
      type: 'waiver', amountPaise: 200000, mode: null, note: 'Early closure discount', contractActive: false,
    }));
    b.update(doc(f, p('contracts', 'c1')), {
      totalPaidPaise: increment(800000), totalWaivedPaise: increment(200000), lastPaymentOn: '2023-11-07',
      status: 'closed', closedAt: now(), updatedAt: now(),
    });
    flip(b, f, false, ['c1-d', 'c1-p1']);
    await assertSucceeds(b.commit());
    expect((await read(p('contracts', 'c1'))).totalWaivedPaise).toBe(200000);
  });
  it('owner rollover (old → rolledOver, new contract with null cancel fields): allowed', async () => {
    await seed({ c1: { totalPaidPaise: 2000000 }, txs: [['c1-p1', { amountPaise: 2000000 }]] });
    const f = as('ravi');
    const b = writeBatch(f);
    b.update(doc(f, p('contracts', 'c1')), {
      status: 'rolledOver', rolledOverToContractId: NEW, closedAt: now(),
      totalPaidPaise: increment(1000000), rolloverSettledPaise: 1000000, updatedAt: now(),
    });
    b.set(doc(f, p('transactions', 'settle-1')), tx('c1', 'ravi', {
      type: 'rolloverSettlement', amountPaise: 1000000, mode: null, contractActive: false,
      paidOn: '2023-12-05', relatedContractId: NEW,
    }));
    b.set(doc(f, p('contracts', NEW)), contract('ravi', {
      loanNo: 9, sanctionedPaise: 5000000, upfrontInput: 500000, upfrontPaise: 500000,
      netDisbursedPaise: 3500000, baseInstallmentCount: 5, firstDueDate: '2023-12-12',
      disbursedOn: '2023-12-05', rolledOverFromContractId: 'c1',
    }));
    for (let seq = 1; seq <= 5; seq++) {
      b.set(doc(f, p('installments', `${NEW}-i${seq}`)), installment(NEW, seq, { loanNo: 9 }));
    }
    b.set(doc(f, p('transactions', `${NEW}-d`)), tx(NEW, 'ravi', {
      type: 'disbursement', amountPaise: 3500000, mode: null, loanNo: 9, paidOn: '2023-12-05',
      relatedContractId: 'c1',
    }));
    b.update(doc(f, `companies/${CID}`), { nextLoanNo: increment(1) });
    flip(b, f, false, ['c1-d', 'c1-p1']);
    await assertSucceeds(b.commit());
    expect((await read(p('contracts', 'c1'))).status).toBe('rolledOver');
    expect((await read(p('contracts', NEW))).cancelledBy).toBeNull();
  });
  it('collector reschedule (source update + rescheduled row + reschedule tx): allowed', async () => {
    await seed();
    const f = as('meena');
    const b = writeBatch(f);
    b.update(doc(f, p('installments', 'c1-i3')), {
      rescheduledOutPaise: increment(1000000), rescheduledToIds: arrayUnion('c1-r1'),
    });
    b.set(doc(f, p('installments', 'c1-r1')), installment('c1', 4, {
      kind: 'rescheduled', rescheduledFromId: 'c1-i3', dueDate: '2023-12-08', createdBy: 'meena',
    }));
    b.set(doc(f, p('transactions', 'c1-tx-r1')), tx('c1', 'meena', {
      type: 'reschedule', amountPaise: 0, mode: null, paidOn: '2023-11-20', note: 'Harvest delayed',
      rescheduleInfo: {
        fromInstallmentId: 'c1-i3', toInstallmentId: 'c1-r1', amountPaise: 1000000, newDueDate: '2023-12-08',
      },
    }));
    await assertSucceeds(b.commit());
  });
  it('onboarding batch 1 (with sync list), then the resumer: allowed', async () => {
    await seed();
    await assertSucceeds(onboardBatch1());
    await assertSucceeds(resumed(NEW, 11, 5));
    await assertSucceeds(resumed(NEW, 16, 5));
    await assertSucceeds(updateDoc(doc(as('ravi'), p('onboardingQueues', NEW)), {
      status: 'complete', updatedAt: serverTimestamp(),
    }));
    const c = await read(p('contracts', NEW));
    expect(c.totalPaidPaise).toBe(20 * OI);
    expect(c.cancelledBy).toBeNull();
  });
  it('7c onboarded cancel: reversals, then status + cancel fields + flips: allowed', async () => {
    await seed({ onb: {} });
    await assertSucceeds(onbReversals([`${ONB}-p1`, `${ONB}-p2`]));
    const f = as('ravi');
    const b = writeBatch(f);
    b.update(doc(f, p('contracts', ONB)), {
      status: 'cancelled', closedAt: now(), updatedAt: now(),
      cancelledBy: 'ravi', cancelledByName: 'Ravi', cancelledReason: 'Onboarded by mistake',
    });
    b.update(doc(f, p('transactions', `${ONB}-p1`)), { contractActive: false });
    b.update(doc(f, p('transactions', `${ONB}-p2`)), { contractActive: false });
    await assertSucceeds(b.commit());
    const c = await read(p('contracts', ONB));
    expect(c.status).toBe('cancelled');
    expect(c.totalPaidPaise).toBe(0);
  });
  it('7c finish-cancelling: status already cancelled, remaining reversals still land', async () => {
    await seed({
      onb: {
        status: 'cancelled', closedAt: now(), cancelledBy: 'ravi', cancelledByName: 'Ravi',
        cancelledReason: 'Onboarded by mistake',
      },
    });
    await assertSucceeds(onbReversals([`${ONB}-p1`, `${ONB}-p2`]));
    expect((await read(p('contracts', ONB))).totalPaidPaise).toBe(0);
  });
  it('7c cancel of a closed onboarded loan with totals > 0 in the status batch: allowed', async () => {
    await seed({ onb: { status: 'closed', closedAt: now() } });
    await assertSucceeds(updateDoc(doc(as('ravi'), p('contracts', ONB)), {
      status: 'cancelled', updatedAt: now(), cancelledBy: 'ravi', cancelledByName: 'Ravi',
      cancelledReason: 'Onboarded by mistake',
    }));
  });
  it('payment on a cancelled loan: DENIED (collector, owner, onboarding resumer)', async () => {
    await seed({
      onb: { status: 'cancelled', cancelledBy: 'ravi', cancelledByName: 'Ravi', cancelledReason: 'x' },
    });
    await assertSucceeds(cancelBatch('ravi'));
    await assertFails(paymentBatch('meena', { id: 'pay-m' }));
    await assertFails(paymentBatch('ravi', { id: 'pay-o' }));
    await assertFails(paymentBatch('meena', { id: 'pay-mc', closes: true }));
    await assertFails(resumed(ONB, 3, 1));
    expect((await read(p('contracts', 'c1'))).totalPaidPaise).toBe(0);
  });
  it('waiver on a cancelled loan: DENIED', async () => {
    await seed();
    await assertSucceeds(cancelBatch('ravi'));
    await assertFails(updateDoc(doc(as('ravi'), p('contracts', 'c1')), {
      totalWaivedPaise: increment(100000), updatedAt: now(),
    }));
  });
  it('un-cancel (to active / closed, owner or collector): DENIED', async () => {
    await seed();
    await assertSucceeds(cancelBatch('ravi'));
    for (const [uid, status] of [['ravi', 'active'], ['ravi', 'closed'], ['meena', 'active'], ['meena', 'closed']]) {
      await assertFails(updateDoc(doc(as(uid), p('contracts', 'c1')), {
        status, closedAt: null, updatedAt: now(),
      }));
    }
    expect((await read(p('contracts', 'c1'))).status).toBe('cancelled');
  });
  it('editing cancelledReason / cancelledBy / cancelledByName after the cancel: DENIED', async () => {
    await seed({
      onb: { status: 'cancelled', cancelledBy: 'ravi', cancelledByName: 'Ravi', cancelledReason: 'x' },
    });
    await assertSucceeds(cancelBatch('ravi'));
    for (const [id, field, v] of [
      ['c1', 'cancelledReason', 'Something else'], ['c1', 'cancelledBy', 'meena'],
      ['c1', 'cancelledByName', 'Meena'], ['c1', 'cancelledReason', null],
      [ONB, 'cancelledReason', 'Edited'],
    ]) {
      await assertFails(updateDoc(doc(as('ravi'), p('contracts', id)), { [field]: v, updatedAt: now() }));
    }
  });
});

// ------------------------------------------------------------- observations
describe('T17b attempt 2: the rules check the totals BEFORE and after the write', () => {
  it('owner zeroing totalPaidPaise inside the cancel batch on a paid loan: denied', async () => {
    // Attempt 2 hardening: `before.totalPaidPaise == 0` is required too, so
    // an owner cannot set the cached total to 0 and cancel in one write.
    await seed({ c1: { totalPaidPaise: 1000000 }, txs: [['c1-p1', {}]] });
    await assertFails(cancelBatch('ravi', { over: { totalPaidPaise: 0 }, txIds: ['c1-d', 'c1-p1'] }));
    expect((await read(p('contracts', 'c1'))).status).toBe('active');
  });
  it('owner zeroing totalWaivedPaise inside the cancel batch: denied', async () => {
    await seed({ c1: { totalWaivedPaise: 200000 } });
    await assertFails(cancelBatch('ravi', { over: { totalWaivedPaise: 0 } }));
  });
});
