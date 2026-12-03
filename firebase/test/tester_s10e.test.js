// Sprint 10e (Task 42): attachments saved while creating or onboarding a
// loan. Replays the exact maps ContractRepository writes (dumped from the
// Dart code against fake_cloud_firestore on 2026-12-03): the new contract,
// its installments, the disbursement, the `nextLoanNo` increment, n
// `parentKind: contract` attachment docs (no txId) and ONE loanCreated /
// loanOnboarded activity doc with `meta.attachments`, all in one batch.
// The attachment create rule must pass through `existsAfter(contract)`.
// Firestore emulator only (no rules changes needed).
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
  getDoc,
  increment,
  serverTimestamp,
  setDoc,
  writeBatch,
} from 'firebase/firestore';

const here = dirname(fileURLToPath(import.meta.url));
const CID = 'S10E';
const NEW = '10e10e00-0000-4000-8000-000000000001';

/** @type {import('@firebase/rules-unit-testing').RulesTestEnvironment} */
let env;
const fs = (uid) => env.authenticatedContext(uid).firestore();
const p = (col, id) => `companies/${CID}/${col}/${id}`;

const DAY = 86400000;
const istToday = () => new Date(Date.now() + 330 * 60000).toISOString().slice(0, 10);
const addDays = (civil, n) => new Date(Date.parse(`${civil}T00:00:00Z`) + n * DAY)
  .toISOString().slice(0, 10);
const T = istToday();
const D = (n) => addDays(T, n);

const company = (owners) => ({
  name: 'Sri Lakshmi Finance', nameLower: 'sri lakshmi finance', city: null, phoneE164: null,
  ownerUids: owners, nextLoanNo: 3, createdBy: owners[0], createdAt: Timestamp.now(),
  schemaVersion: 1,
});
const member = (uid, role) => ({
  uid, role, displayName: uid, phoneE164: null, status: 'active', inviteCode: null,
  invitedBy: null, joinedAt: Timestamp.now(), schemaVersion: 1,
});

// Dumped `Contract.toJson` of a new weekly ₹30,000 loan (3 × ₹10,000).
const contract = (uid, over = {}) => ({
  borrowerId: 'b1', borrowerName: 'Anita Sharma', borrowerPhoneE164: '+919845012890',
  loanNo: 4, purpose: null, status: 'active', origin: 'standard', onboardedOn: null,
  previousRef: null, onboardedPaymentCount: null, onboardedTotalPaise: null,
  sanctionedPaise: 3000000, upfrontMode: 'flat', upfrontInput: 0, upfrontPaise: 0,
  netDisbursedPaise: 3000000, frequency: 'weekly', preferredWeekday: 2, preferredMonthDay: null,
  installmentPaise: 1000000, baseInstallmentCount: 3, firstDueDate: D(5), disbursedOn: T,
  guarantor: null, notes: null, totalPaidPaise: 0, totalWaivedPaise: 0, lastPaymentOn: null,
  closedAt: null, rolledOverFromContractId: null, rolledOverToContractId: null,
  rolloverSettledPaise: null, cancelledBy: null, cancelledByName: null, cancelledReason: null,
  createdBy: uid, createdAt: Timestamp.now(), updatedAt: Timestamp.now(), schemaVersion: 1,
  ...over,
});
const installment = (uid, seq, due, amountDuePaise = 1000000) => ({
  contractId: NEW, borrowerId: 'b1', borrowerName: 'Anita Sharma', loanNo: 4, contractActive: true,
  seq, kind: 'base', dueDate: due, amountDuePaise, rescheduledOutPaise: 0, rescheduledToIds: [],
  rescheduledFromId: null, createdBy: uid, createdAt: Timestamp.now(), schemaVersion: 1,
});
const tx = (uid, over = {}) => ({
  contractId: NEW, borrowerId: 'b1', borrowerName: 'Anita Sharma', loanNo: 4, contractActive: true,
  type: 'disbursement', amountPaise: 3000000, paidOn: T, mode: null, reference: null, note: null,
  reversesTxId: null, relatedContractId: null, rescheduleInfo: null, origin: 'live',
  openingBalance: false, recordedBy: uid, recordedByName: 'Ravi', recordedAt: serverTimestamp(),
  clientRecordedAt: Timestamp.now(), deviceId: 'dev-1', schemaVersion: 1,
  ...over,
});
// Dumped `Attachment.toJson` for a contract parent: no txId, optional
// caption absent when unset.
const attDoc = (id, uid, { contractId = NEW, kind = 'image', caption, txId } = {}) => ({
  parentKind: 'contract', parentId: contractId, contractId, borrowerId: 'b1',
  ...(txId ? { txId } : {}),
  kind, contentType: kind === 'image' ? 'image/jpeg' : 'application/pdf',
  fileName: kind === 'image' ? 'Photo 2026-12-03 10:00.jpg' : 'agreement.pdf',
  sizeBytes: 250000, ...(caption != null ? { caption } : {}),
  storagePath: `companies/${CID}/attachments/${id}`, status: 'pending', removed: false,
  createdBy: uid, createdByName: 'Ravi', clientCreatedAt: Timestamp.now(), deviceId: 'dev-1',
  schemaVersion: 1, createdAt: serverTimestamp(),
});
const activity = (uid, type, meta, amountPaise = 3000000) => ({
  type, categories: ['loans'], actorUid: uid, actorName: 'Ravi', actorRole: 'owner',
  occurredAt: Timestamp.now(), recordedAt: serverTimestamp(), deviceId: 'dev-1',
  subjectKind: 'contract', subjectId: NEW, subjectLabel: 'Loan #04 · Anita Sharma',
  contractId: NEW, borrowerId: 'b1', loanNo: 4, amountPaise, meta, schemaVersion: 1,
});

