// Sprint 9 Task 17b: "Cancel loan" (a standard loan entered by mistake)
// replayed against the rules (emulator only). Payloads mirror EXACTLY what
// PaymentRepository.cancelLoan writes: ONE batch with the contract's
// status / closedAt / updatedAt / cancelledBy / cancelledByName /
// cancelledReason and `contractActive: false` on every installment and
// transaction. Run: `npm test` from firebase/.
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
  deleteDoc,
  doc,
  getDoc,
  increment,
  serverTimestamp,
  setDoc,
  updateDoc,
  writeBatch,
} from 'firebase/firestore';

const here = dirname(fileURLToPath(import.meta.url));
const CID = 'S9C';

/** @type {import('@firebase/rules-unit-testing').RulesTestEnvironment} */
let env;
const as = (uid) => env.authenticatedContext(uid).firestore();
const p = (col, id) => `companies/${CID}/${col}/${id}`;

// Contract.toJson: ₹30,000 weekly 3 × ₹10,000, nothing paid.
const contract = (over = {}) => ({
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
  createdBy: 'ravi', createdAt: Timestamp.now(), updatedAt: Timestamp.now(), schemaVersion: 1,
  ...over,
});
const tx = (recordedBy, over = {}) => ({
  contractId: 'c1', borrowerId: 'b1', borrowerName: 'Anita Sharma', loanNo: 4, contractActive: true,
  type: 'payment', amountPaise: 1000000, paidOn: '2023-10-31', mode: 'cash', reference: null,
  note: null, reversesTxId: null, relatedContractId: null, rescheduleInfo: null,
  recordedBy, recordedByName: recordedBy, recordedAt: serverTimestamp(),
  clientRecordedAt: Timestamp.now(), deviceId: 'dev-1', schemaVersion: 1,
  ...over,
});
const INST = ['c1-i1', 'c1-i2', 'c1-i3'];

// PaymentRepository.cancelLoan: one batch.
const cancelBatch = (uid, { contractOver = {}, txIds = ['c1-d'] } = {}) => {
  const f = as(uid);
  const b = writeBatch(f);
  b.update(doc(f, p('contracts', 'c1')), {
    status: 'cancelled', closedAt: Timestamp.now(), updatedAt: Timestamp.now(),
    cancelledBy: uid, cancelledByName: 'Ravi', cancelledReason: 'Entered by mistake',
    ...contractOver,
  });
  for (const id of INST) b.update(doc(f, p('installments', id)), { contractActive: false });
  for (const id of txIds) b.update(doc(f, p('transactions', id)), { contractActive: false });
  return b.commit();
};