beforeAll(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-nordic-s10e',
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
    await setDoc(doc(f, `companies/${CID}`), company(['ravi']));
    await setDoc(doc(f, p('members', 'ravi')), member('ravi', 'owner'));
    await setDoc(doc(f, p('members', 'meena')), member('meena', 'collector'));
  });
});

/** The New loan batch with [n] attachments, as `createContract` writes it. */
const createBatch = (uid, n, { attOver = () => ({}), meta } = {}) => {
  const f = fs(uid);
  const b = writeBatch(f);
  b.set(doc(f, p('contracts', NEW)), contract(uid));
  for (let seq = 1; seq <= 3; seq++) {
    b.set(doc(f, p('installments', `${NEW}-i${seq}`)), installment(uid, seq, D(5 + 7 * (seq - 1))));
  }
  b.set(doc(f, p('transactions', `${NEW}-d`)), tx(uid));
  b.update(doc(f, `companies/${CID}`), { nextLoanNo: increment(1) });
  for (let i = 0; i < n; i++) {
    const id = `la-${i}`;
    b.set(doc(f, p('attachments', id)), attDoc(id, uid, { kind: i % 2 ? 'pdf' : 'image', ...attOver(i) }));
  }
  b.set(doc(f, p('activity', `act-create-${n}`)), activity(uid, 'loanCreated', meta ?? {
    sanctionedPaise: 3000000, disbursedOn: T, ...(n > 0 ? { attachments: n } : {}),
  }));
  return b;
};