// recordPayment (collector or owner): payment + running total.
const paymentBatch = (uid, id = 'pay-x') => {
  const f = as(uid);
  const b = writeBatch(f);
  b.set(doc(f, p('transactions', id)), tx(uid, { contractActive: true, amountPaise: 100000 }));
  b.update(doc(f, p('contracts', 'c1')), {
    totalPaidPaise: increment(100000), lastPaymentOn: '2023-11-07', updatedAt: Timestamp.now(),
  });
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

const seed = (contractOver = {}, extraTx = []) => env.withSecurityRulesDisabled(async (ctx) => {
  const f = ctx.firestore();
  await setDoc(doc(f, `companies/${CID}`), {
    name: 'Sri Lakshmi Finance', nameLower: 'sri lakshmi finance', city: null, phoneE164: null,
    ownerUids: ['ravi'], nextLoanNo: 5, createdBy: 'ravi', createdAt: Timestamp.now(), schemaVersion: 1,
  });
  for (const [uid, role] of [['ravi', 'owner'], ['meena', 'collector']]) {
    await setDoc(doc(f, `companies/${CID}/members/${uid}`), {
      uid, role, displayName: uid, phoneE164: null, status: 'active', inviteCode: null,
      invitedBy: null, joinedAt: Timestamp.now(), schemaVersion: 1,
    });
  }
  await setDoc(doc(f, p('contracts', 'c1')), contract(contractOver));
  await Promise.all(INST.map((id, i) => setDoc(doc(f, p('installments', id)), {
    contractId: 'c1', borrowerId: 'b1', borrowerName: 'Anita Sharma', loanNo: 4, contractActive: true,
    seq: i + 1, kind: 'base', dueDate: `2023-11-0${i + 1}`, amountDuePaise: 1000000,
    rescheduledOutPaise: 0, rescheduledToIds: [], rescheduledFromId: null,
    createdBy: 'ravi', createdAt: Timestamp.now(), schemaVersion: 1,
  })));
  await setDoc(doc(f, p('transactions', 'c1-d')), tx('ravi', {
    type: 'disbursement', amountPaise: 3000000, mode: null, paidOn: '2023-10-24',
    recordedAt: Timestamp.now(),
  }));
  for (const [id, over] of extraTx) {
    await setDoc(doc(f, p('transactions', id)), tx('ravi', { recordedAt: Timestamp.now(), ...over }));
  }
});

const readContract = async () => {
  let data;
  await env.withSecurityRulesDisabled(async (ctx) => {
    data = (await getDoc(doc(ctx.firestore(), p('contracts', 'c1')))).data();
  });
  return data;
};

describe('Task 17b: cancel a standard loan with no payments', () => {
  beforeEach(async () => { await env.clearFirestore(); await seed(); });
  it('owner, the one cancel batch: allowed', async () => {
    await assertSucceeds(cancelBatch('ravi'));
    const c = await readContract();
    expect(c.status).toBe('cancelled');
    expect(c.cancelledBy).toBe('ravi');
    expect(c.cancelledReason).toBe('Entered by mistake');
  });
  it('collector, the same batch: denied', async () => {
    await assertFails(cancelBatch('meena'));
    expect((await readContract()).status).toBe('active');
  });
  it('collector setting only status cancelled: denied', async () => {
    await assertFails(updateDoc(doc(as('meena'), p('contracts', 'c1')), {
      status: 'cancelled', updatedAt: Timestamp.now(),
    }));
  });
  it('no reason / an empty reason / a reason over 200 characters: denied', async () => {
    await assertFails(cancelBatch('ravi', { contractOver: { cancelledReason: null } }));
    await assertFails(cancelBatch('ravi', { contractOver: { cancelledReason: '   ' } }));
    await assertFails(cancelBatch('ravi', { contractOver: { cancelledReason: 'x'.repeat(201) } }));
  });
  it('cancelledBy not the caller / missing: denied', async () => {
    await assertFails(cancelBatch('ravi', { contractOver: { cancelledBy: 'meena' } }));
    await assertFails(cancelBatch('ravi', { contractOver: { cancelledBy: null } }));
  });
  it('a cancel batch that raises a total: denied', async () => {
    await assertFails(cancelBatch('ravi', { contractOver: { totalPaidPaise: increment(100000) } }));
  });
  it('contracts are never deleted', async () => {
    await assertFails(deleteDoc(doc(as('ravi'), p('contracts', 'c1'))));
  });
});

describe('Task 17b: blocked while money is recorded', () => {
  beforeEach(async () => { await env.clearFirestore(); });
  it('an unreversed payment (totalPaidPaise > 0): denied', async () => {
    await seed({ totalPaidPaise: 1000000 }, [['c1-p1', {}]]);
    await assertFails(cancelBatch('ravi', { txIds: ['c1-d', 'c1-p1'] }));
  });
  it('an unreversed waiver (totalWaivedPaise > 0): denied', async () => {
    await seed({ totalWaivedPaise: 200000 }, [['c1-w1', { type: 'waiver', mode: null, note: 'x', amountPaise: 200000 }]]);
    await assertFails(cancelBatch('ravi', { txIds: ['c1-d', 'c1-w1'] }));
  });
  it('every payment reversed (totals back to 0): allowed', async () => {
    await seed({ totalPaidPaise: 0 }, [
      ['c1-p1', {}],
      ['c1-r1', { type: 'reversal', reversesTxId: 'c1-p1', note: 'Wrong loan' }],
    ]);
    await assertSucceeds(cancelBatch('ravi', { txIds: ['c1-d', 'c1-p1', 'c1-r1'] }));
  });
  it('attempt 2: zeroing the totals inside the cancel batch: denied', async () => {
    await seed({ totalPaidPaise: 1000000, totalWaivedPaise: 200000 }, [['c1-p1', {}]]);
    await assertFails(cancelBatch('ravi', { contractOver: { totalPaidPaise: 0 }, txIds: ['c1-d', 'c1-p1'] }));
    await assertFails(cancelBatch('ravi', {
      contractOver: { totalPaidPaise: 0, totalWaivedPaise: 0 }, txIds: ['c1-d', 'c1-p1'],
    }));
    expect((await readContract()).status).toBe('active');
  });
  it('attempt 2: a replay of the same cancel batch stays allowed', async () => {
    await seed();
    await assertSucceeds(cancelBatch('ravi'));
    await assertSucceeds(cancelBatch('ravi'));
  });
  it('attempt 2: a reason over 200 code points (101 × "கி") is denied; 200 is allowed', async () => {
    await seed();
    await assertFails(cancelBatch('ravi', { contractOver: { cancelledReason: 'கி'.repeat(101) } }));
    await assertSucceeds(cancelBatch('ravi', { contractOver: { cancelledReason: 'கி'.repeat(100) } }));
  });
  it('a closed loan: denied', async () => {
    await seed({ status: 'closed', closedAt: Timestamp.now() });
    await assertFails(cancelBatch('ravi'));
  });
});

describe('Task 17b: rolled-over loans cannot be cancelled', () => {
  beforeEach(async () => { await env.clearFirestore(); });
  it('the old loan (status rolledOver): denied', async () => {
    await seed({ status: 'rolledOver', rolledOverToContractId: 'c2', totalPaidPaise: 0 });
    await assertFails(cancelBatch('ravi'));
  });
  it('the new loan (rolledOverFromContractId set): denied', async () => {
    await seed({ rolledOverFromContractId: 'c0' });
    await assertFails(cancelBatch('ravi'));
  });
});

describe('Task 17b: cancelled is terminal', () => {
  beforeEach(async () => {
    await env.clearFirestore();
    await seed();
    await assertSucceeds(cancelBatch('ravi'));
  });
  it('owner moving it back to active: denied', async () => {
    await assertFails(updateDoc(doc(as('ravi'), p('contracts', 'c1')), {
      status: 'active', closedAt: null, updatedAt: Timestamp.now(),
    }));
  });
  it('owner editing the reason / canceller afterwards: denied', async () => {
    await assertFails(updateDoc(doc(as('ravi'), p('contracts', 'c1')), {
      cancelledReason: 'Something else', updatedAt: Timestamp.now(),
    }));
    await assertFails(updateDoc(doc(as('ravi'), p('contracts', 'c1')), {
      cancelledBy: 'meena', updatedAt: Timestamp.now(),
    }));
  });
  it('a collector payment batch on the cancelled loan: denied', async () => {
    await assertFails(paymentBatch('meena'));
  });
  it('an owner payment batch on the cancelled loan: denied', async () => {
    await assertFails(paymentBatch('ravi', 'pay-o'));
    expect((await readContract()).totalPaidPaise).toBe(0);
  });
  it('an owner waiver on the cancelled loan: denied', async () => {
    await assertFails(updateDoc(doc(as('ravi'), p('contracts', 'c1')), {
      totalWaivedPaise: increment(100000), updatedAt: Timestamp.now(),
    }));
  });
  it('a harmless owner touch that keeps it cancelled: allowed', async () => {
    await assertSucceeds(updateDoc(doc(as('ravi'), p('contracts', 'c1')), {
      updatedAt: Timestamp.now(),
    }));
  });
  it('members still read it; the docs stay (no delete)', async () => {
    await assertSucceeds(getDoc(doc(as('meena'), p('contracts', 'c1'))));
    await assertFails(deleteDoc(doc(as('ravi'), p('transactions', 'c1-d'))));
    await assertFails(deleteDoc(doc(as('ravi'), p('installments', 'c1-i1'))));
  });
});