describe('S10e: New loan with attachments (one batch)', () => {
  it('owner: contract + 3 inst + disbursement + nextLoanNo + 2 attachments + loanCreated (meta.attachments 2)', async () => {
    await assertSucceeds(createBatch('ravi', 2, { attOver: (i) => (i === 1 ? { caption: 'Signed agreement' } : {}) }).commit());
    const f = env.authenticatedContext('ravi').firestore();
    const a = (await getDoc(doc(f, p('attachments', 'la-1')))).data();
    if (a.parentKind !== 'contract' || a.parentId !== NEW || 'txId' in a) {
      throw new Error(`unexpected attachment ${JSON.stringify(a)}`);
    }
  });

  it('owner: 10 attachments (the cap) in the create batch', async () => {
    await assertSucceeds(createBatch('ravi', 10).commit());
  });

  it('daily 366-row loan + 10 attachments + activity = 380 ops in one batch', async () => {
    const f = fs('ravi');
    const b = writeBatch(f);
    b.set(doc(f, p('contracts', NEW)), contract('ravi', {
      sanctionedPaise: 3660000, netDisbursedPaise: 3660000, frequency: 'daily',
      preferredWeekday: null, installmentPaise: 10000, baseInstallmentCount: 366, firstDueDate: D(1),
    }));
    for (let seq = 1; seq <= 366; seq++) {
      b.set(doc(f, p('installments', `${NEW}-i${seq}`)), installment('ravi', seq, D(seq), 10000));
    }
    b.set(doc(f, p('transactions', `${NEW}-d`)), tx('ravi', { amountPaise: 3660000 }));
    b.update(doc(f, `companies/${CID}`), { nextLoanNo: increment(1) });
    for (let i = 0; i < 10; i++) {
      b.set(doc(f, p('attachments', `dl-${i}`)), attDoc(`dl-${i}`, 'ravi'));
    }
    b.set(doc(f, p('activity', 'act-daily')), activity('ravi', 'loanCreated',
      { sanctionedPaise: 3660000, disbursedOn: T, attachments: 10 }, 3660000));
    await assertSucceeds(b.commit());
  });

  it('a contract attachment carrying a txId fails the whole batch', async () => {
    await assertFails(createBatch('ravi', 1, { attOver: () => ({ txId: `${NEW}-d` }) }).commit());
    const c = await env.withSecurityRulesDisabled(async (ctx) =>
      (await getDoc(doc(ctx.firestore(), p('contracts', NEW)))).exists());
    if (c) throw new Error('the contract must not exist');
  });

  it('an attachment pointing at a contract that is not in the batch (nor stored) is denied', async () => {
    const f = fs('ravi');
    await assertFails(setDoc(doc(f, p('attachments', 'orphan')), attDoc('orphan', 'ravi', { contractId: 'nope' })));
  });

  it('a collector cannot create the loan, with or without attachments', async () => {
    await assertFails(createBatch('meena', 0).commit());
    await assertFails(createBatch('meena', 1).commit());
  });
});

describe('S10e: Existing loan (onboarding) batch 1 with attachments', () => {
  it('450 ops: contract (increment) + 366 inst + disbursement + nextLoanNo + 70 payments + 10 attachments + loanOnboarded', async () => {
    const f = fs('ravi');
    const b = writeBatch(f);
    const k = 70;
    const first = D(-399);
    b.set(doc(f, p('contracts', NEW)), {
      ...contract('ravi', {
        origin: 'onboarded', onboardedOn: T, previousRef: 'OLD-1', disbursedOn: D(-400),
        firstDueDate: first, sanctionedPaise: 3660000, netDisbursedPaise: 3660000,
        frequency: 'daily', preferredWeekday: null, installmentPaise: 10000,
        baseInstallmentCount: 366, onboardedPaymentCount: k, onboardedTotalPaise: k * 10000,
        lastPaymentOn: addDays(first, k - 1),
      }),
      totalPaidPaise: increment(k * 10000),
    });
    for (let seq = 1; seq <= 366; seq++) {
      b.set(doc(f, p('installments', `${NEW}-i${seq}`)), installment('ravi', seq, addDays(first, seq - 1), 10000));
    }
    const onb = { origin: 'onboarding' };
    b.set(doc(f, p('transactions', `${NEW}-d`)), tx('ravi', {
      ...onb, amountPaise: 3660000, paidOn: D(-400),
    }));
    b.update(doc(f, `companies/${CID}`), { nextLoanNo: increment(1) });
    for (let i = 1; i <= k; i++) {
      b.set(doc(f, p('transactions', `${NEW}-p${i}`)), tx('ravi', {
        ...onb, type: 'payment', amountPaise: 10000, paidOn: addDays(first, i - 1), mode: 'cash',
      }));
    }
    for (let i = 0; i < 10; i++) {
      b.set(doc(f, p('attachments', `ob-${i}`)), attDoc(`ob-${i}`, 'ravi', { kind: i % 2 ? 'pdf' : 'image' }));
    }
    b.set(doc(f, p('activity', 'act-onb')), activity('ravi', 'loanOnboarded', {
      paymentCount: k, onboardedTotalPaise: k * 10000, disbursedOn: D(-400), attachments: 10,
    }, 3660000));
    // 1 + 366 + 1 + 1 + 70 + 10 + 1 = 450
    await assertSucceeds(b.commit());
  });
});
